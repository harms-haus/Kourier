use std::path::PathBuf;

use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kourier_backend::model::{Delivery, Media, Message};
use kourier_backend::{backend, media, CancelToken, SendError};

use super::{Item, MediaState};
use crate::app_state::utils::{file_url, local_path};
use crate::ffi;

/// The RCS limit.
const MAX_FILE: u64 = 100 << 20;

impl ffi::MessageList {
    fn outgoing(&self, body: &str, reply_to: &QString) -> Message {
        let id = uuid::Uuid::new_v4().to_string();
        let now = chrono::Utc::now().timestamp_micros();
        let mut message = Message::outgoing(id, self.conversation.clone(), body.to_owned(), now);
        message.reply_to = Some(reply_to.to_string()).filter(|id| !id.is_empty());
        message
    }

    fn finish_send(mut self: Pin<&mut Self>, id: &str, result: Result<(), SendError>) {
        self.as_mut().rust_mut().uploads.remove(id);
        // On success the phone reports the message itself.
        let text = match result {
            Ok(()) | Err(SendError::Cancelled) => return,
            Err(SendError::NoAnswer) => "The phone has not answered. It may still send this.".into(),
            Err(SendError::Failed(e)) => {
                self.as_mut().edit(id, |item| item.message.delivery = Delivery::Failed);
                format!("Not sent: {e}")
            }
        };
        eprintln!("send: {text}");
        self.failed(&QString::from(&text));
    }

    /// `reply_to` is the id of the message to answer, or empty.
    pub fn send_message(mut self: Pin<&mut Self>, text: &QString, reply_to: &QString) {
        let body = text.to_string().trim().to_owned();
        if body.is_empty() || self.conversation.is_empty() {
            return;
        }
        let message = self.outgoing(&body, reply_to);
        let (id, to) = (message.id.clone(), message.conversation_id.clone());
        let reply_to = message.reply_to.clone();
        self.as_mut().insert(0, message.into());
        let ui = self.qt_thread();
        backend().spawn(async move {
            let result = backend().send_text(&to, body, reply_to, id.clone()).await;
            let _ = ui.queue(move |list| list.finish_send(&id, result));
        });
    }

    /// Returns false when the file cannot be sent at all.
    pub fn send_media(
        mut self: Pin<&mut Self>,
        url: &QString,
        text: &QString,
        reply_to: &QString,
    ) -> bool {
        let Some(path) = local_path(url).filter(|_| !self.conversation.is_empty()) else {
            return false;
        };
        let caption = text.to_string().trim().to_owned();
        match std::fs::metadata(&path) {
            Ok(meta) if meta.len() > MAX_FILE => {
                self.failed(&QString::from("Not sent: larger than 100 MB"));
                return false;
            }
            Err(e) => {
                self.failed(&QString::from(&format!("Not sent: {e}")));
                return false;
            }
            Ok(_) => {}
        }

        let mime = media::mime_for(&path);
        let mut message = self.outgoing(&caption, reply_to);
        if mime == "application/octet-stream" {
            let name = path.file_name().unwrap_or_default().to_string_lossy();
            message.body = format!("{caption}\n[Attachment: {name}]").trim().to_owned();
        } else {
            message.media = Some(Media::local(mime));
        }
        let (id, to) = (message.id.clone(), message.conversation_id.clone());
        let reply_to = message.reply_to.clone();
        let mut item = Item::from(message);
        let is_picture = mime.starts_with("image/");
        if !is_picture {
            item.media_url = file_url(&path);
            item.media_state = MediaState::Ready;
        }
        let pasted = backend().pasted().take(&path);
        item.pasted = pasted.clone();
        self.as_mut().insert(0, item);

        let cancel = CancelToken::new();
        self.as_mut().rust_mut().uploads.insert(id.clone(), cancel.clone());
        if mime.starts_with("video/") {
            self.as_mut().show_still(id.clone(), path.clone());
        }
        let ui = self.qt_thread();
        backend().spawn(async move {
            if is_picture {
                let shown = backend().cache().preview_of(&path).await;
                let id = id.clone();
                let _ = ui.queue(move |list| list.show_picture(&id, shown));
            }
            let result = backend().send_file(&to, &path, caption, reply_to, id.clone(), &cancel).await;
            drop(pasted);
            let _ = ui.queue(move |list| list.finish_send(&id, result));
        });
        true
    }

    fn show_picture(self: Pin<&mut Self>, id: &str, file: Option<PathBuf>) {
        self.edit(id, |item| match file {
            Some(file) => {
                item.media_url = file_url(&file);
                item.media_state = MediaState::Ready;
            }
            None => item.media_state = MediaState::Refused,
        });
    }

    fn show_still(self: Pin<&mut Self>, id: String, video: PathBuf) {
        let ui = self.qt_thread();
        backend().spawn(async move {
            if let Some(still) = backend().cache().preview_of(&video).await {
                let _ = ui.queue(move |list| {
                    list.edit(&id, |item| item.thumbnail_url = file_url(&still));
                });
            }
        });
    }

    /// Finds what to show for a picture or video the user is about to send. There may be nothing.
    pub fn request_thumbnail(self: Pin<&mut Self>, url: &QString) {
        let Some(path) = local_path(url) else { return };
        let (ui, url) = (self.qt_thread(), url.clone());
        backend().spawn(async move {
            if let Some(still) = backend().cache().preview_of(&path).await {
                let _ = ui.queue(move |list| list.thumbnail_ready(&url, &file_url(&still)));
            }
        });
    }

    /// -1 for a folder or anything else that is not a file.
    pub fn get_file_size(&self, url: &QString) -> i64 {
        local_path(url)
            .and_then(|path| std::fs::metadata(path).ok())
            .filter(|meta| meta.is_file())
            .map_or(-1, |meta| meta.len() as i64)
    }

    /// Tells the other side that the user is typing. It wears off by itself.
    pub fn send_typing(self: Pin<&mut Self>) {
        let conversation = self.conversation.clone();
        backend().spawn(async move {
            if let Err(e) = backend().typing(&conversation).await {
                eprintln!("typing: {e}");
            }
        });
    }

    /// Deletes a message on the phone. One that is not there yet is cancelled or dropped.
    pub fn delete_message(mut self: Pin<&mut Self>, id: &QString) {
        let id = id.to_string();
        let Some(row) = self.position(&id) else { return };
        let local = self.items[row].message.is_local();
        self.as_mut().remove(row);
        if let Some(upload) = self.as_mut().rust_mut().uploads.remove(&id) {
            upload.cancel();
        }
        if local {
            return;
        }
        let ui = self.qt_thread();
        backend().spawn(async move {
            if let Err(e) = backend().delete_message(&id).await {
                let _ = ui.queue(move |mut list| {
                    list.as_mut().failed(&QString::from(&format!("Not deleted: {e}")));
                    list.refresh();
                });
            }
        });
    }
}
