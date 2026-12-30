use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    println!("cargo:rerun-if-changed=src");
    println!("cargo:rerun-if-changed=build.rs");
    CxxQtBuilder::new_qml_module(QmlModule::new("org.kourier").qml_files([
        "src/qml/Main.qml",
        "src/qml/Badge.qml",
        "src/qml/Composer.qml",
        "src/qml/ConversationItem.qml",
        "src/qml/LinkCard.qml",
        "src/qml/MessageDelegate.qml",
        "src/qml/QuoteBlock.qml",
        "src/qml/ReactionPicker.qml",
        "src/qml/ReactionRow.qml",
        "src/qml/SafeImage.qml",
        "src/qml/MediaViewerDialog.qml",
        "src/qml/LoginDialog.qml",
        "src/qml/text.js",
    ]))
    .files(["src/lib.rs"])
    .qrc("src/qml/resources.qrc")
    .build();
}
