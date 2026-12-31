Kourier

This is a Rust/CXX/Qt project using QML for the UI. It is a native KDE desktop client for Google Messages (the web UI for the Android app with SMS and RCS). The old name was gmessages-qt.

As this tech stack is rather obscure, there are various references for you to learn from here. 
In /references/kirigami-gallery, the various QML widgets which Kirigami are showcased. Whereever possible, use a Kirigami widget.

In /references/cxx-qt/examples, the cxx-qt examples live. Inspect them for details on how to interface qt and rust.

You can also retrieve the cxx-qt book. Particularly useful chapters might be https://kdab.github.io/cxx-qt/book/concepts/generated_qobject.html and https://kdab.github.io/cxx-qt/book/concepts/types.html

Layout
- `vendor/gmessages-proto`: the protocol library, a patched copy. See `vendor/README.md`.
- `backend`: login, keyring, connection, downloads. No Qt, so its tests run with plain `cargo test -p kourier-backend`.
- `signin`: the Google sign-in window. It is a separate process because it uses GTK and WebKit.
- `src/app_state`: thin Qt models on top of `backend`. `src/qml`: the interface.
- `src/user_activity`: C++ type that tells when nobody has used the computer for a while. Nothing may be marked as read then.
- QML tests: `XDG_CONFIG_HOME=$(mktemp -d) /usr/lib/qt6/bin/qmltestrunner -platform offscreen -import tests/qml/stubs -input tests/qml`. `/usr/bin/qmltestrunner` is Qt 5 on Arch. Without the folder, the tests use your real `~/.config/kourierrc`.

Security rules
- A session holds Google cookies, which open the whole Google account. Never print one or write it outside the keyring. Never print message text.
- Text from messages, names and servers is untrusted. Show it with `Text.PlainText`, or through `linkify` in `text.js`.
- `backend/src/link.rs` is the only code that may fetch an address from a message. It blocks private addresses, other ports, cookies and large pages, and checks every redirect. Keep it that way, and show the host of the link itself, not one the page claims.
- `backend/src/gif.rs` is the only code that talks to KLIPY. The user's key is part of the request address, so never print an address or an error of the HTTP client there. Search only after the user types.
- Animated pictures need `AnimatedImage`, which has no `sourceSize`. Use it only for files from `gif.rs`, which checks their size.
- A small GIF can unpack to billions of pixels, and Qt reads them all. `backend/src/picture/gif.rs` refuses such files. It follows Qt's reader, so check it again when that changes.
- Show pictures from others only with `SafeImage.qml`. `Image` with a `sourceSize` can scale a tiny file up to gigabytes, and so does `Avatar` from Kirigami Addons.
- Never run `ffmpeg` on a received file.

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
