use std::sync::{Arc, Mutex as StdMutex};

use serde_json::json;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use super::*;
use crate::keyring::tests::fake;
use crate::picture::gif::tests::gif;

const RING: &str = "case $1 in store) cat >item;; lookup) cat item 2>/dev/null;; clear) rm item 2>/dev/null;; esac";
const KEY: &str = "SECRET/KEY?1";

fn gif_file(width: u16, height: u16) -> Vec<u8> {
    gif((width, height), (0, 0), (width, height), usize::from(width) * usize::from(height))
}

/// A result as in KLIPY's documentation. `sizes` are the bytes of the hd, md and sm files.
fn item(base: &str, sizes: [u64; 3]) -> Value {
    let file = |name: &str, size: u64| json!({ "gif": { "url": format!("{base}/{name}.gif"), "width": 220, "height": 220, "size": size } });
    json!({
        "id": 1, "slug": "cat", "title": "A <b>cat</b>", "type": "gif", "tags": [],
        "file": { "hd": file("hd", sizes[0]), "md": file("md", sizes[1]), "sm": file("sm", sizes[2]) }
    })
}

/// Answers searches with `status` and `body`, and serves GIF files. Keeps the request lines.
async fn server(status: &'static str, body: impl Fn(&str) -> String) -> (String, Arc<StdMutex<Vec<String>>>) {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let base = format!("http://{}", listener.local_addr().unwrap());
    let (seen, body) = (Arc::new(StdMutex::new(Vec::new())), body(&base));
    let log = seen.clone();
    tokio::spawn(async move {
        while let Ok((mut socket, _)) = listener.accept().await {
            let mut request = [0; 4096];
            let n = socket.read(&mut request).await.unwrap_or(0);
            let request = String::from_utf8_lossy(&request[..n]).into_owned();
            let path = request.split(' ').nth(1).unwrap_or_default().to_owned();
            log.lock().unwrap().push(path.clone());
            let (status, kind, data) = match path.as_str() {
                "/sm.gif" => ("200 OK", "image/gif", gif_file(220, 220)),
                "/hd.gif" => ("200 OK", "image/gif", gif_file(498, 498)),
                "/wide.gif" => ("200 OK", "image/gif", gif_file(1001, 10)),
                "/frame.gif" => ("200 OK", "image/gif", gif((100, 100), (0, 0), (20_000, 20_000), 10)),
                "/page.gif" => ("200 OK", "image/gif", b"<html>".to_vec()),
                "/big.gif" => ("200 OK", "image/gif", [gif_file(9, 9), vec![0; IMAGE_LIMIT]].concat()),
                "/moved.gif" => ("302 Found\r\nlocation: /sm.gif", "image/gif", vec![]),
                _ => (status, "application/json; charset=utf-8", body.clone().into_bytes()),
            };
            let head = format!("HTTP/1.1 {status}\r\ncontent-type: {kind}\r\nconnection: close\r\n\r\n");
            let _ = socket.write_all(&[head.into_bytes(), data].concat()).await;
        }
    });
    (base, seen)
}

async fn gifs(name: &str, base: &str) -> Gifs {
    let (cache, _) = Cache::for_test(name);
    let client = Client::builder().no_proxy().redirect(reqwest::redirect::Policy::none()).build().unwrap();
    let local = |url: &Url| url.host_str() == Some("127.0.0.1");
    let gifs = Gifs::new(client, Url::parse(base).unwrap(), local, fake(name, RING), &cache);
    gifs.save_key(KEY).await.unwrap();
    gifs
}

fn results(items: &[Value]) -> String {
    json!({ "result": true, "data": { "data": items, "current_page": 1, "per_page": 24, "has_next": true } }).to_string()
}

#[tokio::test]
async fn finds_gifs_and_skips_ads_and_foreign_files() {
    let (base, seen) = server("200 OK", |base| {
        let ad = json!({ "type": "ad", "content": "<iframe>", "width": 1 });
        results(&[item(base, [2_000_000, 900_000, 90_000]), ad, item("https://evil.example", [1, 1, 1]), json!(7)])
    })
    .await;
    let gifs = gifs("gif-find", &base).await;
    let page = gifs.search(" smiling cat & dog ", 2).await.unwrap();
    assert!(page.more);
    assert_eq!(page.gifs.len(), 1);
    let gif = &page.gifs[0];
    assert_eq!(gif.title, "A <b>cat</b>");
    assert_eq!(gif.file.path(), "/md.gif", "the largest that fits in an MMS");
    assert_eq!(gif.preview.path(), "/sm.gif");
    assert_eq!(
        *seen.lock().unwrap(),
        ["/SECRET%2FKEY%3F1/gifs/search?q=smiling+cat+%26+dog&page=2&per_page=24&format_filter=gif&content_filter=medium"],
        "nothing about the user"
    );
}

#[tokio::test]
async fn takes_the_smallest_file_when_all_are_large() {
    let (base, _) = server("200 OK", |base| results(&[item(base, [9_000_000, 8_000_000, 7_000_000])])).await;
    let page = gifs("gif-large", &base).await.search("x", 1).await.unwrap();
    assert_eq!(page.gifs[0].file.path(), "/sm.gif");
}

#[tokio::test]
async fn each_problem_has_its_own_message_without_the_key() {
    let refused = r#"{"result":false,"errors":{"message":["The provided API key is invalid."]}}"#;
    for (status, body, expected) in [
        ("404 Not Found", refused, GifError::BadKey),
        ("401 Unauthorized", refused, GifError::BadKey),
        ("429 Too Many Requests", "{}", GifError::Limit),
        ("500 Oops", "{}", GifError::Failed),
        ("302 Found\r\nlocation: https://example.com/", "{}", GifError::Failed),
        ("200 OK", "{}", GifError::Failed),
        ("200 OK", "not json", GifError::Failed),
    ] {
        let (base, _) = server(status, |_| body.to_owned()).await;
        let error = gifs("gif-problems", &base).await.search("x", 1).await.unwrap_err();
        assert_eq!(error, expected, "{status}");
    }
    let closed = TcpListener::bind("127.0.0.1:0").await.unwrap().local_addr().unwrap();
    let error = gifs("gif-offline", &format!("http://{closed}/")).await.search("x", 1).await.unwrap_err();
    assert_eq!(error, GifError::Offline);
    assert!(!format!("{error} {error:?}").contains("SECRET"));
}

#[tokio::test]
async fn keeps_only_small_gifs() {
    let (base, _) = server("200 OK", |_| String::new()).await;
    let gifs = gifs("gif-files", &base).await;
    let result = |name: &str| {
        let url = Url::parse(&format!("{base}/{name}.gif")).unwrap();
        Gif { title: String::new(), preview: url.clone(), file: url }
    };
    let preview = gifs.preview(&result("sm")).await.unwrap();
    let file = gifs.file(&result("hd")).await.unwrap();
    assert!(preview.exists() && file.exists());
    for bad in ["wide", "frame", "page", "big", "moved"] {
        assert_eq!(gifs.file(&result(bad)).await, Err(GifError::Failed), "{bad}");
    }
    gifs.forget_previews();
    assert!(!preview.exists() && file.exists(), "a message can still need the file");
    gifs.forget_files();
    assert!(!file.exists());
}

#[tokio::test]
async fn results_and_previews_have_a_limit() {
    let (base, _) = server("200 OK", |base| results(&vec![item(base, [1, 1, 1]); 1000])).await;
    let gifs = gifs("gif-limits", &base).await;
    let page = gifs.search("x", 1).await.unwrap();
    assert_eq!((page.gifs.len(), page.more), (24, true));
    let size = gifs.preview(&page.gifs[0]).await.unwrap().metadata().unwrap().len();
    assert_eq!(gifs.previews_size.load(Relaxed), size);

    gifs.previews_size.store(PREVIEWS_LIMIT, Relaxed);
    assert_eq!(gifs.preview(&page.gifs[0]).await, Err(GifError::Failed));
    assert!(!gifs.search("x", 2).await.unwrap().more);
    gifs.forget_previews();
    assert!(gifs.preview(&page.gifs[0]).await.is_ok());
}

/// "Clear Cache" must not take a GIF that waits above the message.
#[tokio::test]
async fn clearing_the_cache_keeps_what_waits_to_be_sent() {
    let (base, _) = server("200 OK", |base| results(&[item(base, [1, 1, 1])])).await;
    let gifs = gifs("gif-clear", &base).await;
    let found = gifs.search("x", 1).await.unwrap().gifs.remove(0);
    let (preview, file) = (gifs.preview(&found).await.unwrap(), gifs.file(&found).await.unwrap());
    let cache = Cache::at(preview.parent().unwrap().parent().unwrap());
    let picture = cache.path("media", "1", "png");
    cache.write(&picture, b"x").unwrap();
    cache.clear_except(&[CHOSEN]).unwrap();
    assert!(file.exists() && !preview.exists() && !picture.exists());
    cache.clear().unwrap();
    cache.clear_except(&[CHOSEN]).unwrap();
}

#[test]
fn only_the_documented_hosts_may_serve_files() {
    let allowed = |s: &str| is_klipy_media(&Url::parse(s).unwrap());
    assert!(allowed("https://static.klipy.com/a.gif") && allowed("https://static2.klipy.com/a.gif"));
    for bad in [
        "http://static.klipy.com/a", "https://klipy.com/a", "https://static.klipy.com.evil.example/a",
        "https://static.klipy.com:8443/a", "https://me@static.klipy.com/a", "https://127.0.0.1/a",
    ] {
        assert!(!allowed(bad), "{bad}");
    }
}

#[tokio::test]
async fn the_key_can_be_changed_and_removed() {
    let gifs = gifs("gif-key", "http://127.0.0.1/").await;
    assert_eq!(gifs.has_key().await, Ok(true));
    for bad in ["", "  ", "two words", "schlüssel"] {
        assert_eq!(gifs.save_key(bad).await, Err(GifError::BadKey), "{bad}");
    }
    assert_eq!(gifs.key().await.unwrap(), KEY, "a bad one changes nothing");
    gifs.save_key(" new \n").await.unwrap();
    assert_eq!(gifs.key().await.unwrap(), "new");
    gifs.remove_key().await.unwrap();
    assert_eq!(gifs.has_key().await, Ok(false));
    assert_eq!(gifs.search("x", 1).await, Err(GifError::NoKey));
}

#[tokio::test]
async fn a_locked_keyring_is_not_a_missing_key() {
    let mut gifs = gifs("gif-locked", "http://127.0.0.1/").await;
    gifs.key = Mutex::default();
    gifs.keyring = fake("gif-locked-ring", "echo 'the keyring is locked' >&2; exit 1");
    assert!(matches!(gifs.has_key().await, Err(GifError::Keyring(why)) if why.contains("locked")));
    assert!(matches!(gifs.save_key("abc").await, Err(GifError::Keyring(_))));
    assert_eq!(*gifs.key.lock().await, None, "a key that was not saved is not used");
}
