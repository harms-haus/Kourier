//! Files for pictures from the clipboard. A file goes away with the last one who needs it.

use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use crate::media::Cache;
use crate::picture;

/// The folder in the cache.
pub(crate) const FOLDER: &str = "pasted";
/// Most bytes in a picture, which is the limit of RCS.
pub const LIMIT: usize = 100 << 20;

const BAD: &str = "The picture is damaged, too large or too slow to open.";

/// Deletes its file when it is dropped. Hold it while the file is being sent or shown.
pub struct PastedFile(PathBuf);

impl Drop for PastedFile {
    fn drop(&mut self) {
        // It may be gone already, after a logout.
        let _ = fs::remove_file(&self.0);
    }
}

pub struct Pasted {
    cache: Cache,
    /// Those that wait to be sent
    staged: Mutex<HashMap<PathBuf, PastedFile>>,
    /// Whether the program is ending. Held during a write, so that no file comes after the last cleaning.
    closed: Mutex<bool>,
}

impl Default for Pasted {
    fn default() -> Self {
        Pasted::new(&Cache::default())
    }
}

impl Pasted {
    fn new(cache: &Cache) -> Self {
        Pasted { cache: cache.folder(FOLDER), staged: Mutex::default(), closed: Mutex::default() }
    }

    fn staged(&self) -> MutexGuard<'_, HashMap<PathBuf, PastedFile>> {
        self.staged.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Writes a picture to a private file. `name` has to be a random one. `opens` decodes the picture,
    /// which happens only when its size is fine.
    pub fn add(
        &self,
        name: &str,
        data: &[u8],
        opens: impl FnOnce(&'static str) -> bool,
    ) -> Result<PathBuf, &'static str> {
        if data.is_empty() {
            return Err("The other program did not hand over the picture.");
        }
        if data.len() > LIMIT {
            return Err("The picture is too large to send.");
        }
        let Some(extension) = picture::extension(data).filter(|e| *e != "heic") else {
            return Err(BAD);
        };
        if !opens(extension) {
            return Err(BAD);
        }
        let closed = self.closed.lock().unwrap_or_else(PoisonError::into_inner);
        if *closed {
            return Err("Kourier is closing.");
        }
        let path = self.cache.path(FOLDER, name, extension);
        let file = PastedFile(path.clone());
        self.cache.write(&path, data).map_err(|_| "The picture could not be saved.")?;
        self.staged().insert(path.clone(), file);
        Ok(path)
    }

    /// For a file that is being sent. Returns nothing for a file that was not pasted as a picture.
    pub fn take(&self, path: &Path) -> Option<Arc<PastedFile>> {
        self.staged().remove(path).map(Arc::new)
    }

    /// Deletes a file that will not be sent. Leaves every file alone that is not from here.
    pub fn discard(&self, path: &Path) {
        self.staged().remove(path);
    }

    /// Deletes all of them and takes no more.
    pub(crate) fn close(&self) {
        *self.closed.lock().unwrap_or_else(PoisonError::into_inner) = true;
        self.clear();
    }

    /// Deletes all of them, also those left by a crash.
    pub fn clear(&self) {
        self.staged().clear();
        if let Err(e) = self.cache.clear() {
            eprintln!("paste: could not clear the cache: {}", e.kind());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    fn setup(name: &str) -> (Pasted, Cache) {
        let cache = Cache::for_test(&format!("pasted-{name}")).0;
        (Pasted::new(&cache), cache)
    }

    #[test]
    fn a_file_is_private_and_lives_as_long_as_it_is_needed() {
        let (pasted, cache) = setup("life");
        let path = pasted.add("a", &picture::png(9, 9), |kind| kind == "png").unwrap();
        let mode = |p: &Path| fs::metadata(p).unwrap().permissions().mode() & 0o777;
        assert_eq!((mode(&path), mode(path.parent().unwrap())), (0o600, 0o700));

        let sending = pasted.take(&path).unwrap();
        let shown = sending.clone();
        pasted.discard(&path);
        drop(sending);
        assert!(path.exists(), "the chat still shows it");
        drop(shown);
        assert!(!path.exists());
        cache.clear().unwrap();
    }

    #[test]
    fn a_removed_one_is_deleted_and_other_files_are_not() {
        let (pasted, cache) = setup("discard");
        let path = pasted.add("a", &picture::png(9, 9), |_| true).unwrap();
        let copied = cache.path("copied", "cat", "png");
        cache.write(&copied, b"x").unwrap();
        assert!(pasted.take(&copied).is_none());
        pasted.discard(&copied);
        pasted.discard(&path);
        assert_eq!((copied.exists(), path.exists()), (true, false));
        cache.clear().unwrap();
    }

    #[test]
    fn what_a_crash_left_goes_at_the_next_start() {
        let (pasted, cache) = setup("crash");
        let path = pasted.add("a", &picture::png(9, 9), |_| true).unwrap();
        cache.clear_except(&[FOLDER]).unwrap();
        assert!(path.exists(), "clearing the cache must not break a message");
        let (next, file) = (Pasted::new(&cache), pasted.take(&path));
        next.clear();
        assert!(!path.exists());
        drop(file);
        cache.clear().unwrap();
    }

    /// A check can end after the program has stopped waiting for it.
    #[test]
    fn nothing_is_left_behind_after_closing() {
        let (pasted, cache) = setup("close");
        pasted.add("a", &picture::png(9, 9), |_| true).unwrap();
        let late = pasted.add("b", &picture::png(9, 9), |_| {
            pasted.close();
            true
        });
        assert!(late.is_err());
        assert!(!cache.folder(FOLDER).path(FOLDER, "a", "png").parent().unwrap().exists());
    }

    #[test]
    fn a_bad_picture_is_refused_before_it_is_decoded() {
        let (pasted, cache) = setup("bad");
        let never = |_: &str| panic!("decoded");
        for data in [&picture::png(60_000, 60_000)[..], b"no picture", b"", &vec![0; LIMIT + 1]] {
            assert!(pasted.add("a", data, never).is_err());
        }
        assert!(pasted.add("a", &picture::png(9, 9), |_| false).is_err());
        assert!(!cache.folder(FOLDER).path(FOLDER, "a", "png").exists());
        cache.clear().unwrap();
    }
}
