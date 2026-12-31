mod app_state;

use cxx_qt_lib_extras as _;

pub use app_state::AppStateRust;
pub use app_state::ConversationListRust;
pub use app_state::GifSearchRust;
pub use app_state::MessageListRust;

#[cxx_qt::bridge]
mod ffi {
    unsafe extern "C++" {
        include!(< QtCore/QAbstractListModel >);
        type QAbstractListModel;

        include!("cxx-qt-lib/qmodelindex.h");
        type QModelIndex = cxx_qt_lib::QModelIndex;

        include!("cxx-qt-lib/qvariant.h");
        type QVariant = cxx_qt_lib::QVariant;

        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;

        include!("cxx-qt-lib/qhash.h");
        type QHash_i32_QByteArray = cxx_qt_lib::QHash<cxx_qt_lib::QHashPair_i32_QByteArray>;
    }

    // ── AppState ─────────────────────────────────────────────────

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(bool, logged_in)]
        #[qproperty(bool, login_in_progress)]
        #[qproperty(QString, pairing_emoji)]
        #[qproperty(QString, status_message)]
        #[qproperty(QString, connection_status)]
        type AppState = super::AppStateRust;

        #[qinvokable]
        fn initialize(self: Pin<&mut AppState>);

        #[qsignal]
        fn initialized(self: Pin<&mut AppState>, logged_in: bool);

        #[qsignal]
        fn notice(self: Pin<&mut AppState>, text: &QString);

        #[qinvokable]
        fn start_login(self: Pin<&mut AppState>, remember: bool);

        #[qinvokable]
        fn cancel_login(self: Pin<&mut AppState>);

        #[qinvokable]
        fn logout(self: Pin<&mut AppState>);

        #[qinvokable]
        fn activate(self: Pin<&mut AppState>);

        #[qinvokable]
        fn clear_cache(self: Pin<&mut AppState>);
    }

    impl cxx_qt::Threading for AppState {}
    impl cxx_qt::Threading for ConversationList {}

    // ── GifSearch ────────────────────────────────────────────────

    extern "RustQt" {
        /// `key_state` is empty until `open` has looked, then "saved", "missing" or, when the
        /// keyring does not answer, "unknown". `problem` is plain text for the user.
        #[qobject]
        #[qml_element]
        #[qproperty(QString, key_state)]
        #[qproperty(bool, busy)]
        #[qproperty(bool, has_more)]
        #[qproperty(QString, problem)]
        type GifSearch = super::GifSearchRust;

        #[qinvokable]
        fn open(self: Pin<&mut GifSearch>);

        #[qinvokable]
        fn close(self: Pin<&mut GifSearch>);

        #[qinvokable]
        fn save_key(self: Pin<&mut GifSearch>, key: &QString);

        #[qinvokable]
        fn remove_key(self: Pin<&mut GifSearch>);

        #[qsignal]
        fn key_changed(self: Pin<&mut GifSearch>);

        #[qinvokable]
        fn search(self: Pin<&mut GifSearch>, text: &QString);

        #[qinvokable]
        fn stop(self: Pin<&mut GifSearch>);

        #[qinvokable]
        fn load_more(self: Pin<&mut GifSearch>);

        #[qinvokable]
        fn choose(self: Pin<&mut GifSearch>, row: i32);

        /// More results, as a JSON list of titles. The first one ever has row 0.
        #[qsignal]
        fn found(self: Pin<&mut GifSearch>, titles: &QString);

        /// The animation for a row. Empty when it could not be fetched.
        #[qsignal]
        fn preview_ready(self: Pin<&mut GifSearch>, row: i32, url: &QString);

        #[qsignal]
        fn chosen(self: Pin<&mut GifSearch>, url: &QString);
    }

    impl cxx_qt::Threading for GifSearch {}

    // ── ConversationList ─────────────────────────────────────────

    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[base = QAbstractListModel]
        #[qproperty(bool, loading)]
        type ConversationList = super::ConversationListRust;

        #[cxx_override]
        #[rust_name = "row_count"]
        fn rowCount(&self, parent: &QModelIndex) -> i32;

        #[cxx_override]
        fn data(&self, index: &QModelIndex, role: i32) -> QVariant;

        #[cxx_override]
        #[rust_name = "role_names"]
        fn roleNames(&self) -> QHash_i32_QByteArray;

        #[qinvokable]
        fn load_more(self: Pin<&mut ConversationList>);

        #[qinvokable]
        fn row_of(self: &ConversationList, conversation_id: &QString) -> i32;

        #[qinvokable]
        fn picture_of(self: &ConversationList, conversation_id: &QString) -> QString;

        #[qinvokable]
        fn apply_filter(self: Pin<&mut ConversationList>, filter: &QString);

        #[qinvokable]
        fn watch(self: Pin<&mut ConversationList>);

        #[qinvokable]
        fn clear(self: Pin<&mut ConversationList>);

        #[qinvokable]
        fn mark_conversation_read(self: Pin<&mut ConversationList>, conversation_id: &QString);

        #[qinvokable]
        fn update_preview(
            self: Pin<&mut ConversationList>,
            conversation_id: &QString,
            preview: &QString,
        );

        /// Someone sent a text that Kourier has not announced yet.
        #[qsignal]
        fn new_text(
            self: Pin<&mut ConversationList>,
            conversation_id: &QString,
            name: &QString,
            preview: &QString,
        );

        #[qsignal]
        fn failed(self: Pin<&mut ConversationList>, text: &QString);

        #[inherit]
        #[rust_name = "begin_reset_model"]
        fn beginResetModel(self: Pin<&mut Self>);

        #[inherit]
        #[rust_name = "end_reset_model"]
        fn endResetModel(self: Pin<&mut Self>);

        #[inherit]
        #[rust_name = "begin_insert_rows"]
        fn beginInsertRows(self: Pin<&mut Self>, parent: &QModelIndex, first: i32, last: i32);

        #[inherit]
        #[rust_name = "end_insert_rows"]
        fn endInsertRows(self: Pin<&mut Self>);

        #[inherit]
        #[rust_name = "data_changed"]
        fn dataChanged(self: Pin<&mut Self>, top_left: &QModelIndex, bottom_right: &QModelIndex);

        #[inherit]
        fn index(self: &Self, row: i32, column: i32, parent: &QModelIndex) -> QModelIndex;
    }

    // ── MessageList ──────────────────────────────────────────────

    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[base = QAbstractListModel]
        #[qproperty(bool, loading)]
        #[qproperty(bool, loading_more)]
        #[qproperty(bool, link_previews)]
        type MessageList = super::MessageListRust;

        #[cxx_override]
        #[rust_name = "row_count"]
        fn rowCount(&self, parent: &QModelIndex) -> i32;

        #[cxx_override]
        fn data(&self, index: &QModelIndex, role: i32) -> QVariant;

        #[cxx_override]
        #[rust_name = "role_names"]
        fn roleNames(&self) -> QHash_i32_QByteArray;

        #[qinvokable]
        fn watch(self: Pin<&mut MessageList>);

        #[qinvokable]
        fn clear(self: Pin<&mut MessageList>);

        #[qinvokable]
        fn load(self: Pin<&mut MessageList>, conversation_id: &QString);

        #[qinvokable]
        fn load_more(self: Pin<&mut MessageList>);

        #[qinvokable]
        fn mark_latest_as_read(self: Pin<&mut MessageList>);

        #[qinvokable]
        fn cancel_marking_read(self: Pin<&mut MessageList>);

        #[qinvokable]
        fn send_message(self: Pin<&mut MessageList>, text: &QString, reply_to: &QString);

        #[qinvokable]
        fn react(self: Pin<&mut MessageList>, message_id: &QString, emoji: &QString) -> bool;

        #[qinvokable]
        fn request_link_preview(self: Pin<&mut MessageList>, message_id: &QString);

        #[qinvokable]
        fn stop_link_previews(self: Pin<&mut MessageList>);

        #[qinvokable]
        fn row_of(self: &MessageList, message_id: &QString) -> i32;

        #[qinvokable]
        fn send_media(
            self: Pin<&mut MessageList>,
            file_url: &QString,
            text: &QString,
            reply_to: &QString,
        ) -> bool;

        #[qinvokable]
        fn send_typing(self: Pin<&mut MessageList>);

        #[qinvokable]
        fn delete_message(self: Pin<&mut MessageList>, message_id: &QString);

        #[qinvokable]
        fn get_file_size(self: &MessageList, file_url: &QString) -> i64;

        #[qinvokable]
        fn request_thumbnail(self: Pin<&mut MessageList>, file_url: &QString);

        #[qinvokable]
        fn open_media(self: Pin<&mut MessageList>, message_id: &QString);

        #[qinvokable]
        fn save_media(self: Pin<&mut MessageList>, source_url: &QString) -> QString;

        #[qsignal]
        fn thumbnail_ready(
            self: Pin<&mut MessageList>,
            file_url: &QString,
            thumbnail_url: &QString,
        );

        #[qsignal]
        fn media_ready(self: Pin<&mut MessageList>, url: &QString, mime_type: &QString);

        /// The open conversation may have something new to mark as read.
        #[qsignal]
        fn message_arrived(self: Pin<&mut MessageList>);

        #[qsignal]
        fn failed(self: Pin<&mut MessageList>, text: &QString);

        #[inherit]
        #[rust_name = "begin_reset_model"]
        fn beginResetModel(self: Pin<&mut Self>);

        #[inherit]
        #[rust_name = "end_reset_model"]
        fn endResetModel(self: Pin<&mut Self>);

        #[inherit]
        #[rust_name = "begin_insert_rows"]
        fn beginInsertRows(self: Pin<&mut Self>, parent: &QModelIndex, first: i32, last: i32);

        #[inherit]
        #[rust_name = "end_insert_rows"]
        fn endInsertRows(self: Pin<&mut Self>);

        #[inherit]
        #[rust_name = "begin_remove_rows"]
        fn beginRemoveRows(self: Pin<&mut Self>, parent: &QModelIndex, first: i32, last: i32);

        #[inherit]
        #[rust_name = "end_remove_rows"]
        fn endRemoveRows(self: Pin<&mut Self>);

        #[inherit]
        #[rust_name = "data_changed"]
        fn dataChanged(self: Pin<&mut Self>, top_left: &QModelIndex, bottom_right: &QModelIndex);

        #[inherit]
        fn index(self: &Self, row: i32, column: i32, parent: &QModelIndex) -> QModelIndex;
    }

    impl cxx_qt::Threading for MessageList {}
}
