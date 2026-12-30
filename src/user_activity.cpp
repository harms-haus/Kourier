#include "user_activity.h"

#include <QDebug>
#include <QGuiApplication>
#include <QtWaylandClient/QWaylandClientExtension>

#include "ext-idle-notify-v1.h"
// The header comes first: it gives the names in here external linkage in C++.
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wattributes"
#include "ext-idle-notify-v1-code.h"
#pragma GCC diagnostic pop

/// The version that added notifications about input alone.
constexpr int InputIdleVersion = EXT_IDLE_NOTIFIER_V1_GET_INPUT_IDLE_NOTIFICATION_SINCE_VERSION;

class IdleNotifier : public QWaylandClientExtensionTemplate<IdleNotifier>
{
public:
    IdleNotifier()
        : QWaylandClientExtensionTemplate(InputIdleVersion)
    {
        connect(this, &QWaylandClientExtension::activeChanged, this, [this] {
            if (!isActive()) {
                release();
            }
        });
        initialize();
    }

    ~IdleNotifier() override { release(); }

    static const wl_interface *interface() { return &ext_idle_notifier_v1_interface; }

    void init(wl_registry *registry, int id, int version)
    {
        object = static_cast<ext_idle_notifier_v1 *>(wl_registry_bind(registry, id, interface(), version));
    }

    ext_idle_notifier_v1 *object = nullptr;

private:
    void release()
    {
        if (object) {
            ext_idle_notifier_v1_destroy(object);
            object = nullptr;
        }
    }
};

UserActivity::UserActivity(QObject *parent)
    : QObject(parent)
{
}

UserActivity::~UserActivity()
{
    disconnectFromCompositor();
}

void UserActivity::watch(int idleMs)
{
    if (qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>()) {
        m_notifier = std::make_unique<IdleNotifier>();
        connect(m_notifier.get(), &QWaylandClientExtension::activeChanged, this, [this, idleMs] {
            connectToCompositor(idleMs);
        });
        connectToCompositor(idleMs);
    }
    if (!m_notification) {
        qWarning("The desktop does not report idle time. Messages in the active window count as read.");
    }
}

/// Also runs when the compositor comes or goes, for example after it crashed.
void UserActivity::connectToCompositor(int idleMs)
{
    disconnectFromCompositor();
    setAway(false);
    const auto wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
    if (!m_notifier->isActive() || m_notifier->version() < InputIdleVersion || !wayland->seat()) {
        return;
    }
    static const ext_idle_notification_v1_listener listener = {
        .idled = [](void *self, ext_idle_notification_v1 *) { static_cast<UserActivity *>(self)->setAway(true); },
        .resumed = [](void *self, ext_idle_notification_v1 *) { static_cast<UserActivity *>(self)->setAway(false); },
    };
    m_notification = ext_idle_notifier_v1_get_input_idle_notification(m_notifier->object, idleMs, wayland->seat());
    ext_idle_notification_v1_add_listener(m_notification, &listener, this);
}

void UserActivity::disconnectFromCompositor()
{
    if (m_notification) {
        ext_idle_notification_v1_destroy(m_notification);
        m_notification = nullptr;
    }
}

void UserActivity::setAway(bool away)
{
    if (m_away != away) {
        m_away = away;
        Q_EMIT awayChanged();
    }
}
