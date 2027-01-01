use std::path::{Path, PathBuf};
use std::process::Command;

use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    println!("cargo:rerun-if-changed=src");
    println!("cargo:rerun-if-changed=build.rs");
    let protocols = idle_protocol();
    CxxQtBuilder::new_qml_module(QmlModule::new("org.kourier").qml_files([
        "src/qml/Main.qml",
        "src/qml/AlertMark.qml",
        "src/qml/AppDrawer.qml",
        "src/qml/AttachmentDialog.qml",
        "src/qml/Badge.qml",
        "src/qml/BubbleMedia.qml",
        "src/qml/ColumnResizer.qml",
        "src/qml/Composer.qml",
        "src/qml/ComposerDrawer.qml",
        "src/qml/ConversationItem.qml",
        "src/qml/ConversationListPage.qml",
        "src/qml/ConversationListView.qml",
        "src/qml/ConversationPage.qml",
        "src/qml/EmojiBarEditor.qml",
        "src/qml/EmojiCell.qml",
        "src/qml/EmojiGrid.qml",
        "src/qml/EmojiPicker.qml",
        "src/qml/EmojiPopup.qml",
        "src/qml/EmojiStore.qml",
        "src/qml/EmptyNote.qml",
        "src/qml/FailedNote.qml",
        "src/qml/FieldMenu.qml",
        "src/qml/GifKeyForm.qml",
        "src/qml/GifView.qml",
        "src/qml/GoogleScheme.qml",
        "src/qml/HoverActions.qml",
        "src/qml/InputField.qml",
        "src/qml/LinkCard.qml",
        "src/qml/LoginDialog.qml",
        "src/qml/MediaViewer.qml",
        "src/qml/MenuEntry.qml",
        "src/qml/MenuLine.qml",
        "src/qml/MenuPanel.qml",
        "src/qml/MessageDelegate.qml",
        "src/qml/MessageField.qml",
        "src/qml/MessageListView.qml",
        "src/qml/MessageMenu.qml",
        "src/qml/MutedMark.qml",
        "src/qml/Notices.qml",
        "src/qml/PanelHeader.qml",
        "src/qml/PillButton.qml",
        "src/qml/QuoteBlock.qml",
        "src/qml/ReactionPicker.qml",
        "src/qml/ReactionRow.qml",
        "src/qml/RemoveButton.qml",
        "src/qml/SafeImage.qml",
        "src/qml/Scheme.qml",
        "src/qml/SearchPill.qml",
        "src/qml/SeekBar.qml",
        "src/qml/SpellChecker.qml",
        "src/qml/SpellSwitch.qml",
        "src/qml/Spinner.qml",
        "src/qml/StagedFile.qml",
        "src/qml/StatusMark.qml",
        "src/qml/SteadyPopup.qml",
        "src/qml/SystemScheme.qml",
        "src/qml/TextMenu.qml",
        "src/qml/Theme.qml",
        "src/qml/ThinScrollBar.qml",
        "src/qml/TickBox.qml",
        "src/qml/Tip.qml",
        "src/qml/TrayIcon.qml",
        "src/qml/VideoPlayer.qml",
        "src/qml/WarningNote.qml",
        "src/qml/WelcomePage.qml",
        "src/qml/colors.js",
        "src/qml/emoji.js",
        "src/qml/emoji-data.js",
        "src/qml/text.js",
    ]))
    .files(["src/lib.rs"])
    .cpp_file("src/clipboard.cpp")
    .cpp_file("src/log_filter.cpp")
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
