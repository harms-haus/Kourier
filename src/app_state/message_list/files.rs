use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kourier_backend::{backend, media, CancelToken, FetchError};

use super::MediaState;
use crate::app_state::utils::{file_url, local_path};
use crate::ffi;

impl ffi::MessageList {
    pub(super) fn stop_downloads(self: Pin<&mut Self>) {
        if let Some(running) = self.rust_mut().downloads.take() {
            running.cancel();
        }
    }

    /// Downloads the pictures of the open conversation, one at a time. Videos wait for a
    /// click and only show the small picture that came with them.
    pub(super) fn fetch_pictures(mut self: Pin<&mut Self>) {
        self.as_mut().stop_downloads();
        let wanted: Vec<_> = self
            .items
            .iter()
            .filter(|i| !i.message.is_local() && i.media_url.is_empty() && i.thumbnail_url.is_empty())
            .filter(|i| matches!(i.media_state, MediaState::Loading | MediaState::Offered))
            .filter_map(|i| Some((i.message.id.clone(), i.message.media.clone()?)))
            .collect();
        if wanted.is_empty() {
            return;
        }
        let cancel = CancelToken::new();
        self.as_mut().rust_mut().downloads = Some(cancel.clone());
        let ui = self.qt_thread();
        backend().spawn(async move {
            let work = async {
                for (id, file) in wanted {
                    if file.is_video() {
                        if let Some(small) = backend().preview(&file) {
                            let _ = ui.queue(move |list| {
                                list.edit(&id, |item| item.thumbnail_url = file_url(&small));
                            });
                        }
                    } else {
                        let result = backend().fetch(&file, media::AUTO_LIMIT).await;
                        let _ = ui.queue(move |list| list.fetched(&id, result));
                    }
                }
            };
            tokio::select! {
                _ = cancel.cancelled() => {}
                _ = work => {}
            }
        });
    }

    fn fetched(self: Pin<&mut Self>, id: &str, result: Result<std::path::PathBuf, FetchError>) {
        self.edit(id, |item| match result {
            Ok(path) => {
                item.media_url = file_url(&path);
                item.media_state = MediaState::Ready;
            }
            Err(FetchError::Refused) => item.media_state = MediaState::Refused,
            Err(FetchError::Failed(why)) => {
                eprintln!("media: {why}");
                item.media_state = MediaState::Failed;
            }
        });
    }

    /// Fetches a video, or a picture that failed, after a click.
    pub fn open_media(mut self: Pin<&mut Self>, id: &QString) {
        let id = id.to_string();
        let Some(row) = self.position(&id) else { return };
        let item = &self.items[row];
        let Some(file) = item.message.media.clone() else { return };
        if item.media_state == MediaState::Loading {
            return;
        }
        self.as_mut().edit(&id, |item| item.media_state = MediaState::Loading);
        let ui = self.qt_thread();
        backend().spawn(async move {
            let result = backend().fetch(&file, media::CLICK_LIMIT).await;
            let _ = ui.queue(move |mut list| {
                let done = result.as_ref().ok().map(|path| file_url(path));
                list.as_mut().fetched(&id, result);
                if let Some(url) = done.filter(|_| list.position(&id).is_some()) {
                    list.media_ready(&url, &QString::from(&file.mime));
                }
            });
        });
    }

    /// Copies a file to the Downloads folder. Returns the new path, or nothing if it failed.
    pub fn save_media(self: Pin<&mut Self>, url: &QString) -> QString {
        let copy = || -> Option<std::io::Result<String>> {
            let source = local_path(url)?;
            let folder = dirs::download_dir()?;
            let extension = source.extension()?.to_str()?;
            let time = chrono::Local::now().format("%Y%m%d_%H%M%S_%3f");
            let target = folder.join(format!("kourier_{time}.{extension}"));
            let copied = std::fs::create_dir_all(&folder).and_then(|_| std::fs::copy(&source, &target));
            Some(copied.map(|_| target.to_string_lossy().into_owned()))
        };
        match copy() {
            Some(Ok(path)) => QString::from(&path),
            Some(Err(e)) => {
                eprintln!("save media: {e}");
                QString::default()
            }
            None => QString::default(),
        }
    }
}
