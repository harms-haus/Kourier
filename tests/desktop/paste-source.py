"""Puts something on the clipboard, as another program would: paste-source.py FORMAT=FILE..."""
import sys

import gi

gi.require_version("Gtk", "4.0")
from gi.repository import Gdk, GLib, Gtk

offers = []
for pair in sys.argv[1:]:
    kind, _, file = pair.partition("=")
    with open(file, "rb") as source:
        offers.append(Gdk.ContentProvider.new_for_bytes(kind, GLib.Bytes.new(source.read())))


def copy(window, _):
    if window.is_active():
        window.get_clipboard().set_content(Gdk.ContentProvider.new_union(offers))
        GLib.timeout_add(200, lambda: print("ready", flush=True))


def activate(app):
    window = Gtk.ApplicationWindow(application=app, title="source")
    window.connect("notify::is-active", copy)
    window.present()


app = Gtk.Application()
app.connect("activate", activate)
app.run([])
