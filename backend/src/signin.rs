//! Google sign-in: a helper process shows the browser window, then the phone confirms.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::process::Stdio;
use std::time::Duration;

use gmessages_proto::{
    AccountPairingOptions, CancelToken, Error, PairingError, pair_with_google_account,
};
use serde::Deserialize;
use tokio::io::AsyncReadExt;
use tokio::process::Command;

use crate::login::{Browser, Login};

/// Where the library expects the BotGuard token among the cookies.
const BOTGUARD_KEY: &str = "__botguard";
/// How long the user may take to tap the emoji.
const PAIRING_WAIT: Duration = Duration::from_secs(180);

/// Progress to show in the sign-in dialog.
pub enum SignInStage {
    /// The Google window is open.
    Window,
    /// Signed in to Google. The phone is being contacted.
    Phone,
    /// The user has to tap this emoji on the phone.
    Emoji(&'static str),
}

/// What the helper prints: one JSON object, then it exits.
#[derive(Deserialize)]
#[serde(rename_all = "snake_case")]
enum Reply {
    Credentials { cookies: BTreeMap<String, String>, botguard: String },
    Error(String),
}

fn helper() -> PathBuf {
    std::env::current_exe()
        .map(|exe| exe.with_file_name("kourier-signin"))
        .unwrap_or_else(|_| "kourier-signin".into())
}

fn parse(reply: &[u8]) -> Result<(BTreeMap<String, String>, Browser), String> {
    let (mut cookies, botguard) = match serde_json::from_slice(reply) {
        Ok(Reply::Credentials { cookies, botguard }) => (cookies, botguard),
        Ok(Reply::Error(e)) => return Err(e),
        Err(_) => return Err("the sign-in window closed unexpectedly".into()),
    };
    let browser = serde_json::from_str(&botguard)
        .map_err(|_| "the sign-in window sent an unreadable token".to_owned())?;
    cookies.insert(BOTGUARD_KEY.into(), botguard);
    Ok((cookies, browser))
}

async fn ask_google(cancel: &CancelToken) -> Result<(BTreeMap<String, String>, Browser), String> {
    let mut child = Command::new(helper())
        // The helper quits when this pipe closes, so it cannot outlive Kourier.
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        // WebKit can log page addresses.
        .stderr(Stdio::null())
        .env("WEBKIT_DISABLE_DMABUF_RENDERER", "1")
        .kill_on_drop(true)
        .spawn()
        .map_err(|e| format!("the sign-in window did not start: {e}"))?;
    let mut stdout = child.stdout.take().expect("piped");
    let mut reply = Vec::new();
    tokio::select! {
        read = stdout.read_to_end(&mut reply) => {
            read.map_err(|e| format!("the sign-in window failed: {e}"))?;
        }
        _ = cancel.cancelled() => return Err("Sign-in cancelled".into()),
    }
    parse(&reply)
}

/// Runs the whole sign-in.
pub async fn sign_in(
    cancel: &CancelToken,
    mut on_stage: impl FnMut(SignInStage) + Send,
) -> Result<Login, String> {
    on_stage(SignInStage::Window);
    let (cookies, browser) = ask_google(cancel).await?;
    on_stage(SignInStage::Phone);

    let pairing = pair_with_google_account(
        browser.config(),
        cookies,
        AccountPairingOptions::default(),
        cancel,
        |prompt| on_stage(SignInStage::Emoji(prompt.emoji)),
    );
    tokio::pin!(pairing);
    let session = match tokio::time::timeout(PAIRING_WAIT, &mut pairing).await {
        Ok(result) => result.map_err(|e| explain(&e))?,
        Err(_) => {
            // Withdraw the request, so that a late tap cannot leave the phone paired.
            cancel.cancel();
            match tokio::time::timeout(Duration::from_secs(15), &mut pairing).await {
                // The tap came just in time.
                Ok(Ok(session)) => session,
                _ => return Err(explain(&PairingError::TimedOut.into())),
            }
        }
    };
    Ok(Login { session, browser })
}

fn explain(e: &Error) -> String {
    let Error::Pairing(e) = e else {
        return format!("Pairing failed: {e}");
    };
    match e {
        PairingError::WrongEmoji => "The wrong emoji was tapped. Try again.".into(),
        PairingError::CancelledOnPhone => "Pairing was cancelled on the phone.".into(),
        PairingError::Cancelled => "Sign-in cancelled".into(),
        PairingError::TimedOut => "The phone did not answer in time. Is it online?".into(),
        PairingError::NoPhone => {
            "This Google account has no phone with Google Messages. Check that the phone uses the \
             same account."
                .into()
        }
        PairingError::BadCookies(why) => format!("Google refused the sign-in: {why}"),
        e => format!("Pairing failed: {e}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn credentials_carry_the_token_and_the_browser() {
        let reply = r#"{"credentials":{"cookies":{"SID":"s"},
            "botguard":"{\"token\":\"t\",\"salt\":\"x\",\"user_agent\":\"UA\"}"}}"#;
        let (cookies, browser) = parse(reply.as_bytes()).unwrap();
        assert!(cookies.contains_key("SID") && cookies.contains_key(BOTGUARD_KEY));
        assert_eq!(browser.user_agent, "UA");
    }

    #[test]
    fn failures_are_reported_without_the_input() {
        assert_eq!(parse(br#"{"error":"Sign-in cancelled"}"#).unwrap_err(), "Sign-in cancelled");
        for bad in ["", "secret", r#"{"credentials":{"cookies":{"SID":"secret"},"botguard":"secret"}}"#] {
            assert!(!parse(bad.as_bytes()).unwrap_err().contains("secret"));
        }
    }

    #[test]
    fn pairing_errors_are_explained() {
        assert!(explain(&PairingError::WrongEmoji.into()).contains("wrong emoji"));
        assert!(explain(&PairingError::BadCookies("HTTP 403".into()).into()).contains("403"));
    }
}
