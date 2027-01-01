#include "log_filter.h"

#include <QDir>
#include <QLibraryInfo>
#include <QLoggingCategory>
#include <QString>
#include <QUrl>
#include <QtLogging>

namespace
{
QtMessageHandler before = nullptr;

/// Where the first file of a person is named. The QML files of Qt and KDE warn with their own address.
qsizetype firstFile(const QString &message)
{
    // Never destroyed, because Qt can still print at the very end of the program.
    static const QString &home = *new QString(QDir::homePath() + QLatin1Char('/'));
    static const QString &qml = *new QString(QUrl::fromLocalFile(QLibraryInfo::path(QLibraryInfo::QmlImportsPath) + QLatin1Char('/')).toString());
    qsizetype address = message.indexOf(QLatin1String("file:/"), 0, Qt::CaseInsensitive);
    while (address >= 0 && QStringView(message).sliced(address).startsWith(qml)) {
        address = message.indexOf(QLatin1String("file:/"), address + qml.size(), Qt::CaseInsensitive);
    }
    const qsizetype path = message.indexOf(home);
    return address < 0 || path < 0 ? qMax(address, path) : qMin(address, path);
}

/// A name can hold anything, also a line break, so everything from the first file on goes.
QString withoutFiles(const QString &message)
{
    const qsizetype start = firstFile(message);
    if (start < 0) {
        return message;
    }
    QString rest;
    // Here Qt puts the reason last.
    if (message.left(start).endsWith(QLatin1String("Error decoding: "))) {
        rest = message.mid(message.lastIndexOf(QLatin1String(": ")));
    }
    return message.left(start) + QLatin1String("(a file)") + rest;
}

void print(QtMsgType type, const QMessageLogContext &context, const QString &message)
{
    before(type, context, withoutFiles(message));
}
}

void hideFileNamesInLog()
{
    if (!before) {
        before = qInstallMessageHandler(nullptr);
        qInstallMessageHandler(print);
        // FFmpeg prints the path of each video by itself when this is on. Its warnings stay.
        QLoggingCategory::setFilterRules(QStringLiteral("qt.multimedia.ffmpeg.mediadataholder.info=false"));
    }
}
