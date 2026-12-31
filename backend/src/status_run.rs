//! Our own messages show how far they got only where that changes, on the last of each run.

use crate::model::Message;

/// Messages from others are not part of a run, and do not end one.
fn counts(message: &Message) -> bool {
    message.from_me && !message.is_notice
}

/// Whether `message` is the last of our own messages in a row with its status. `newer` are the messages
/// after it, the nearest first.
pub fn ends_run<'a>(message: &Message, mut newer: impl Iterator<Item = &'a Message>) -> bool {
    counts(message)
        && newer.find(|m| counts(m)).is_none_or(|next| next.delivery != message.delivery)
}

/// Which of the `older` messages, the nearest first, has to be looked at again after a change.
pub fn before<'a>(mut older: impl Iterator<Item = &'a Message>) -> Option<usize> {
    older.position(counts)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::Delivery::{self, *};

    fn mine(delivery: Delivery) -> Message {
        let mut m = Message::outgoing(String::new(), String::new(), "hi".into(), 0);
        m.delivery = delivery;
        m
    }

    fn theirs() -> Message {
        Message { from_me: false, ..mine(Received) }
    }

    /// Which messages show their status. The list starts with the oldest message.
    fn shown(list: &[Message]) -> Vec<bool> {
        (0..list.len()).map(|at| ends_run(&list[at], list[at + 1..].iter())).collect()
    }

    #[test]
    fn the_last_of_each_run_shows_its_status() {
        let list = [Read, Read, Received, Received, Received, Sent].map(mine);
        assert_eq!(shown(&list), [false, true, false, false, true, true]);
    }

    #[test]
    fn others_and_notices_neither_show_one_nor_end_a_run() {
        let notice = Message { is_notice: true, ..mine(Sent) };
        let list = [mine(Read), theirs(), notice, mine(Read), theirs()];
        assert_eq!(shown(&list), [false, false, false, true, false]);
    }

    #[test]
    fn a_message_on_its_way_or_failed_is_a_run_of_its_own() {
        let list = [Sent, Failed, Sent, Sending].map(mine);
        assert_eq!(shown(&list), [true; 4]);
    }

    /// After any change, the row itself and the one from `before` are all that can look different.
    #[test]
    fn a_change_reaches_only_the_message_before() {
        let kinds = || [mine(Read), mine(Sent), theirs()];
        for code in 0..3usize.pow(5) {
            let list: Vec<_> = (0..5).map(|i| kinds()[code / 3usize.pow(i) % 3].clone()).collect();
            for at in 0..5 {
                let old = shown(&list);
                let again = before(list[..at].iter().rev()).map(|steps| at - 1 - steps);
                let same = |new: &[bool], what: &str| {
                    for row in (0..at).filter(|&row| Some(row) != again) {
                        assert_eq!(new[row], old[row], "{what} {at} in {code}, row {row}");
                    }
                };
                let mut removed = list.clone();
                removed.remove(at);
                same(&shown(&removed), "without");
                for kind in kinds() {
                    let mut changed = list.clone();
                    changed[at] = kind.clone();
                    same(&shown(&changed), "changed");
                    let mut longer = list.clone();
                    longer.insert(at, kind);
                    same(&shown(&longer), "inserted");
                }
            }
        }
    }
}
