use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use kourier_backend::model::Message;
use kourier_backend::{backend, UiEvent};

use super::find;
use crate::ffi;

impl ffi::MessageList {
    /// Follows the connection from now on. Call once.
    pub fn watch(self: Pin<&mut Self>) {
        let ui = self.qt_thread();
        let mut events = backend().subscribe();
        backend().spawn(async move {
            while let Some(event) = events.recv().await {
                let sent = match event {
                    UiEvent::Connected => ui.queue(|mut list| {
                        list.as_mut().refresh();
                        list.fetch_people();
                    }),
                    UiEvent::Message { message, .. } => {
                        ui.queue(move |list| list.received(*message))
                    }
                    _ => continue,
                };
                if sent.is_err() {
                    break;
                }
            }
        });
    }

    fn received(mut self: Pin<&mut Self>, message: Message) {
        if let Some(reported) = self.as_mut().rust_mut().reacting.get_mut(&message.id) {
            *reported = true;
        }
        if message.conversation_id != self.conversation {
            return self.received_elsewhere(message);
        }
        if message.is_deleted {
            if let Some(row) = self.position(&message.id) {
                self.remove(row);
            }
            return;
        }
        if message.is_empty() {
            return;
        }
        let from_me = message.from_me;
        self.as_mut().upsert(message);
        self.as_mut().fetch_pictures();
        if !from_me {
            self.message_arrived();
        }
    }

    /// Keeps a conversation opened before up to date. New messages load when it opens again.
    fn received_elsewhere(self: Pin<&mut Self>, message: Message) {
        let mut rust = self.rust_mut();
        let Some(cached) = rust.cache.get_mut(&message.conversation_id) else { return };
        let Some(row) = find(&cached.items, &message.id, &message.tmp_id) else { return };
        if message.is_deleted {
            cached.items.remove(row);
        } else if !message.is_empty() {
            cached.items[row].update(message);
        }
    }

    /// Forgets everything after a logout.
    pub fn clear(mut self: Pin<&mut Self>) {
        self.as_mut().load(&Default::default());
        let mut rust = self.as_mut().rust_mut();
        rust.cache.clear();
        rust.uploads.drain().for_each(|(_, upload)| upload.cancel());
    }
}
