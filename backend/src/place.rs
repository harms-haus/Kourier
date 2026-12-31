//! Messages that one person sends in a row are shown as one group.

use crate::model::Message;

/// Where a message is in its group.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Place {
    Alone,
    First,
    Middle,
    Last,
}

impl Place {
    /// `older` and `newer` are the messages next to it.
    pub fn of(
        older: Option<&Message>,
        message: &Message,
        newer: Option<&Message>,
        same_day: impl Fn(&Message, &Message) -> bool,
    ) -> Self {
        let joins = |other: Option<&Message>| {
            other.is_some_and(|other| same_person(other, message) && same_day(other, message))
        };
        match (joins(older), joins(newer)) {
            (false, false) => Place::Alone,
            (false, true) => Place::First,
            (true, true) => Place::Middle,
            (true, false) => Place::Last,
        }
    }

    /// Whether the group starts here.
    pub fn is_start(self) -> bool {
        matches!(self, Place::Alone | Place::First)
    }

    /// The name the QML uses.
    pub fn as_str(self) -> &'static str {
        match self {
            Place::Alone => "alone",
            Place::First => "first",
            Place::Middle => "middle",
            Place::Last => "last",
        }
    }
}

/// Our own messages have no sender until the phone reports them.
fn same_person(a: &Message, b: &Message) -> bool {
    !a.is_notice && !b.is_notice && a.from_me == b.from_me && (a.from_me || a.sender_id == b.sender_id)
}

#[cfg(test)]
mod tests {
    use super::*;

    const DAY: i64 = 86_400_000_000;

    fn from(sender: &str, at: i64) -> Message {
        let mut m = Message::outgoing(String::new(), String::new(), "hi".into(), at);
        m.from_me = sender == "me";
        m.sender_id = sender.into();
        m
    }

    /// The places of a list that starts with the oldest message.
    fn places(list: &[Message]) -> Vec<Place> {
        let same_day = |a: &Message, b: &Message| a.timestamp / DAY == b.timestamp / DAY;
        let near = |row: usize| list.get(row);
        (0..list.len())
            .map(|row| {
                let older = row.checked_sub(1).and_then(near);
                Place::of(older, &list[row], near(row + 1), same_day)
            })
            .collect()
    }

    #[test]
    fn messages_in_a_row_are_a_group() {
        let list = ["ann", "ann", "ann", "bob", "me", "me"].map(|who| from(who, 0));
        use Place::*;
        assert_eq!(places(&list), [First, Middle, Last, Alone, First, Last]);
    }

    #[test]
    fn a_new_day_starts_a_group() {
        let list = [from("ann", DAY - 1), from("ann", DAY), from("ann", DAY + 1)];
        assert_eq!(places(&list), [Place::Alone, Place::First, Place::Last]);
    }

    #[test]
    fn a_notice_splits_a_group_and_is_never_in_one() {
        let mut notice = from("ann", 0);
        notice.is_notice = true;
        let list = [from("ann", 0), notice.clone(), notice, from("ann", 0)];
        assert_eq!(places(&list), [Place::Alone; 4]);
    }

    #[test]
    fn a_message_on_its_way_joins_the_sent_ones() {
        let mut on_its_way = from("me", 0);
        on_its_way.sender_id.clear();
        assert_eq!(places(&[from("me", 0), on_its_way]), [Place::First, Place::Last]);
    }

    #[test]
    fn an_unknown_sender_is_not_us() {
        assert_eq!(places(&[from("me", 0), from("", 0)]), [Place::Alone; 2]);
    }
}
