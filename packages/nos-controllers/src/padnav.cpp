// nos-padnav: moving around nOS with a controller.
// Every controller is read (never held, so games still get it). While the shell says an nOS window or menu is in front
// ($XDG_RUNTIME_DIR/nos-front.json), its buttons become keys on a keyboard of our own (uinput):
//   D-pad and left stick: arrows. Confirm: Enter. Back: Escape. Shoulders: Tab back and forth.
//   Top or left face button: the on-screen keyboard.
// Confirm and back follow what is printed on the controller: on Nintendo's own, A is on the right; on the others, at the bottom.
// The Home button is always passed to the shell, as a tap or a hold (one second), and the shell decides: Steam has its own
// use for it, so a tap is left alone while a game or Steam is in front.
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QFile>
#include <QHash>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSet>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QTimer>
#include <cmath>
#include <cstdio>
#include <fcntl.h>
#include <libevdev/libevdev-uinput.h>
#include <libevdev/libevdev.h>
#include <libudev.h>
#include <unistd.h>

struct Pad {
    int fd = -1;
    libevdev *dev = nullptr;
    QSocketNotifier *note = nullptr;
    bool nintendo = false;
    int stickX = 0, stickY = 0;   // -1, 0 or 1, after the dead zone
    int hatX = 0, hatY = 0;
    QHash<int, int> held;         // our key -> how many sources hold it (d-pad and stick may both)
};

class Nav : public QObject {
public:
    Nav() {
        m_udev = udev_new();
        m_mon = udev_monitor_new_from_netlink(m_udev, "udev");
        udev_monitor_filter_add_match_subsystem_devtype(m_mon, "input", nullptr);
        udev_monitor_enable_receiving(m_mon);
        auto *n = new QSocketNotifier(udev_monitor_get_fd(m_mon), QSocketNotifier::Read, this);
        connect(n, &QSocketNotifier::activated, this, [this] {
            while (udev_device *d = udev_monitor_receive_device(m_mon)) udev_device_unref(d);
            m_soon.start();
        });
        m_soon.setSingleShot(true);
        m_soon.setInterval(400);
        connect(&m_soon, &QTimer::timeout, this, &Nav::look);
        m_hold.setSingleShot(true);
        m_hold.setInterval(1000);
        connect(&m_hold, &QTimer::timeout, this, [this] { m_homeUsed = true; shell(QStringLiteral("hold")); });
        makeKeyboard();
        look();
    }
    ~Nav() override {
        for (Pad *p : std::as_const(m_pads)) drop(p);
        if (m_keys) libevdev_uinput_destroy(m_keys);
        udev_monitor_unref(m_mon);
        udev_unref(m_udev);
    }

private:
    void makeKeyboard() {
        libevdev *d = libevdev_new();
        libevdev_set_name(d, "nOS controller keys");
        libevdev_set_id_bustype(d, BUS_VIRTUAL);
        for (int k : {KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_ESC, KEY_TAB, KEY_LEFTSHIFT})
            libevdev_enable_event_code(d, EV_KEY, k, nullptr);
        if (libevdev_uinput_create_from_device(d, LIBEVDEV_UINPUT_OPEN_MANAGED, &m_keys) < 0) {
            std::fprintf(stderr, "nos-padnav: can't make the keyboard (is /dev/uinput open to this user?)\n");
            m_keys = nullptr;
        }
        libevdev_free(d);
    }

    // Every controller now, by event device. Steam's own pretend controller is left out: it copies a real one.
    void look() {
        QSet<QString> now;
        udev_enumerate *e = udev_enumerate_new(m_udev);
        udev_enumerate_add_match_subsystem(e, "input");
        udev_enumerate_add_match_sysname(e, "event*");
        udev_enumerate_add_match_property(e, "ID_INPUT_JOYSTICK", "1");
        udev_enumerate_scan_devices(e);
        udev_list_entry *it;
        udev_list_entry_foreach(it, udev_enumerate_get_list_entry(e)) {
            udev_device *d = udev_device_new_from_syspath(m_udev, udev_list_entry_get_name(it));
            if (!d) continue;
            if (const char *node = udev_device_get_devnode(d)) now << QString::fromUtf8(node);
            udev_device_unref(d);
        }
        udev_enumerate_unref(e);
        for (const QString &node : m_pads.keys())
            if (!now.contains(node)) drop(m_pads.take(node));
        for (const QString &node : std::as_const(now))
            if (!m_pads.contains(node)) take(node);
    }

    void take(const QString &node) {
        auto *p = new Pad;
        p->fd = ::open(node.toLocal8Bit().constData(), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (p->fd < 0 || libevdev_new_from_fd(p->fd, &p->dev) < 0) { drop(p); return; }
        const int vendor = libevdev_get_id_vendor(p->dev), product = libevdev_get_id_product(p->dev);
        if (vendor == 0x28de && product == 0x11ff) { drop(p); return; }   // Steam's
        p->nintendo = vendor == 0x057e;
        p->note = new QSocketNotifier(p->fd, QSocketNotifier::Read, this);
        connect(p->note, &QSocketNotifier::activated, this, [this, p] { read(p); });
        m_pads.insert(node, p);
        std::fprintf(stderr, "nos-padnav: reading %s (%s)\n", libevdev_get_name(p->dev), qPrintable(node));
    }
    void drop(Pad *p) {
        if (!p) return;
        for (auto i = p->held.cbegin(); i != p->held.cend(); ++i)
            if (i.value() > 0) key(i.key(), 0);
        delete p->note;
        if (p->dev) libevdev_free(p->dev);
        if (p->fd >= 0) ::close(p->fd);
        delete p;
    }

    // Is something of ours in front? The shell keeps this file up to date.
    // It also names the window in front ("win"), empty for nOS's own menus, which pick their first item themselves.
    bool ours(QString *win = nullptr) const {
        QFile f(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/nos-front.json"));
        if (!f.open(QIODevice::ReadOnly)) return false;
        const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
        if (win) *win = o[QStringLiteral("win")].toString();
        return o[QStringLiteral("nav")].toBool();
    }

    void key(int code, int value) {
        if (!m_keys) return;
        libevdev_uinput_write_event(m_keys, EV_KEY, code, value);
        libevdev_uinput_write_event(m_keys, EV_SYN, SYN_REPORT, 0);
    }
    void tap(int code, bool shift = false) {
        if (!ours()) return;
        if (shift) key(KEY_LEFTSHIFT, 1);
        key(code, 1);
        key(code, 0);
        if (shift) key(KEY_LEFTSHIFT, 0);
    }
    // A direction held from one source (d-pad or stick). Held keys repeat in the app, like a held arrow key.
    void hold(Pad *p, int code, bool down) {
        int &n = p->held[code];
        if (down) {
            QString win;
            const bool mine = n == 0 && ours(&win);
            // A window starts with nothing picked, so arrows have nowhere to move from: the first push picks its first button.
            if (mine && !win.isEmpty() && !m_seen.contains(win)) { m_seen.insert(win); tap(KEY_TAB); return; }
            if (n++ == 0 && mine) key(code, 1);
            else if (n == 1) n = 0;   // not ours: forget it, so it never needs letting go
        } else if (n > 0 && --n == 0) key(code, 0);
    }
    void axis(Pad *p, int &was, int now, int less, int more) {
        if (now == was) return;
        if (was) hold(p, was < 0 ? less : more, false);
        was = now;
        if (now) hold(p, now < 0 ? less : more, true);
    }
    // A stick, as -1, 0 or 1: past 60% to push, back under 40% to let go.
    int side(Pad *p, int code, int value, int was) const {
        const input_absinfo *a = libevdev_get_abs_info(p->dev, code);
        if (!a || a->maximum == a->minimum) return 0;
        const double mid = (a->maximum + a->minimum) / 2.0, half = (a->maximum - a->minimum) / 2.0;
        const double v = (value - mid) / half;
        if (std::abs(v) > 0.6) return v < 0 ? -1 : 1;
        if (std::abs(v) < 0.4) return 0;
        return was;
    }

    void read(Pad *p) {
        input_event ev;
        int rc;
        while ((rc = libevdev_next_event(p->dev, LIBEVDEV_READ_FLAG_NORMAL, &ev)) >= 0) {
            if (rc == LIBEVDEV_READ_STATUS_SYNC) {
                while (libevdev_next_event(p->dev, LIBEVDEV_READ_FLAG_SYNC, &ev) == LIBEVDEV_READ_STATUS_SYNC) {}
                continue;
            }
            if (ev.type == EV_KEY) button(p, ev.code, ev.value);
            else if (ev.type == EV_ABS) stick(p, ev.code, ev.value);
        }
        if (rc == -ENODEV) {
            // Gone: let go now, since a new controller may get the same device number before we look again.
            p->note->setEnabled(false);
            for (auto i = m_pads.begin(); i != m_pads.end(); ++i)
                if (i.value() == p) { m_pads.erase(i); break; }
            QTimer::singleShot(0, this, [this, p] { drop(p); });
            m_soon.start();
        }
    }

    void button(Pad *p, int code, int value) {
        if (value == 2) return;   // the controller's own repeat
        const bool down = value == 1;
        const int confirm = p->nintendo ? BTN_EAST : BTN_SOUTH, back = p->nintendo ? BTN_SOUTH : BTN_EAST;
        switch (code) {
        case BTN_MODE:
            if (down) { m_homeUsed = false; m_hold.start(); }
            else if (m_hold.isActive()) { m_hold.stop(); if (!m_homeUsed) shell(QStringLiteral("tap")); }
            return;
        case BTN_DPAD_UP: hold(p, KEY_UP, down); return;
        case BTN_DPAD_DOWN: hold(p, KEY_DOWN, down); return;
        case BTN_DPAD_LEFT: hold(p, KEY_LEFT, down); return;
        case BTN_DPAD_RIGHT: hold(p, KEY_RIGHT, down); return;
        case BTN_TL: if (down) tap(KEY_TAB, true); return;
        case BTN_TR: if (down) tap(KEY_TAB); return;
        case BTN_NORTH:
        case BTN_WEST:
            if (down && ours()) keyboard();
            return;
        default:
            if (code == confirm) { if (down) tap(KEY_ENTER); }
            else if (code == back) { if (down) tap(KEY_ESC); }
        }
    }
    void stick(Pad *p, int code, int value) {
        switch (code) {
        case ABS_X: axis(p, p->stickX, side(p, code, value, p->stickX), KEY_LEFT, KEY_RIGHT); break;
        case ABS_Y: axis(p, p->stickY, side(p, code, value, p->stickY), KEY_UP, KEY_DOWN); break;
        case ABS_HAT0X: axis(p, p->hatX, value < 0 ? -1 : value > 0 ? 1 : 0, KEY_LEFT, KEY_RIGHT); break;
        case ABS_HAT0Y: axis(p, p->hatY, value < 0 ? -1 : value > 0 ? 1 : 0, KEY_UP, KEY_DOWN); break;
        }
    }

    // KWin's on-screen keyboard: show it, or put it away.
    void keyboard() {
        QDBusInterface vk(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualKeyboard"), QStringLiteral("org.kde.kwin.VirtualKeyboard"),
                          QDBusConnection::sessionBus());
        if (!vk.isValid()) return;
        if (vk.property("visible").toBool()) vk.setProperty("active", false);
        else vk.call(QStringLiteral("forceActivate"));
    }

    void shell(const QString &what) {
        QProcess::startDetached(QStringLiteral("quickshell"), {QStringLiteral("--path"), QStringLiteral("/usr/share/nos/shell"), QStringLiteral("ipc"), QStringLiteral("--any-display"),
                                                               QStringLiteral("call"), QStringLiteral("shell"), QStringLiteral("pad"), what});
    }

    udev *m_udev = nullptr;
    udev_monitor *m_mon = nullptr;
    QTimer m_soon, m_hold;
    bool m_homeUsed = false;
    libevdev_uinput *m_keys = nullptr;
    QHash<QString, Pad *> m_pads;
    QSet<QString> m_seen;   // windows the d-pad has been used in
};

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-padnav"));
    Nav nav;
    return app.exec();
}
