use core::pin::Pin;
use std::collections::HashMap;
use std::path::PathBuf;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kourier_backend::model::{AvatarId, Conversation};
use kourier_backend::{backend, Cursor, News, UiEvent};

use super::utils::{file_url, filter_items, format_human_timestamp};
use crate::ffi::{self, QHash_i32_QByteArray, QModelIndex, QVariant};

const ROLES: [&str; 9] =
    ["name", "preview", "time", "avatar_url", "is_group_chat", "unread", "conversation_id", "colour", "muted"];

#[derive(Default)]
pub struct ConversationListRust {
    pub loading: bool,
    all: Vec<Conversation>,
    shown: Vec<Conversation>,
    filter: String,
    avatars: HashMap<AvatarId, QString>,
    next: Option<Cursor>,
    loading_more: bool,
    /// Something changed while the list was loading, so load it once more.
    stale: bool,
    news: News,
}

impl ConversationListRust {
    fn sort_and_filter(&mut self) {
        self.all.sort_by_key(|c| std::cmp::Reverse(c.last_activity));
        self.shown = filter_items(&self.all, &self.filter);
    }

    /// Adds or replaces a conversation, or drops one that left the inbox.
    fn apply(&mut self, new: Conversation) {
        let position = self.all.iter().position(|c| c.id == new.id);
        match position {
            Some(i) if !new.in_inbox => drop(self.all.remove(i)),
            Some(i) => self.all[i] = new,
            None if new.in_inbox => self.all.push(new),
            None => {}
        }
    }
}

impl ffi::ConversationList {
    pub fn row_count(&self, _parent: &QModelIndex) -> i32 {
        self.shown.len() as i32
    }

    pub fn data(&self, index: &QModelIndex, role: i32) -> QVariant {
        let Some(c) = self.shown.get(index.row() as usize) else {
            return QVariant::default();
        };
        match role {
            0 => QVariant::from(&QString::from(&c.name)),
            1 => QVariant::from(&QString::from(&c.preview)),
            2 => QVariant::from(&QString::from(&format_human_timestamp(c.last_activity))),
            3 => QVariant::from(&self.picture(c)),
            4 => QVariant::from(&c.is_group),
            5 => QVariant::from(&c.unread),
            6 => QVariant::from(&QString::from(&c.id)),
            7 => {
                let person = c.others.first().filter(|p| !c.is_group && !p.colour.is_empty());
                QVariant::from(&QString::from(person.map_or(&c.colour, |p| &p.colour)))
            }
            8 => QVariant::from(&c.muted),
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

    /// The row of a conversation, or -1.
    pub fn row_of(&self, conversation_id: &QString) -> i32 {
        let id = conversation_id.to_string();
        self.shown.iter().position(|c| c.id == id).map_or(-1, |row| row as i32)
    }

    /// Empty without a picture. One member's picture would stand for a whole group.
    fn picture(&self, c: &Conversation) -> QString {
        let person = c.others.first().filter(|_| !c.is_group);
        person.and_then(|p| self.avatars.get(&p.avatar)).cloned().unwrap_or_default()
    }

    /// The picture for a conversation, also while a search hides it.
    pub fn picture_of(&self, conversation_id: &QString) -> QString {
        let id = conversation_id.to_string();
        self.all.iter().find(|c| c.id == id).map(|c| self.picture(c)).unwrap_or_default()
    }

    /// Follows the connection from now on. Call once.
    pub fn watch(self: Pin<&mut Self>) {
        let ui = self.qt_thread();
        let mut events = backend().subscribe();
        backend().spawn(async move {
            while let Some(event) = events.recv().await {
                let sent = match event {
                    UiEvent::Connected => ui.queue(|list| list.load()),
                    // The phone replays missed messages, but not the conversations.
                    UiEvent::Message { old: true, .. } => ui.queue(|list| list.load()),
                    UiEvent::Conversation(c) => ui.queue(move |list| list.changed(c)),
                    _ => continue,
                };
                if sent.is_err() {
                    break;
                }
            }
        });
    }

    fn load(mut self: Pin<&mut Self>) {
        if self.loading {
            self.rust_mut().stale = true;
            return;
        }
        self.as_mut().set_loading(true);
        let ui = self.qt_thread();
        backend().spawn(async move {
            let result = backend().conversations(None).await;
            let _ = ui.queue(move |mut list| {
                match result {
                    // An empty answer is more likely a fault than an empty inbox.
                    Ok((page, next)) if !page.is_empty() || list.all.is_empty() => {
                        // Oldest first, as they arrived.
                        page.iter().rev().for_each(|c| list.as_mut().announce(c));
                        if !page.is_empty() {
                            list.as_mut().rust_mut().news.start();
                        }
                        list.as_mut().reset(|rust| {
                            rust.all = page;
                            rust.next = next;
                        });
                        list.as_mut().fetch_avatars();
                    }
                    Ok(_) => eprintln!("conversations: ignored an empty list"),
                    Err(e) => {
                        eprintln!("conversations: {e}");
                        let text = format!("Could not load conversations: {e}");
                        list.as_mut().failed(&QString::from(&text));
                    }
                }
                list.as_mut().set_loading(false);
                if std::mem::take(&mut list.as_mut().rust_mut().stale) {
                    list.load();
                }
            });
        });
    }

    pub fn load_more(mut self: Pin<&mut Self>) {
        if self.loading || self.loading_more {
            return;
        }
        let Some(cursor) = self.next.clone() else { return };
        self.as_mut().rust_mut().loading_more = true;
        let ui = self.qt_thread();
        backend().spawn(async move {
            let result = backend().conversations(Some(cursor.clone())).await;
            let _ = ui.queue(move |mut list| {
                list.as_mut().rust_mut().loading_more = false;
                if list.next.as_ref() != Some(&cursor) {
                    return; // The list was loaded again and this page may not follow it.
                }
                match result {
                    Ok((page, next)) => {
                        page.iter().for_each(|c| list.as_mut().rust_mut().news.note(c));
                        list.as_mut().append(page, next);
                        list.fetch_avatars();
                    }
                    Err(e) => eprintln!("conversations: {e}"),
                }
            });
        });
    }

    /// Appends older conversations, which keeps the scroll position.
    fn append(mut self: Pin<&mut Self>, mut page: Vec<Conversation>, next: Option<Cursor>) {
        page.retain(|new| !self.all.iter().any(|c| c.id == new.id));
        let shown = filter_items(&page, &self.filter);
        let first = self.shown.len() as i32;
        if !shown.is_empty() {
            let last = first + shown.len() as i32 - 1;
            self.as_mut().begin_insert_rows(&QModelIndex::default(), first, last);
        }
        let inserted = !shown.is_empty();
        let mut rust = self.as_mut().rust_mut();
        rust.next = next;
        rust.all.extend(page);
        rust.shown.extend(shown);
        if inserted {
            self.end_insert_rows();
        }
    }

    fn reset(mut self: Pin<&mut Self>, change: impl FnOnce(&mut ConversationListRust)) {
        self.as_mut().begin_reset_model();
        let mut rust = self.as_mut().rust_mut();
        change(&mut rust);
        rust.sort_and_filter();
        self.end_reset_model();
    }

    fn row_changed(mut self: Pin<&mut Self>, row: usize) {
        let index = self.index(row as i32, 0, &QModelIndex::default());
        self.as_mut().data_changed(&index, &index);
    }

    pub fn apply_filter(self: Pin<&mut Self>, filter: &QString) {
        let filter = filter.to_string();
        self.reset(|rust| rust.filter = filter);
    }

    fn announce(mut self: Pin<&mut Self>, c: &Conversation) {
        if self.as_mut().rust_mut().news.is_news(c) {
            self.new_text(
                &QString::from(&c.id),
                &QString::from(&c.name),
                &QString::from(&c.preview),
            );
        }
    }

    fn changed(mut self: Pin<&mut Self>, c: Conversation) {
        self.as_mut().announce(&c);
        self.as_mut().reset(|rust| rust.apply(c));
        self.fetch_avatars();
    }

    /// Fetches pictures that are not here yet. The backend remembers who has none.
    fn fetch_avatars(self: Pin<&mut Self>) {
        let first_others = self.all.iter().filter(|c| !c.is_group).filter_map(|c| c.others.first());
        let missing: Vec<AvatarId> = first_others
            .map(|p| p.avatar.clone())
            .filter(|id| !self.avatars.contains_key(id))
            .collect();
        if missing.is_empty() {
            return;
        }
        let ui = self.qt_thread();
        backend().spawn(async move {
            let show = |found: HashMap<AvatarId, PathBuf>| {
                let _ = ui.queue(move |mut list| {
                    let urls = found.iter().map(|(id, path)| (id.clone(), file_url(path)));
                    list.as_mut().rust_mut().avatars.extend(urls);
                    for row in 0..list.shown.len() {
                        let person = list.shown[row].others.first();
                        if person.is_some_and(|p| found.contains_key(&p.avatar)) {
                            list.as_mut().row_changed(row);
                        }
                    }
                });
            };
            backend().avatars(&missing, show).await;
        });
    }

    pub fn mark_conversation_read(mut self: Pin<&mut Self>, id: &QString) {
        let id = id.to_string();
        let mut rust = self.as_mut().rust_mut();
        if let Some(c) = rust.all.iter_mut().find(|c| c.id == id) {
            c.unread = false;
        }
        let row = rust.shown.iter().position(|c| c.id == id && c.unread);
        if let Some(row) = row {
            rust.shown[row].unread = false;
        }
        if let Some(row) = row {
            self.row_changed(row);
        }
    }

    /// Shows a message the user just sent, before the phone reports it.
    pub fn update_preview(self: Pin<&mut Self>, id: &QString, preview: &QString) {
        let (id, preview) = (id.to_string(), preview.to_string());
        self.reset(|rust| {
            if let Some(c) = rust.all.iter_mut().find(|c| c.id == id) {
                c.preview = preview;
                c.last_activity = c.last_activity.max(chrono::Utc::now().timestamp_micros());
            }
        });
    }

    /// Forgets everything after a logout.
    pub fn clear(self: Pin<&mut Self>) {
        self.reset(|rust| {
            rust.all.clear();
            rust.avatars.clear();
            rust.next = None;
            rust.filter.clear();
            rust.news = News::default();
        });
    }
}
