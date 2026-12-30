use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kourier_backend::{backend, first_link};

use super::Link;
use crate::ffi;

impl ffi::MessageList {
    /// Stops all fetches. The messages can ask again later.
    pub fn stop_link_previews(self: Pin<&mut Self>) {
        backend().stop_link_previews();
        for item in &mut self.rust_mut().items {
            if matches!(item.link, Link::Pending) {
                item.link = Link::Unknown;
            }
        }
    }

    /// Fetches the preview card of a message that is on screen. It happens only then, so
    /// opening the app does not contact every site that anyone ever sent.
    pub fn request_link_preview(mut self: Pin<&mut Self>, id: &QString) {
        let id = id.to_string();
        let Some(row) = self.position(&id).filter(|_| self.link_previews) else { return };
        let item = &self.items[row];
        if !matches!(item.link, Link::Unknown) {
            return;
        }
        let link = first_link(&item.message.body).map(str::to_owned);
        self.as_mut().rust_mut().items[row].link =
            if link.is_some() { Link::Pending } else { Link::None };
        let Some(link) = link else { return };
        let ui = self.qt_thread();
        let fetch = backend().link_preview(link.clone());
        backend().spawn(async move {
            let found = fetch.await;
            let _ = ui.queue(move |list| {
                // The message can have its final id by now, but its text stays.
                let same = |body: &str| first_link(body) == Some(link.as_str());
                let id = match list.position(&id) {
                    Some(_) => id,
                    None => match list.items.iter().find(|i| i.message.tmp_id == id) {
                        Some(i) => i.message.id.clone(),
                        None => id,
                    },
                };
                list.edit(&id, |item| {
                    // Not pending any more when the fetch was stopped.
                    if matches!(item.link, Link::Pending) && same(&item.message.body) {
                        item.link = found.map_or(Link::None, Link::Shown);
                    }
                });
            });
        });
    }
}
