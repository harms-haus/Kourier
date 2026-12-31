//! The app's own view of conversations and messages.

use gmessages_proto as gm;

/// Whose picture to fetch. One of the two can be empty.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct AvatarId {
    pub participant: String,
    /// Id in the address book of the phone.
    pub contact: String,
}

#[derive(Clone)]
pub struct Person {
    pub participant_id: String,
    pub name: String,
    /// `#rrggbb`, or empty.
    pub colour: String,
    pub avatar: AvatarId,
}

#[derive(Clone)]
pub struct Conversation {
    pub id: String,
    pub name: String,
    pub preview: String,
    pub unread: bool,
    /// Muted on the phone. New messages arrive without any notice.
    pub muted: bool,
    pub is_group: bool,
    /// False once archived, deleted, blocked or marked as spam.
    pub in_inbox: bool,
    /// Microseconds since the Unix epoch.
    pub last_activity: i64,
    /// `#rrggbb`, or empty.
    pub colour: String,
    /// Everyone but us.
    pub others: Vec<Person>,
    /// Our participant ids, one for each SIM.
    pub own_ids: Vec<String>,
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

/// One emoji under a message.
#[derive(Clone, Debug, PartialEq)]
pub struct Reaction {
    pub emoji: String,
    /// Participant ids.
    pub by: Vec<String>,
    /// A picture we cannot show or send. `emoji` only stands in for it.
    pub is_picture: bool,
}

impl Reaction {
    pub fn is_ours(&self, own_ids: &[String]) -> bool {
        self.by.iter().any(|id| own_ids.contains(id))
    }
}

/// Whether two texts are the same emoji. Phones and programs differ on the selector U+FE0F,
/// which asks for the colored form.
pub fn same_emoji(a: &str, b: &str) -> bool {
    let plain = |s: &str| s.replace('\u{fe0f}', "");
    plain(a) == plain(b)
}

/// Replaces our reaction, as the phone will. `None` removes it.
pub fn set_own_reaction(list: &mut Vec<Reaction>, own_ids: &[String], emoji: Option<&str>) {
    for r in list.iter_mut() {
        r.by.retain(|id| !own_ids.contains(id));
    }
    if let (Some(emoji), Some(me)) = (emoji, own_ids.first()) {
        match list.iter_mut().find(|r| same_emoji(&r.emoji, emoji) && !r.is_picture) {
            Some(r) => r.by.push(me.clone()),
            None => list.push(Reaction { emoji: emoji.to_owned(), by: vec![me.clone()], is_picture: false }),
        }
    }
    list.retain(|r| !r.by.is_empty());
}

#[derive(Clone, PartialEq)]
pub struct Message {
    /// The phone's id, or the temporary one while a message is on its way.
    pub id: String,
    pub tmp_id: String,
    pub conversation_id: String,
    pub sender_id: String,
    /// Often empty. The conversation knows the names of its members.
    pub sender_name: String,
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
    pub reactions: Vec<Reaction>,
    /// Id of the message this one answers.
    pub reply_to: Option<String>,
}

impl Message {
    /// A message the user just sent.
    pub fn outgoing(tmp_id: String, conversation: String, body: String, timestamp: i64) -> Self {
        Message {
            id: tmp_id.clone(),
            tmp_id,
            conversation_id: conversation,
            sender_id: String::new(),
            sender_name: String::new(),
            body,
            timestamp,
            delivery: Delivery::Sending,
            from_me: true,
            is_notice: false,
            is_deleted: false,
            transport: 4,
            media: None,
            reactions: vec![],
            reply_to: None,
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
        let mut others: Vec<_> = c.participants.iter().filter(|p| !p.is_me).collect();
        others.retain(|p| !p.id.is_empty() || !p.contact_id.is_empty());
        // The phone lists people who are not really there. The first one stands for the conversation.
        others.sort_by_key(|p| !p.visible);
        let others = others.into_iter().map(|p| Person {
            participant_id: p.id.clone(),
            name: p.display_name().to_owned(),
            colour: colour(&p.colour),
            avatar: AvatarId { participant: p.id.clone(), contact: p.contact_id.clone() },
        });
        let own_ids = c.participants.iter().filter(|p| p.is_me).map(|p| &p.id);
        let mut own_ids: Vec<String> = [&c.our_participant_id].into_iter().chain(own_ids).cloned().collect();
        own_ids.retain(|id| !id.is_empty());
        Conversation {
            id: c.id.clone(),
            name: c.name.clone(),
            preview: c.preview.as_ref().map(|p| preview(p, c.is_group)).unwrap_or_default(),
            unread: c.unread,
            muted: c.muted,
            is_group: c.is_group,
            in_inbox: c.folder() == Some(gm::Folder::Inbox),
            last_activity: c.last_activity.as_micros(),
            colour: colour(&c.colour),
            others: others.collect(),
            own_ids,
        }
    }
}

/// The phone writes colours with or without `#`. Anything else becomes empty.
fn colour(hex: &str) -> String {
    let digits = hex.trim_start_matches('#');
    if digits.len() == 6 && digits.bytes().all(|b| b.is_ascii_hexdigit()) {
        format!("#{digits}")
    } else {
        String::new()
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

fn reactions(groups: &[gm::ReactionGroup]) -> Vec<Reaction> {
    let shown = groups.iter().filter(|g| !g.participant_ids.is_empty()).map(|g| Reaction {
        is_picture: g.emoji.is_empty(),
        emoji: if g.emoji.is_empty() { "\u{2b50}".into() } else { g.emoji.clone() },
        by: g.participant_ids.clone(),
    });
    shown.collect()
}

impl From<&gm::Message> for Message {
    fn from(m: &gm::Message) -> Self {
        let tmp_id = m.tmp_id.clone().unwrap_or_default();
        let mut body = m.text().trim().to_owned();
        let mut shown = None;
        for (_, part) in m.media() {
            let mime = part.mime_type();
            // `picture::extension` refuses AVIF.
            let is_avif = mime.to_ascii_lowercase().starts_with("image/avif");
            let can_show = !is_avif && (mime.starts_with("image/") || mime.starts_with("video/"));
            if shown.is_none() && can_show {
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
            sender_name: m.sender.as_ref().map(|s| s.display_name().to_owned()).unwrap_or_default(),
            body,
            timestamp: m.timestamp.as_micros(),
            delivery: delivery(m.status),
            from_me: m.is_ours(),
            is_notice: m.is_system_notice(),
            is_deleted: m.is_deleted(),
            transport: m.transport,
            media: shown,
            reactions: reactions(&m.reactions),
            reply_to: m.reply_to.clone().filter(|id| !id.is_empty()),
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

    /// A heart from a phone can lack the selector that ours has.
    #[test]
    fn our_heart_joins_the_same_heart_from_a_phone() {
        assert!(same_emoji("❤", "❤️") && !same_emoji("❤️", "🧡") && !same_emoji("👍", "👍🏽"));
        let mut list = vec![Reaction { emoji: "❤".into(), by: vec!["ann".into()], is_picture: false }];
        set_own_reaction(&mut list, &["me".into()], Some("❤️"));
        assert_eq!(list, [Reaction { emoji: "❤".into(), by: vec!["ann".into(), "me".into()], is_picture: false }]);
    }

    #[test]
    fn our_reaction_replaces_the_one_before() {
        let me = ["me".to_owned(), "me2".to_owned()];
        let by = |emoji: &str, ids: &[&str]| Reaction {
            emoji: emoji.into(),
            by: ids.iter().map(|s| s.to_string()).collect(),
            is_picture: false,
        };
        let mut list = vec![by("a", &["ann", "me2"]), by("b", &["me"])];
        set_own_reaction(&mut list, &me, Some("c"));
        assert_eq!(list, [by("a", &["ann"]), by("c", &["me"])]);
        set_own_reaction(&mut list, &me, Some("a"));
        assert_eq!(list, [by("a", &["ann", "me"])]);
        set_own_reaction(&mut list, &me, None);
        assert_eq!(list, [by("a", &["ann"])]);
    }

    #[test]
    fn people_without_a_full_name_show_their_number() {
        let person = gm::Participant { id: "1".into(), number: "+15550100".into(), ..Default::default() };
        let c = gm::Conversation { participants: vec![person], ..Default::default() };
        assert_eq!(Conversation::from(&c).others[0].name, "+15550100");
    }

    #[test]
    fn someone_who_is_really_there_stands_for_the_conversation() {
        let person = |id: &str, visible| gm::Participant {
            id: id.into(),
            contact_id: format!("contact {id}"),
            visible,
            ..Default::default()
        };
        let c = gm::Conversation { participants: vec![person("1", false), person("2", true)], ..Default::default() };
        let others = Conversation::from(&c).others;
        assert_eq!(others.len(), 2);
        assert_eq!(others[0].avatar, AvatarId { participant: "2".into(), contact: "contact 2".into() });
    }

    #[test]
    fn colours_are_checked() {
        assert_eq!(colour("ff8800"), "#ff8800");
        assert_eq!(colour("#FF8800"), "#FF8800");
        assert_eq!(colour("red\" onload"), "");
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
    fn avif_pictures_are_named_like_other_files() {
        for (mime, name, body) in [
            ("image/avif", "a.avif", "[Attachment: a.avif]"),
            ("image/AVIF", "", "[Attachment: image/AVIF]"),
        ] {
            let m = Message::from(&message("1", 1, MessageStatus::RECEIVED, vec![file(mime, name)]));
            assert_eq!(m.body, body);
            assert!(m.media.is_none());
        }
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
