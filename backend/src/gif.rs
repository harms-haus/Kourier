//! GIF searches with KLIPY, using a key that belongs to the user.
//!
//! The key is part of each request address. So nothing here prints an address or passes on
//! an error of the HTTP client, which can quote one.

use std::fmt;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};

use reqwest::{Client, StatusCode, Url, header};
use serde_json::Value;
use tokio::sync::{Mutex, Semaphore};

use crate::keyring::Keyring;
use crate::link::{IMAGE_LIMIT, public_client, read};
use crate::media::Cache;
use crate::picture;

const API: &str = "https://api.klipy.com/api/v1/";
/// The hosts KLIPY documents for its files.
const MEDIA_HOSTS: [&str; 3] = ["static.klipy.com", "static1.klipy.com", "static2.klipy.com"];
/// The folder in the cache for GIFs that wait to be sent or are on their way.
pub(crate) const CHOSEN: &str = "gifs";
const REPLY_LIMIT: usize = 1 << 20;
const PER_PAGE: usize = 24;
/// Most previews to keep, in bytes. The search ends there.
const PREVIEWS_LIMIT: u64 = 100 << 20;
const MAX_QUERY: usize = 100;
/// Files fetched at the same time.
const PARALLEL: usize = 4;
/// Many phone companies refuse larger pictures in an MMS.
const GOOD_SIZE: u64 = 1_000_000;
/// Most pixels on a side. Qt keeps one or two frames of an animation in memory.
const PREVIEW_SIDE: u16 = 500;
const FILE_SIDE: u16 = 1000;

#[derive(Clone, Debug, PartialEq)]
pub struct Gif {
    pub title: String,
    preview: Url,
    file: Url,
}

#[derive(Debug, PartialEq)]
pub struct GifPage {
    pub gifs: Vec<Gif>,
    pub more: bool,
}

#[derive(Debug, PartialEq)]
pub enum GifError {
    NoKey,
    /// The keyring is locked or missing, with the reason.
    Keyring(String),
    BadKey,
    Limit,
    Offline,
    Failed,
}

impl fmt::Display for GifError {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        f.write_str(match self {
            GifError::NoKey => "There is no KLIPY key yet.",
            GifError::Keyring(why) => return write!(f, "The keyring did not work: {why}."),
            GifError::BadKey => "KLIPY did not accept the key. Check it, or enter a new one.",
            GifError::Limit => "Your key has reached KLIPY's hourly limit. Try again later.",
            GifError::Offline => "KLIPY could not be reached. Check the internet connection.",
            GifError::Failed => "KLIPY sent something Kourier cannot use. Try again later.",
        })
    }
}

fn is_klipy_media(url: &Url) -> bool {
    url.scheme() == "https"
        && url.host_str().is_some_and(|host| MEDIA_HOSTS.contains(&host))
        && url.port().is_none()
        && url.username().is_empty()
        && url.password().is_none()
}

pub struct Gifs {
    client: Client,
    api: Url,
    allowed: fn(&Url) -> bool,
    keyring: Keyring,
    /// Read from the keyring once.
    key: Mutex<Option<String>>,
    slots: Semaphore,
    previews: Cache,
    previews_size: AtomicU64,
    /// GIFs on their way into a message.
    chosen: Cache,
}

impl Default for Gifs {
    fn default() -> Self {
        let api = Url::parse(API).expect("address");
        Gifs::new(public_client(), api, is_klipy_media, Keyring::gif_key(), &Cache::default())
    }
}

impl Gifs {
    fn new(client: Client, api: Url, allowed: fn(&Url) -> bool, keyring: Keyring, cache: &Cache) -> Self {
        Gifs {
            client,
            api,
            allowed,
            keyring,
            key: Mutex::default(),
            slots: Semaphore::new(PARALLEL),
            previews: cache.folder("gif-previews"),
            previews_size: AtomicU64::new(0),
            chosen: cache.folder(CHOSEN),
        }
    }

    async fn key(&self) -> Result<String, GifError> {
        let mut key = self.key.lock().await;
        if key.is_none() {
            *key = self.keyring.load().await.map_err(GifError::Keyring)?;
        }
        key.clone().ok_or(GifError::NoKey)
    }

    /// Whether the keyring has a key.
    pub async fn has_key(&self) -> Result<bool, GifError> {
        match self.key().await {
            Ok(_) => Ok(true),
            Err(GifError::NoKey) => Ok(false),
            Err(e) => Err(e),
        }
    }

    pub async fn save_key(&self, key: &str) -> Result<(), GifError> {
        let new = key.trim();
        if new.is_empty() || !new.bytes().all(|b| b.is_ascii_graphic()) {
            return Err(GifError::BadKey);
        }
        let mut key = self.key.lock().await;
        self.keyring.store(new).await.map_err(GifError::Keyring)?;
        *key = Some(new.to_owned());
        Ok(())
    }

    pub async fn remove_key(&self) -> Result<(), GifError> {
        let mut key = self.key.lock().await;
        self.keyring.delete().await.map_err(GifError::Keyring)?;
        *key = None;
        Ok(())
    }

    /// Pages count from 1.
    pub async fn search(&self, text: &str, page: u32) -> Result<GifPage, GifError> {
        let key = self.key().await?;
        let mut url = self.api.clone();
        url.path_segments_mut().expect("web address").pop_if_empty().extend([&key, "gifs", "search"]);
        let text: String = text.trim().chars().take(MAX_QUERY).collect();
        url.query_pairs_mut()
            .append_pair("q", &text)
            .append_pair("page", &page.to_string())
            .append_pair("per_page", &PER_PAGE.to_string())
            .append_pair("format_filter", "gif")
            .append_pair("content_filter", "medium");

        let mut reply = self.client.get(url).send().await.map_err(|_| GifError::Offline)?;
        let kind = reply.headers().get(header::CONTENT_TYPE).and_then(|v| v.to_str().ok());
        let is_json = kind.is_some_and(|kind| kind.starts_with("application/json"));
        match reply.status() {
            StatusCode::TOO_MANY_REQUESTS => return Err(GifError::Limit),
            // KLIPY says 404 to an unknown key.
            StatusCode::UNAUTHORIZED | StatusCode::FORBIDDEN | StatusCode::NOT_FOUND if is_json => {
                return Err(GifError::BadKey);
            }
            status if !status.is_success() || !is_json => return Err(GifError::Failed),
            _ => {}
        }
        let json = read(&mut reply, REPLY_LIMIT).await.map_err(|_| GifError::Offline)?;
        self.parse(&json).ok_or(GifError::Failed)
    }

    fn parse(&self, json: &[u8]) -> Option<GifPage> {
        let reply: Value = serde_json::from_slice(json).ok()?;
        let data = &reply["data"];
        let gifs = data["data"].as_array()?.iter().filter_map(|item| self.gif(item)).take(PER_PAGE).collect();
        let more = data["has_next"].as_bool().unwrap_or(false) && !self.previews_full();
        Some(GifPage { gifs, more })
    }

    /// `None` for anything else in the results, such as an ad.
    fn gif(&self, item: &Value) -> Option<Gif> {
        if item["type"] != "gif" {
            return None;
        }
        let version = |name: &str| {
            let file = &item["file"][name]["gif"];
            let url = Url::parse(file["url"].as_str()?).ok().filter(self.allowed)?;
            Some((url, file["size"].as_u64().unwrap_or(u64::MAX)))
        };
        let largest_first = ["hd", "md", "sm", "xs"].into_iter().filter_map(version);
        let (file, _) = largest_first.clone().find(|(_, size)| *size <= GOOD_SIZE).or(largest_first.last())?;
        let (preview, _) = version("sm").or_else(|| version("xs"))?;
        Some(Gif { title: item["title"].as_str().unwrap_or_default().to_owned(), preview, file })
    }

    /// A small animation for the list of results.
    pub async fn preview(&self, gif: &Gif) -> Result<PathBuf, GifError> {
        if self.previews_full() {
            return Err(GifError::Failed);
        }
        let path = self.fetch(&gif.preview, PREVIEW_SIDE, &self.previews).await?;
        self.previews_size.fetch_add(path.metadata().map_or(0, |m| m.len()), Relaxed);
        Ok(path)
    }

    fn previews_full(&self) -> bool {
        self.previews_size.load(Relaxed) >= PREVIEWS_LIMIT
    }

    /// The file to send.
    pub async fn file(&self, gif: &Gif) -> Result<PathBuf, GifError> {
        self.fetch(&gif.file, FILE_SIDE, &self.chosen).await
    }

    async fn fetch(&self, url: &Url, side: u16, cache: &Cache) -> Result<PathBuf, GifError> {
        let path = cache.path("gif", url.as_str(), "gif");
        if path.exists() {
            return Ok(path);
        }
        let _slot = self.slots.acquire().await.map_err(|_| GifError::Failed)?;
        let mut reply = self.client.get(url.clone()).send().await.map_err(|_| GifError::Offline)?;
        if !reply.status().is_success() {
            return Err(GifError::Failed);
        }
        let data = read(&mut reply, IMAGE_LIMIT).await.map_err(|_| GifError::Offline)?;
        let fits = picture::gif::size(&data).is_some_and(|(w, h)| w.max(h) <= side.into());
        if data.len() >= IMAGE_LIMIT || !fits || picture::extension(&data) != Some("gif") {
            return Err(GifError::Failed);
        }
        cache.write(&path, &data).map_err(|e| {
            eprintln!("gif: could not save a file: {e}");
            GifError::Failed
        })?;
        Ok(path)
    }

    /// KLIPY allows no lasting copies.
    pub fn forget_previews(&self) {
        clear(&self.previews);
        self.previews_size.store(0, Relaxed);
    }

    /// For the start of the app and a logout, when no message can still need a file.
    pub fn forget_files(&self) {
        self.forget_previews();
        clear(&self.chosen);
    }
}

fn clear(cache: &Cache) {
    if let Err(e) = cache.clear() {
        eprintln!("gif: could not clear the cache: {e}");
    }
}

#[cfg(test)]
mod tests;
