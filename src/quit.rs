//! The end of the program.

use cxx::UniquePtr;
use cxx_qt_lib::QQmlApplicationEngine;

/// Finishes the work of the backend and removes the window. Call it after the event loop.
///
/// At the end of `main`, Qt removes what its picture decoders need. One that still runs then would crash.
/// So if one does not stop in time, this ends the program here and skips that part. By then the login is
/// saved, the pasted files are deleted, and the window is gone with its settings written.
pub fn quit(engine: UniquePtr<QQmlApplicationEngine>) {
    let all_ended = kourier_backend::backend().shutdown();
    drop(engine);
    if !all_ended {
        eprintln!("quit: a picture was still being checked");
        kourier_backend::exit_at_once();
    }
}
