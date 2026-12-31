use core::pin::Pin;
use std::future::Future;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kourier_backend::{backend, CancelToken, Gif, GifError, GifPage};
use serde_json::json;

use crate::app_state::utils::file_url;
use crate::ffi;

/// The GIF view: the user's key, one search and its results.
#[derive(Default)]
pub struct GifSearchRust {
    pub key_state: QString,
    pub busy: bool,
    pub has_more: bool,
    pub problem: QString,
    text: String,
    page: u32,
    /// Their row is their id in the QML.
    results: Vec<Gif>,
    /// Ends all work for the current search.
    cancel: CancelToken,
}

impl ffi::GifSearch {
    /// Runs `work`, then `done` on this object, unless the search is over by then.
    fn start<T: Send + 'static>(
        self: Pin<&mut Self>,
        work: impl Future<Output = T> + Send + 'static,
        done: impl FnOnce(Pin<&mut Self>, T) + Send + 'static,
    ) {
        let (ui, cancel) = (self.qt_thread(), self.cancel.clone());
        backend().spawn(async move {
            let result = tokio::select! {
                biased;
                _ = cancel.cancelled() => return,
                result = work => result,
            };
            let _ = ui.queue(move |gifs| {
                if !cancel.is_cancelled() {
                    done(gifs, result);
                }
            });
        });
    }

    /// Ends the current search and forgets its results.
    pub fn stop(mut self: Pin<&mut Self>) {
        self.cancel.cancel();
        let mut inner = self.as_mut().rust_mut();
        inner.cancel = CancelToken::new();
        inner.results.clear();
        self.as_mut().set_busy(false);
        self.as_mut().set_has_more(false);
        self.set_problem(QString::default());
    }

    pub fn close(self: Pin<&mut Self>) {
        self.stop();
        backend().gifs().forget_previews();
    }

    /// Looks for the key. Contacts nobody.
    pub fn open(mut self: Pin<&mut Self>) {
        self.as_mut().stop();
        self.start(backend().gifs().has_key(), |mut gifs, found| match found {
            Ok(found) => gifs.set_key_state(QString::from(if found { "saved" } else { "missing" })),
            Err(e) => {
                gifs.as_mut().set_key_state(QString::from("unknown"));
                gifs.show(&e);
            }
        });
    }

    fn show(self: Pin<&mut Self>, problem: &GifError) {
        self.set_problem(QString::from(&problem.to_string()));
    }

    pub fn save_key(self: Pin<&mut Self>, key: &QString) {
        let key = key.to_string();
        self.change_key(async move { backend().gifs().save_key(&key).await }, "saved");
    }

    pub fn remove_key(self: Pin<&mut Self>) {
        self.change_key(backend().gifs().remove_key(), "missing");
    }

    /// Runs to its end even when the view closes.
    fn change_key(
        mut self: Pin<&mut Self>,
        work: impl Future<Output = Result<(), GifError>> + Send + 'static,
        state: &'static str,
    ) {
        self.as_mut().stop();
        self.as_mut().set_busy(true);
        let ui = self.qt_thread();
        backend().spawn(async move {
            let result = work.await;
            let _ = ui.queue(move |mut gifs| {
                gifs.as_mut().stop();
                match result {
                    Ok(()) => {
                        gifs.as_mut().set_key_state(QString::from(state));
                        gifs.key_changed();
                    }
                    Err(e) => gifs.show(&e),
                }
            });
        });
    }

    pub fn search(mut self: Pin<&mut Self>, text: &QString) {
        self.as_mut().stop();
        backend().gifs().forget_previews();
        let mut inner = self.as_mut().rust_mut();
        inner.text = text.to_string();
        inner.page = 0;
        self.next_page();
    }

    pub fn load_more(self: Pin<&mut Self>) {
        if *self.has_more() && !*self.busy() {
            self.next_page();
        }
    }

    fn next_page(mut self: Pin<&mut Self>) {
        self.as_mut().set_busy(true);
        self.as_mut().set_problem(QString::default());
        let (text, page) = (self.text.clone(), self.page + 1);
        let work = async move { backend().gifs().search(&text, page).await };
        self.start(work, move |mut gifs, result| {
            gifs.as_mut().set_busy(false);
            match result {
                Ok(found) => {
                    gifs.as_mut().rust_mut().page = page;
                    gifs.add(found);
                }
                Err(e) => {
                    gifs.as_mut().set_has_more(false);
                    gifs.show(&e);
                }
            }
        });
    }

    fn add(mut self: Pin<&mut Self>, found: GifPage) {
        let first = self.results.len();
        let titles: Vec<_> = found.gifs.iter().map(|gif| json!(gif.title)).collect();
        self.as_mut().rust_mut().results.extend(found.gifs.iter().cloned());
        self.as_mut().set_has_more(found.more);
        self.as_mut().found(&QString::from(&json!(titles).to_string()));
        for (row, gif) in (first..).zip(found.gifs) {
            let work = async move { backend().gifs().preview(&gif).await };
            self.as_mut().start(work, move |gifs, file| {
                let url = file.map(|path| file_url(&path)).unwrap_or_default();
                gifs.preview_ready(row as i32, &url);
            });
        }
    }

    /// Fetches a result to send.
    pub fn choose(mut self: Pin<&mut Self>, row: i32) {
        let gif = usize::try_from(row).ok().and_then(|row| self.results.get(row)).cloned();
        let Some(gif) = gif.filter(|_| !*self.busy()) else { return };
        self.as_mut().set_busy(true);
        self.start(async move { backend().gifs().file(&gif).await }, |mut gifs, file| {
            gifs.as_mut().set_busy(false);
            match file {
                Ok(path) => gifs.chosen(&file_url(&path)),
                Err(e) => gifs.show(&e),
            }
        });
    }
}
