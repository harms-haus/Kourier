//! The connection to the phone, shared by all Qt models.

use std::collections::HashMap;
use std::future::Future;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

use gmessages_proto::{
    self as gm, CancelToken, Client, Cursor, Event, Folder, LogoutReason, OutgoingMessage, ReactionOp,
    SendResult,
};
use tokio::sync::{mpsc, watch};

use crate::avatars::{Avatars, By, Fault};
use crate::checks::Checks;
use crate::gif::{self, Gifs};
use crate::keyring::Keyring;
use crate::link::{LinkPreview, Links};
use crate::login::Login;
use crate::media::{self, Cache};
use crate::model::{AvatarId, Conversation, Media, Message, sort_newest_first};
use crate::pasted::{self, Pasted};
use crate::picture;
use crate::signin::{self, SignInStage};
use crate::slot::Slot;

const UNPAIR_WAIT: Duration = Duration::from_secs(20);
/// Long enough to unpair or to withdraw a pairing.
const SHUTDOWN_WAIT: Duration = Duration::from_secs(25);
/// For pictures that are being checked. Most stop at once, but a WebP cannot be stopped.
const CHECKS_WAIT: Duration = Duration::from_secs(2);

/// What the models hear about.
#[derive(Clone)]
pub enum UiEvent {
    /// Connected, or connected again. Lists may be out of date.
    Connected,
    /// Something to tell the user about the connection. Empty when all is well.
    Status(String),
    /// Something the user should see even when the window is closed.
    Notice(String),
    Conversation(Conversation),
    /// `old` marks a message replayed after a reconnection.
    Message { message: Box<Message>, old: bool },
    /// The login is over, with the reason.
    LoggedOut(String),
}

/// Why a message did not go out.
#[derive(Debug, PartialEq)]
pub enum SendError {
    Cancelled,
    /// Google took the message, but the phone has not answered. It may still send it.
    NoAnswer,
    Failed(String),
}

impl From<String> for SendError {
    fn from(why: String) -> Self {
        SendError::Failed(why)
    }
}

/// Why a file did not come.
#[derive(Debug, PartialEq)]
pub enum FetchError {
    /// Kourier cannot show this picture, so another try is of no use.
    Refused,
    Failed(String),
}

impl From<String> for FetchError {
    fn from(why: String) -> Self {
        FetchError::Failed(why)
    }
}

struct Account {
    login: Login,
    remember: bool,
}

pub struct Backend {
    runtime: tokio::runtime::Runtime,
    keyring: Keyring,
    cache: Cache,
    links: Links,
    gifs: Gifs,
    pasted: Pasted,
    checks: Checks,
    /// Held during a whole logout, so that a new login cannot mix with it.
    account: tokio::sync::Mutex<Option<Account>>,
    /// Held during a whole sign-in or logout, so that quitting can wait for it.
    account_work: tokio::sync::Mutex<()>,
    sign_in_cancel: Mutex<CancelToken>,
    connection: Slot,
    client: Mutex<Option<Client>>,
    /// The connection broke and waits to try again.
    disconnected: AtomicBool,
    subscribers: Mutex<Vec<mpsc::UnboundedSender<UiEvent>>>,
    /// As the phone sent them. Sending needs the SIM and our participant id.
    conversations: Mutex<HashMap<String, gm::Conversation>>,
    avatars: Avatars,
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

fn text(e: gm::Error) -> String {
    e.to_string()
}

pub fn backend() -> &'static Backend {
    static BACKEND: OnceLock<Backend> = OnceLock::new();
    BACKEND.get_or_init(|| Backend {
        runtime: tokio::runtime::Builder::new_multi_thread()
            // The work is waiting for the network, so more threads would only use memory.
            .worker_threads(2)
            .enable_all()
            .build()
            .expect("tokio runtime"),
        keyring: Keyring::login(),
        cache: Cache::default(),
        links: Links::default(),
        gifs: Gifs::default(),
        pasted: Pasted::default(),
        checks: Checks::default(),
        account: tokio::sync::Mutex::new(None),
        account_work: tokio::sync::Mutex::new(()),
        sign_in_cancel: Mutex::new(CancelToken::new()),
        connection: Slot::default(),
        client: Mutex::default(),
        disconnected: AtomicBool::new(false),
        subscribers: Mutex::default(),
        conversations: Mutex::default(),
        avatars: Avatars::default(),
    })
}

impl Backend {
    pub fn spawn(&self, task: impl Future<Output = ()> + Send + 'static) {
        self.runtime.spawn(task);
    }

    /// For work that keeps a processor busy.
    pub fn spawn_blocking(&self, work: impl FnOnce() + Send + 'static) {
        self.runtime.spawn_blocking(work);
    }

    pub fn cache(&self) -> &Cache {
        &self.cache
    }

    pub fn pasted(&self) -> &Pasted {
        &self.pasted
    }

    pub fn checks(&self) -> &Checks {
        &self.checks
    }

    pub fn gifs(&self) -> &Gifs {
        &self.gifs
    }

    /// Events from now on.
    pub fn subscribe(&self) -> mpsc::UnboundedReceiver<UiEvent> {
        let (tx, rx) = mpsc::unbounded_channel();
        lock(&self.subscribers).push(tx);
        rx
    }

    fn emit(&self, event: UiEvent) {
        lock(&self.subscribers).retain(|tx| tx.send(event.clone()).is_ok());
    }

    // ------------------------------------------------------------ login

    /// Loads the saved login. Returns whether there is one.
    pub async fn restore(&self) -> Result<bool, String> {
        let Some(json) = self.keyring.load().await? else { return Ok(false) };
        let login = Login::from_json(&json)?;
        *self.account.lock().await = Some(Account { login, remember: true });
        Ok(true)
    }

    /// Signs in and pairs. The `Ok` text is a warning when the login could not be saved.
    pub async fn sign_in(
        &self,
        remember: bool,
        on_stage: impl FnMut(SignInStage) + Send,
    ) -> Result<Option<String>, String> {
        let _working = self.account_work.lock().await;
        let cancel = CancelToken::new();
        *lock(&self.sign_in_cancel) = cancel.clone();
        let login = signin::sign_in(&cancel, on_stage).await?;
        let mut account = self.account.lock().await;
        let warning = if remember {
            let saved = self.keyring.store(&login.to_json()).await;
            saved.err().map(|e| not_saved(&e))
        } else {
            None
        };
        *account = Some(Account { login, remember });
        Ok(warning)
    }

    pub fn cancel_sign_in(&self) {
        lock(&self.sign_in_cancel).cancel();
    }

    /// Unpairs from the phone and forgets the login. The error says what is left to do.
    pub async fn log_out(&self) -> Result<(), String> {
        let _working = self.account_work.lock().await;
        self.connection.stop().await;
        let mut account = self.account.lock().await;
        let mut problems = Vec::new();
        if let Some(Account { login, .. }) = account.take() {
            let unpair = gm::unpair(login.browser.config(), login.session);
            let result = tokio::time::timeout(UNPAIR_WAIT, unpair).await;
            if !matches!(result, Ok(Ok(()))) {
                problems.push(
                    "The phone could not be told. Remove Kourier under Device pairing in Google \
                     Messages."
                        .to_owned(),
                );
            }
        }
        problems.extend(self.forget().await.err());
        if problems.is_empty() { Ok(()) } else { Err(problems.join(" ")) }
    }

    /// Deletes everything kept about the account.
    async fn forget(&self) -> Result<(), String> {
        lock(&self.conversations).clear();
        self.links.cancel_all();
        self.clear_cache();
        self.gifs.forget_files();
        self.pasted.clear();
        self.keyring
            .delete()
            .await
            .map_err(|e| format!("The saved login is still in the keyring: {e}"))
    }

    /// Finishes account work and saves the login. Blocks, so call it after the event loop. Returns false
    /// when Qt is still checking a picture on another thread.
    pub fn shutdown(&self) -> bool {
        self.cancel_sign_in();
        self.checks.stop();
        let finish = async {
            let _finished = self.account_work.lock().await;
            self.connection.stop().await;
        };
        let done = self.runtime.block_on(async { tokio::time::timeout(SHUTDOWN_WAIT, finish).await });
        if done.is_err() {
            eprintln!("shutdown: gave up waiting");
        }
        let checked = self.checks.wait(CHECKS_WAIT);
        self.pasted.close();
        checked
    }

    /// Keeps the files that wait to be sent or are on their way.
    pub fn clear_cache(&self) {
        self.avatars.forget();
        if let Err(e) = self.cache.clear_except(&[gif::CHOSEN, pasted::FOLDER]) {
            eprintln!("cache: could not clear: {e}");
        }
    }

    // ------------------------------------------------------------ connection

    /// Connects, replacing any earlier connection.
    pub fn connect(&'static self) {
        self.connection
            .replace(self.runtime.handle(), move |cancel| async move { self.run(&cancel).await });
    }

    async fn run(&'static self, cancel: &CancelToken) {
        let login = self.account.lock().await.as_ref().map(|a| a.login.clone());
        let Some(login) = login else { return };
        self.emit(UiEvent::Status("Connecting…".into()));
        let connecting = Client::connect(login.browser.config(), login.session);
        let (client, mut events) = tokio::select! {
            _ = cancel.cancelled() => return,
            result = connecting => match result {
                Ok(connected) => connected,
                Err(e) if e.is_session_gone() => return self.refused(&text(e)),
                Err(e) => return self.emit(UiEvent::Status(format!("Could not connect: {e}"))),
            }
        };
        self.disconnected.store(false, Relaxed);
        *lock(&self.client) = Some(client.clone());

        // Saving can wait for the keyring's password prompt, so it has its own task.
        let (changed, changes) = watch::channel(None);
        let saver = tokio::spawn(self.save_changes(changes));
        let reason = loop {
            tokio::select! {
                _ = cancel.cancelled() => break None,
                event = events.recv() => match event {
                    Some(Event::SessionChanged(s)) => {
                        changed.send_replace(Some(*s));
                    }
                    Some(Event::LoggedOut(reason)) => break Some(reason),
                    Some(event) => self.forward(event),
                    None => break None,
                }
            }
        };
        client.disconnect();
        *lock(&self.client) = None;
        // A change can still be waiting among the events.
        changed.send_replace(Some(client.session()));
        drop(changed);
        let _ = saver.await;
        match reason {
            None => {}
            Some(LogoutReason::Unpaired) => {
                self.end_login("Kourier was unpaired from the phone.").await
            }
            Some(LogoutReason::AccountLoggedOut) => {
                self.end_login("The Google account was logged out.").await
            }
            Some(LogoutReason::CredentialsRejected(why)) => self.refused(&why),
            Some(_) => self.refused("the connection ended"),
        }
    }

    /// Google can refuse a login that is still good, so only the user may throw it away.
    fn refused(&self, why: &str) {
        eprintln!("login refused: {why}");
        self.emit(UiEvent::Status(
            "Google refused the login. Press Refresh to try again. If that keeps failing, log \
             out and sign in again."
                .into(),
        ));
        self.emit(UiEvent::Notice("Kourier is offline: Google refused the login.".into()));
    }

    /// Keeps the account current. Without this the login would expire after a restart.
    async fn save_changes(&'static self, mut changes: watch::Receiver<Option<gm::Session>>) {
        while changes.changed().await.is_ok() {
            let Some(session) = changes.borrow_and_update().clone() else { continue };
            let json = {
                let mut account = self.account.lock().await;
                let Some(account) = account.as_mut() else { return };
                account.login.session = session;
                account.remember.then(|| account.login.to_json())
            };
            if let Some(json) = json
                && let Err(e) = self.keyring.store(&json).await
            {
                self.emit(UiEvent::Status(not_saved(&e)));
            }
        }
    }

    async fn end_login(&self, reason: &str) {
        eprintln!("session ended: {reason}");
        *self.account.lock().await = None;
        let reason = match self.forget().await {
            Ok(()) => reason.to_owned(),
            Err(e) => format!("{reason} {e}"),
        };
        self.emit(UiEvent::LoggedOut(reason));
    }

    fn forward(&self, event: Event) {
        let status = |text: &str| self.emit(UiEvent::Status(text.into()));
        match event {
            // Lists fail to load while the phone is away, so its return counts as well.
            Event::Connected | Event::PhoneResponding => {
                self.disconnected.store(false, Relaxed);
                self.avatars.try_again();
                status("");
                self.emit(UiEvent::Connected);
            }
            Event::PhoneNotResponding => status("The phone is not answering. Is it online?"),
            Event::Disconnected { retry_in, .. } => {
                self.disconnected.store(true, Relaxed);
                status(&format!("Disconnected. Trying again in {} s.", retry_in.as_secs()))
            }
            Event::Alert(a) if a.is_browser_inactive() => {
                status("Messages is open in another browser. Press Refresh to use Kourier.")
            }
            Event::ConversationUpdated(c) => {
                self.emit(UiEvent::Conversation(Conversation::from(&*c)));
                self.remember(*c);
            }
            Event::MessageUpserted { message, old } => {
                self.emit(UiEvent::Message { message: Box::new(Message::from(&*message)), old });
            }
            _ => {}
        }
    }

    fn client(&self) -> Result<Client, String> {
        lock(&self.client).clone().ok_or_else(|| "not connected".to_owned())
    }

    /// Takes over from another browser session, or connects again when there is no connection.
    pub async fn activate(&'static self) -> Result<(), String> {
        let Ok(client) = self.client() else {
            // A logout has no client either. Behind it, there is no account to connect.
            let _working = self.account_work.lock().await;
            self.connect();
            return Ok(());
        };
        if self.disconnected.load(Relaxed) {
            self.emit(UiEvent::Status("Connecting…".into()));
            client.reconnect(); // Ends the wait. `Connected` follows when it works.
            return Ok(());
        }
        client.activate().await.map_err(text)?;
        self.emit(UiEvent::Status(String::new()));
        self.emit(UiEvent::Connected);
        Ok(())
    }

    // ------------------------------------------------------------ conversations

    fn remember(&self, c: gm::Conversation) {
        lock(&self.conversations).insert(c.id.clone(), c);
    }

    /// One page of the inbox, newest first.
    pub async fn conversations(
        &self,
        cursor: Option<Cursor>,
    ) -> Result<(Vec<Conversation>, Option<Cursor>), String> {
        let page = self
            .client()?
            .list_conversations(Folder::Inbox, 40, cursor.as_ref())
            .await
            .map_err(text)?;
        let mut list: Vec<Conversation> = page.conversations.iter().map(Into::into).collect();
        page.conversations.into_iter().for_each(|c| self.remember(c));
        list.retain(|c| c.in_inbox);
        list.sort_by_key(|c| std::cmp::Reverse(c.last_activity));
        Ok((list, page.next))
    }

    async fn known(&self, client: &Client, id: &str) -> Result<gm::Conversation, String> {
        if let Some(c) = lock(&self.conversations).get(id) {
            return Ok(c.clone());
        }
        let c = client.get_conversation(id).await.map_err(text)?;
        self.remember(c.clone());
        Ok(c)
    }

    pub async fn conversation(&self, id: &str) -> Result<Conversation, String> {
        Ok(Conversation::from(&self.known(&self.client()?, id).await?))
    }

    // ------------------------------------------------------------ messages

    /// One page of messages, newest first. A cursor leads to older ones.
    pub async fn messages(
        &self,
        conversation: &str,
        cursor: Option<Cursor>,
    ) -> Result<(Vec<Message>, Option<Cursor>), String> {
        let page = self
            .client()?
            .list_messages(conversation, 50, cursor.as_ref())
            .await
            .map_err(text)?;
        let mut list: Vec<Message> = page.messages.iter().map(Into::into).collect();
        list.retain(|m| !m.is_empty() && !m.is_deleted);
        sort_newest_first(&mut list);
        Ok((list, page.next))
    }

    pub async fn send_text(
        &self,
        to: &str,
        body: String,
        reply_to: Option<String>,
        tmp_id: String,
    ) -> Result<(), SendError> {
        let client = self.client()?;
        let mut message = OutgoingMessage::new(&self.known(&client, to).await?, body);
        message.reply_to = reply_to;
        send(&client, message, tmp_id).await
    }

    /// Uploads a file and sends it. Cancelling works until the upload is done.
    pub async fn send_file(
        &self,
        to: &str,
        file: &Path,
        caption: String,
        reply_to: Option<String>,
        tmp_id: String,
        cancel: &CancelToken,
    ) -> Result<(), SendError> {
        let client = self.client()?;
        let data = tokio::fs::read(file).await.map_err(|e| format!("could not read the file: {e}"))?;
        let name = file.file_name().unwrap_or_default().to_string_lossy();
        let uploaded = tokio::select! {
            _ = cancel.cancelled() => return Err(SendError::Cancelled),
            r = client.upload_media(&data, &name, media::mime_for(file)) => r.map_err(text)?,
        };
        drop(data);
        let mut message = OutgoingMessage::new(&self.known(&client, to).await?, caption);
        message.reply_to = reply_to;
        send(&client, message.with_media(uploaded), tmp_id).await
    }

    /// Sets our reaction to a message, or removes it. `had` is the one before.
    pub async fn react(
        &self,
        conversation: &str,
        message: &str,
        had: Option<String>,
        emoji: Option<String>,
    ) -> Result<(), String> {
        let (emoji, op) = match (had, emoji) {
            (None, Some(new)) => (new, ReactionOp::Add),
            (Some(_), Some(new)) => (new, ReactionOp::Replace),
            (Some(old), None) => (old, ReactionOp::Remove),
            (None, None) => return Ok(()),
        };
        let client = self.client()?;
        let sim = self.known(&client, conversation).await?.sim_selector();
        client.react(message, &emoji, op, sim).await.map_err(text)
    }

    pub async fn mark_read(&self, conversation: &str, message: &str) -> Result<(), String> {
        self.client()?.mark_read(conversation, message).await.map_err(text)
    }

    pub async fn typing(&self, conversation: &str) -> Result<(), String> {
        let client = self.client()?;
        let sim = lock(&self.conversations).get(conversation).and_then(|c| c.sim_selector());
        client.set_typing(conversation, sim).await.map_err(text)
    }

    pub async fn delete_message(&self, message: &str) -> Result<(), String> {
        self.client()?.delete_message(message).await.map_err(text)
    }

    // ------------------------------------------------------------ files

    /// Downloads a picture or video, up to `limit` bytes, unless it is already here.
    pub async fn fetch(&self, media: &Media, limit: usize) -> Result<PathBuf, FetchError> {
        if media.id.is_empty() {
            return self.preview(media).ok_or_else(|| FetchError::Failed("not on the phone yet".to_owned()));
        }
        let known = if media.is_video() {
            &[media::video_extension(&media.mime)][..]
        } else {
            &["png", "jpg", "gif", "webp", "heic"]
        };
        let path = |extension: &str| self.cache.path("media", &media.id, extension);
        if let Some(found) = known.iter().map(|e| path(e)).find(|p| p.exists()) {
            return Ok(found);
        }
        let client = self.client()?;
        let mut download =
            client.download_media_stream(&media.id, &media.key).await.map_err(text)?;
        let mut data = Vec::new();
        while let Some(chunk) = download.next_chunk().await.map_err(text)? {
            if data.len() + chunk.len() > limit {
                return Err(FetchError::Failed(format!("larger than {} MB", limit >> 20)));
            }
            data.extend(chunk);
        }
        let extension = if media.is_video() {
            media::video_extension(&media.mime)
        } else {
            picture::extension(&data).ok_or(FetchError::Refused)?
        };
        let path = path(extension);
        self.cache.write(&path, &data).map_err(|e| format!("could not save: {e}"))?;
        Ok(path)
    }

    /// The preview card for a link in a message. This contacts the site it leads to.
    /// Call it before spawning a task, so that `stop_link_previews` reaches it from then on.
    pub fn link_preview(
        &self,
        link: String,
    ) -> impl Future<Output = Option<LinkPreview>> + Send + '_ {
        self.links.preview(link, &self.cache)
    }

    pub fn stop_link_previews(&self) {
        self.links.cancel_all();
    }

    /// The small picture that came with a message, if any.
    pub fn preview(&self, media: &Media) -> Option<PathBuf> {
        let extension = picture::extension(&media.inline_preview)?;
        let id = String::from_utf8_lossy(&media.inline_preview);
        let path = self.cache.path("preview", &id, extension);
        if !path.exists() {
            self.cache.write(&path, &media.inline_preview).ok()?;
        }
        Some(path)
    }

    /// Pictures of people. Calls `show` with those that are here, and with more as they come.
    pub async fn avatars(&self, ids: &[AvatarId], show: impl FnMut(HashMap<AvatarId, PathBuf>)) {
        let ask = |by, ids: Vec<String>| {
            let client = self.client();
            async move {
                let client = client.map_err(|_| Fault::Away("not connected"))?;
                let found = match by {
                    By::Participant => client.participant_thumbnails(&ids).await,
                    By::Contact => client.contact_thumbnails(&ids).await,
                };
                let found = found.map_err(|e| fault(&e))?;
                Ok(found.into_iter().map(|t| (t.id, t.image)).collect())
            }
        };
        self.avatars.get(ids, &self.cache, ask, show).await;
    }
}

/// The text of an error can hold parts of an answer, and with it ids, so it stays out of the log. The
/// server cannot read the questions, so its errors are never about one person.
fn fault(e: &gm::Error) -> Fault {
    match e {
        gm::Error::PhoneRefused(_) | gm::Error::Decode(_) | gm::Error::Crypto(_) | gm::Error::InvalidInput(_) => {
            Fault::Refused
        }
        gm::Error::Timeout => Fault::Away("the phone did not answer"),
        _ => Fault::Away("the network or the server failed"),
    }
}

fn not_saved(e: &str) -> String {
    format!("The login could not be saved, so it ends when Kourier closes. {e}")
}

async fn send(client: &Client, mut message: OutgoingMessage, tmp_id: String) -> Result<(), SendError> {
    message.tmp_id = Some(tmp_id);
    let outcome = client.send_message(message).await.map_err(|e| match e {
        gm::Error::Timeout => SendError::NoAnswer,
        e => SendError::Failed(text(e)),
    })?;
    match outcome.result {
        SendResult::Accepted => Ok(()),
        SendResult::Failed => {
            Err("the phone refused it. Is Google Messages its default SMS app?".to_owned().into())
        }
        other => Err(format!("the phone answered {other:?}").into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Instant;

    #[test]
    fn only_an_error_from_the_phone_is_about_one_person() {
        let server = |status| gm::Error::Server { status, code: None, message: String::new(), details: vec![] };
        for e in [gm::Error::Timeout, gm::Error::Closed, server(500), server(429)] {
            assert!(matches!(fault(&e), Fault::Away(_)), "{e}");
        }
        for e in [gm::Error::PhoneRefused(String::new()), gm::Error::Decode(String::new())] {
            assert_eq!(fault(&e), Fault::Refused, "{e}");
        }
    }

    /// Quitting during a logout used to leave the phone paired and the login saved. A picture that is still
    /// being checked must not change that.
    #[test]
    fn shutdown_waits_for_account_work_and_not_long_for_pictures() {
        let stop = std::sync::Arc::default();
        let check = backend().checks().start(&stop);
        let (started, wait) = std::sync::mpsc::channel();
        backend().spawn(async move {
            let _working = backend().account_work.lock().await;
            let cancel = lock(&backend().sign_in_cancel).clone();
            started.send(()).unwrap();
            cancel.cancelled().await;
            tokio::time::sleep(Duration::from_millis(100)).await;
        });
        wait.recv().unwrap();
        let start = Instant::now();
        assert!(!backend().shutdown());
        let took = start.elapsed();
        assert!(took >= CHECKS_WAIT + Duration::from_millis(100) && took < SHUTDOWN_WAIT, "{took:?}");
        assert!(stop.load(Relaxed));
        drop(check);
        assert!(backend().shutdown());
    }
}
