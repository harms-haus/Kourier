//! Private files on disk: downloaded pictures and videos, avatars and thumbnails.

use std::fs;
use std::io::{self, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::time::{Duration, SystemTime};

use sha2::{Digest, Sha256};

/// Most to fetch without being asked.
pub const AUTO_LIMIT: usize = 20 << 20;
/// Most to fetch after a click.
pub const CLICK_LIMIT: usize = 200 << 20;
const CACHE_LIMIT: u64 = 500 << 20;
const MAX_AGE: Duration = Duration::from_secs(7 * 24 * 3600);

pub struct Cache {
    dir: PathBuf,
}

impl Default for Cache {
    fn default() -> Self {
        let base = dirs::cache_dir().unwrap_or_else(std::env::temp_dir);
        // Qt makes `kourier` itself, readable by others, for its own cache.
        Cache { dir: base.join("kourier/private") }
    }
}

impl Cache {
    /// The file for an id. Ids come from the network, so only their hash is in the name.
    pub fn path(&self, kind: &str, id: &str, extension: &str) -> PathBuf {
        let hash: String = Sha256::digest(format!("{kind}\0{id}"))
            .iter()
            .map(|b| format!("{b:02x}"))
            .collect();
        self.dir.join(format!("{hash}.{extension}"))
    }

    fn create_dir(&self) -> io::Result<()> {
        fs::DirBuilder::new().recursive(true).mode(0o700).create(&self.dir)
    }

    /// Writes a file that appears only once complete.
    pub fn write(&self, path: &Path, data: &[u8]) -> io::Result<()> {
        self.create_dir()?;
        let part = path.with_extension("part");
        fs::OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(true)
            .mode(0o600)
            .open(&part)?
            .write_all(data)?;
        fs::rename(part, path)
    }

    pub fn clear(&self) -> io::Result<()> {
        match fs::remove_dir_all(&self.dir) {
            Err(e) if e.kind() != io::ErrorKind::NotFound => Err(e),
            _ => Ok(()),
        }
    }

    /// Removes old files, then the oldest ones until the rest fits.
    pub fn trim(&self) {
        self.trim_to(CACHE_LIMIT, SystemTime::now() - MAX_AGE);
    }

    fn trim_to(&self, limit: u64, oldest: SystemTime) {
        let Ok(entries) = fs::read_dir(&self.dir) else { return };
        let mut files: Vec<_> = entries
            .filter_map(|e| {
                let e = e.ok()?;
                let meta = e.metadata().ok()?;
                Some((meta.modified().ok()?, meta.len(), e.path()))
            })
            .collect();
        files.sort_by_key(|f| std::cmp::Reverse(f.0));
        let mut total = 0;
        for (modified, size, path) in files {
            total += size;
            if (modified < oldest || total > limit)
                && let Err(e) = fs::remove_file(&path)
            {
                eprintln!("cache: could not remove a file: {e}");
            }
        }
    }

    /// A still from a video the user picked. Never call this on a received file: `ffmpeg`
    /// runs here without a sandbox.
    pub async fn thumbnail(&self, video: &Path) -> Option<PathBuf> {
        let video = video.canonicalize().ok()?;
        let still = self.path("still", video.to_str()?, "jpg");
        if still.exists() {
            return Some(still);
        }
        self.create_dir().ok()?;
        let mut child = tokio::process::Command::new("ffmpeg")
            .args(["-nostdin", "-y", "-protocol_whitelist", "file", "-i"])
            .arg(&video)
            .args(["-frames:v", "1", "-q:v", "2"])
            .arg(&still)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .kill_on_drop(true)
            .spawn()
            .ok()?;
        let status = tokio::time::timeout(Duration::from_secs(10), child.wait()).await;
        (status.is_ok_and(|s| s.is_ok_and(|s| s.success())) && still.exists()).then_some(still)
    }
}

/// The extension for a picture Qt can show, judged by content and not by the sender's word.
pub fn picture_extension(data: &[u8]) -> Option<&'static str> {
    let brand = data.get(4..12).unwrap_or_default();
    match data {
        [0x89, b'P', b'N', b'G', ..] => Some("png"),
        [0xff, 0xd8, 0xff, ..] => Some("jpg"),
        [b'G', b'I', b'F', b'8', ..] => Some("gif"),
        [b'R', b'I', b'F', b'F', _, _, _, _, b'W', b'E', b'B', b'P', ..] => Some("webp"),
        _ if [b"ftypheic", b"ftypheix", b"ftypmif1"].iter().any(|b| *b == brand) => Some("heic"),
        _ if brand == b"ftypavif" => Some("avif"),
        _ => None,
    }
}

pub fn video_extension(mime: &str) -> &'static str {
    match mime {
        "video/webm" => "webm",
        "video/3gpp" => "3gp",
        "video/3gpp2" => "3g2",
        _ => "mp4",
    }
}

/// The MIME type for a file the user picked.
pub fn mime_for(path: &Path) -> &'static str {
    let extension = path.extension().and_then(|e| e.to_str()).unwrap_or_default();
    match extension.to_ascii_lowercase().as_str() {
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "webp" => "image/webp",
        "mp4" => "video/mp4",
        "webm" => "video/webm",
        "3gp" => "video/3gpp",
        "3g2" => "video/3gpp2",
        _ => "application/octet-stream",
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    fn cache(name: &str) -> Cache {
        let dir = std::env::temp_dir().join(format!("kourier-cache-{}-{name}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        Cache { dir }
    }

    #[test]
    fn ids_cannot_leave_the_cache() {
        let c = cache("ids");
        let path = c.path("media", "../../.bashrc", "png");
        assert_eq!(path.parent(), Some(c.dir.as_path()));
        assert_ne!(path, c.path("avatar", "../../.bashrc", "png"));
    }

    #[test]
    fn files_are_private() {
        let c = cache("mode");
        let path = c.path("media", "1", "png");
        c.write(&path, b"x").unwrap();
        let mode = |p: &Path| fs::metadata(p).unwrap().permissions().mode() & 0o777;
        assert_eq!((mode(&c.dir), mode(&path)), (0o700, 0o600));
        c.clear().unwrap();
        c.clear().unwrap();
        assert!(!path.exists());
    }

    #[test]
    fn trims_the_oldest_files_first() {
        let c = cache("trim");
        let now = SystemTime::now();
        for (id, age) in [("new", 1), ("older", 2), ("oldest", 3)] {
            let path = c.path("media", id, "png");
            c.write(&path, &[0; 10]).unwrap();
            let file = fs::File::options().write(true).open(path).unwrap();
            file.set_modified(now - Duration::from_secs(age)).unwrap();
        }
        let left = || ["new", "older", "oldest"].map(|id| c.path("media", id, "png").exists());
        c.trim_to(20, SystemTime::UNIX_EPOCH);
        assert_eq!(left(), [true, true, false]);
        c.trim_to(20, now - Duration::from_millis(1500));
        assert_eq!(left(), [true, false, false]);
        c.clear().unwrap();
    }

    #[test]
    fn pictures_are_judged_by_content() {
        assert_eq!(picture_extension(b"\x89PNG\r\n\x1a\n"), Some("png"));
        assert_eq!(picture_extension(b"\0\0\0\x18ftypheic"), Some("heic"));
        assert_eq!(picture_extension(b"<svg xmlns='http://www.w3.org/2000/svg'>"), None);
        assert_eq!(picture_extension(b""), None);
    }
}
