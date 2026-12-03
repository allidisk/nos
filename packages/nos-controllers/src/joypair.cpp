// nos-joypair: joins a left and a right Joy-Con into one controller, for every pair saved in Controller Setup
// (~/.config/nos/controllers.json). While joined, the two are held (grabbed) so games see only the joined one.
// It shows up under the name joycond uses, so SDL, Steam and emulators treat it as the pair it is.
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QTimer>
#include <algorithm>
#include <cstdio>
#include <fcntl.h>
#include <libevdev/libevdev-uinput.h>
#include <libevdev/libevdev.h>
#include <libudev.h>
#include <unistd.h>

static QString configFile() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/nos/controllers.json");
}

struct Side {
    int fd = -1;
    libevdev *dev = nullptr;
    QSocketNotifier *note = nullptr;
};

struct Joined {
    QString left, right;
    Side l, r;
    libevdev *shape = nullptr;
    libevdev_uinput *out = nullptr;
};

class Joiner : public QObject {
public:
    Joiner() {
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
        connect(&m_soon, &QTimer::timeout, this, &Joiner::look);
        QDir().mkpath(QFileInfo(configFile()).path());
        m_watch.addPath(QFileInfo(configFile()).path());
        connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_soon.start(); });
        look();
    }
    ~Joiner() override {
        for (Joined *j : std::as_const(m_on)) stop(j);
        m_on.clear();
        tell();
        udev_monitor_unref(m_mon);
        udev_unref(m_udev);
    }

private:
    // Joy-Con present now, by their address, each with its event device.
    QHash<QString, QString> present() const {
        QHash<QString, QString> r;
        udev_enumerate *e = udev_enumerate_new(m_udev);
        udev_enumerate_add_match_subsystem(e, "input");
        udev_enumerate_add_match_sysname(e, "event*");
        udev_enumerate_scan_devices(e);
        udev_list_entry *it;
        udev_list_entry_foreach(it, udev_enumerate_get_list_entry(e)) {
            udev_device *d = udev_device_new_from_syspath(m_udev, udev_list_entry_get_name(it));
            if (!d) continue;
            udev_device *in = udev_device_get_parent_with_subsystem_devtype(d, "input", nullptr);
            const char *node = udev_device_get_devnode(d);
            if (in && node) {
                const QString name = QString::fromUtf8(udev_device_get_sysattr_value(in, "name"));
                if (name.contains(QLatin1String("Joy-Con")) && !name.contains(QLatin1String("IMU")) && !name.contains(QLatin1String("Combined")))
                {
                    QString id = QString::fromUtf8(udev_device_get_sysattr_value(in, "uniq")).trimmed().toLower();
                    if (id.isEmpty()) id = QString::fromUtf8(udev_device_get_sysattr_value(in, "phys")).trimmed().toLower();
                    if (id.isEmpty()) id = QString::fromUtf8(node);
                    r[id] = QString::fromUtf8(node);
                }
            }
            udev_device_unref(d);
        }
        udev_enumerate_unref(e);
        return r;
    }

    void look() {
        QFile f(configFile());
        QList<QPair<QString, QString>> wanted;
        if (f.open(QIODevice::ReadOnly))
            for (const QJsonValue &v : QJsonDocument::fromJson(f.readAll()).object()[QStringLiteral("pairs")].toArray())
                wanted << qMakePair(v[QStringLiteral("left")].toString().toLower(), v[QStringLiteral("right")].toString().toLower());
        // Pairs taken apart in Controller Setup let go of their two at once.
        for (int i = m_on.size() - 1; i >= 0; --i)
            if (!wanted.contains(qMakePair(m_on[i]->left, m_on[i]->right))) stop(m_on.takeAt(i));
        const auto here = present();
        for (const auto &[left, right] : wanted) {
            const bool running = std::any_of(m_on.cbegin(), m_on.cend(), [&](Joined *j) { return j->left == left; });
            if (!running && here.contains(left) && here.contains(right)) start(left, right, here[left], here[right]);
        }
        tell();
    }

    // Which pairs are joined right now, and as which device: Controller Setup reads this. uinput keeps no
    // address or path of ours on the joined device, so this is how it is told apart.
    void tell() const {
        QJsonArray list;
        for (const Joined *j : m_on)
            list << QJsonObject{{QStringLiteral("left"), j->left}, {QStringLiteral("right"), j->right},
                                {QStringLiteral("node"), QString::fromUtf8(libevdev_uinput_get_devnode(j->out) ?: "")}};
        QFile f(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/nos-joypair.json"));
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(QJsonDocument(QJsonObject{{QStringLiteral("joined"), list}}).toJson());
    }

    static bool openSide(Side &s, const QString &node) {
        s.fd = ::open(node.toLocal8Bit().constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC);
        if (s.fd < 0) return false;
        if (libevdev_new_from_fd(s.fd, &s.dev) < 0) return false;
        return libevdev_grab(s.dev, LIBEVDEV_GRAB) == 0;
    }
    static void closeSide(Side &s) {
        delete s.note;
        s.note = nullptr;
        if (s.dev) { libevdev_grab(s.dev, LIBEVDEV_UNGRAB); libevdev_free(s.dev); }
        s.dev = nullptr;
        if (s.fd >= 0) ::close(s.fd);
        s.fd = -1;
    }

    void start(const QString &left, const QString &right, const QString &lnode, const QString &rnode) {
        auto *j = new Joined{left, right, {}, {}, nullptr, nullptr};
        if (!openSide(j->l, lnode) || !openSide(j->r, rnode)) {
            std::fprintf(stderr, "nos-joypair: can't hold %s and %s\n", qPrintable(lnode), qPrintable(rnode));
            stop(j);
            return;
        }
        // One device with every button and stick of both.
        j->shape = libevdev_new();
        libevdev_set_name(j->shape, "Nintendo Switch Combined Joy-Cons");
        libevdev_set_id_bustype(j->shape, BUS_VIRTUAL);
        libevdev_set_id_vendor(j->shape, 0x057e);
        libevdev_set_id_product(j->shape, 0x2008);
        libevdev_set_id_version(j->shape, 1);
        for (libevdev *from : {j->l.dev, j->r.dev}) {
            for (int c = 0; c <= KEY_MAX; ++c)
                if (libevdev_has_event_code(from, EV_KEY, c)) libevdev_enable_event_code(j->shape, EV_KEY, c, nullptr);
            for (int c = 0; c <= ABS_MAX; ++c)
                if (libevdev_has_event_code(from, EV_ABS, c)) libevdev_enable_event_code(j->shape, EV_ABS, c, libevdev_get_abs_info(from, c));
        }
        if (libevdev_uinput_create_from_device(j->shape, LIBEVDEV_UINPUT_OPEN_MANAGED, &j->out) < 0) {
            std::fprintf(stderr, "nos-joypair: can't make the joined controller (is /dev/uinput open to this user?)\n");
            stop(j);
            return;
        }
        for (Side *s : {&j->l, &j->r}) {
            s->note = new QSocketNotifier(s->fd, QSocketNotifier::Read, this);
            connect(s->note, &QSocketNotifier::activated, this, [this, j, s] { pass(j, *s); });
        }
        m_on << j;
        tell();
        std::fprintf(stderr, "nos-joypair: joined %s and %s\n", qPrintable(left), qPrintable(right));
    }
    void stop(Joined *j) {
        closeSide(j->l);
        closeSide(j->r);
        if (j->out) libevdev_uinput_destroy(j->out);
        if (j->shape) libevdev_free(j->shape);
        delete j;
    }

    void pass(Joined *j, Side &s) {
        if (!m_on.contains(j)) return;   // already letting go
        input_event ev;
        int rc;
        while ((rc = libevdev_next_event(s.dev, LIBEVDEV_READ_FLAG_NORMAL, &ev)) >= 0) {
            if (rc == LIBEVDEV_READ_STATUS_SYNC) {
                while (libevdev_next_event(s.dev, LIBEVDEV_READ_FLAG_SYNC, &ev) == LIBEVDEV_READ_STATUS_SYNC)
                    libevdev_uinput_write_event(j->out, ev.type, ev.code, ev.value);
                continue;
            }
            if (ev.type == EV_KEY || ev.type == EV_ABS || (ev.type == EV_SYN && ev.code == SYN_REPORT))
                libevdev_uinput_write_event(j->out, ev.type, ev.code, ev.value);
        }
        if (rc == -ENODEV) {
            // One of the two went away (off, or out of range): let go of the other too. It joins again when both are back.
            m_on.removeOne(j);
            tell();
            QTimer::singleShot(0, this, [this, j] { stop(j); });
        }
    }

    udev *m_udev = nullptr;
    udev_monitor *m_mon = nullptr;
    QTimer m_soon;
    QFileSystemWatcher m_watch;
    QList<Joined *> m_on;
};

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-joypair"));
    Joiner joiner;
    return app.exec();
}
