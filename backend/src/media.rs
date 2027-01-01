//! Private files on disk: downloaded pictures and videos, avatars and thumbnails.

use std::fs;
use std::io::{self, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::time::{Duration, SystemTime};

use sha2::{Digest, Sha256};

use crate::picture;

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
        // A test must not touch the files of the user.
        let base = dirs::cache_dir().filter(|_| !cfg!(test)).unwrap_or_else(std::env::temp_dir);
        // Qt makes `kourier` itself, readable by others, for its own cache.
        Cache { dir: base.join("kourier/private") }
    }
}

impl Cache {
    #[cfg(test)]
    pub(crate) fn for_test(name: &str) -> (Cache, PathBuf) {
        let dir = std::env::temp_dir().join(format!("kourier-cache-{}-{name}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        (Cache { dir: dir.clone() }, dir)
    }

    #[cfg(test)]
    pub(crate) fn at(dir: &Path) -> Cache {
        Cache { dir: dir.into() }
    }

    /// The file for an id. Ids come from the network, so only their hash is in the name.
    pub fn path(&self, kind: &str, id: &str, extension: &str) -> PathBuf {
        let hash: String = Sha256::digest(format!("{kind}\0{id}"))
            .iter()
            .map(|b| format!("{b:02x}"))
            .collect();
        self.dir.join(format!("{hash}.{extension}"))
    }

    /// A folder inside this one, which can be cleared alone.
    pub(crate) fn folder(&self, name: &str) -> Cache {
        Cache { dir: self.dir.join(name) }
    }

    fn create_dir(&self) -> io::Result<()> {
        fs::DirBuilder::new().recursive(true).mode(0o700).create(&self.dir)?;
        // It may have been there before.
        fs::set_permissions(&self.dir, fs::Permissions::from_mode(0o700))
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

    /// Clears all but some folders.
    pub(crate) fn clear_except(&self, folders: &[&str]) -> io::Result<()> {
        let entries = match fs::read_dir(&self.dir) {
            Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(()),
            entries => entries?,
        };
        for entry in entries {
            let entry = entry?;
            if entry.file_type()?.is_dir() {
                if !folders.iter().any(|f| entry.file_name() == *f) {
                    fs::remove_dir_all(entry.path())?;
                }
            } else {
                fs::remove_file(entry.path())?;
            }
        }
        Ok(())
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
                let meta = e.metadata().ok().filter(|meta| meta.is_file())?;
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

    /// What to show for a file that the user is about to send: a picture itself, or a still from a video.
    /// Nothing when that fails or would take too long. The file can still be sent.
    pub async fn preview_of(&self, file: &Path) -> Option<PathBuf> {
        if mime_for(file).starts_with("video/") {
            return self.thumbnail(file).await;
        }
        let file = file.to_owned();
        let check = move || picture::opens_quickly(&file).unwrap_or(false).then_some(file);
        tokio::task::spawn_blocking(check).await.ok()?
    }

    /// A still from a video the user picked. Never call this on a received file: `ffmpeg`
    /// runs here without a sandbox.
    async fn thumbnail(&self, video: &Path) -> Option<PathBuf> {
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

    fn cache(name: &str) -> Cache {
        Cache::for_test(name).0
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
        fs::set_permissions(&c.dir, fs::Permissions::from_mode(0o755)).unwrap();
        c.write(&path, b"x").unwrap();
        assert_eq!(mode(&c.dir), 0o700, "also a folder from before");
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

}
