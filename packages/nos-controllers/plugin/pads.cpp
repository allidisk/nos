// What Controller Setup needs to know about controllers: which are plugged in or connected, what each one's
// buttons and sticks are doing right now, and which two Joy-Con should act as one. Bluetooth pairing is
// Quickshell's (Quickshell.Bluetooth); this only reads the input devices the kernel made for them.
#include <QDir>
#include <algorithm>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QQmlEngine>
#include <QQmlExtensionPlugin>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QTimer>
#include <fcntl.h>
#include <libevdev/libevdev.h>
#include <libudev.h>
#include <linux/input.h>
#include <sys/ioctl.h>
#include <unistd.h>

static QString configFile() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/nos/controllers.json");
}

// ---------- The controllers on this computer

class Pads : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList pads READ pads NOTIFY changed)
    Q_PROPERTY(QVariantList pairs READ pairs NOTIFY changed)
public:
    Pads() {
        m_udev = udev_new();
        m_mon = udev_monitor_new_from_netlink(m_udev, "udev");
        udev_monitor_filter_add_match_subsystem_devtype(m_mon, "input", nullptr);
        udev_monitor_filter_add_match_subsystem_devtype(m_mon, "power_supply", nullptr);
        udev_monitor_enable_receiving(m_mon);
        auto *n = new QSocketNotifier(udev_monitor_get_fd(m_mon), QSocketNotifier::Read, this);
        connect(n, &QSocketNotifier::activated, this, [this] {
            while (udev_device *d = udev_monitor_receive_device(m_mon)) udev_device_unref(d);
            m_soon.start();
        });
        // A controller arrives as several devices in a burst: look once it settles.
        m_soon.setSingleShot(true);
        m_soon.setInterval(250);
        connect(&m_soon, &QTimer::timeout, this, &Pads::reload);
        // Battery levels change without any device event.
        m_tick.setInterval(30000);
        connect(&m_tick, &QTimer::timeout, this, &Pads::reload);
        m_tick.start();
        QDir().mkpath(QFileInfo(configFile()).path());
        m_watch.addPath(QFileInfo(configFile()).path());
        connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_soon.start(); });
        connect(&m_watch, &QFileSystemWatcher::fileChanged, this, [this] { m_soon.start(); });
        reload();
    }
    ~Pads() override { udev_monitor_unref(m_mon); udev_unref(m_udev); }

    QVariantList pads() const { return m_pads; }
    QVariantList pairs() const { return m_pairs; }

    Q_INVOKABLE void reload() {
        // Pairs nos-joypair has joined right now, by the device it made for each.
        m_joinedNow.clear();
        QFile live(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/nos-joypair.json"));
        if (live.exists() && !m_watch.files().contains(live.fileName())) m_watch.addPath(live.fileName());
        if (live.open(QIODevice::ReadOnly))
            for (const QJsonValue &v : QJsonDocument::fromJson(live.readAll()).object()[QStringLiteral("joined")].toArray())
                m_joinedNow[v[QStringLiteral("node")].toString()] = v[QStringLiteral("left")].toString() + QLatin1Char('+') + v[QStringLiteral("right")].toString();
        QVariantList list;
        QStringList joined;                       // Joy-Con being used as one right now
        udev_enumerate *e = udev_enumerate_new(m_udev);
        udev_enumerate_add_match_subsystem(e, "input");
        udev_enumerate_add_match_sysname(e, "event*");
        udev_enumerate_scan_devices(e);
        udev_list_entry *it;
        udev_list_entry_foreach(it, udev_enumerate_get_list_entry(e)) {
            udev_device *d = udev_device_new_from_syspath(m_udev, udev_list_entry_get_name(it));
            if (!d) continue;
            const QVariantMap p = describe(d);
            if (!p.isEmpty()) {
                list << p;
                if (p[QStringLiteral("kind")] == QLatin1String("joined"))
                    joined << p[QStringLiteral("uniq")].toString().split(QLatin1Char('+'));
            }
            udev_device_unref(d);
        }
        udev_enumerate_unref(e);
        for (QVariant &v : list) {
            QVariantMap p = v.toMap();
            p[QStringLiteral("inPair")] = joined.contains(p[QStringLiteral("uniq")].toString());
            v = p;
        }
        std::sort(list.begin(), list.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap()[QStringLiteral("name")].toString() < b.toMap()[QStringLiteral("name")].toString();
        });

        QVariantList pairs;
        for (const QJsonValue &v : read()[QStringLiteral("pairs")].toArray()) {
            QVariantMap p = v.toObject().toVariantMap();
            p[QStringLiteral("on")] = joined.contains(p[QStringLiteral("left")].toString());
            pairs << p;
        }
        if (list != m_pads || pairs != m_pairs) {
            m_pads = list;
            m_pairs = pairs;
            Q_EMIT changed();
        }
    }

    // Remembers a left and a right Joy-Con as one controller. nos-joypair joins them whenever both are on.
    Q_INVOKABLE void join(const QString &left, const QString &right, const QString &leftName, const QString &rightName) {
        QJsonObject all = read();
        QJsonArray kept;
        for (const QJsonValue &v : all[QStringLiteral("pairs")].toArray()) {
            const QJsonObject o = v.toObject();
            const QStringList two{o[QStringLiteral("left")].toString(), o[QStringLiteral("right")].toString()};
            if (!two.contains(left) && !two.contains(right)) kept << o;
        }
        kept << QJsonObject{{QStringLiteral("left"), left}, {QStringLiteral("right"), right},
                            {QStringLiteral("leftName"), leftName}, {QStringLiteral("rightName"), rightName}};
        all[QStringLiteral("pairs")] = kept;
        write(all);
        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("--user"), QStringLiteral("start"), QStringLiteral("nos-joypair.service")});
    }
    Q_INVOKABLE void split(const QString &left) {
        QJsonObject all = read();
        QJsonArray kept;
        for (const QJsonValue &v : all[QStringLiteral("pairs")].toArray())
            if (v.toObject()[QStringLiteral("left")].toString() != left) kept << v;
        all[QStringLiteral("pairs")] = kept;
        write(all);
    }

Q_SIGNALS:
    void changed();

private:
    static QString attr(udev_device *d, const char *name) { return QString::fromUtf8(udev_device_get_sysattr_value(d, name)).trimmed(); }

    QVariantMap describe(udev_device *ev) const {
        udev_device *in = udev_device_get_parent_with_subsystem_devtype(ev, "input", nullptr);
        const char *node = udev_device_get_devnode(ev);
        if (!in || !node) return {};
        const QString name = attr(in, "name");
        const bool joystick = QLatin1String(udev_device_get_property_value(ev, "ID_INPUT_JOYSTICK") ?: "") == QLatin1String("1");
        // A Wii Remote's buttons come as keys, so it does not count as a joystick. Its motion parts are separate devices.
        const bool remote = name.contains(QLatin1String("Wii Remote")) && !name.contains(QLatin1String("Accelerometer"))
                            && !name.contains(QLatin1String("IR")) && !name.contains(QLatin1String("Motion"));
        if ((!joystick && !remote) || name.contains(QLatin1String("IMU")) || name.contains(QLatin1String("Motion Sensors"))) return {};

        const QString phys = attr(in, "phys");
        // Real controllers carry their Bluetooth address; a device without one is known by where it is connected.
        QString uniq = attr(in, "uniq").toLower();
        if (uniq.isEmpty()) uniq = phys.toLower();
        if (uniq.isEmpty()) uniq = QString::fromUtf8(node);
        const uint bus = attr(in, "id/bustype").toUInt(nullptr, 16);
        QString kind = QStringLiteral("pad");
        const QString nodeName = QString::fromUtf8(node);
        if (m_joinedNow.contains(nodeName)) { kind = QStringLiteral("joined"); uniq = m_joinedNow.value(nodeName); }
        else if (name.contains(QLatin1String("Left Joy-Con"))) kind = QStringLiteral("left");
        else if (name.contains(QLatin1String("Right Joy-Con"))) kind = QStringLiteral("right");

        QVariantMap p{{QStringLiteral("node"), QString::fromUtf8(node)},
                      {QStringLiteral("name"), name},
                      {QStringLiteral("uniq"), uniq},
                      {QStringLiteral("kind"), kind},
                      {QStringLiteral("bus"), bus == BUS_BLUETOOTH ? QStringLiteral("bluetooth") : bus == BUS_USB ? QStringLiteral("usb") : QStringLiteral("other")}};
        // The battery hangs off the controller's HID device: a percentage, or only a level on some.
        if (udev_device *hid = udev_device_get_parent_with_subsystem_devtype(ev, "hid", nullptr)) {
            const QDir ps(QString::fromUtf8(udev_device_get_syspath(hid)) + QStringLiteral("/power_supply"));
            for (const QString &b : ps.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
                const QString at = ps.filePath(b);
                const QString cap = slurp(at + QStringLiteral("/capacity")), level = slurp(at + QStringLiteral("/capacity_level"));
                const QString st = slurp(at + QStringLiteral("/status"));
                if (!cap.isEmpty()) p[QStringLiteral("battery")] = cap.toInt();
                else if (!level.isEmpty()) p[QStringLiteral("level")] = level;
                p[QStringLiteral("charging")] = st == QLatin1String("Charging");
                break;
            }
        }
        return p;
    }
    static QString slurp(const QString &path) {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
    }
    static QJsonObject read() {
        QFile f(configFile());
        return f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
    }
    static void write(const QJsonObject &o) {
        QFile f(configFile() + QStringLiteral(".new"));
        if (!f.open(QIODevice::WriteOnly)) return;
        f.write(QJsonDocument(o).toJson());
        f.close();
        QFile::remove(configFile());
        f.rename(configFile());
    }

    udev *m_udev = nullptr;
    udev_monitor *m_mon = nullptr;
    QTimer m_soon, m_tick;
    QFileSystemWatcher m_watch;
    QVariantList m_pads, m_pairs;
    QHash<QString, QString> m_joinedNow;
};

// ---------- What one controller is doing right now, for the test page

class Tester : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString node READ node WRITE setNode NOTIFY nodeChanged)
    Q_PROPERTY(QVariantMap state READ state NOTIFY moved)      // the drawn parts: south, lx, lt, up…
    Q_PROPERTY(QVariantMap has READ has NOTIFY nodeChanged)    // which of those parts it has at all
    Q_PROPERTY(QVariantList extras READ extras NOTIFY moved)   // its other buttons, by name
    Q_PROPERTY(QString last READ last NOTIFY moved)            // the last button pressed
    Q_PROPERTY(bool canRumble READ canRumble NOTIFY nodeChanged)
    Q_PROPERTY(QString problem READ problem NOTIFY nodeChanged)
public:
    ~Tester() override { close(); }
    QString node() const { return m_node; }
    QVariantMap state() const { return m_state; }
    QVariantMap has() const { return m_has; }
    QVariantList extras() const {
        QVariantList r;
        for (auto it = m_extra.cbegin(); it != m_extra.cend(); ++it)
            r << QVariantMap{{QStringLiteral("name"), label(it.key())}, {QStringLiteral("down"), it.value()}};
        return r;
    }
    QString last() const { return m_last; }
    bool canRumble() const { return m_dev && libevdev_has_event_type(m_dev, EV_FF) && libevdev_has_event_code(m_dev, EV_FF, FF_RUMBLE); }
    QString problem() const { return m_problem; }

    void setNode(const QString &n) {
        if (n == m_node) return;
        close();
        m_node = n;
        m_problem.clear();
        if (!n.isEmpty()) open();
        Q_EMIT nodeChanged();
        Q_EMIT moved();
    }

    Q_INVOKABLE void rumble() {
        if (!canRumble()) return;
        if (m_effect < 0) {
            ff_effect fx{};
            fx.type = FF_RUMBLE;
            fx.id = -1;
            fx.u.rumble.strong_magnitude = 0xc000;
            fx.u.rumble.weak_magnitude = 0xc000;
            fx.replay.length = 500;
            if (ioctl(m_fd, EVIOCSFF, &fx) < 0) return;
            m_effect = fx.id;
        }
        input_event play{};
        play.type = EV_FF;
        play.code = m_effect;
        play.value = 1;
        if (::write(m_fd, &play, sizeof play) < 0) return;
    }

Q_SIGNALS:
    void nodeChanged();
    void moved();

private:
    // Positions, not letters: the same button is labelled differently on every brand of controller.
    static QString part(int code) {
        switch (code) {
        case BTN_SOUTH: return QStringLiteral("south");
        case BTN_EAST: return QStringLiteral("east");
        case BTN_NORTH: return QStringLiteral("north");
        case BTN_WEST: return QStringLiteral("west");
        case BTN_TL: return QStringLiteral("tl");
        case BTN_TR: return QStringLiteral("tr");
        case BTN_TL2: return QStringLiteral("tl2");
        case BTN_TR2: return QStringLiteral("tr2");
        case BTN_SELECT: return QStringLiteral("select");
        case BTN_START: return QStringLiteral("start");
        case BTN_MODE: return QStringLiteral("mode");
        case BTN_THUMBL: return QStringLiteral("thumbl");
        case BTN_THUMBR: return QStringLiteral("thumbr");
        case BTN_Z: return QStringLiteral("capture");
        case BTN_DPAD_UP: return QStringLiteral("up");
        case BTN_DPAD_DOWN: return QStringLiteral("down");
        case BTN_DPAD_LEFT: return QStringLiteral("left");
        case BTN_DPAD_RIGHT: return QStringLiteral("right");
        }
        return {};
    }
    static QString label(int code) {
        static const QHash<int, const char *> plain{
            {BTN_SOUTH, "Bottom button"}, {BTN_EAST, "Right button"}, {BTN_NORTH, "Top button"}, {BTN_WEST, "Left button"},
            {BTN_TL, "Left shoulder"}, {BTN_TR, "Right shoulder"}, {BTN_TL2, "Left trigger"}, {BTN_TR2, "Right trigger"},
            {BTN_SELECT, "Select"}, {BTN_START, "Start"}, {BTN_MODE, "Home"}, {BTN_Z, "Capture"},
            {BTN_THUMBL, "Left stick, pressed"}, {BTN_THUMBR, "Right stick, pressed"},
            {BTN_DPAD_UP, "Up"}, {BTN_DPAD_DOWN, "Down"}, {BTN_DPAD_LEFT, "Left"}, {BTN_DPAD_RIGHT, "Right"}};
        if (plain.contains(code)) return QString::fromLatin1(plain.value(code));
        if (code >= BTN_TRIGGER_HAPPY1 && code <= BTN_TRIGGER_HAPPY40) return QStringLiteral("Extra button %1").arg(code - BTN_TRIGGER_HAPPY1 + 1);
        QString s = QString::fromLatin1(libevdev_event_code_get_name(EV_KEY, code) ?: "Button");
        s = s.section(QLatin1Char('_'), 1).toLower().replace(QLatin1Char('_'), QLatin1Char(' '));
        if (!s.isEmpty()) s[0] = s[0].toUpper();
        return s;
    }

    void open() {
        m_fd = ::open(m_node.toLocal8Bit().constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC);
        if (m_fd < 0) m_fd = ::open(m_node.toLocal8Bit().constData(), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (m_fd < 0 || libevdev_new_from_fd(m_fd, &m_dev) < 0) {
            m_problem = QStringLiteral("nOS can't read this controller.");
            close();
            return;
        }
        m_crossed = crossed(m_node);
        for (int c = BTN_MISC; c <= KEY_MAX; ++c) {
            if (!libevdev_has_event_code(m_dev, EV_KEY, c)) continue;
            const QString p = part(c);
            if (p.isEmpty()) m_extra[c] = false;
            else { m_has[p] = true; m_state[p] = false; }
        }
        // Some controllers only have this on the keyboard side of the range.
        for (int c = KEY_ESC; c < BTN_MISC; ++c)
            if (libevdev_has_event_code(m_dev, EV_KEY, c)) m_extra[c] = false;
        const auto axis = [this](int code, const char *name) {
            if (!libevdev_has_event_code(m_dev, EV_ABS, code)) return;
            m_has[QString::fromLatin1(name)] = true;
            m_state[QString::fromLatin1(name)] = 0.0;
        };
        axis(ABS_X, "lx"); axis(ABS_Y, "ly"); axis(ABS_RX, "rx"); axis(ABS_RY, "ry");
        axis(ABS_Z, "lt"); axis(ABS_RZ, "rt");
        if (libevdev_has_event_code(m_dev, EV_ABS, ABS_HAT0X))
            for (const char *d : {"up", "down", "left", "right"}) { m_has[QString::fromLatin1(d)] = true; m_state[QString::fromLatin1(d)] = false; }
        // Start from where the sticks already are, not from the middle.
        for (int code : {ABS_X, ABS_Y, ABS_RX, ABS_RY, ABS_Z, ABS_RZ})
            if (libevdev_has_event_code(m_dev, EV_ABS, code)) take(EV_ABS, code, libevdev_get_event_value(m_dev, EV_ABS, code));
        m_note = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
        connect(m_note, &QSocketNotifier::activated, this, &Tester::drain);
    }
    void close() {
        delete m_note;
        m_note = nullptr;
        if (m_dev) libevdev_free(m_dev);
        m_dev = nullptr;
        if (m_fd >= 0) ::close(m_fd);
        m_fd = -1;
        m_effect = -1;
        m_state.clear();
        m_has.clear();
        m_extra.clear();
        m_last.clear();
    }
    void drain() {
        input_event ev;
        bool any = false;
        int rc;
        while ((rc = libevdev_next_event(m_dev, LIBEVDEV_READ_FLAG_NORMAL, &ev)) >= 0) {
            if (rc == LIBEVDEV_READ_STATUS_SYNC) {   // we fell behind: catch up on the true state
                while (libevdev_next_event(m_dev, LIBEVDEV_READ_FLAG_SYNC, &ev) == LIBEVDEV_READ_STATUS_SYNC) any |= take(ev.type, ev.code, ev.value);
                continue;
            }
            any |= take(ev.type, ev.code, ev.value);
        }
        if (rc == -ENODEV) { m_problem = QStringLiteral("It disconnected."); close(); Q_EMIT nodeChanged(); }
        if (any) Q_EMIT moved();
    }
    // The wired Xbox driver (xpad, also used by many Xbox-style pads) sends X as BTN_NORTH and Y as BTN_WEST: by their letters,
    // not where they are. On those controllers X is on the left and Y on top, so the two are swapped back here.
    // Xbox controllers over Bluetooth use another driver and have not been tried yet.
    static bool crossed(const QString &node) {
        const QString name = node.section(QLatin1Char('/'), -1);
        for (const char *up : {"/device/device/driver", "/device/device/device/driver"})
            if (QFileInfo(QStringLiteral("/sys/class/input/") + name + QLatin1String(up)).symLinkTarget().endsWith(QLatin1String("/xpad"))) return true;
        return false;
    }
    int where(int code) const {
        if (m_crossed && code == BTN_NORTH) return BTN_WEST;
        if (m_crossed && code == BTN_WEST) return BTN_NORTH;
        return code;
    }
    bool take(int type, int code, int value) {
        if (type == EV_KEY) {
            code = where(code);
            const QString p = part(code);
            if (!p.isEmpty()) m_state[p] = value != 0;
            else if (m_extra.contains(code)) m_extra[code] = value != 0;
            else return false;
            if (value == 1) m_last = label(code);
            return true;
        }
        if (type != EV_ABS) return false;
        const input_absinfo *a = libevdev_get_abs_info(m_dev, code);
        if (!a || a->maximum == a->minimum) return false;
        const double mid = (a->maximum + a->minimum) / 2.0, half = (a->maximum - a->minimum) / 2.0;
        const double centred = qBound(-1.0, (value - mid) / half, 1.0), from0 = qBound(0.0, double(value - a->minimum) / (a->maximum - a->minimum), 1.0);
        switch (code) {
        case ABS_X: m_state[QStringLiteral("lx")] = centred; break;
        case ABS_Y: m_state[QStringLiteral("ly")] = centred; break;
        case ABS_RX: m_state[QStringLiteral("rx")] = centred; break;
        case ABS_RY: m_state[QStringLiteral("ry")] = centred; break;
        case ABS_Z: m_state[QStringLiteral("lt")] = from0; break;
        case ABS_RZ: m_state[QStringLiteral("rt")] = from0; break;
        case ABS_HAT0X: m_state[QStringLiteral("left")] = value < 0; m_state[QStringLiteral("right")] = value > 0; break;
        case ABS_HAT0Y: m_state[QStringLiteral("up")] = value < 0; m_state[QStringLiteral("down")] = value > 0; break;
        default: return false;
        }
        return true;
    }

    QString m_node, m_problem, m_last;
    int m_fd = -1, m_effect = -1;
    bool m_crossed = false;
    libevdev *m_dev = nullptr;
    QSocketNotifier *m_note = nullptr;
    QVariantMap m_state, m_has;
    QMap<int, bool> m_extra;
};

class NosPadsPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterSingletonType<Pads>(uri, 1, 0, "Pads", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Pads; });
        qmlRegisterType<Tester>(uri, 1, 0, "Tester");
    }
};
#include "pads.moc"
