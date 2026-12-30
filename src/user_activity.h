#pragma once

#include <QObject>
#include <QtQmlIntegration/qqmlintegration.h>

#include <memory>

class IdleNotifier;
struct ext_idle_notification_v1;

/// Tells whether the user is at the computer, by input to any application.
///
/// It asks the Wayland compositor for input alone, because the usual idle time stands still
/// while a video plays. KIdleTime only offers the latter.
class UserActivity : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    /// Stays false where the desktop does not report input.
    Q_PROPERTY(bool away READ away NOTIFY awayChanged)

public:
    explicit UserActivity(QObject *parent = nullptr);
    ~UserActivity() override;

    bool away() const { return m_away; }

    /// Counts the user as away after this long without input. Call once.
    Q_INVOKABLE void watch(int idleMs);

Q_SIGNALS:
    void awayChanged();

private:
    void connectToCompositor(int idleMs);
    void disconnectFromCompositor();
    void setAway(bool away);

    std::unique_ptr<IdleNotifier> m_notifier;
    ext_idle_notification_v1 *m_notification = nullptr;
    bool m_away = false;
};
