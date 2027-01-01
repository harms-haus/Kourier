//! For `tests/desktop/paste.sh`: pastes once with the real clipboard, and prints what came of it.
//! Starts no connection and asks for no login.

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QUrl};

fn main() {
    kourier_backend::disable_core_dumps();
    kourier::hide_file_names_in_log();
    cxx_qt::init_crate!(kourier);
    cxx_qt::init_qml_module!("org.kourier");
    let mut app = QGuiApplication::new();
    let mut engine = QQmlApplicationEngine::new();
    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from("file:tests/desktop/paste.qml"));
    }
    if let Some(app) = app.as_mut() {
        app.exec();
    }
    kourier::quit(engine);
}
