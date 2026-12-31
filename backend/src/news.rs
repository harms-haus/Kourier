//! Decides which conversation updates deserve a notification.

use std::collections::HashMap;

use crate::model::Conversation;

/// Two texts can arrive in the wrong order. In microseconds.
const SLACK: i64 = 60_000_000;

/// Remembers how far each conversation got. It only compares times from the phone, because
/// the clock of this computer can differ.
#[derive(Default)]
pub struct News {
    seen: HashMap<String, i64>,
    started: bool,
}

impl News {
    /// Until this call everything counts as already known.
    pub fn start(&mut self) {
        self.started = true;
    }

    /// Notes the conversation without calling it news.
    pub fn note(&mut self, c: &Conversation) {
        let seen = self.seen.entry(c.id.clone()).or_default();
        *seen = c.last_activity.max(*seen);
    }

    /// Whether the conversation has an unread text that is new since the last call.
    /// Pass several conversations oldest first.
    pub fn is_news(&mut self, c: &Conversation) -> bool {
        // An old conversation can show up late, for example when it is marked as unread.
        let newest = || self.seen.values().max().map_or(0, |at| at - SLACK);
        let known = self.seen.get(&c.id).copied().unwrap_or_else(newest);
        self.note(c);
        self.started && c.unread && !c.muted && c.in_inbox && c.last_activity > known
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn conversation(id: &str, minute: i64, unread: bool) -> Conversation {
        Conversation {
            id: id.into(),
            name: String::new(),
            preview: String::new(),
            unread,
            muted: false,
            is_group: false,
            in_inbox: true,
            last_activity: minute * 60_000_000,
            colour: String::new(),
            others: vec![],
            own_ids: vec![],
        }
    }

    fn started() -> News {
        let mut news = News::default();
        assert!(!news.is_news(&conversation("a", 100, true)), "known from the first load");
        news.start();
        news
    }

    #[test]
    fn a_new_text_is_news_once() {
        let mut news = started();
        assert!(!news.is_news(&conversation("a", 100, true)));
        assert!(news.is_news(&conversation("a", 101, true)));
        assert!(!news.is_news(&conversation("a", 101, true)));
    }

    #[test]
    fn read_or_archived_conversations_are_not_news() {
        let mut news = started();
        assert!(!news.is_news(&conversation("a", 101, false)));
        assert!(!news.is_news(&Conversation { in_inbox: false, ..conversation("a", 102, true) }));
    }

    #[test]
    fn muted_conversations_are_not_news_even_after_unmuting() {
        let mut news = started();
        assert!(!news.is_news(&Conversation { muted: true, ..conversation("a", 101, true) }));
        assert!(!news.is_news(&conversation("a", 101, true)));
        assert!(news.is_news(&conversation("a", 102, true)));
    }

    #[test]
    fn an_unknown_conversation_is_news_only_when_recent() {
        let mut news = started();
        assert!(news.is_news(&conversation("b", 101, true)));
        assert!(!news.is_news(&conversation("c", 50, true)));
        // Several at once, oldest first.
        assert!(news.is_news(&conversation("d", 110, true)));
        assert!(news.is_news(&conversation("e", 120, true)));
    }

    #[test]
    fn older_pages_do_not_become_news() {
        let mut news = started();
        news.note(&conversation("d", 40, true));
        assert!(!news.is_news(&conversation("d", 40, true)));
        assert!(news.is_news(&conversation("d", 102, true)));
    }
}
