//! The messages of the open conversation, newest first.

mod events;
mod files;
mod load;
mod send;

use std::collections::HashMap;

use core::pin::Pin;
use cxx_qt::CxxQtType;
use cxx_qt_lib::QString;
use kourier_backend::model::Message;
use kourier_backend::{CancelToken, Cursor};

use super::utils::{format_human_message_time, format_section_date};
use crate::ffi::{self, QHash_i32_QByteArray, QModelIndex, QVariant};

const ROLES: [&str; 18] = [
    "body",
    "from_me",
    "transport_type",
    "message_id",
    "status",
    "time",
    "section_date",
    "is_start_of_day",
    "is_info",
    "avatar_url",
    "is_media",
    "mime_type",
    "media_url",
    "media_state",
    "thumbnail_url",
    "media_width",
    "media_height",
    "is_local",
];
/// How many conversations to keep in memory.
const CACHED: usize = 10;

#[derive(Clone, Copy, PartialEq)]
enum MediaState {
    /// Waits for a click.
    Offered,
    Loading,
    Ready,
    Failed,
}

#[derive(Clone)]
struct Item {
    message: Message,
    media_url: QString,
    thumbnail_url: QString,
    media_state: MediaState,
}

impl From<Message> for Item {
    fn from(message: Message) -> Self {
        let is_video = message.media.as_ref().is_some_and(|m| m.is_video());
        Item {
            message,
            media_url: QString::default(),
            thumbnail_url: QString::default(),
            media_state: if is_video { MediaState::Offered } else { MediaState::Loading },
        }
    }
}

impl Item {
    /// Takes a newer version of the message and keeps the file if it is still the same one.
    fn update(&mut self, message: Message) {
        let same_file = match (&self.message.media, &message.media) {
            // Our own copy is as good as the one the phone made from it.
            (Some(old), Some(new)) => self.message.is_local() || old.is_same_file(new),
            _ => false,
        };
        if same_file {
            self.message = message;
        } else {
            *self = Item::from(message);
        }
    }
}

/// Finds a message by its id, or by the temporary id it had on its way.
fn find(items: &[Item], id: &str, tmp_id: &str) -> Option<usize> {
    items.iter().position(|i| i.message.id == id || (!tmp_id.is_empty() && i.message.id == tmp_id))
}

struct Cached {
    items: Vec<Item>,
    next: Option<Cursor>,
}

#[derive(Default)]
pub struct MessageListRust {
    pub loading: bool,
    pub loading_more: bool,
    items: Vec<Item>,
    conversation: String,
    next: Option<Cursor>,
    cache: HashMap<String, Cached>,
    /// Pictures by participant id.
    avatars: HashMap<String, QString>,
    /// Uploads that can still be stopped, by temporary id.
    uploads: HashMap<String, CancelToken>,
    /// Stops the automatic downloads of the conversation shown before.
    downloads: Option<CancelToken>,
}

impl ffi::MessageList {
    pub fn row_count(&self, _parent: &QModelIndex) -> i32 {
        self.items.len() as i32
    }

    pub fn data(&self, index: &QModelIndex, role: i32) -> QVariant {
        let row = index.row() as usize;
        let Some(item) = self.items.get(row) else {
            return QVariant::default();
        };
        let m = &item.message;
        let text = |s: &str| QVariant::from(&QString::from(s));
        match role {
            0 => text(&m.body),
            1 => QVariant::from(&m.from_me),
            2 => QVariant::from(&m.transport),
            3 => text(&m.id),
            4 => text(m.delivery.as_str()),
            5 => text(&format_human_message_time(m.timestamp)),
            6 => text(&format_section_date(m.timestamp)),
            7 => {
                let day = |i: &Item| format_section_date(i.message.timestamp);
                QVariant::from(&self.items.get(row + 1).is_none_or(|older| day(older) != day(item)))
            }
            8 => QVariant::from(&m.is_notice),
            9 => QVariant::from(&self.avatars.get(&m.sender_id).cloned().unwrap_or_default()),
            10 => QVariant::from(&m.media.is_some()),
            11 => text(m.media.as_ref().map_or("", |media| &media.mime)),
            12 => QVariant::from(&item.media_url),
            13 => text(match item.media_state {
                MediaState::Offered => "offered",
                MediaState::Loading => "loading",
                MediaState::Ready => "ready",
                MediaState::Failed => "failed",
            }),
            14 => QVariant::from(&item.thumbnail_url),
            15 => QVariant::from(&m.media.as_ref().map_or(0, |media| media.width)),
            16 => QVariant::from(&m.media.as_ref().map_or(0, |media| media.height)),
            17 => QVariant::from(&m.is_local()),
            _ => QVariant::default(),
        }
    }

    pub fn role_names(&self) -> QHash_i32_QByteArray {
        let mut roles = QHash_i32_QByteArray::default();
        for (i, name) in ROLES.into_iter().enumerate() {
            roles.insert(i as i32, name.into());
        }
        roles
    }

    fn position(&self, id: &str) -> Option<usize> {
        find(&self.items, id, "")
    }

    fn row_changed(mut self: Pin<&mut Self>, row: usize) {
        let index = self.index(row as i32, 0, &QModelIndex::default());
        self.as_mut().data_changed(&index, &index);
    }

    fn insert(mut self: Pin<&mut Self>, row: usize, item: Item) {
        self.as_mut().begin_insert_rows(&QModelIndex::default(), row as i32, row as i32);
        self.as_mut().rust_mut().items.insert(row, item);
        self.as_mut().end_insert_rows();
        self.newer_neighbour_changed(row);
    }

    fn remove(mut self: Pin<&mut Self>, row: usize) {
        self.as_mut().begin_remove_rows(&QModelIndex::default(), row as i32, row as i32);
        self.as_mut().rust_mut().items.remove(row);
        self.as_mut().end_remove_rows();
        self.newer_neighbour_changed(row);
    }

    /// Whether a message shows a date depends on the next older one.
    fn newer_neighbour_changed(self: Pin<&mut Self>, row: usize) {
        if row > 0 {
            self.row_changed(row - 1);
        }
    }

    /// Changes one message, in the open conversation or in one opened before.
    fn edit(mut self: Pin<&mut Self>, id: &str, change: impl FnOnce(&mut Item)) {
        if let Some(row) = self.position(id) {
            change(&mut self.as_mut().rust_mut().items[row]);
            self.row_changed(row);
            return;
        }
        let mut rust = self.rust_mut();
        let mut cached = rust.cache.values_mut().flat_map(|c| &mut c.items);
        if let Some(item) = cached.find(|i| i.message.id == id) {
            change(item);
        }
    }
}
