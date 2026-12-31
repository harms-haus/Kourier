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
