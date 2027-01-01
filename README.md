# Kourier

An unofficial native KDE desktop client for Google Messages (SMS/RCS), built with Rust, CXX-Qt, and KDE Kirigami. It talks to the Google Messages web client APIs through `gmessages-proto` (in `vendor/`) to provide a fast and seamless native messaging experience on Linux.

![Kourier Logo](src/svg/kourier.svg)

## Features

- **Native UI**: Built with Qt6 and Kirigami for seamless integration with KDE Plasma and modern desktop environments.
- **Branding**: Modern and clean design with the custom Kourier identity.
- **Real-time Sync**: Features real-time background long-polling updates for incoming messages and conversation state.
- **Two Looks**: "Google dark" resembles Google Messages. "System colors" follows your KDE color scheme, also when it changes. Choose one in the menu at the top left.
- **Keyboard**: Tab goes from the conversations to the messages and the text field. There it types a tab, and Shift+Tab goes back. The arrow keys move inside a list, and Enter opens a conversation or the menu of a message. Ctrl+F searches.
- **Spell Checking**: Uses the KDE spell checker and its settings. Turn it on or off in the menu of the text field. It needs a dictionary, such as one for Hunspell.
- **Media Viewer**: Full-screen viewing of image attachments (supports "fit to window" and "actual-size" modes) with local caching.
- **Emoji**: Reactions with any emoji, a reaction bar you can change, and a search by keyword.
- **GIFs**: A GIF search in the composer, with your own KLIPY key.
- **Message Management**: Support for deleting messages and viewing detailed read receipts or status indicators (sending, sent, received, read).
- **System Integration**: Background daemon support (`--background` flag), providing system-tray persistence and native desktop notifications for incoming texts.

## Requirements

### Build Dependencies
- Rust (Cargo)
- CMake
- KDE Extra CMake Modules (`extra-cmake-modules`)
- Qt6 (`qt6-base`, `qt6-declarative`, `qt6-multimedia`)
- Wayland (`wayland`): `libwayland-client` and `wayland-scanner`
- KDE Kirigami (`kirigami`, `kirigami-addons`, `qqc2-desktop-style`)
- WebKitGTK (`webkit2gtk-4.1`, `gtk3`): the Google sign-in window
- libsecret (`libsecret`): its `secret-tool` keeps the login in your desktop keyring

### Optional Runtime Dependencies
- FFmpeg (`ffmpeg`): Required for generating and displaying video thumbnails.

## Building & Installation

### Arch Linux (Recommended)
This repository includes a `PKGBUILD` configured to build and package the application correctly. To build and install the native Arch package in-place:

```bash
makepkg -si
```
This will automatically compile the release build, set up the `kourier.desktop` launcher, and tie the installation to your package manager.

### Manual CMake Installation
If you are on another distribution, you can install the application using standard CMake commands:
```bash
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build build
sudo cmake --install build
```

### Development (Cargo)
You can directly run the application using Cargo during development:
```bash
cargo run
```

## Storage and sign-in

You sign in to Google in a separate window, then tap an emoji on your phone to pair it. The login holds Google cookies, so Kourier keeps it only in your desktop keyring, under the name "Kourier login". If the keyring is missing or locked, the login lasts until Kourier closes.

A message with a link shows a preview card. Kourier fetches it from the linked site when the message is on screen, so that site sees your IP address. You can turn off "Link previews" in the menu.

Pictures, videos and previews are cached in `~/.cache/kourier/private`, which only your user can read. A picture you paste into a message waits there too. Its file goes away when you take it off the message or change to another conversation. Once sent, it stays while Kourier keeps that conversation in memory, and at the latest until the next start. "Log out" unpairs the phone and deletes the login and the cache.

The GIF search uses [KLIPY](https://klipy.com) with a free key of your own. Sign up at [partner.klipy.com](https://partner.klipy.com/), create a platform under API Keys, and copy its key. In Kourier, press "+" next to the message, then GIF, and enter it there. Kourier keeps the key in your desktop keyring under the name "Kourier KLIPY key", and "Log out" leaves it alone. KLIPY gets what you type in the GIF search and your IP address, and nothing before you search.

## License

Kourier is distributed under [AGPL-3.0-only](LICENSE), because it includes `gmessages-proto`, which uses that license. The original Kourier code by ripdog names BSD-2-Clause in `Cargo.toml` and GPL-3.0-or-later in `PKGBUILD`, up to version 0.3.1.
