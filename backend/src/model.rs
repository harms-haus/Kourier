//! The app's own view of conversations and messages.

use gmessages_proto as gm;

/// Whose picture to fetch. The phone has one call for each kind.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub enum AvatarId {
    Contact(String),
    Participant(String),
}

#[derive(Clone)]
pub struct Person {
    pub participant_id: String,
    pub avatar: AvatarId,
}

#[derive(Clone)]
pub struct Conversation {
    pub id: String,
    pub name: String,
    pub preview: String,
    pub unread: bool,
    pub is_group: bool,
    /// False once archived, deleted, blocked or marked as spam.
    pub in_inbox: bool,
    /// Microseconds since the Unix epoch.
    pub last_activity: i64,
    /// Everyone but us.
    pub others: Vec<Person>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Delivery {
    Sending,
    Sent,
    Delivered,
    Read,
    Failed,
    Received,
}

impl Delivery {
    /// The name the QML uses.
    pub fn as_str(self) -> &'static str {
        match self {
            Delivery::Sending => "sending",
            Delivery::Sent => "sent",
            Delivery::Delivered | Delivery::Received => "received",
            Delivery::Read => "read",
            Delivery::Failed => "failed",
        }
    }
}

/// A picture or video. It has no `Debug`, because it holds the decryption key.
#[derive(Clone, Default, PartialEq)]
pub struct Media {
    pub(crate) id: String,
    pub(crate) key: Vec<u8>,
    /// A small picture that came with the message.
    pub(crate) inline_preview: Vec<u8>,
    pub mime: String,
    pub width: i64,
    pub height: i64,
}

impl Media {
    /// A file the user picked, which the phone does not have yet.
    pub fn local(mime: &str) -> Self {
        Media { mime: mime.to_owned(), ..Default::default() }
    }

    /// Whether this is the same file on the phone.
    pub fn is_same_file(&self, other: &Media) -> bool {
        self.id == other.id
    }

    pub fn is_video(&self) -> bool {
        self.mime.starts_with("video/")
    }
}

#[derive(Clone, PartialEq)]
pub struct Message {
    /// The phone's id, or the temporary one while a message is on its way.
    pub id: String,
    pub tmp_id: String,
    pub conversation_id: String,
    pub sender_id: String,
    pub body: String,
    /// Microseconds since the Unix epoch.
    pub timestamp: i64,
    pub delivery: Delivery,
    pub from_me: bool,
    /// A notice from the system, such as someone joining a group.
    pub is_notice: bool,
    pub is_deleted: bool,
    /// 1 to 3 are SMS and MMS, 4 is RCS.
    pub transport: i64,
    pub media: Option<Media>,
}

impl Message {
    /// A message the user just sent.
    pub fn outgoing(tmp_id: String, conversation: String, body: String, timestamp: i64) -> Self {
        Message {
            id: tmp_id.clone(),
            tmp_id,
            conversation_id: conversation,
            sender_id: String::new(),
            body,
            timestamp,
            delivery: Delivery::Sending,
            from_me: true,
            is_notice: false,
            is_deleted: false,
            transport: 4,
            media: None,
        }
    }

    /// Whether only this app knows the message.
    pub fn is_local(&self) -> bool {
        self.id == self.tmp_id && matches!(self.delivery, Delivery::Sending | Delivery::Failed)
    }

    /// Whether there is anything to show.
    pub fn is_empty(&self) -> bool {
        self.body.is_empty() && self.media.is_none()
    }
}

impl From<&gm::Conversation> for Conversation {
    fn from(c: &gm::Conversation) -> Self {
        let others = c.participants.iter().filter(|p| !p.is_me).filter_map(|p| {
            let avatar = if !p.contact_id.is_empty() {
                AvatarId::Contact(p.contact_id.clone())
            } else if !p.id.is_empty() {
                AvatarId::Participant(p.id.clone())
            } else {
                return None;
            };
            Some(Person { participant_id: p.id.clone(), avatar })
        });
        Conversation {
            id: c.id.clone(),
            name: c.name.clone(),
            preview: c.preview.as_ref().map(|p| preview(p, c.is_group)).unwrap_or_default(),
            unread: c.unread,
            is_group: c.is_group,
            in_inbox: c.folder() == Some(gm::Folder::Inbox),
            last_activity: c.last_activity.as_micros(),
            others: others.collect(),
        }
    }
}

fn preview(p: &gm::Preview, is_group: bool) -> String {
    let text = match p.text.trim() {
        "" => "Attachment",
        text => text,
    };
    if p.from_me {
        format!("You: {text}")
    } else if is_group && !p.sender_name.is_empty() {
        format!("{}: {text}", p.sender_name)
    } else {
        text.to_owned()
    }
}

fn delivery(status: gm::MessageStatus) -> Delivery {
    if !status.is_outgoing() {
        Delivery::Received
    } else if status.is_not_sent() {
        Delivery::Failed
    } else if status.is_pending() {
        Delivery::Sending
    } else if status.is_read() {
        Delivery::Read
    } else if status == gm::MessageStatus::DELIVERED {
        Delivery::Delivered
    } else {
        Delivery::Sent
    }
}

fn media(m: &gm::Media) -> Media {
    let (id, key) = if m.media_id.is_empty() {
        (&m.preview_id, &m.preview_key)
    } else {
        (&m.media_id, &m.key)
    };
    let size = m.dimensions.unwrap_or_default();
    Media {
        id: id.clone(),
        key: key.clone(),
        inline_preview: m.inline_preview.clone(),
        mime: m.mime_type().to_ascii_lowercase(),
        width: size.width,
        height: size.height,
    }
}

impl From<&gm::Message> for Message {
    fn from(m: &gm::Message) -> Self {
        let tmp_id = m.tmp_id.clone().unwrap_or_default();
        let mut body = m.text().trim().to_owned();
        let mut shown = None;
        for (_, part) in m.media() {
            let mime = part.mime_type();
            if shown.is_none() && (mime.starts_with("image/") || mime.starts_with("video/")) {
                shown = Some(media(part));
            } else {
                // Kourier cannot open these, but the user should know they exist.
                let name = if part.file_name.is_empty() { mime } else { &part.file_name };
                if !body.is_empty() {
                    body.push('\n');
                }
                body.push_str(&format!("[Attachment: {name}]"));
            }
        }
        Message {
            id: if m.id.is_empty() { tmp_id.clone() } else { m.id.clone() },
            tmp_id,
            conversation_id: m.conversation_id.clone(),
            sender_id: m.sender_id.clone(),
            body,
            timestamp: m.timestamp.as_micros(),
            delivery: delivery(m.status),
            from_me: m.is_ours(),
            is_notice: m.is_system_notice(),
            is_deleted: m.is_deleted(),
            transport: m.transport,
            media: shown,
        }
    }
}

/// Puts the newest message first, as the view shows them bottom to top.
pub fn sort_newest_first(messages: &mut [Message]) {
    messages.sort_by_key(|m| std::cmp::Reverse(m.timestamp));
}

/// Whether the shown messages continue, without a gap, past the end of a newer page.
/// Expects the page newest first.
pub fn continues_past<'a>(shown: impl IntoIterator<Item = &'a Message>, page: &[Message]) -> bool {
    let Some(oldest) = page.last().map(|m| m.timestamp) else { return false };
    let (mut overlaps, mut older) = (false, false);
    for m in shown.into_iter().filter(|m| !m.is_local()) {
        overlaps |= page.iter().any(|new| new.id == m.id);
        older |= m.timestamp < oldest;
    }
    overlaps && older
}

/// The message to mark as read: the newest one the phone knows. Expects newest first.
pub fn newest_known<'a>(ids: impl IntoIterator<Item = (&'a str, Delivery)>) -> Option<&'a str> {
    ids.into_iter()
        .find(|(id, d)| !id.is_empty() && !matches!(d, Delivery::Sending | Delivery::Failed))
        .map(|(id, _)| id)
}

#[cfg(test)]
mod tests {
    use super::*;
    use gm::{MessagePart, MessageStatus, PartContent, Timestamp};

    fn message(id: &str, at: i64, status: MessageStatus, parts: Vec<PartContent>) -> gm::Message {
        gm::Message {
            id: id.into(),
            timestamp: Timestamp(at),
            status,
            parts: parts.into_iter().map(|content| MessagePart { part_id: None, content }).collect(),
            ..Default::default()
        }
    }

    fn file(mime: &str, name: &str) -> PartContent {
        PartContent::Media(gm::Media {
            media_id: "full".into(),
            preview_id: "small".into(),
            mime: mime.into(),
            file_name: name.into(),
            ..Default::default()
        })
    }

    #[test]
    fn the_newest_message_gets_marked_as_read() {
        let mut list: Vec<Message> = [("old", 1), ("new", 3), ("middle", 2)]
            .map(|(id, at)| Message::from(&message(id, at, MessageStatus::RECEIVED, vec![])))
            .into();
        sort_newest_first(&mut list);
        assert_eq!(list.iter().map(|m| m.id.as_str()).collect::<Vec<_>>(), ["new", "middle", "old"]);
        assert_eq!(newest_known(list.iter().map(|m| (m.id.as_str(), m.delivery))), Some("new"));
    }

    #[test]
    fn older_pages_stay_only_when_there_is_no_gap() {
        let list = |times: &[i64]| -> Vec<Message> {
            let at = |t: &i64| Message::from(&message(&t.to_string(), *t, MessageStatus::RECEIVED, vec![]));
            times.iter().map(at).collect()
        };
        let page = list(&[9, 8, 7]);
        assert!(continues_past(&list(&[8, 7, 6, 5]), &page));
        assert!(!continues_past(&list(&[5, 4]), &page), "6 could be missing");
        assert!(!continues_past(&list(&[9, 8]), &page), "nothing older is shown");
        let unsent = Message::outgoing("tmp".into(), "c".into(), "x".into(), 1);
        assert!(!continues_past(&[list(&[8]), vec![unsent]].concat(), &page));
        assert!(!continues_past(&page, &[]));
    }

    #[test]
    fn a_message_on_its_way_is_not_marked_as_read() {
        let ids = [("tmp", Delivery::Sending), ("bad", Delivery::Failed), ("a", Delivery::Received)];
        assert_eq!(newest_known(ids), Some("a"));
    }

    #[test]
    fn delivery_follows_the_status() {
        for (status, expected) in [
            (MessageStatus::SENDING, "sending"),
            (MessageStatus::SENT, "sent"),
            (MessageStatus::DELIVERED, "received"),
            (MessageStatus::READ, "read"),
            (MessageStatus::FAILED_TOO_LARGE, "failed"),
            (MessageStatus::RECEIVED, "received"),
        ] {
            assert_eq!(delivery(status).as_str(), expected, "{status:?}");
        }
    }

    #[test]
    fn first_picture_is_shown_and_other_files_are_named() {
        let parts = vec![
            PartContent::Text(" hi ".into()),
            file("image/png", "a.png"),
            file("application/pdf", "b.pdf"),
        ];
        let m = Message::from(&message("1", 1, MessageStatus::RECEIVED, parts));
        assert_eq!(m.body, "hi\n[Attachment: b.pdf]");
        assert_eq!(m.media.unwrap().id, "full");
    }

    #[test]
    fn previews_name_the_sender() {
        let p = |text: &str, from_me| gm::Preview {
            text: text.into(),
            from_me,
            sender_name: "Ann".into(),
            ..Default::default()
        };
        assert_eq!(preview(&p("hey", false), true), "Ann: hey");
        assert_eq!(preview(&p("hey", false), false), "hey");
        assert_eq!(preview(&p(" ", true), true), "You: Attachment");
    }
}
