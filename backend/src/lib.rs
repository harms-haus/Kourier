//! Everything in Kourier that talks to Google, the keyring or the disk.
//!
//! The Qt models only see the types of [`model`]. Nothing here may print a session, a
//! cookie or message text.

mod avatars;
mod checks;
pub mod clipboard;
mod gif;
mod keyring;
mod link;
mod login;
pub mod media;
pub mod model;
mod news;
mod page;
mod pasted;
mod picture;
mod place;
pub mod status_run;
mod session;
mod signin;
mod slot;

pub use gmessages_proto::{CancelToken, Cursor};
pub use checks::{Check, Checks};
pub use clipboard::Paste;
pub use gif::{Gif, GifError, GifPage, Gifs};
pub use link::{LinkPreview, first_link};
pub use news::News;
pub use pasted::{Pasted, PastedFile};
pub use place::Place;
pub use session::{Backend, FetchError, SendError, UiEvent, backend};
pub use signin::SignInStage;

/// Keeps core dumps off the disk, because memory holds Google cookies. Child processes
/// inherit this.
pub fn disable_core_dumps() {
    let none = libc::rlimit { rlim_cur: 0, rlim_max: 0 };
    // SAFETY: setrlimit only reads the struct, which outlives the call.
    unsafe { libc::setrlimit(libc::RLIMIT_CORE, &none) };
}

/// Ends the program without the cleanup that libraries do, for when a thread still uses them.
pub fn exit_at_once() -> ! {
    // SAFETY: nothing runs after this, and no other thread does either.
    unsafe { libc::_exit(0) }
}
