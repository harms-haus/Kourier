use std::path::{Path, PathBuf};
use std::process::Command;

use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    println!("cargo:rerun-if-changed=src");
    println!("cargo:rerun-if-changed=build.rs");
    let protocols = idle_protocol();
    CxxQtBuilder::new_qml_module(QmlModule::new("org.kourier").qml_files([
        "src/qml/Main.qml",
        "src/qml/AttachmentDialog.qml",
        "src/qml/Badge.qml",
        "src/qml/Composer.qml",
        "src/qml/ComposerButton.qml",
        "src/qml/ComposerDrawer.qml",
        "src/qml/ConversationItem.qml",
        "src/qml/EmojiBarEditor.qml",
        "src/qml/EmojiCell.qml",
        "src/qml/EmojiGrid.qml",
        "src/qml/EmojiPicker.qml",
        "src/qml/EmojiPopup.qml",
        "src/qml/EmojiStore.qml",
        "src/qml/GifKeyForm.qml",
        "src/qml/GifView.qml",
        "src/qml/LinkCard.qml",
        "src/qml/MessageDelegate.qml",
        "src/qml/QuoteBlock.qml",
        "src/qml/ReactionPicker.qml",
        "src/qml/ReactionRow.qml",
        "src/qml/SafeImage.qml",
        "src/qml/SteadyPopup.qml",
        "src/qml/MediaViewerDialog.qml",
        "src/qml/LoginDialog.qml",
        "src/qml/TrayIcon.qml",
        "src/qml/emoji.js",
        "src/qml/emoji-data.js",
        "src/qml/text.js",
    ]))
    .files(["src/lib.rs"])
    .cpp_file("src/user_activity.h")
    .cpp_file("src/user_activity.cpp")
    .include_dir("src")
    .include_dir(protocols)
    .qt_module("WaylandClient")
    .qrc("src/qml/resources.qrc")
    .build();
    println!("cargo:rustc-link-lib=wayland-client");
}

/// Generates the C code for the Wayland protocol that reports idle users.
fn idle_protocol() -> PathBuf {
    let xml = Path::new("vendor/ext-idle-notify-v1.xml");
    println!("cargo:rerun-if-changed={}", xml.display());
    let dir = PathBuf::from(std::env::var_os("OUT_DIR").unwrap()).join("wayland");
    std::fs::create_dir_all(&dir).unwrap();
    for (kind, file) in [("client-header", "ext-idle-notify-v1.h"), ("private-code", "ext-idle-notify-v1-code.h")] {
        let status = Command::new("wayland-scanner").arg(kind).arg(xml).arg(dir.join(file)).status();
        assert!(status.expect("wayland-scanner is missing").success());
    }
    dir
}
