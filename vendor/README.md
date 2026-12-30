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
- `examples/` and its dev dependencies are removed.

Go back to the published crate once it has the token support and these fixes.
