#include "clipboard.h"

#include <QClipboard>
#include <QDeadlineTimer>
#include <QGuiApplication>
#include <QIODevice>
#include <QImageReader>
#include <QMimeData>
#include <QUrl>

#include <cstring>

QStringList clipboardFormats()
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    return data ? data->formats() : QStringList();
}

QString clipboardText()
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    return data ? data->text() : QString();
}

QString clipboardHtml()
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    return data ? data->html() : QString();
}

QStringList clipboardFiles()
{
    QStringList files;
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (data && data->hasFormat(QStringLiteral("text/uri-list"))) {
        for (QUrl url : data->urls()) {
            if (url.host() == QLatin1String("localhost")) {
                url.setHost(QString());
            }
            if (url.isLocalFile() && url.host().isEmpty()) {
                files << url.toString(QUrl::FullyEncoded);
            }
        }
    }
    return files;
}

QByteArray clipboardData(const QString &format)
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    return data ? data->data(format) : QByteArray();
}

namespace
{
/// More than the largest picture needs. A small file can ask for hours of work.
constexpr int mostMs = 10'000;

/// Hands out data until the time is over. A decoder asks for more all the time, so this ends its work.
/// It must not be a QBuffer, whose data Qt's JPEG decoder takes in one go.
class TimedData : public QIODevice
{
public:
    TimedData(const QByteArray &data, const bool *stop)
        : m_data(data)
        , m_stop(stop)
        , m_deadline(mostMs)
    {
        open(QIODevice::ReadOnly | QIODevice::Unbuffered);
    }

    bool isOver() const { return __atomic_load_n(m_stop, __ATOMIC_RELAXED) || m_deadline.hasExpired(); }
    qint64 size() const override { return m_data.size(); }

protected:
    qint64 readData(char *to, qint64 most) override
    {
        const qint64 length = isOver() ? 0 : qBound<qint64>(0, m_data.size() - pos(), most);
        if (length > 0) {
            memcpy(to, m_data.constData() + pos(), length);
        }
        return length;
    }
    qint64 writeData(const char *, qint64) override { return -1; }

private:
    const QByteArray &m_data;
    const bool *m_stop;
    QDeadlineTimer m_deadline;
};
}

bool pictureOpens(const QByteArray &data, const QString &format, const bool *stop)
{
    TimedData device(data, stop);
    // Only the decoder for what the data was checked as
    QImageReader reader(&device, format.toLatin1());
    reader.setDecideFormatFromContent(false);
    // A decoder can take the early end for the end of the picture.
    return !reader.read().isNull() && !device.isOver();
}
