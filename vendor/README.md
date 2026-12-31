# Vendored code

## gmessages-proto

Copied from [louisrubet/gmessages-tui PR 1](https://github.com/louisrubet/gmessages-tui/pull/1),
directory `gmessages-proto`, commit `3adda935dc0ba430c706dbd91b8fa73ddd1bc10a`. That is version
0.1.1 plus the BotGuard token that Google requires for some accounts. Its license is
AGPL-3.0-only, in `gmessages-proto/LICENSE`.

Changes made here:

- HTTP: no redirects, HTTPS only, and a 90 second read timeout.
- Only `google.com` hosts can change the saved cookies.
- A reply that fails its integrity check is an error. It used to be an empty success.
- Long multi-byte text in a decode error no longer panics.
- The event stream task restarts if it panics.
- `Conversation::muted`. The phone sends field 7 = 1 for a muted conversation and leaves it out
  otherwise, as seen by [artistro08/messages](https://github.com/artistro08/messages). The request
  that mutes a conversation uses the same number.
- `examples/` and its dev dependencies are removed.

Go back to the published crate once it has the token support and these fixes.

## ext-idle-notify-v1.xml

Unchanged from [wayland-protocols](https://gitlab.freedesktop.org/wayland/wayland-protocols),
`staging/ext-idle-notify`, version 2 of the interface. Its license is MIT, in the file itself.
`build.rs` generates code from it for `src/user_activity.cpp`.

## Emoji

`src/qml/emoji-data.js` is made by `tools/emoji-data.py` from these files. Their license is in
`unicode-license.txt`, which is installed with the app.

| File | SHA-256 |
| --- | --- |
| [emoji-test.txt](https://www.unicode.org/Public/18.0.0/emoji/emoji-test.txt) of Unicode 18.0 | `8f3735cda1f92a779d78af67cf86066bb1f07143dc22f2ac29394d9bc57ab21a` |
| [annotations/en.xml](https://raw.githubusercontent.com/unicode-org/cldr/release-49/common/annotations/en.xml) of CLDR 49 | `14d0e9bb5003c085250df4ac7bd7ba1e26d92e74174d7a3a2f42dc16e07fb155` |
| [annotationsDerived/en.xml](https://raw.githubusercontent.com/unicode-org/cldr/release-49/common/annotationsDerived/en.xml) of CLDR 49 | `a4a6c1a4c341d94179cb116623c5f44c47400a5bc55da483423ef7430ecf622e` |
