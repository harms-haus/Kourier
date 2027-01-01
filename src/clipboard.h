#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>

// What Rust needs to know about the clipboard. Only for the thread of the window.

/// Asks for no contents.
QStringList clipboardFormats();
QString clipboardText();
QString clipboardHtml();
/// The URLs of copied files on this computer.
QStringList clipboardFiles();
QByteArray clipboardData(const QString &format);

/// Whether Qt can decode a picture within some seconds. Works on any thread. `format` is a name of Qt,
/// such as "png". Gives up soon after `stop` turns true.
bool pictureOpens(const QByteArray &data, const QString &format, const bool *stop);
