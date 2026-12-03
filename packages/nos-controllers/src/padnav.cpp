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

#include <QFile>
#include <QHash>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSet>
#include <QSettings>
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
#include <xkbcommon/xkbcommon.h>

struct Pad {
    int fd = -1;
    libevdev *dev = nullptr;
    QSocketNotifier *note = nullptr;
    bool nintendo = false;
    int stickX = 0, stickY = 0;   // -1, 0 or 1, after the dead zone
    int rightX = 0, rightY = 0;   // the right stick: scrolls web pages
    int hatX = 0, hatY = 0;
    QHash<int, int> held;         // our key -> how many sources hold it (d-pad and stick may both)
    QHash<int, int> sent;         // the key each held one was sent as (Firefox gets its own)
};

class Nav : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.nos.PadNav")
public:
    Nav() {
        // The on-screen keyboard (in the shell) hands us what was written, to type into the window in front.
        QDBusConnection bus = QDBusConnection::sessionBus();
        bus.registerService(QStringLiteral("org.nos.PadNav"));
        bus.registerObject(QStringLiteral("/PadNav"), this, QDBusConnection::ExportScriptableSlots);
        m_pace.setInterval(6);
        connect(&m_pace, &QTimer::timeout, this, &Nav::next);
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

public Q_SLOTS:
    // Types text as key presses, in the keyboard layout chosen in Settings, then Enter if asked.
    // Waits a moment first, so the window the keyboard covered has its focus back.
    Q_SCRIPTABLE void Type(const QString &text, bool enter) {
        const QHash<uint, Stroke> map = strokes();
        QList<Stroke> todo;
        for (const uint c : text.toUcs4()) {
            if (map.contains(c)) todo << map[c];
            else std::fprintf(stderr, "nos-padnav: U+%04X isn't on this keyboard layout\n", c);
        }
        if (enter) todo << Stroke{KEY_ENTER, false, false};
        QTimer::singleShot(250, this, [this, todo] { m_todo += todo; m_pace.start(); });
    }

private:
    struct Stroke { int code; bool shift, altgr; };

    // Which key (and Shift or AltGr) makes each character, from the layout in Settings (kxkbrc), first one listed.
    static QHash<uint, Stroke> strokes() {
        QSettings kx(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/kxkbrc"), QSettings::IniFormat);
        const QByteArray layout = kx.value(QStringLiteral("Layout/LayoutList")).toStringList().value(0, QStringLiteral("us")).toUtf8();
        const QByteArray variant = kx.value(QStringLiteral("Layout/VariantList")).toStringList().value(0).toUtf8();
        QHash<uint, Stroke> r;
        xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
        xkb_rule_names names{"evdev", "pc105", layout.constData(), variant.constData(), nullptr};
        xkb_keymap *km = xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
        if (!km) {
            names.layout = "us";
            names.variant = "";
            km = xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
        }
        if (km) {
            const xkb_mod_mask_t shift = 1u << xkb_keymap_mod_get_index(km, XKB_MOD_NAME_SHIFT);
            const xkb_mod_mask_t altgr = 1u << xkb_keymap_mod_get_index(km, "Mod5");
            // Plain keys first, then Shift, then AltGr, so the simplest way wins.
            for (xkb_level_index_t level = 0; level < 4; ++level)
                for (xkb_keycode_t kc = xkb_keymap_min_keycode(km); kc <= xkb_keymap_max_keycode(km); ++kc) {
                    if (kc < 9 || kc - 8 > KEY_MICMUTE || level >= xkb_keymap_num_levels_for_key(km, kc, 0)) continue;
                    const xkb_keysym_t *syms;
                    if (xkb_keymap_key_get_syms_by_level(km, kc, 0, level, &syms) != 1) continue;
                    const uint c = xkb_keysym_to_utf32(syms[0]);
                    if (!c || c < 32 || r.contains(c)) continue;
                    xkb_mod_mask_t masks[8];
                    const size_t n = xkb_keymap_key_get_mods_for_level(km, kc, 0, level, masks, 8);
                    for (size_t i = 0; i < n; ++i)
                        if (!(masks[i] & ~(shift | altgr))) { r[c] = Stroke{int(kc - 8), bool(masks[i] & shift), bool(masks[i] & altgr)}; break; }
                }
            xkb_keymap_unref(km);
        }
        xkb_context_unref(ctx);
        return r;
    }
    void next() {
        if (m_todo.isEmpty()) { m_pace.stop(); return; }
        const Stroke s = m_todo.takeFirst();
        if (s.shift) key(KEY_LEFTSHIFT, 1);
        if (s.altgr) key(KEY_RIGHTALT, 1);
        key(s.code, 1);
        key(s.code, 0);
        if (s.altgr) key(KEY_RIGHTALT, 0);
        if (s.shift) key(KEY_LEFTSHIFT, 0);
    }

    void makeKeyboard() {
        libevdev *d = libevdev_new();
        libevdev_set_name(d, "nOS controller keys");
        libevdev_set_id_bustype(d, BUS_VIRTUAL);
        for (int k = KEY_ESC; k <= KEY_MICMUTE; ++k)   // every key, for typing what the on-screen keyboard wrote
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
            if (i.value() > 0) key(p->sent.value(i.key(), i.key()), 0);
        delete p->note;
        if (p->dev) libevdev_free(p->dev);
        if (p->fd >= 0) ::close(p->fd);
        delete p;
    }

    // Is something of ours in front? The shell keeps this file up to date.
    // It also names the window in front ("win"), empty for nOS's own menus, which pick their first item themselves.
    // "web" says Firefox is in front: its nOS Controller add-on moves around the page on keys of its own.
    bool ours(QString *win = nullptr, bool *web = nullptr) const {
        QFile f(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/nos-front.json"));
        if (!f.open(QIODevice::ReadOnly)) return false;
        const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
        if (win) *win = o[QStringLiteral("win")].toString();
        if (web) *web = o[QStringLiteral("web")].toBool();
        return o[QStringLiteral("nav")].toBool();
    }

    void key(int code, int value) {
        if (!m_keys) return;
        libevdev_uinput_write_event(m_keys, EV_KEY, code, value);
        libevdev_uinput_write_event(m_keys, EV_SYN, SYN_REPORT, 0);
    }
    // In Firefox: Enter is F18 and Escape F19 (the add-on's A and B), and Tab switches tabs (Ctrl+Tab).
    void tap(int code, bool shift = false) {
        bool web = false;
        if (!ours(nullptr, &web)) return;
        bool ctrl = false;
        if (web) {
            if (code == KEY_ENTER) code = KEY_F18;
            else if (code == KEY_ESC) code = KEY_F19;
            else if (code == KEY_TAB) ctrl = true;
        }
        if (ctrl) key(KEY_LEFTCTRL, 1);
        if (shift) key(KEY_LEFTSHIFT, 1);
        key(code, 1);
        key(code, 0);
        if (shift) key(KEY_LEFTSHIFT, 0);
        if (ctrl) key(KEY_LEFTCTRL, 0);
    }
    // The right stick holds RIGHT + an arrow key; it only does something in Firefox, where it scrolls.
    static constexpr int RIGHT = 1000;
    // A direction held from one source (d-pad or stick). Held keys repeat in the app, like a held arrow key.
    void hold(Pad *p, int code, bool down) {
        int &n = p->held[code];
        if (down) {
            QString win;
            bool web = false;
            const bool mine = n == 0 && ours(&win, &web);
            // A window starts with nothing picked, so arrows have nowhere to move from: the first push picks its first button.
            if (mine && code < RIGHT && !win.isEmpty() && !m_seen.contains(win)) { m_seen.insert(win); tap(KEY_TAB); return; }
            // In Firefox the d-pad is F14 to F17 for the add-on, and the right stick plain arrows, which scroll.
            int as = code;
            if (code >= RIGHT) as = web ? code - RIGHT : 0;
            else if (web) as = code == KEY_UP ? KEY_F14 : code == KEY_DOWN ? KEY_F15 : code == KEY_LEFT ? KEY_F16 : KEY_F17;
            if (n++ == 0 && mine && as) { p->sent[code] = as; key(as, 1); }
            else if (n == 1) n = 0;   // not ours: forget it, so it never needs letting go
        } else if (n > 0 && --n == 0) key(p->sent.value(code, code), 0);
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
            if (down && ours()) shell(QStringLiteral("keys"));   // the on-screen keyboard: open it, or Done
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
        case ABS_RX: axis(p, p->rightX, side(p, code, value, p->rightX), RIGHT + KEY_LEFT, RIGHT + KEY_RIGHT); break;
        case ABS_RY: axis(p, p->rightY, side(p, code, value, p->rightY), RIGHT + KEY_UP, RIGHT + KEY_DOWN); break;
        }
    }


    // Calls the shell: "keys" opens the on-screen keyboard (or finishes it); "tap" and "hold" are the Home button.
    void shell(const QString &what) {
        QStringList args{QStringLiteral("--path"), QStringLiteral("/usr/share/nos/shell"), QStringLiteral("ipc"), QStringLiteral("--any-display"),
                         QStringLiteral("call"), QStringLiteral("shell")};
        if (what == QLatin1String("keys")) args << what;
        else args << QStringLiteral("pad") << what;
        QProcess::startDetached(QStringLiteral("quickshell"), args);
    }

    udev *m_udev = nullptr;
    udev_monitor *m_mon = nullptr;
    QTimer m_soon, m_hold;
    bool m_homeUsed = false;
    libevdev_uinput *m_keys = nullptr;
    QHash<QString, Pad *> m_pads;
    QSet<QString> m_seen;   // windows the d-pad has been used in
    QList<Stroke> m_todo;   // keys still to type, one every few milliseconds
    QTimer m_pace;
};

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-padnav"));
    Nav nav;
    return app.exec();
}
#include "padnav.moc"
