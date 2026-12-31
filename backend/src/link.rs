//! Previews of links in messages.
//!
//! Anyone can text a link, so a page is fetched without cookies, only from public addresses
//! on the usual ports, and with limits on time and size.

use std::io;
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use gmessages_proto::CancelToken;
use reqwest::dns::{Addrs, Name, Resolve, Resolving};
use reqwest::{Client, ClientBuilder, Response, Url, header, redirect};
use serde::{Deserialize, Serialize};
use tokio::sync::Semaphore;

use crate::media::Cache;
use crate::{page, picture};

const PAGE_LIMIT: usize = 512 << 10;
pub(crate) const IMAGE_LIMIT: usize = 5 << 20;
const REDIRECTS: usize = 5;
const TIMEOUT: Duration = Duration::from_secs(10);
/// Pages fetched at the same time.
const PARALLEL: usize = 4;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct LinkPreview {
    /// The link as it is in the message.
    pub link: String,
    /// The address that was checked and fetched. Open this one, because a browser can read
    /// `link` in another way. It never comes from the page.
    pub url: String,
    /// The host of `url`.
    pub host: String,
    pub title: String,
    pub description: String,
    pub image: Option<PathBuf>,
}

/// The first web address in a message. Follows the same rules as `linkify` in `text.js`.
pub fn first_link(body: &str) -> Option<&str> {
    let starts = body.char_indices().map(|(i, _)| &body[i..]);
    for rest in starts {
        let scheme = ["https://", "http://"]
            .into_iter()
            .find(|s| rest.get(..s.len()).is_some_and(|start| start.eq_ignore_ascii_case(s)));
        let Some(scheme) = scheme else { continue };
        let end = rest.find(|c: char| c.is_whitespace() || "<>\"'\\".contains(c));
        let link = rest[..end.unwrap_or(rest.len())].trim_end_matches(|c| ".,;:!?)]".contains(c));
        if link.len() > scheme.len() {
            return Some(link);
        }
    }
    None
}

fn is_public_v4(ip: Ipv4Addr) -> bool {
    let [a, b, c, _] = ip.octets();
    !(ip.is_private()
        || ip.is_loopback()
        || ip.is_link_local()
        || ip.is_documentation()
        || a == 0
        || a >= 224
        || (a == 100 && (64..128).contains(&b))
        || (a == 192 && b == 0 && c == 0)
        || (a == 198 && (18..20).contains(&b)))
}

fn is_public(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(ip) => is_public_v4(ip),
        IpAddr::V6(ip) => is_public_v6(ip),
    }
}

fn is_public_v6(ip: Ipv6Addr) -> bool {
    if let Some(v4) = ip.to_ipv4_mapped() {
        return is_public_v4(v4);
    }
    let [a, b, ..] = ip.segments();
    // Global addresses, without tunnels that can lead back to a private one.
    (0x2000..0x4000).contains(&a) && a != 0x2002 && !(a == 0x2001 && (b == 0 || b == 0xdb8))
}

/// Whether a page may be fetched. Host names are checked again when they are looked up.
fn is_allowed(url: &Url) -> bool {
    let host_ok = match url.host_str() {
        None => false,
        Some(host) => match host.trim_matches(['[', ']']).parse::<IpAddr>() {
            Ok(ip) => is_public(ip),
            Err(_) => true,
        },
    };
    host_ok
        && matches!(url.scheme(), "http" | "https")
        && matches!(url.port_or_known_default(), Some(80 | 443))
        && url.username().is_empty()
        && url.password().is_none()
}

/// A client without cookies, proxies or automatic redirects.
fn client(builder: ClientBuilder) -> Client {
    builder
        // Each hop has to be checked.
        .redirect(redirect::Policy::none())
        // A proxy would do the lookups itself.
        .no_proxy()
        .timeout(TIMEOUT)
        .user_agent("Mozilla/5.0 (compatible; LinkPreview/1.0)")
        .build()
        .expect("HTTP client")
}

/// The same client, for public addresses only.
pub(crate) fn public_client() -> Client {
    client(Client::builder().dns_resolver(Arc::new(PublicOnly)))
}

/// The first `limit` bytes of a reply.
pub(crate) async fn read(reply: &mut Response, limit: usize) -> reqwest::Result<Vec<u8>> {
    let mut data = Vec::new();
    while data.len() < limit {
        let Some(chunk) = reply.chunk().await? else { break };
        data.extend_from_slice(&chunk);
    }
    data.truncate(limit);
    Ok(data)
}

/// Looks up names and drops private addresses, so a name cannot point into the home network.
struct PublicOnly;

impl Resolve for PublicOnly {
    fn resolve(&self, name: Name) -> Resolving {
        Box::pin(async move {
            let found: Vec<SocketAddr> = tokio::net::lookup_host((name.as_str(), 0))
                .await?
                .filter(|a| is_public(a.ip()))
                .collect();
            if found.is_empty() {
                return Err(io::Error::other("no public address").into());
            }
            Ok(Box::new(found.into_iter()) as Addrs)
        })
    }
}

pub struct Links {
    client: Client,
    allowed: fn(&Url) -> bool,
    slots: Semaphore,
    cancel: Mutex<CancelToken>,
}

impl Default for Links {
    fn default() -> Self {
        Links::new(public_client(), is_allowed)
    }
}

impl Links {
    fn new(client: Client, allowed: fn(&Url) -> bool) -> Self {
        Links { client, allowed, slots: Semaphore::new(PARALLEL), cancel: Mutex::new(CancelToken::new()) }
    }

    /// Stops every fetch, also those that wait for their turn.
    pub fn cancel_all(&self) {
        let mut current = self.cancel.lock().unwrap_or_else(PoisonError::into_inner);
        std::mem::replace(&mut *current, CancelToken::new()).cancel();
    }

    /// The preview of a link, from the cache if possible. `None` when the page has none.
    /// `cancel_all` counts from this call on, even if nobody has awaited the result yet.
    pub fn preview<'a>(
        &'a self,
        link: String,
        cache: &'a Cache,
    ) -> impl Future<Output = Option<LinkPreview>> + Send + 'a {
        let cancel = self.cancel.lock().unwrap_or_else(PoisonError::into_inner).clone();
        async move {
            tokio::select! {
                biased;
                _ = cancel.cancelled() => None,
                found = self.find(&link, cache) => found,
            }
        }
    }

    async fn find(&self, link: &str, cache: &Cache) -> Option<LinkPreview> {
        let saved = cache.path("link", link, "json");
        if let Ok(json) = std::fs::read(&saved)
            && let Ok(mut preview) = serde_json::from_slice::<LinkPreview>(&json)
        {
            preview.image = preview.image.filter(|path| path.exists());
            return Some(preview);
        }
        let _slot = self.slots.acquire().await.ok()?;
        // A page can stall at every step.
        let fetched = tokio::time::timeout(TIMEOUT * 2, self.fetch(link, cache)).await;
        let preview = fetched.ok()??;
        if let Ok(json) = serde_json::to_vec(&preview)
            && let Err(e) = cache.write(&saved, &json)
        {
            eprintln!("link: could not save a preview: {e}");
        }
        Some(preview)
    }

    async fn fetch(&self, link: &str, cache: &Cache) -> Option<LinkPreview> {
        let url = Url::parse(link).ok()?;
        let host = url.host_str()?.trim_start_matches("www.").to_owned();
        let address = url.to_string();
        let (html, end) = self.get(url, "text/html", PAGE_LIMIT).await?;
        let info = page::read(&String::from_utf8_lossy(&html));
        if info.title.is_empty() {
            return None;
        }
        let image = match end.join(&info.image) {
            Ok(url) if !info.image.is_empty() => self.image(url, cache).await,
            _ => None,
        };
        Some(LinkPreview {
            link: link.to_owned(),
            url: address,
            host,
            title: info.title,
            description: info.description,
            image,
        })
    }

    async fn image(&self, url: Url, cache: &Cache) -> Option<PathBuf> {
        let id = url.to_string();
        let (data, _) = self.get(url, "image/", IMAGE_LIMIT).await?;
        if data.len() >= IMAGE_LIMIT {
            return None; // Cut off
        }
        let path = cache.path("link", &id, picture::extension(&data)?);
        cache.write(&path, &data).ok()?;
        Some(path)
    }

    /// Fetches the first `limit` bytes. Returns them with the address after redirects.
    async fn get(&self, mut url: Url, kind: &str, limit: usize) -> Option<(Vec<u8>, Url)> {
        for _ in 0..=REDIRECTS {
            if !(self.allowed)(&url) {
                return None;
            }
            let mut reply = self.client.get(url.clone()).send().await.ok()?;
            let header = |name| reply.headers().get(name).and_then(|v| v.to_str().ok());
            if reply.status().is_redirection() {
                url = url.join(header(header::LOCATION)?).ok()?;
                continue;
            }
            if !reply.status().is_success() || !header(header::CONTENT_TYPE)?.starts_with(kind) {
                return None;
            }
            return Some((read(&mut reply, limit).await.ok()?, url));
        }
        None
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    #[test]
    fn finds_the_first_link() {
        assert_eq!(first_link("see HTTPS://a.example/x?y=1). Or http://b.example"), Some("HTTPS://a.example/x?y=1"));
        assert_eq!(first_link("é http://ü.example/ñ"), Some("http://ü.example/ñ"));
        // Our parser goes to google.com and a browser to evil.example, so stop at the `\\`.
        assert_eq!(first_link("https://google.com\\@evil.example/x"), Some("https://google.com"));
        for none in ["", "www.a.example", "file:///etc/passwd", "javascript:x", "https://", "http"] {
            assert_eq!(first_link(none), None, "{none}");
        }
    }

    #[test]
    fn only_public_web_addresses_are_allowed() {
        let allowed = |s: &str| is_allowed(&Url::parse(s).unwrap());
        assert!(allowed("https://example.com/") && allowed("http://1.1.1.1/"));
        assert!(allowed("https://[2606:4700::1111]/"));
        for bad in [
            "http://127.0.0.1/", "http://127.1/", "http://0x7f000001/", "http://2130706433/",
            "http://192.168.1.1/", "http://10.0.0.1/", "http://172.16.0.1/", "http://100.64.0.1/",
            "http://169.254.169.254/", "http://0.0.0.0/", "http://255.255.255.255/",
            "http://[::1]/", "http://[::]/", "http://[fe80::1]/", "http://[fd00::1]/",
            "http://[::ffff:192.168.1.1]/", "http://[64:ff9b::c0a8:101]/", "http://[2002:c0a8:101::]/",
            "http://example.com:8080/", "http://user@example.com/", "ftp://example.com/", "file:///etc/passwd",
        ] {
            assert!(!allowed(bad), "{bad}");
        }
    }

    #[tokio::test]
    async fn a_name_for_a_private_address_is_refused() {
        let look_up = PublicOnly.resolve("localhost".parse().unwrap());
        assert!(look_up.await.is_err());
    }

    /// Needs the internet: `cargo test -p kourier-backend -- --ignored`.
    #[tokio::test]
    #[ignore]
    async fn previews_a_real_page() {
        let (cache, _) = Cache::for_test("real-link");
        let page = Links::default().preview("https://example.com".into(), &cache).await.unwrap();
        assert_eq!((page.title.as_str(), page.host.as_str()), ("Example Domain", "example.com"));
    }

    /// Serves fixed replies by path, and counts requests.
    async fn server() -> (String, std::sync::Arc<std::sync::atomic::AtomicUsize>) {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let base = format!("http://{}", listener.local_addr().unwrap());
        let hits = std::sync::Arc::new(std::sync::atomic::AtomicUsize::new(0));
        let count = hits.clone();
        tokio::spawn(async move {
            while let Ok((mut socket, _)) = listener.accept().await {
                count.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
                let mut request = [0; 2048];
                let n = socket.read(&mut request).await.unwrap_or(0);
                let request = String::from_utf8_lossy(&request[..n]).to_lowercase();
                assert!(!request.contains("cookie:") && !request.contains("referer:"));
                let reply = |kind: &str, body: &[u8]| {
                    let head = format!("HTTP/1.1 200 OK\r\ncontent-type: {kind}\r\nconnection: close\r\n\r\n");
                    [head.as_bytes(), body].concat()
                };
                let path = request.split(' ').nth(1).unwrap_or_default().to_owned();
                let bytes = match path.as_str() {
                    "/page" => reply(
                        "text/html; charset=utf-8",
                        b"<title>Hi</title><meta property=og:url content=file:///x><meta property=og:image content=/i>",
                    ),
                    "/i" => reply("image/png", &picture::png(40, 20)),
                    "/moved" => b"HTTP/1.1 302 Found\r\nlocation: /page\r\nconnection: close\r\n\r\n".to_vec(),
                    "/home" => b"HTTP/1.1 302 Found\r\nlocation: http://192.168.1.1/\r\nconnection: close\r\n\r\n".to_vec(),
                    "/loop" => b"HTTP/1.1 302 Found\r\nlocation: /loop\r\nconnection: close\r\n\r\n".to_vec(),
                    "/pdf" => reply("application/pdf", b"<title>no</title>"),
                    "/huge" => reply("text/html", &[b"<title>Big</title>".as_slice(), &vec![b' '; 2 << 20]].concat()),
                    _ => b"HTTP/1.1 404 Not Found\r\nconnection: close\r\n\r\n".to_vec(),
                };
                let _ = socket.write_all(&bytes).await;
            }
        });
        (base, hits)
    }

    #[tokio::test]
    async fn cancelling_stops_a_fetch_and_saves_nothing() {
        // Accepts connections and never answers.
        let silent = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let link = format!("http://{}/", silent.local_addr().unwrap());
        let links = Links::new(client(Client::builder()), |_| true);
        let (cache, dir) = Cache::for_test("cancel");
        let stop = async {
            silent.accept().await.unwrap();
            links.cancel_all();
        };
        let start = std::time::Instant::now();
        let (found, ()) = tokio::join!(links.preview(link.clone(), &cache), stop);
        assert!(found.is_none() && start.elapsed() < TIMEOUT / 2 && !dir.exists());
    }

    /// A task can wait in the queue while the user switches previews off.
    #[tokio::test]
    async fn cancelling_counts_before_the_fetch_starts() {
        let links = Links::new(client(Client::builder()), |_| true);
        let (cache, _) = Cache::for_test("early");
        let (base, hits) = server().await;
        let link = format!("{base}/page");
        let queued = links.preview(link.clone(), &cache);
        links.cancel_all();
        assert_eq!(queued.await, None);
        assert_eq!(hits.load(std::sync::atomic::Ordering::SeqCst), 0);
        assert!(links.preview(link.clone(), &cache).await.is_some(), "later ones work");
    }

    #[tokio::test]
    async fn previews_pages_within_the_limits() {
        // The rule for tests lets the local server through, and nothing else private.
        let links = Links::new(client(Client::builder()), |u| u.host_str() == Some("127.0.0.1"));
        let (cache, dir) = Cache::for_test("links");
        let (base, hits) = server().await;
        let get = async |path: &str| links.preview(format!("{base}{path}"), &cache).await;

        let page = get("/page").await.unwrap();
        assert_eq!((page.title.as_str(), page.host.as_str()), ("Hi", "127.0.0.1"));
        assert_eq!(page.link, page.url);
        assert_eq!(page.url, format!("{base}/page"), "never the address the page claims");
        assert!(page.image.as_ref().unwrap().starts_with(&dir));

        let before = hits.load(std::sync::atomic::Ordering::SeqCst);
        assert_eq!(get("/page").await.unwrap(), page);
        assert_eq!(hits.load(std::sync::atomic::Ordering::SeqCst), before, "comes from the cache");

        assert_eq!(get("/moved").await.unwrap().title, "Hi");
        assert_eq!(get("/huge").await.unwrap().title, "Big");
        for none in ["/home", "/loop", "/pdf", "/missing"] {
            assert_eq!(get(none).await, None, "{none}");
        }
    }
}
