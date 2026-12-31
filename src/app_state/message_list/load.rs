use core::pin::Pin;
use std::collections::HashMap;
use std::path::PathBuf;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kourier_backend::{backend, Cursor};
use kourier_backend::model::{continues_past, newest_known, AvatarId, Message};

use super::{find, Cached, Item, CACHED};
use crate::app_state::utils::file_url;
use crate::ffi::{self, QModelIndex};

impl ffi::MessageList {
    /// Opens a conversation. An empty id closes the current one.
    pub fn load(mut self: Pin<&mut Self>, conversation: &QString) {
        let id = conversation.to_string();
        self.as_mut().stop_downloads();
        self.as_mut().stop_link_previews();
        self.as_mut().begin_reset_model();
        let mut rust = self.as_mut().rust_mut();
        let previous = std::mem::replace(&mut rust.conversation, id.clone());
        let old = Cached { items: std::mem::take(&mut rust.items), next: rust.next.take() };
        if !previous.is_empty() {
            if rust.cache.len() >= CACHED {
                // Only this app knows of messages that were not sent, so keep those.
                let settled = |c: &Cached| !c.items.iter().any(|i| i.message.is_local());
                let any = rust.cache.iter().find(|(_, c)| settled(c)).map(|(id, _)| id.clone());
                any.and_then(|id| rust.cache.remove(&id));
            }
            rust.cache.insert(previous, old);
        }
        if let Some(cached) = rust.cache.remove(&id) {
            rust.items = cached.items;
            rust.next = cached.next;
        }
        rust.avatars.clear();
        rust.people.clear();
        rust.own_ids.clear();
        rust.is_group = false;
        self.as_mut().end_reset_model();
        self.as_mut().set_loading_more(false);
        if id.is_empty() {
            self.set_loading(false);
            return;
        }
        let empty = self.items.is_empty();
        self.as_mut().set_loading(empty);
        self.as_mut().refresh();
        self.fetch_people();
    }

    /// Fetches the newest messages of the open conversation again.
    pub(super) fn refresh(self: Pin<&mut Self>) {
        let id = self.conversation.clone();
        if id.is_empty() {
            return;
        }
        let ui = self.qt_thread();
        backend().spawn(async move {
            let result = backend().messages(&id, None).await;
            let _ = ui.queue(move |mut list| {
                if list.conversation != id {
                    return;
                }
                match result {
                    Ok((page, next)) if !page.is_empty() => {
                        list.as_mut().merge(page, next);
                        list.as_mut().message_arrived();
                        list.as_mut().fetch_pictures();
                    }
                    Ok(_) => {}
                    Err(e) => {
                        eprintln!("messages: {e}");
                        let text = format!("Could not load messages: {e}");
                        list.as_mut().failed(&QString::from(&text));
                    }
                }
                list.set_loading(false);
            });
        });
    }

    /// Brings the list in line with the newest page, row by row to keep the scroll position.
    fn merge(mut self: Pin<&mut Self>, page: Vec<Message>, next: Option<Cursor>) {
        let keep_older = continues_past(self.items.iter().map(|i| &i.message), &page);
        if !keep_older {
            self.as_mut().rust_mut().next = next;
        }
        if self.items.is_empty() {
            self.as_mut().begin_reset_model();
            self.as_mut().rust_mut().items = page.into_iter().map(Item::from).collect();
            self.end_reset_model();
            return;
        }
        // A message newer than the page arrived while it was on its way.
        let newest = page.first().map_or(0, |m| m.timestamp);
        let oldest = page.last().map_or(0, |m| m.timestamp);
        for row in (0..self.items.len()).rev() {
            let m = &self.items[row].message;
            let listed = page.iter().any(|new| new.id == m.id);
            let covered = m.timestamp <= newest && (m.timestamp >= oldest || !keep_older);
            if !listed && !m.is_local() && covered {
                self.as_mut().remove(row);
            }
        }
        for message in page {
            self.as_mut().upsert(message);
        }
    }

    /// Updates the message with the same id or temporary id, or inserts it by time.
    pub(super) fn upsert(mut self: Pin<&mut Self>, message: Message) {
        match find(&self.items, &message.id, &message.tmp_id) {
            Some(row) if self.items[row].message == message => {}
            Some(row) => {
                let id = message.id.clone();
                self.as_mut().rust_mut().items[row].update(message);
                self.as_mut().row_changed(row);
                self.as_mut().neighbours_changed(row..row + 1);
                self.quotes_changed(&id);
            }
            None => {
                let at = self.items.partition_point(|i| i.message.timestamp > message.timestamp);
                self.insert(at, message.into());
            }
        }
    }

    pub fn load_more(mut self: Pin<&mut Self>) {
        if self.loading || self.loading_more {
            return;
        }
        let Some(cursor) = self.next.clone() else { return };
        let id = self.conversation.clone();
        self.as_mut().set_loading_more(true);
        let ui = self.qt_thread();
        backend().spawn(async move {
            let result = backend().messages(&id, Some(cursor.clone())).await;
            let _ = ui.queue(move |mut list| {
                if list.conversation != id {
                    return;
                }
                match result {
                    // After a refresh this page may no longer follow what is shown.
                    Ok(_) if list.next.as_ref() != Some(&cursor) => {}
                    Ok((page, next)) => {
                        list.as_mut().rust_mut().next = next;
                        list.as_mut().append(page);
                        list.as_mut().fetch_pictures();
                    }
                    Err(e) => eprintln!("messages: {e}"),
                }
                list.set_loading_more(false);
            });
        });
    }

    fn append(mut self: Pin<&mut Self>, mut page: Vec<Message>) {
        page.retain(|m| self.position(&m.id).is_none());
        let quoting: Vec<usize> = (0..self.items.len())
            .filter(|&row| {
                let quoted = &self.items[row].message.reply_to;
                quoted.as_ref().is_some_and(|id| page.iter().any(|m| m.id == *id))
            })
            .collect();
        if page.is_empty() {
            return;
        }
        let first = self.items.len() as i32;
        let last = first + page.len() as i32 - 1;
        self.as_mut().begin_insert_rows(&QModelIndex::default(), first, last);
        self.as_mut().rust_mut().items.extend(page.into_iter().map(Item::from));
        self.as_mut().end_insert_rows();
        self.as_mut().neighbours_changed(first as usize..last as usize + 1);
        // The messages they answer can be shown now.
        for row in quoting {
            self.as_mut().row_changed(row);
        }
    }

    pub fn mark_latest_as_read(self: Pin<&mut Self>) {
        let ids = self.items.iter().map(|i| (i.message.id.as_str(), i.message.delivery));
        let Some(message) = newest_known(ids).map(str::to_owned) else { return };
        let conversation = self.conversation.clone();
        let cancel = self.marking_read.clone();
        backend().spawn(async move {
            tokio::select! {
                biased;
                _ = cancel.cancelled() => {}
                result = backend().mark_read(&conversation, &message) => {
                    if let Err(e) = result {
                        eprintln!("mark read: {e}");
                    }
                }
            }
        });
    }

    /// Right after connecting, such a request can wait for some seconds.
    pub fn cancel_marking_read(self: Pin<&mut Self>) {
        std::mem::take(&mut self.rust_mut().marking_read).cancel();
    }

    /// Fetches names first, then pictures.
    pub(super) fn fetch_people(self: Pin<&mut Self>) {
        let id = self.conversation.clone();
        if id.is_empty() {
            return;
        }
        let ui = self.qt_thread();
        backend().spawn(async move {
            let people = match backend().conversation(&id).await {
                Ok(c) => c,
                Err(e) => return eprintln!("people: {e}"),
            };
            let (is_group, own_ids, people) = (people.is_group, people.own_ids, people.others);
            let (known, opened) = (people.clone(), id.clone());
            let _ = ui.queue(move |mut list| {
                if list.conversation != opened {
                    return;
                }
                let mut rust = list.as_mut().rust_mut();
                rust.is_group = is_group;
                rust.own_ids = own_ids;
                rust.people = known.into_iter().map(|p| (p.participant_id.clone(), p)).collect();
                list.all_changed();
            });
            let ids: Vec<_> = people.iter().map(|p| p.avatar.clone()).collect();
            let show = |found: HashMap<AvatarId, PathBuf>| {
                let with_picture = people.iter().filter_map(|p| Some((p.participant_id.clone(), found.get(&p.avatar)?.clone())));
                let (paths, id): (Vec<_>, _) = (with_picture.collect(), id.clone());
                let _ = ui.queue(move |mut list| {
                    if list.conversation != id {
                        return;
                    }
                    let urls = paths.into_iter().map(|(person, path)| (person, file_url(&path)));
                    list.as_mut().rust_mut().avatars.extend(urls);
                    list.all_changed();
                });
            };
            backend().avatars(&ids, show).await;
        });
    }
}
