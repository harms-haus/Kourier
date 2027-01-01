Kourier

This is a Rust/CXX/Qt project using QML for the UI. It is a native KDE desktop client for Google Messages (the web UI for the Android app with SMS and RCS). The old name was gmessages-qt.

As this tech stack is rather obscure, there are various references for you to learn from here. 
In /references/kirigami-gallery, the various QML widgets which Kirigami are showcased. Use Kirigami for pages, units, icons and wheel scrolling. For controls, see "Look" below.

In /references/cxx-qt/examples, the cxx-qt examples live. Inspect them for details on how to interface qt and rust.

You can also retrieve the cxx-qt book. Particularly useful chapters might be https://kdab.github.io/cxx-qt/book/concepts/generated_qobject.html and https://kdab.github.io/cxx-qt/book/concepts/types.html

Layout
- `vendor/gmessages-proto`: the protocol library, a patched copy. See `vendor/README.md`.
- `backend`: login, keyring, connection, downloads. No Qt, so its tests run with plain `cargo test -p kourier-backend`.
- `signin`: the Google sign-in window. It is a separate process because it uses GTK and WebKit.
- `src/app_state`: thin Qt models on top of `backend`. `src/qml`: the interface.
- `src/user_activity`: C++ type that tells when nobody has used the computer for a while. Nothing may be marked as read then.
- QML tests: `XDG_CONFIG_HOME=$(mktemp -d) /usr/lib/qt6/bin/qmltestrunner -platform offscreen -import tests/qml/stubs -input tests/qml`. `/usr/bin/qmltestrunner` is Qt 5 on Arch. Without the folder, the tests use your real `~/.config/kourierrc`.
- `tests/desktop/run.sh "1.25" command...` runs a command on a hidden KWin with real OpenGL at that scale. Use it for everything the offscreen tests cannot see, and for speed. Its session bus starts no services. A bus that does lets `xdg-desktop-portal-kde` and `ksecretd` crash there, and the user gets a crash notice for each.
- `tests/desktop/paste.sh` pastes with the real Wayland clipboard there, through `examples/pasteboard.rs`. Run it after a change to `src/clipboard.cpp`, `pasteboard.rs`, `backend/src/clipboard.rs` or `backend/src/pasted.rs`.
- `tests/desktop/quit.sh` quits many times while a pasted picture is being checked. Run it after a change to `src/quit.rs`, `backend/src/checks.rs` or `shutdown`. Work on other threads that uses Qt must hold a `Check`, or it can crash at exit.
- `tests/desktop/check-scale.sh` checks pictures with round corners at scales from 1 to 2 and on a window that changes screens. Run it after a change to `SafeImage.qml` and after a new Qt version.

Look
- `src/qml/Theme.qml` holds the shared corners, gaps and fonts. `Scheme.qml` names every color. `GoogleScheme.qml` ("Google dark") and `SystemScheme.qml` ("System colors", made from the KDE scheme) fill the names in.
- No other file sets a color. A new component takes `required property Theme theme` and uses `theme.colors.*`. For a new kind of surface, add a name to `Scheme.qml`, fill it in for both, and add its text to the pairs in `tests/qml/tst_theme.qml`: 4.5 for text, 3 for icons and focus marks.
- Do not use controls from `QtQuick.Controls`. They bring the colors of the desktop, which are wrong under "Google dark". Take ours, or build on `QtQuick.Templates`: `PillButton`, `InputField`, `SearchPill`, `MessageField`, `MenuPanel` with `MenuEntry` and `MenuLine`, `TickBox`, `SeekBar`, `ThinScrollBar`, `Spinner`, `EmptyNote`, `WarningNote`, `SteadyPopup`.
- Tooltips: only `Tip`, or `toolTip` of `PillButton`. Notices: only `notify()` of the main window.
- A message or a conversation row is made many times. Put what few of them show in a `Loader`, and use no layers, blur or shadows there. All messages share one menu, `MessageMenu.qml`.
- A window can be 360 pixels wide. Check new parts at that width, on a light and on a dark desktop.
- On Wayland, `Screen.devicePixelRatio` is the next whole number. The real scale is `Window.window.devicePixelRatio`.
- A pointer handler on a text item makes the text take every mouse button. For only a pointer shape there, use a `MouseArea` with `Qt.NoButton`.
- A `ListView` gives the focus to its current row, and has `activeFocus` also when something inside a row has the focus.
- The ring on a message (`ring` in `MessageListView.qml`) comes only from the keyboard. Enter needs it. While a menu closes, the root item of the window has the focus for a moment, so do not take that for a move of the user.
- In an inline `sourceComponent`, `name: name` finds the property of the new object and not the id outside. Give the id another name.

Security rules
- A session holds Google cookies, which open the whole Google account. Never print one or write it outside the keyring. Never print message text.
- Text from messages, names and servers is untrusted. Show it with `Text.PlainText`, or through `linkify` in `text.js`.
- `backend/src/link.rs` is the only code that may fetch an address from a message. It blocks private addresses, other ports, cookies and large pages, and checks every redirect. Keep it that way, and show the host of the link itself, not one the page claims.
- `backend/src/gif.rs` is the only code that talks to KLIPY. The user's key is part of the request address, so never print an address or an error of the HTTP client there. Search only after the user types.
- Animated pictures need `AnimatedImage`, which has no `sourceSize`. Use it only for files from `gif.rs`, which checks their size.
- A small GIF can unpack to billions of pixels, and Qt reads them all. `backend/src/picture/gif.rs` refuses such files. It follows Qt's reader, so check it again when that changes.
- A small JPEG can have thousands of scans, and the decoder goes over the whole picture for each. `backend/src/picture/jpeg.rs` counts them as libjpeg does. The user's own files go through `preview_of` in `media.rs` before they are shown.
- A HEIC file is a container for pictures of many types. `backend/src/picture/heif.rs` lists the few that photos hold and refuses the rest, such as JPEG and AV1, whose decoders set no limit there. Add a type only after timing a hostile file with it.
- Show pictures from others only with `SafeImage.qml`. `Image` with a `sourceSize` can scale a tiny file up to gigabytes, and so does `Avatar` from Kirigami Addons.
- Never run `ffmpeg` on a received file.
- Names of files are private. Qt prints them in its warnings, so `src/log_filter.cpp` takes them out. It knows `file:` addresses and paths in the home folder. Code that goes past the log of Qt, as FFmpeg does, needs its own fix there.
- Read the contents of the clipboard only when the user pastes, and never print them or the name of a copied file. Only `backend/src/pasted.rs` deletes files of pasted pictures, and it knows only those it made.

Standards
- Maintainable, readable, well-structured code
- Good engineering practices (clear ownership, separation of concerns, explicit interfaces)
- Fix bugs at the root cause, not by hacks or papering over symptoms
- High test coverage for critical logic and regressions
- Always check for errors, fix them, then build the app before ending a turn

Learnings
- For CXX-Qt: keep at least one `#[cxx_qt::bridge]` in `src/lib.rs` and include only `src/lib.rs` in `build.rs` `.files(...)`; referencing `src/main.rs` can break the build with `no #[cxx::bridge] module found`
- Qt's JavaScript engine lacks newer methods such as `String.matchAll`. Test QML scripts with `qmltestrunner`, not node.
- Never start a test copy of the app while a login is in the keyring: it signs in with it and takes over from the running copy. `tests/qml/tst_main.qml` runs the real window on stand-in models.
- `secret-tool store` cuts secrets off at 8192 bytes and still exits 0.

File Structure & Refactoring Rules
- NEVER create mega-files!
- Files (especially Rust and QML) should be kept strictly under 500-800 lines.
- When you are prompted to create a new feature, always consider abstracting the logical sections out to separate files or modules to ensure files stay small and easy to navigate.
- For Rust, modularize into `pub mod x` directories.
- For QML, extract `Kirigami.Page`, `Controls.Dialog`, or complex `Item`/`Component`s into their own `.qml` files instead of inline `Component { }` blocks. Ensure dependency injection parameters (like context properties) are configured to keep it decoupled.
