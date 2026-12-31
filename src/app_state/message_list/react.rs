use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kourier_backend::backend;
use kourier_backend::model::{same_emoji, set_own_reaction, Message};
use serde_json::json;

use crate::ffi;

impl ffi::MessageList {
    /// The reactions as the QML reads them.
    pub(super) fn reactions_json(&self, m: &Message) -> String {
        if m.reactions.is_empty() {
            return String::new();
        }
        let name = |id: &String| match self.people.get(id) {
            _ if self.own_ids.contains(id) => "You".to_owned(),
            Some(p) => p.name.clone(),
            None => "Someone".to_owned(),
        };
        let list = m.reactions.iter().map(|r| {
            // We come first, so that the tooltip starts with "You".
            let (ours, others): (Vec<_>, Vec<_>) = r.by.iter().partition(|id| self.own_ids.contains(id));
            let names: Vec<String> = ours.into_iter().chain(others).map(name).collect();
            json!({ "emoji": r.emoji, "names": names, "mine": r.is_ours(&self.own_ids),
                    "is_picture": r.is_picture })
        });
        json!(list.collect::<Vec<_>>()).to_string()
    }

    /// Reacts to a message. The same emoji again takes the reaction back. Returns whether this
    /// adds a reaction.
    pub fn react(mut self: Pin<&mut Self>, id: &QString, emoji: &QString) -> bool {
        let (id, emoji) = (id.to_string(), emoji.to_string());
        let Some(row) = self.position(&id) else { return false };
        // Without our own id we cannot tell whether we reacted before. One change at a time,
        // so that a failure can go back to what the phone knows.
        if self.own_ids.is_empty() || self.reacting.contains_key(&id) {
            self.failed(&QString::from("Kourier is still waiting for the phone."));
            return false;
        }
        let reactions = &self.items[row].message.reactions;
        let had = reactions.iter().find(|r| r.is_ours(&self.own_ids)).map(|r| r.emoji.clone());
        let new = Some(emoji).filter(|e| !had.as_ref().is_some_and(|had| same_emoji(had, e)));
        let adds = new.is_some();

        // Show it at once. The phone reports the message again when it is done.
        let own_ids = self.own_ids.clone();
        self.as_mut().edit(&id, |item| {
            set_own_reaction(&mut item.message.reactions, &own_ids, new.as_deref());
        });
        self.as_mut().rust_mut().reacting.insert(id.clone(), false);
        let conversation = self.conversation.clone();
        let ui = self.qt_thread();
        backend().spawn(async move {
            let result = backend().react(&conversation, &id, had.clone(), new).await;
            let _ = ui.queue(move |mut list| {
                let reported = list.as_mut().rust_mut().reacting.remove(&id).unwrap_or(false);
                if let Err(e) = result {
                    // After a timeout the phone may have done it anyway. What it reported in
                    // the meantime is the truth. Otherwise go back, and ask it.
                    if !reported {
                        list.as_mut().edit(&id, |item| {
                            set_own_reaction(&mut item.message.reactions, &own_ids, had.as_deref());
                        });
                        list.as_mut().refresh();
                    }
                    list.failed(&QString::from(&format!("Reaction not sent: {e}")));
                }
            });
        });
        adds
    }
}
