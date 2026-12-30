//! The Google sign-in window. Kourier runs this as a separate process, because the window
//! uses GTK and Kourier uses Qt, and so that the browser engine's memory is freed afterwards.
//!
//! It prints one line of JSON to stdout, a pipe to Kourier, and exits:
//! `{"credentials":{"cookies":{…},"botguard":"…"}}` or `{"error":"…"}`. It writes
//! credentials nowhere else.

use std::collections::BTreeMap;
use std::io::{IsTerminal, Read, Write};
use std::time::{Duration, Instant};

use serde_json::{Value, json};
use tao::dpi::LogicalSize;
use tao::event::{Event, WindowEvent};
use tao::event_loop::{ControlFlow, EventLoopBuilder};
use tao::platform::unix::WindowExtUnix;
use tao::window::WindowBuilder;
use wry::{PageLoadEvent, WebViewBuilder, WebViewBuilderExtUnix};

type Cookies = BTreeMap<String, String>;

const SIGN_IN: &str =
    "https://accounts.google.com/AccountChooser?continue=https://messages.google.com/web/config";
const CONFIG_URL: &str = "https://messages.google.com/web/config";
const REQUIRED: [&str; 6] = ["SID", "HSID", "SSID", "APISID", "SAPISID", "OSID"];
const OPTIONAL: &str = "__Secure-1PSIDTS";
/// From mautrix-gmessages, by way of gmessages-tui PR 1, plus a check that Google's script
/// comes from `www.google.com`.
const BOTGUARD_JS: &str = include_str!("botguard.js");
/// Longer than the script's own 25 second limit.
const TOKEN_WAIT: Duration = Duration::from_secs(35);
/// How long the page may take to set its last cookies.
const COOKIE_WAIT: Duration = Duration::from_secs(10);
const COOKIE_POLL: Duration = Duration::from_millis(500);

enum Ui {
    Loaded,
    Token(String),
    ParentGone,
}

fn is_messages_page(url: &str) -> bool {
    url == CONFIG_URL || url.starts_with(&format!("{CONFIG_URL}?"))
}

fn pairing_cookies(all: impl Iterator<Item = (String, String)>) -> Option<Cookies> {
    let cookies: Cookies = all
        .filter(|(name, value)| {
            (REQUIRED.contains(&name.as_str()) || name == OPTIONAL) && !value.is_empty()
        })
        .collect();
    REQUIRED.iter().all(|name| cookies.contains_key(*name)).then_some(cookies)
}

/// Checks that the script's reply holds a token. The error never quotes the reply.
fn check_token(reply: &str) -> Result<(), String> {
    let value: Value =
        serde_json::from_str(reply).map_err(|_| "unreadable reply from the page".to_owned())?;
    let has = |key: &str| value[key].as_str().is_some_and(|text| !text.is_empty());
    if has("token") && has("salt") {
        Ok(())
    } else {
        Err(value["error"].as_str().unwrap_or("incomplete token").chars().take(200).collect())
    }
}

fn main() {
    let no_core_dumps = libc::rlimit { rlim_cur: 0, rlim_max: 0 };
    // SAFETY: setrlimit only reads the struct, which outlives the call.
    unsafe { libc::setrlimit(libc::RLIMIT_CORE, &no_core_dumps) };
    if std::io::stdout().is_terminal() {
        eprintln!("This is Kourier's sign-in window. Kourier starts it when you log in.");
        std::process::exit(2);
    }

    let event_loop = EventLoopBuilder::<Ui>::with_user_event().build();
    let parent = event_loop.create_proxy();
    std::thread::spawn(move || {
        // Kourier never writes here. The read ends when Kourier does.
        let _ = std::io::stdin().read(&mut [0]);
        let _ = parent.send_event(Ui::ParentGone);
    });
    let window = WindowBuilder::new()
        .with_title("Sign in to Google Messages - Kourier")
        .with_inner_size(LogicalSize::new(520.0, 720.0))
        .build(&event_loop)
        .expect("window");
    let (loaded, token) = (event_loop.create_proxy(), event_loop.create_proxy());
    let webview = WebViewBuilder::new()
        .with_incognito(true)
        .with_url(SIGN_IN)
        .with_ipc_handler(move |request| {
            let _ = token.send_event(Ui::Token(request.body().clone()));
        })
        .with_on_page_load_handler(move |event, _url| {
            if matches!(event, PageLoadEvent::Finished) {
                let _ = loaded.send_event(Ui::Loaded);
            }
        })
        .build_gtk(window.default_vbox().expect("GTK window"))
        .expect("web view");

    let on_messages = |view: &wry::WebView| view.url().is_ok_and(|url| is_messages_page(&url));
    // Set once the config page loads: when to stop looking for its cookies.
    let mut cookies_by: Option<Instant> = None;
    // Cookies waiting for their token, and when to give up.
    let mut pending: Option<(Cookies, Instant)> = None;
    let mut started = false;

    event_loop.run(move |event, _, flow| {
        let mut finish: Option<Value> = None;
        match event {
            Event::UserEvent(Ui::Loaded) if !started && on_messages(&webview) => {
                started = true;
                cookies_by = Some(Instant::now() + COOKIE_WAIT);
            }
            // Only from the trusted page, and only while a token is awaited.
            Event::UserEvent(Ui::Token(reply)) if on_messages(&webview) => {
                if let Some((cookies, _)) = pending.take() {
                    finish = Some(match check_token(&reply) {
                        Ok(()) => json!({"credentials": {"cookies": cookies, "botguard": reply}}),
                        Err(e) => json!({"error": format!("Google gave no sign-in token: {e}")}),
                    });
                }
            }
            Event::UserEvent(Ui::ParentGone) => {
                *flow = ControlFlow::Exit;
                return;
            }
            Event::WindowEvent { event: WindowEvent::CloseRequested, .. } => {
                finish = Some(json!({"error": "Sign-in cancelled"}));
            }
            _ => {}
        }

        if let Some(deadline) = cookies_by {
            let cookies = webview.cookies_for_url(CONFIG_URL).ok().and_then(|all| {
                pairing_cookies(
                    all.into_iter().map(|c| (c.name().to_owned(), c.value().to_owned())),
                )
            });
            if let Some(cookies) = cookies {
                cookies_by = None;
                pending = Some((cookies, Instant::now() + TOKEN_WAIT));
                if webview.evaluate_script(BOTGUARD_JS).is_err() {
                    finish = Some(json!({"error": "the token script did not start"}));
                }
            } else if Instant::now() >= deadline {
                finish = Some(json!({"error": "signed in, but Google's cookies are missing"}));
            }
        }
        if pending.as_ref().is_some_and(|(_, deadline)| Instant::now() >= *deadline) {
            finish = Some(json!({"error": "Google gave no sign-in token in time"}));
        }

        *flow = if let Some(reply) = finish {
            (cookies_by, pending) = (None, None);
            let sent = writeln!(std::io::stdout(), "{reply}");
            ControlFlow::ExitWithCode(sent.is_err().into())
        } else if cookies_by.is_some() {
            ControlFlow::WaitUntil(Instant::now() + COOKIE_POLL)
        } else if let Some((_, deadline)) = &pending {
            ControlFlow::WaitUntil(*deadline)
        } else {
            ControlFlow::Wait
        };
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_real_config_page_is_trusted() {
        assert!(is_messages_page("https://messages.google.com/web/config"));
        assert!(is_messages_page("https://messages.google.com/web/config?x=1"));
        for url in [
            "http://messages.google.com/web/config",
            "https://messages.google.com.evil.test/web/config",
            "https://messages.google.com@evil.test/web/config",
            "https://messages.google.com/web/config-evil",
        ] {
            assert!(!is_messages_page(url), "{url}");
        }
    }

    #[test]
    fn keeps_only_pairing_cookies_and_needs_all_of_them() {
        let pairs = |names: &[&str]| {
            names.iter().map(|n| (n.to_string(), "v".to_owned())).collect::<Vec<_>>().into_iter()
        };
        let cookies =
            pairing_cookies(pairs(&["SID", "HSID", "SSID", "APISID", "SAPISID", "OSID", "NID"]));
        assert_eq!(cookies.unwrap().len(), 6);
        assert!(pairing_cookies(pairs(&["SID", "HSID"])).is_none());
    }

    #[test]
    fn token_replies_are_checked_without_echoing_the_token() {
        assert!(check_token(r#"{"token":"abc","salt":"s"}"#).is_ok());
        assert_eq!(check_token(r#"{"error":"timed out"}"#).unwrap_err(), "timed out");
        for bad in [r#"{"token":"secret"}"#, "secret-not-json"] {
            assert!(!check_token(bad).unwrap_err().contains("secret"));
        }
    }
}
