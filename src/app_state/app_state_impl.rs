use core::pin::Pin;
use cxx_qt::Threading;
use cxx_qt_lib::QString;
use kourier_backend::{backend, SignInStage, UiEvent};

use crate::ffi;

#[derive(Default)]
pub struct AppStateRust {
    pub logged_in: bool,
    pub login_in_progress: bool,
    pub pairing_emoji: QString,
    pub status_message: QString,
    pub connection_status: QString,
}

impl ffi::AppState {
    /// Loads the saved login and starts listening to the connection. Call once.
    pub fn initialize(self: Pin<&mut Self>) {
        let ui = self.qt_thread();
        let mut events = backend().subscribe();
        backend().spawn(async move {
            while let Some(event) = events.recv().await {
                let sent = match event {
                    UiEvent::Status(text) => ui.queue(move |mut app| {
                        app.as_mut().set_connection_status(QString::from(&text));
                    }),
                    UiEvent::Notice(text) => ui.queue(move |app| app.notice(&QString::from(&text))),
                    UiEvent::LoggedOut(reason) => ui.queue(move |app| app.logged_out(&reason)),
                    _ => continue,
                };
                if sent.is_err() {
                    break;
                }
            }
        });

        let ui = self.qt_thread();
        backend().spawn(async move {
            backend().cache().trim();
            backend().gifs().forget_files();
            backend().pasted().clear();
            let restored = backend().restore().await;
            let _ = ui.queue(move |mut app| {
                let logged_in = matches!(restored, Ok(true));
                app.as_mut().set_logged_in(logged_in);
                if logged_in {
                    backend().connect();
                }
                app.as_mut().initialized(logged_in);
                if let Err(e) = restored {
                    let text = format!("The saved login could not be read. {e}");
                    app.notice(&QString::from(&text));
                }
            });
        });
    }

    /// Opens the Google sign-in window, then waits for the phone.
    pub fn start_login(mut self: Pin<&mut Self>, remember: bool) {
        if *self.logged_in() || *self.login_in_progress() {
            return;
        }
        self.as_mut().set_login_in_progress(true);

        let ui = self.qt_thread();
        backend().spawn(async move {
            let stages = ui.clone();
            let result = backend()
                .sign_in(remember, move |stage| {
                    let (text, emoji) = match stage {
                        SignInStage::Window => ("Sign in to Google in the window that opened.", ""),
                        SignInStage::Phone => ("Contacting your phone…", ""),
                        SignInStage::Emoji(e) => ("Tap this emoji on your phone.", e),
                    };
                    let _ = stages.queue(move |mut app| {
                        app.as_mut().set_status_message(QString::from(text));
                        app.as_mut().set_pairing_emoji(QString::from(emoji));
                    });
                })
                .await;
            let _ = ui.queue(move |mut app| {
                app.as_mut().set_login_in_progress(false);
                app.as_mut().set_pairing_emoji(QString::default());
                match result {
                    Ok(warning) => {
                        app.as_mut().set_status_message(QString::default());
                        app.as_mut().set_logged_in(true);
                        backend().connect();
                        if let Some(warning) = warning {
                            app.notice(&QString::from(&warning));
                        }
                    }
                    Err(e) => app.as_mut().set_status_message(QString::from(&e)),
                }
            });
        });
    }

    pub fn cancel_login(self: Pin<&mut Self>) {
        backend().cancel_sign_in();
    }

    pub fn logout(mut self: Pin<&mut Self>) {
        self.as_mut().set_connection_status(QString::from("Logging out…"));
        let ui = self.qt_thread();
        backend().spawn(async move {
            let left_over = backend().log_out().await.err();
            let _ = ui.queue(move |app| app.logged_out(left_over.as_deref().unwrap_or("Logged out")));
        });
    }

    fn logged_out(mut self: Pin<&mut Self>, reason: &str) {
        self.as_mut().set_connection_status(QString::default());
        self.as_mut().set_logged_in(false);
        self.notice(&QString::from(reason));
    }

    /// Takes over from another browser session, or connects again after a refusal.
    pub fn activate(self: Pin<&mut Self>) {
        let ui = self.qt_thread();
        backend().spawn(async move {
            if let Err(e) = backend().activate().await {
                eprintln!("refresh: {e}");
                let _ = ui.queue(move |app| {
                    app.notice(&QString::from(&format!("Could not refresh: {e}")));
                });
            }
        });
    }

    pub fn clear_cache(self: Pin<&mut Self>) {
        backend().clear_cache();
    }
}
