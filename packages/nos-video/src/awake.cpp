// Keeps the screen on while a window is up, by asking the window manager.
// A library of its own, loaded if it can be: it uses a part of Qt that may change between versions, and a player
// that cannot keep the screen on is better than one that does not start.
#include <QGuiApplication>
#include <QWaylandClientExtension>
#include <QWindow>
#include <qpa/qplatformwindow_p.h>
#include "qwayland-idle-inhibit-unstable-v1.h"

class Manager : public QWaylandClientExtensionTemplate<Manager>, public QtWayland::zwp_idle_inhibit_manager_v1 {
public:
    Manager() : QWaylandClientExtensionTemplate<Manager>(1) { initialize(); }
};
static ::zwp_idle_inhibitor_v1 *held = nullptr;
static ::wl_surface *holder = nullptr;

extern "C" Q_DECL_EXPORT bool nos_awake(QWindow *window, bool on) {
    if (!QGuiApplication::platformName().startsWith(QLatin1String("wayland"))) return false;
    static Manager *manager = new Manager;   // lives as long as the connection it belongs to
    if (!manager->isActive()) return false;
    auto *native = window ? window->nativeInterface<QNativeInterface::Private::QWaylandWindow>() : nullptr;
    ::wl_surface *s = native ? native->surface() : nullptr;
    if (held && (!on || s != holder)) { zwp_idle_inhibitor_v1_destroy(held); held = nullptr; holder = nullptr; }
    if (!on) return true;
    if (!s) return false;
    if (!held) { held = manager->create_inhibitor(s); holder = s; }
    return true;
}
