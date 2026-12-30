//! The desktop keyring, through libsecret's `secret-tool` and the Secret Service API.
//! It works with both GNOME Keyring and KWallet.

use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::time::Duration;

use tokio::io::AsyncWriteExt;
use tokio::process::Command;

/// `secret-tool` cuts longer secrets short and still reports success.
const MAX_LEN: usize = 8192;
/// Long enough to type a password when the keyring asks for one.
const WAIT: Duration = Duration::from_secs(120);
const ATTRIBUTES: [&str; 4] = ["service", "org.kourier", "kind", "login"];
/// Finds the item even in a locked keyring, where `secret-tool` only says nothing.
const SEARCH: [&str; 8] = [
    "call",
    "--session",
    "--dest=org.freedesktop.secrets",
    "--object-path=/org/freedesktop/secrets",
    "--method=org.freedesktop.Secret.Service.SearchItems",
    "--timeout=10",
    "--",
    "{'service': 'org.kourier', 'kind': 'login'}",
];

pub struct Keyring {
    program: PathBuf,
    /// Asks the keyring service directly.
    gdbus: PathBuf,
}

impl Default for Keyring {
    fn default() -> Self {
        Keyring { program: "secret-tool".into(), gdbus: "gdbus".into() }
    }
}

struct Reply {
    ok: bool,
    stdout: Vec<u8>,
    stderr: String,
}

/// Runs a program to its end.
async fn run(program: &Path, args: &[&str], input: &str) -> Result<Reply, String> {
    let name = program.file_name().unwrap_or_default().to_string_lossy();
    let mut child = Command::new(program)
        .args(args)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .kill_on_drop(true)
        .spawn()
        .map_err(|e| format!("{name} did not start: {e}"))?;
    let mut stdin = child.stdin.take().expect("piped");
    let exchange = async {
        // A tool that quits early closes the pipe. Its own message says why.
        let _ = stdin.write_all(input.as_bytes()).await;
        drop(stdin);
        child.wait_with_output().await
    };
    let out = tokio::time::timeout(WAIT, exchange)
        .await
        .map_err(|_| "the keyring did not answer".to_owned())?
        .map_err(|e| format!("{name} failed: {e}"))?;
    Ok(Reply {
        ok: out.status.success(),
        stdout: out.stdout,
        stderr: String::from_utf8_lossy(&out.stderr).trim().to_owned(),
    })
}

impl Keyring {
    async fn run(&self, args: &[&str], input: &str) -> Result<Reply, String> {
        run(&self.program, &[args, &ATTRIBUTES].concat(), input).await
    }

    /// Whether a login is stored, in a locked keyring too.
    async fn exists(&self) -> Result<bool, String> {
        let reply = run(&self.gdbus, &SEARCH, "").await?;
        if !reply.ok {
            return Err(message(&reply));
        }
        // Two lists of object paths, for unlocked and locked items.
        Ok(String::from_utf8_lossy(&reply.stdout).contains("'/"))
    }

    pub async fn store(&self, secret: &str) -> Result<(), String> {
        if secret.len() > MAX_LEN {
            return Err("the login is too large for the keyring".into());
        }
        let reply = self.run(&["store", "--label=Kourier login"], secret).await?;
        if reply.ok && reply.stderr.is_empty() { Ok(()) } else { Err(message(&reply)) }
    }

    /// `None` when nothing is stored.
    pub async fn load(&self) -> Result<Option<String>, String> {
        let reply = self.run(&["lookup"], "").await?;
        if reply.ok {
            let text = String::from_utf8(reply.stdout);
            return text.map(Some).map_err(|_| "the saved login is damaged".to_owned());
        }
        if !reply.stderr.is_empty() || self.exists().await? {
            return Err(message(&reply));
        }
        Ok(None)
    }

    /// Succeeds when nothing was stored.
    pub async fn delete(&self) -> Result<(), String> {
        // `clear` skips locked items without a word. `lookup` asks to unlock them.
        self.run(&["lookup"], "").await?;
        let reply = self.run(&["clear"], "").await?;
        if self.exists().await? { Err(message(&reply)) } else { Ok(()) }
    }
}

fn message(reply: &Reply) -> String {
    if reply.stderr.is_empty() {
        "the keyring is locked or refused".into()
    } else {
        reply.stderr.chars().take(200).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    /// Stand-ins that run shell scripts. The item exists when there is a file `item`.
    fn fake(name: &str, script: &str) -> Keyring {
        let dir = std::env::temp_dir().join(format!("kourier-keyring-{}-{name}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir(&dir).unwrap();
        let write = |name: &str, script: &str| {
            let program = dir.join(name);
            let script = format!("#!/bin/sh\ncd '{}'\n{script}\n", dir.display());
            std::fs::write(&program, script).unwrap();
            std::fs::set_permissions(&program, PermissionsExt::from_mode(0o700)).unwrap();
            program
        };
        let search = "test -e item && echo \"(@ao [], [objectpath '/org/1'])\" || echo '(@ao [], @ao [])'";
        Keyring { program: write("secret-tool", script), gdbus: write("gdbus", search) }
    }

    #[tokio::test]
    async fn stores_loads_and_deletes() {
        let ring = fake(
            "ok",
            "case $1 in store) cat >item;; lookup) cat item 2>/dev/null;; clear) rm item 2>/dev/null;; esac",
        );
        assert_eq!(ring.load().await, Ok(None));
        ring.store("{\"a\":\"line\\n\"}").await.unwrap();
        assert_eq!(ring.load().await.unwrap().unwrap(), "{\"a\":\"line\\n\"}");
        ring.delete().await.unwrap();
        ring.delete().await.unwrap();
        assert_eq!(ring.load().await, Ok(None));
    }

    #[tokio::test]
    async fn a_locked_keyring_is_an_error_and_not_an_empty_one() {
        let ring = fake("locked", "touch item; echo 'secret-tool: Cannot get secret of a locked object' >&2; exit 1");
        for result in [ring.load().await.map(drop), ring.store("x").await, ring.delete().await] {
            assert!(result.unwrap_err().contains("locked"));
        }
    }

    /// `secret-tool` fails without a message when the user closes the unlock prompt.
    #[tokio::test]
    async fn a_silent_failure_with_a_stored_login_is_an_error() {
        let ring = fake("silent", "exit 1");
        assert_eq!(ring.load().await, Ok(None));
        std::fs::write(ring.program.with_file_name("item"), "x").unwrap();
        assert!(ring.load().await.unwrap_err().contains("locked"));
        assert!(ring.delete().await.unwrap_err().contains("locked"));
    }

    #[tokio::test]
    async fn a_missing_tool_is_an_error() {
        let ring = Keyring { program: "/nonexistent/secret-tool".into(), ..Default::default() };
        assert!(ring.load().await.unwrap_err().contains("did not start"));
    }

    #[tokio::test]
    async fn never_stores_part_of_a_login() {
        let ring = fake("long", "cat >/dev/null; echo 'secret-tool: password is too long' >&2");
        assert!(ring.store("short").await.unwrap_err().contains("too long"));
        assert!(ring.store(&"x".repeat(MAX_LEN + 1)).await.unwrap_err().contains("too large"));
    }
}
