//! The messages of the open conversation, newest first.

mod events;
mod files;
mod load;
mod preview;
mod react;
mod send;

use std::collections::HashMap;
use std::sync::Arc;

use core::ops::Range;
use core::pin::Pin;
use cxx_qt::CxxQtType;
use cxx_qt_lib::QString;
use kourier_backend::model::{Message, Person};
use kourier_backend::{status_run, CancelToken, Cursor, LinkPreview, PastedFile, Place};

use super::utils::{file_url, format_human_message_time, format_section_date};
use crate::ffi::{self, QHash_i32_QByteArray, QModelIndex, QVariant};

const ROLES: [&str; 32] = [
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
    "sender_name",
    "sender_colour",
    "shows_sender",
    "reactions",
    "reply_to",
    "reply_name",
    "reply_text",
    "link_url",
    "link_host",
    "link_title",
    "link_text",
    "link_image",
    "group_place",
    "shows_status",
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
    /// Kourier cannot show this picture.
    Refused,
}

#[derive(Clone)]
struct Item {
    message: Message,
    media_url: QString,
    thumbnail_url: QString,
    media_state: MediaState,
    link: Link,
    /// Keeps the file of a pasted picture as long as the message shows it.
    pasted: Option<Arc<PastedFile>>,
}

#[derive(Clone)]
enum Link {
    /// Nobody has looked at the message yet.
    Unknown,
    Pending,
    /// The page offers nothing, or there is no link.
    None,
    Shown(LinkPreview),
}

impl From<Message> for Item {
    fn from(message: Message) -> Self {
        let is_video = message.media.as_ref().is_some_and(|m| m.is_video());
        Item {
            message,
            media_url: QString::default(),
            thumbnail_url: QString::default(),
            media_state: if is_video { MediaState::Offered } else { MediaState::Loading },
            link: Link::Unknown,
            pasted: None,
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
        let same_text = self.message.body == message.body;
        let mut new = Item::from(message);
        if same_text {
            new.link = std::mem::replace(&mut self.link, Link::None);
        }
        if same_file {
            self.message = new.message;
            self.link = new.link;
        } else {
            *self = new;
        }
    }
}

/// Finds a message by its id, or by the temporary id it had on its way.
fn find(items: &[Item], id: &str, tmp_id: &str) -> Option<usize> {
    items.iter().position(|i| i.message.id == id || (!tmp_id.is_empty() && i.message.id == tmp_id))
}

/// What a quote of the message shows.
fn summary(m: &Message) -> &str {
    match &m.media {
        Some(media) if m.body.is_empty() => if media.is_video() { "Video" } else { "Picture" },
        _ => &m.body,
    }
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
    /// Everyone else in the conversation, by participant id.
    people: HashMap<String, Person>,
    own_ids: Vec<String>,
    is_group: bool,
    pub link_previews: bool,
    /// Messages whose reaction is on its way, and whether the phone reported them since.
    reacting: HashMap<String, bool>,
    /// Uploads that can still be stopped, by temporary id.
    uploads: HashMap<String, CancelToken>,
    /// Stops requests to mark messages as read that are still on their way.
    marking_read: CancelToken,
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
                MediaState::Refused => "refused",
            }),
            14 => QVariant::from(&item.thumbnail_url),
            15 => QVariant::from(&m.media.as_ref().map_or(0, |media| media.width)),
            16 => QVariant::from(&m.media.as_ref().map_or(0, |media| media.height)),
            17 => QVariant::from(&m.is_local()),
            18 => text(self.name_of(m)),
            19 => text(self.people.get(&m.sender_id).map_or("", |p| &p.colour)),
            20 => QVariant::from(&self.shows_sender(row)),
            21 => text(&self.reactions_json(m)),
            22 => text(m.reply_to.as_deref().unwrap_or_default()),
            23 | 24 => {
                let quoted = m.reply_to.as_ref().and_then(|id| self.position(id));
                let quoted = quoted.map(|row| &self.items[row].message);
                match (role, quoted) {
                    (23, Some(q)) => text(self.name_of(q)),
                    (24, Some(q)) => text(summary(q)),
                    (24, None) if m.reply_to.is_some() => text("Earlier message"),
                    _ => text(""),
                }
            }
            25..=29 => {
                let Link::Shown(link) = &item.link else { return text("") };
                match role {
                    25 => text(&link.url),
                    26 => text(&link.host),
                    27 => text(&link.title),
                    28 => text(&link.description),
                    _ => QVariant::from(&link.image.as_deref().map(file_url).unwrap_or_default()),
                }
            }
            30 => text(self.place(row).as_str()),
            31 => {
                let newer = self.items[..row].iter().rev().map(|i| &i.message);
                QVariant::from(&status_run::ends_run(m, newer))
            }
            _ => QVariant::default(),
        }
    }

    fn name_of<'a>(&'a self, m: &'a Message) -> &'a str {
        if m.from_me {
            return "You";
        }
        self.people.get(&m.sender_id).map_or(&m.sender_name, |p| &p.name)
    }

    /// Where a message is among those that the same person sent in a row.
    fn place(&self, row: usize) -> Place {
        let message = |row: usize| self.items.get(row).map(|i| &i.message);
        let day = |m: &Message| format_section_date(m.timestamp);
        let newer = row.checked_sub(1).and_then(message);
        Place::of(message(row + 1), &self.items[row].message, newer, |a, b| day(a) == day(b))
    }

    /// A conversation with several people names the sender above the first of their messages in a row.
    fn shows_sender(&self, row: usize) -> bool {
        let m = &self.items[row].message;
        self.is_group && !m.from_me && !m.is_notice && self.place(row).is_start()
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

    /// The row of a message, or -1.
    pub fn row_of(&self, id: &QString) -> i32 {
        self.position(&id.to_string()).map_or(-1, |row| row as i32)
    }

    fn all_changed(mut self: Pin<&mut Self>) {
        if !self.items.is_empty() {
            let root = QModelIndex::default();
            let last = self.items.len() as i32 - 1;
            let (first, last) = (self.index(0, 0, &root), self.index(last, 0, &root));
            self.as_mut().data_changed(&first, &last);
        }
    }

    fn row_changed(mut self: Pin<&mut Self>, row: usize) {
        let index = self.index(row as i32, 0, &QModelIndex::default());
        self.as_mut().data_changed(&index, &index);
    }

    fn insert(mut self: Pin<&mut Self>, row: usize, item: Item) {
        self.as_mut().begin_insert_rows(&QModelIndex::default(), row as i32, row as i32);
        let id = item.message.id.clone();
        self.as_mut().rust_mut().items.insert(row, item);
        self.as_mut().end_insert_rows();
        self.as_mut().neighbours_changed(row..row + 1);
        self.quotes_changed(&id);
    }

    fn remove(mut self: Pin<&mut Self>, row: usize) {
        self.as_mut().begin_remove_rows(&QModelIndex::default(), row as i32, row as i32);
        let removed = self.as_mut().rust_mut().items.remove(row);
        self.as_mut().end_remove_rows();
        self.as_mut().neighbours_changed(row..row);
        self.quotes_changed(&removed.message.id);
    }

    /// Updates the messages that quote this one.
    fn quotes_changed(mut self: Pin<&mut Self>, id: &str) {
        for row in 0..self.items.len() {
            if self.items[row].message.reply_to.as_deref() == Some(id) {
                self.as_mut().row_changed(row);
            }
        }
    }

    /// The messages on both sides of `rows` show a date, a name or a tight corner because of them, and
    /// our own message before them may show its status.
    fn neighbours_changed(mut self: Pin<&mut Self>, rows: Range<usize>) {
        if rows.start > 0 {
            self.as_mut().row_changed(rows.start - 1);
        }
        if rows.end < self.items.len() {
            self.as_mut().row_changed(rows.end);
        }
        let older = self.items[rows.end..].iter().map(|i| &i.message);
        if let Some(steps) = status_run::before(older).filter(|&steps| steps > 0) {
            self.row_changed(rows.end + steps);
        }
    }

    /// Changes one message, in the open conversation or in one opened before.
    fn edit(mut self: Pin<&mut Self>, id: &str, change: impl FnOnce(&mut Item)) {
        if let Some(row) = self.position(id) {
            let delivery = self.items[row].message.delivery;
            change(&mut self.as_mut().rust_mut().items[row]);
            self.as_mut().row_changed(row);
            if self.items[row].message.delivery != delivery {
                self.neighbours_changed(row..row + 1);
            }
            return;
        }
        let mut rust = self.rust_mut();
        let mut cached = rust.cache.values_mut().flat_map(|c| &mut c.items);
        if let Some(item) = cached.find(|i| i.message.id == id) {
            change(item);
        }
    }
}
