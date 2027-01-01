use core::pin::Pin;
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::Arc;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QList, QString, QStringList};
use kourier_backend::{backend, clipboard, Paste};

use super::utils::{file_url, local_path};
use crate::ffi;

/// Most files to take from one paste. More is likely a mistake, and each would be a message.
const MOST_FILES: usize = 10;
/// Most pictures to check at the same time. Each can need some hundred megabytes.
const MOST_CHECKS: usize = 2;

/// Takes pictures and files from the clipboard. Reads it only when the user pastes.
#[derive(Default)]
pub struct PasteboardRust {
    pub busy: bool,
    working: usize,
    /// Ends the work for the open conversation.
    stop: Arc<AtomicBool>,
    /// Each check holds one, also while it is being stopped.
    checks: Arc<()>,
}

fn strings(list: &QStringList) -> Vec<String> {
    QList::<QString>::from(list).iter().map(|s| s.to_string()).collect()
}

impl ffi::Pasteboard {
    /// Looks at the formats only.
    pub fn can_paste(&self) -> bool {
        clipboard::may_hold_files(&strings(&ffi::clipboard_formats()))
    }

    /// Returns false when the clipboard has something for the text field instead. `repeated` is for a key
    /// that is held down, which only repeats text.
    pub fn paste(mut self: Pin<&mut Self>, repeated: bool) -> bool {
        let formats = strings(&ffi::clipboard_formats());
        if !clipboard::may_hold_files(&formats) && !formats.iter().any(|f| f.starts_with("image/")) {
            return false;
        }
        let files = strings(&ffi::clipboard_files());
        let text = || ffi::clipboard_text().to_string();
        let html = || ffi::clipboard_html().to_string();
        match clipboard::decide(&formats, !files.is_empty(), text, html) {
            Paste::Text => return false,
            _ if repeated => {}
            Paste::Unsupported => self.failed(&QString::from("This kind of picture cannot be sent.")),
            Paste::Files => {
                for file in files.iter().take(MOST_FILES) {
                    self.as_mut().added(&QString::from(file));
                }
                if files.len() > MOST_FILES {
                    self.failed(&QString::from(&format!("Only the first {MOST_FILES} files were added.")));
                }
            }
            Paste::Picture(format) => self.add_picture(format),
        }
        true
    }

    /// Checks and saves the picture on another thread.
    fn add_picture(mut self: Pin<&mut Self>, format: &str) {
        if Arc::strong_count(&self.checks) > MOST_CHECKS {
            return self.failed(&QString::from("Wait until the last picture is ready."));
        }
        let data = ffi::clipboard_data(&QString::from(format));
        self.as_mut().rust_mut().working += 1;
        self.as_mut().set_busy(true);
        let (ui, stop, check) = (self.qt_thread(), self.stop.clone(), self.checks.clone());
        backend().spawn_blocking(move || {
            let name = uuid::Uuid::new_v4().to_string();
            let opens = |kind: &str| {
                // The app may be closing by now, and Qt with it.
                // SAFETY: `stop` lives longer than the call and is atomic.
                !stop.load(Relaxed) && unsafe { ffi::picture_opens(&data, &QString::from(kind), stop.as_ptr()) }
            };
            let result = backend().pasted().add(&name, data.as_slice(), opens);
            drop((data, check));
            let path = result.as_ref().ok().cloned();
            let sent = ui.queue(move |mut board| {
                if stop.load(Relaxed) {
                    if let Ok(path) = result {
                        backend().pasted().discard(&path);
                    }
                    return;
                }
                board.as_mut().rust_mut().working -= 1;
                let busy = board.working > 0;
                board.as_mut().set_busy(busy);
                match result {
                    Ok(path) => board.added(&file_url(&path)),
                    Err(why) => board.failed(&QString::from(why)),
                }
            });
            if let (Err(_), Some(path)) = (sent, path) {
                backend().pasted().discard(&path);
            }
        });
    }

    /// Stops the checks. A picture still on its way belongs to the conversation that is open now, and to no other.
    pub fn cancel(mut self: Pin<&mut Self>) {
        self.stop.store(true, Relaxed);
        let mut inner = self.as_mut().rust_mut();
        inner.stop = Arc::default();
        inner.working = 0;
        self.set_busy(false);
    }

    /// Deletes the file of a pasted picture. Leaves files alone that the user copied.
    pub fn discard(self: Pin<&mut Self>, url: &QString) {
        if let Some(path) = local_path(url) {
            backend().pasted().discard(&path);
        }
    }
}
