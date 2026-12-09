// What the Settings app needs from the system. Everything goes through the service that owns it; nothing here runs as root.
#include <KConfigGroup>
#include <KSharedConfig>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QFile>
#include <QJsonArray>
#include <QLocale>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QQmlEngine>
#include <QQmlExtensionPlugin>
#include <QRegularExpression>
#include <QStorageInfo>
#include <QSysInfo>
#include <QTimer>
#include <pwd.h>
#include <unistd.h>

// ---------- Screens, through KScreen
class Display : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList screens READ screens NOTIFY changed)
    Q_PROPERTY(bool pending READ pending NOTIFY pendingChanged)
    Q_PROPERTY(int secondsLeft READ secondsLeft NOTIFY pendingChanged)
public:
    Display() {
        m_count.setInterval(1000);
        connect(&m_count, &QTimer::timeout, this, [this] { if (--m_left <= 0) revert(); else Q_EMIT pendingChanged(); });
        reload();
    }
    QVariantList screens() const { return m_screens; }
    bool pending() const { return m_count.isActive(); }
    int secondsLeft() const { return m_left; }
    Q_INVOKABLE void reload() {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p] { parse(p->readAllStandardOutput()); p->deleteLater(); });
        connect(p, &QProcess::errorOccurred, p, &QObject::deleteLater);
        p->start(QStringLiteral("kscreen-doctor"), {QStringLiteral("-j")});
    }
    // Every change must be confirmed, or it goes back. A screen you cannot see is not a screen you can fix.
    Q_INVOKABLE void apply(const QString &screen, const QString &mode, double scale) {
        for (const QVariant &v : std::as_const(m_screens)) {
            const QVariantMap s = v.toMap();
            if (s["name"].toString() != screen) continue;
            if (!pending()) m_old = {screen, s["mode"].toString(), s["scale"].toDouble()};
            run(screen, mode, scale);
            m_left = 15;
            m_count.start();
            Q_EMIT pendingChanged();
        }
    }
    Q_INVOKABLE void keep() { m_count.stop(); Q_EMIT pendingChanged(); }
    Q_INVOKABLE void revert() {
        if (!pending()) return;
        m_count.stop();
        run(m_old.screen, m_old.mode, m_old.scale);
        Q_EMIT pendingChanged();
    }
Q_SIGNALS:
    void changed();
    void pendingChanged();
private:
    struct Old { QString screen, mode; double scale = 1; } m_old;
    void run(const QString &screen, const QString &mode, double scale) {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p] { p->deleteLater(); QTimer::singleShot(400, this, &Display::reload); });
        const QString out = QStringLiteral("output.") + screen;
        p->start(QStringLiteral("kscreen-doctor"), {out + ".mode." + mode, out + ".scale." + QString::number(scale)});
    }
    void parse(const QByteArray &json) {
        QVariantList list;
        const auto outputs = QJsonDocument::fromJson(json).object()["outputs"].toArray();
        for (const auto &o : outputs) {
            const QJsonObject s = o.toObject();
            if (!s["connected"].toBool() || !s["enabled"].toBool()) continue;
            QVariantList modes;
            const auto all = s["modes"].toArray();
            for (const auto &m : all) {
                const QJsonObject mo = m.toObject();
                const QJsonObject size = mo["size"].toObject();
                modes << QVariantMap{{"id", mo["id"].toString()}, {"width", size["width"].toInt()}, {"height", size["height"].toInt()}, {"hz", qRound(mo["refreshRate"].toDouble())}};
            }
            std::stable_sort(modes.begin(), modes.end(), [](const QVariant &a, const QVariant &b) {
                const auto x = a.toMap(), y = b.toMap();
                const int p = x["width"].toInt() * x["height"].toInt(), q = y["width"].toInt() * y["height"].toInt();
                return p != q ? p > q : x["hz"].toInt() > y["hz"].toInt();
            });
            list << QVariantMap{{"name", s["name"].toString()}, {"mode", s["currentModeId"].toString()}, {"scale", s["scale"].toDouble(1)}, {"modes", modes}};
        }
        m_screens = list;
        Q_EMIT changed();
    }
    QVariantList m_screens;
    QTimer m_count;
    int m_left = 0;
};

// ---------- Time zone and clock, through systemd-timedated (asks for an admin password when needed)
class Clock : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString zone READ zone NOTIFY changed)
    Q_PROPERTY(bool automatic READ automatic NOTIFY changed)
    Q_PROPERTY(QStringList zones READ zones NOTIFY changed)
public:
    Clock() {
        QDBusConnection::systemBus().connect(S, P, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this, SLOT(refresh()));
        refresh();
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(QDBusMessage::createMethodCall(S, P, S, QStringLiteral("ListTimezones"))), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] { QDBusPendingReply<QStringList> r = *w; if (!r.isError()) m_zones = r.value(); w->deleteLater(); Q_EMIT changed(); });
    }
    QString zone() const { return m_zone; }
    bool automatic() const { return m_auto; }
    QStringList zones() const { return m_zones; }
    Q_INVOKABLE void setZone(const QString &z) { send(QStringLiteral("SetTimezone"), {z, true}); }
    Q_INVOKABLE void setAutomatic(bool on) { send(QStringLiteral("SetNTP"), {on, true}); }
public Q_SLOTS:
    void refresh() {
        QDBusInterface i(S, P, S, QDBusConnection::systemBus());
        m_zone = i.property("Timezone").toString();
        m_auto = i.property("NTP").toBool();
        Q_EMIT changed();
    }
Q_SIGNALS:
    void changed();
    void failed(const QString &why);
private:
    void send(const QString &method, const QVariantList &args) {
        auto m = QDBusMessage::createMethodCall(S, P, S, method);
        m.setArguments(args);
        m.setInteractiveAuthorizationAllowed(true);
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 120000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
            QDBusPendingReply<> r = *w;
            w->deleteLater();
            if (r.isError()) Q_EMIT failed(r.error().name().contains(QLatin1String("AccessDenied")) || r.error().name().contains(QLatin1String("AuthorizationRequired")) ? QStringLiteral("That needs an admin's OK.") : r.error().message());
            refresh();
        });
    }
    const QString S = QStringLiteral("org.freedesktop.timedate1"), P = QStringLiteral("/org/freedesktop/timedate1");
    QString m_zone;
    bool m_auto = false;
    QStringList m_zones;
};

// ---------- Keyboard layouts and pointers, through KWin
class Input : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList layouts READ layouts NOTIFY changed)
    Q_PROPERTY(QVariantList allLayouts READ allLayouts CONSTANT)
    Q_PROPERTY(bool hasTouchpad READ hasTouchpad NOTIFY changed)
    Q_PROPERTY(double speed READ speed WRITE setSpeed NOTIFY changed)
    Q_PROPERTY(bool naturalScroll READ naturalScroll WRITE setNaturalScroll NOTIFY changed)
    Q_PROPERTY(bool tapToClick READ tapToClick WRITE setTapToClick NOTIFY changed)
    Q_PROPERTY(bool acceleration READ acceleration WRITE setAcceleration NOTIFY changed)
public:
    Input() {
        QFile f(QStringLiteral("/usr/share/X11/xkb/rules/evdev.lst"));
        if (f.open(QIODevice::ReadOnly)) {
            bool in = false;
            const auto lines = QString::fromUtf8(f.readAll()).split('\n');
            for (const QString &l : lines) {
                if (l.startsWith('!')) { in = l.trimmed() == QLatin1String("! layout"); continue; }
                static const QRegularExpression re(QStringLiteral("^\\s+(\\S+)\\s+(.+)$"));
                const auto m = re.match(l);
                if (in && m.hasMatch() && m.captured(1) != QLatin1String("custom")) m_all << QVariantMap{{"id", m.captured(1)}, {"name", m.captured(2)}};
            }
        }
        find();
    }
    QVariantList allLayouts() const { return m_all; }
    QStringList layouts() const {
        KSharedConfig::Ptr c = KSharedConfig::openConfig(QStringLiteral("kxkbrc"));
        c->reparseConfiguration();
        return KConfigGroup(c, QStringLiteral("Layout")).readEntry("LayoutList", QStringList{QStringLiteral("us")});
    }
    Q_INVOKABLE void setLayouts(const QStringList &l) {
        if (l.isEmpty()) return;
        KSharedConfig::Ptr c = KSharedConfig::openConfig(QStringLiteral("kxkbrc"));
        KConfigGroup g(c, QStringLiteral("Layout"));
        g.writeEntry("LayoutList", l, KConfig::Persistent | KConfig::Notify); // KWin listens for the notice
        g.writeEntry("Use", true, KConfig::Persistent | KConfig::Notify);
        c->sync();
        Q_EMIT changed();
    }
    bool hasTouchpad() const { for (const auto &d : m_dev) if (d.touchpad) return true; return false; }
    double speed() const { return get("pointerAcceleration", 0.0).toDouble(); }
    void setSpeed(double v) { set("pointerAcceleration", qBound(-1.0, v, 1.0)); }
    bool naturalScroll() const { return get("naturalScroll", false).toBool(); }
    void setNaturalScroll(bool v) { set("naturalScroll", v); }
    bool tapToClick() const { return get("tapToClick", false, true).toBool(); }
    void setTapToClick(bool v) { set("tapToClick", v, true); }
    // Mouse acceleration: on, the pointer goes further when the mouse moves fast. Mice only; touchpads keep theirs.
    bool acceleration() const {
        for (const auto &d : m_dev) {
            if (d.touchpad) continue;
            QDBusInterface i(QStringLiteral("org.kde.KWin"), d.path, QStringLiteral("org.kde.KWin.InputDevice"), QDBusConnection::sessionBus());
            if (!i.property("supportsPointerAccelerationProfileFlat").toBool()) continue; // tablets and the like have none
            return !i.property("pointerAccelerationProfileFlat").toBool();
        }
        return true;
    }
    void setAcceleration(bool on) {
        for (const auto &d : std::as_const(m_dev)) {
            if (d.touchpad) continue;
            QDBusInterface i(QStringLiteral("org.kde.KWin"), d.path, QStringLiteral("org.kde.KWin.InputDevice"), QDBusConnection::sessionBus());
            if (!i.property("supportsPointerAccelerationProfileFlat").toBool()) continue;
            i.setProperty("pointerAccelerationProfileFlat", !on); // false gives the normal (adaptive) one; KWin remembers it
        }
        Q_EMIT changed();
    }
Q_SIGNALS:
    void changed();
private:
    struct Dev { QString path; bool touchpad; };
    void find() {
        QDBusInterface mgr(QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/InputDevice"), QStringLiteral("org.kde.KWin.InputDeviceManager"), QDBusConnection::sessionBus());
        const QStringList names = mgr.property("devicesSysNames").toStringList();
        for (const QString &n : names) {
            const QString path = QStringLiteral("/org/kde/KWin/InputDevice/") + n;
            QDBusInterface d(QStringLiteral("org.kde.KWin"), path, QStringLiteral("org.kde.KWin.InputDevice"), QDBusConnection::sessionBus());
            if (d.property("pointer").toBool()) m_dev << Dev{path, d.property("touchpad").toBool()};
        }
    }
    QVariant get(const char *prop, const QVariant &fallback, bool touchpad = false) const {
        for (const auto &d : m_dev) {
            if (touchpad && !d.touchpad) continue;
            QDBusInterface i(QStringLiteral("org.kde.KWin"), d.path, QStringLiteral("org.kde.KWin.InputDevice"), QDBusConnection::sessionBus());
            const QVariant v = i.property(prop);
            if (v.isValid()) return v;
        }
        return fallback;
    }
    void set(const char *prop, const QVariant &v, bool touchpad = false) {
        for (const auto &d : std::as_const(m_dev)) {
            if (touchpad && !d.touchpad) continue;
            QDBusInterface i(QStringLiteral("org.kde.KWin"), d.path, QStringLiteral("org.kde.KWin.InputDevice"), QDBusConnection::sessionBus());
            i.setProperty(prop, v); // KWin remembers it
        }
        Q_EMIT changed();
    }
    QVariantList m_all;
    QList<Dev> m_dev;
};

// ---------- Locking, through KWin's screen locker
class Lock : public QObject {
    Q_OBJECT
    Q_PROPERTY(int minutes READ minutes WRITE setMinutes NOTIFY changed)   // 0 means never
    Q_PROPERTY(bool onSleep READ onSleep WRITE setOnSleep NOTIFY changed)
public:
    int minutes() const { auto g = group(); return g.readEntry("Autolock", true) ? g.readEntry("Timeout", 10) : 0; }
    bool onSleep() const { return group().readEntry("LockOnResume", true); }
    void setMinutes(int m) { auto g = group(); g.writeEntry("Autolock", m > 0); if (m > 0) g.writeEntry("Timeout", m); save(g); }
    void setOnSleep(bool on) { auto g = group(); g.writeEntry("LockOnResume", on); save(g); }
Q_SIGNALS:
    void changed();
private:
    static KConfigGroup group() { auto c = KSharedConfig::openConfig(QStringLiteral("kscreenlockerrc")); c->reparseConfiguration(); return KConfigGroup(c, QStringLiteral("Daemon")); }
    void save(KConfigGroup &g) {
        g.sync();
        QDBusConnection::sessionBus().send(QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"), QStringLiteral("org.kde.screensaver"), QStringLiteral("configure")));
        Q_EMIT changed();
    }
};

// ---------- Changing your own password, by answering passwd's questions
class Password : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    bool busy() const { return m_p; }
    Q_INVOKABLE void change(const QString &current, const QString &fresh) {
        if (m_p) return;
        if (fresh.isEmpty() || fresh.contains('\n') || current.contains('\n')) { Q_EMIT done(false, QStringLiteral("Type a new password first.")); return; }
        m_p = new QProcess(this);
        m_said.clear();
        m_asked = 0;
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
        m_p->setProcessEnvironment(env);
        m_p->setProcessChannelMode(QProcess::MergedChannels);
        // Answer only what is asked, when it is asked. Passwords go through the pipe, never on a command line.
        connect(m_p, &QProcess::readyReadStandardOutput, this, [this, current, fresh] {
            m_said += QString::fromUtf8(m_p->readAllStandardOutput());
            static const QRegularExpression prompt(QStringLiteral("(Current|New|Retype new|Retype)[^\\n:]*password:\\s*"), QRegularExpression::CaseInsensitiveOption);
            auto it = prompt.globalMatch(m_said);
            int n = 0;
            while (it.hasNext()) {
                const QString kind = it.next().captured(1);
                if (++n <= m_asked) continue;
                m_asked = n;
                m_p->write((kind.compare(QLatin1String("Current"), Qt::CaseInsensitive) == 0 ? current : fresh).toUtf8() + '\n');
            }
        });
        connect(m_p, &QProcess::finished, this, [this](int code, QProcess::ExitStatus st) {
            m_said += QString::fromUtf8(m_p->readAllStandardOutput());
            const bool ok = st == QProcess::NormalExit && code == 0;
            QString why;
            if (!ok) {
                if (m_said.contains(QLatin1String("Authentication token manipulation")) || m_said.contains(QLatin1String("Authentication failure")) || m_said.contains(QLatin1String("password unchanged")) ) why = QStringLiteral("That didn't work. Check your current password.");
                const auto bad = QRegularExpression(QStringLiteral("(BAD PASSWORD: |You must choose )([^\\n]+)")).match(m_said);
                if (bad.hasMatch()) why = QStringLiteral("Pick a stronger one: ") + bad.captured(2);
                if (m_said.contains(QLatin1String("shorter")) || m_said.contains(QLatin1String("longer password"))) why = QStringLiteral("Pick a longer one.");
                if (why.isEmpty()) why = QStringLiteral("That didn't work.");
            }
            m_said.fill('x');
            m_p->deleteLater();
            m_p = nullptr;
            Q_EMIT busyChanged();
            Q_EMIT done(ok, ok ? QStringLiteral("Password changed.") : why);
        });
        connect(m_p, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
            if (e != QProcess::FailedToStart || !m_p) return;
            m_p->deleteLater(); m_p = nullptr; Q_EMIT busyChanged(); Q_EMIT done(false, QStringLiteral("That didn't work."));
        });
        m_p->start(QStringLiteral("passwd"), {});
        QTimer::singleShot(20000, m_p, [p = m_p] { p->kill(); });
        Q_EMIT busyChanged();
    }
Q_SIGNALS:
    void busyChanged();
    void done(bool ok, const QString &text);
private:
    QProcess *m_p = nullptr;
    QString m_said;
    int m_asked = 0;
};

// ---------- Everyone who can sign in. /usr/lib/nos/people does the work; changes go through pkexec.
class People : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY listChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString me READ me CONSTANT)
public:
    People() { reload(); }
    QVariantList list() const { return m_list; }
    bool busy() const { return m_p; }
    QString me() const { return QString::fromLocal8Bit(qgetenv("USER")); }
    Q_INVOKABLE void reload() {
        QProcess p;
        p.start(QString::fromLatin1(HELPER), {QStringLiteral("list")});
        p.waitForFinished(5000);
        m_list = QJsonDocument::fromJson(p.readAllStandardOutput()).array().toVariantList();
        Q_EMIT listChanged();
    }
    Q_INVOKABLE void add(const QString &name, const QString &password, bool admin) { run({QStringLiteral("add"), name, admin ? QStringLiteral("1") : QStringLiteral("0")}, password); }
    Q_INVOKABLE void remove(const QString &user) { run({QStringLiteral("remove"), user}); }
    Q_INVOKABLE void setAdmin(const QString &user, bool on) { run({QStringLiteral("admin"), user, on ? QStringLiteral("1") : QStringLiteral("0")}); }
    Q_INVOKABLE void setPassword(const QString &user, const QString &password) { run({QStringLiteral("password"), user}, password); }
Q_SIGNALS:
    void listChanged();
    void busyChanged();
    void done(bool ok, const QString &text);
private:
    static constexpr const char *HELPER = "/usr/lib/nos/people";
    void run(QStringList args, const QString &secret = {}) {
        if (m_p) return;
        if (secret.contains('\n')) { Q_EMIT done(false, QStringLiteral("Passwords can't have line breaks.")); return; }
        m_p = new QProcess(this);
        connect(m_p, &QProcess::finished, this, [this](int code, QProcess::ExitStatus st) {
            const QStringList lines = QString::fromUtf8(m_p->readAllStandardOutput()).trimmed().split('\n');
            const bool ok = st == QProcess::NormalExit && code == 0;
            // 126 and 127: pkexec was turned away (wrong password or cancelled).
            QString text = code == 126 || code == 127 ? QString() : lines.last();
            if (!ok && text.isEmpty() && code != 126) text = QStringLiteral("That didn't work.");
            m_p->deleteLater();
            m_p = nullptr;
            Q_EMIT busyChanged();
            reload();
            Q_EMIT done(ok, text);
        });
        connect(m_p, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
            if (e != QProcess::FailedToStart || !m_p) return;
            m_p->deleteLater(); m_p = nullptr; Q_EMIT busyChanged(); Q_EMIT done(false, QStringLiteral("That didn't work."));
        });
        args.prepend(QString::fromLatin1(HELPER));
        m_p->start(QStringLiteral("pkexec"), args);
        // The password goes through the pipe, never on a command line.
        if (!secret.isEmpty()) m_p->write(secret.toUtf8() + '\n');
        m_p->closeWriteChannel();
        Q_EMIT busyChanged();
    }
    QVariantList m_list;
    QProcess *m_p = nullptr;
};

// ---------- About this computer
class About : public QObject {
    Q_OBJECT
public:
    Q_INVOKABLE QVariantList rows() const {
        const QStorageInfo root = QStorageInfo::root();
        auto size = [](qint64 b) { return QLocale().formattedDataSize(b, 1, QLocale::DataSizeSIFormat); };
        QVariantList r;
        auto add = [&](const char *k, const QString &v) { if (!v.isEmpty()) r << QVariantMap{{"name", QString::fromLatin1(k)}, {"value", v}}; };
        add("Version", QSysInfo::prettyProductName());
        add("Kernel", QSysInfo::kernelVersion());
        add("Processor", grab("/proc/cpuinfo", "model name\\s*:\\s*(.+)"));
        add("Memory", size(grab("/proc/meminfo", "MemTotal:\\s*(\\d+)").toLongLong() * 1024));
        add("Storage", size(root.bytesAvailable()) + QStringLiteral(" free of ") + size(root.bytesTotal()));
        add("Computer name", QSysInfo::machineHostName());
        if (const passwd *p = getpwuid(getuid())) add("Account", QString::fromLocal8Bit(p->pw_name));
        return r;
    }
private:
    static QString grab(const char *file, const char *re) {
        QFile f(QString::fromLatin1(file));
        if (!f.open(QIODevice::ReadOnly)) return {};
        const auto m = QRegularExpression(QString::fromLatin1(re)).match(QString::fromUtf8(f.readAll()));
        return m.captured(1).trimmed();
    }
};

// ---------- Accessibility: KWin's own pointer size, color filter and keyboard help, and the screen reader (Orca)
class Access : public QObject {
    Q_OBJECT
    Q_PROPERTY(int pointer READ pointer WRITE setPointer NOTIFY changed)        // pointer size in pixels
    Q_PROPERTY(int filter READ filter WRITE setFilter NOTIFY changed)           // 0 off, 1 red and green, 2 blue and yellow
    Q_PROPERTY(bool sticky READ sticky WRITE setSticky NOTIFY changed)
    Q_PROPERTY(bool slow READ slow WRITE setSlow NOTIFY changed)
    Q_PROPERTY(bool bounce READ bounce WRITE setBounce NOTIFY changed)
    Q_PROPERTY(bool reader READ reader WRITE setReader NOTIFY changed)
    Q_PROPERTY(bool hasReader READ hasReader CONSTANT)
public:
    Access() {
        // Super+Alt+S turns the reader on and off from anywhere, so look again now and then while the page is open.
        m_poll.setInterval(1500);
        connect(&m_poll, &QTimer::timeout, this, [this] { const bool r = readReader(); if (r != m_reader) { m_reader = r; Q_EMIT changed(); } });
        m_reader = readReader();
        m_poll.start();
    }
    int pointer() const { return group(QStringLiteral("kcminputrc"), QStringLiteral("Mouse")).readEntry("cursorSize", 24); }
    void setPointer(int size) {
        auto g = group(QStringLiteral("kcminputrc"), QStringLiteral("Mouse"));
        g.writeEntry("cursorSize", size, KConfig::Persistent | KConfig::Notify);
        g.sync();
        // KWin reads the pointer again when told the cursor changed (KGlobalSettings' CursorChanged is 5).
        QDBusMessage notice = QDBusMessage::createSignal(QStringLiteral("/KGlobalSettings"), QStringLiteral("org.kde.KGlobalSettings"), QStringLiteral("notifyChange"));
        notice << 5 << 0;
        QDBusConnection::sessionBus().send(notice);
        QProcess::startDetached(QStringLiteral("gsettings"), {QStringLiteral("set"), QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("cursor-size"), QString::number(size)});
        Q_EMIT changed();
    }
    int filter() const {
        if (!group(QStringLiteral("kwinrc"), QStringLiteral("Plugins")).readEntry("colorblindnesscorrectionEnabled", false)) return 0;
        return group(QStringLiteral("kwinrc"), QStringLiteral("Effect-colorblindnesscorrection")).readEntry("Mode", 0) == 2 ? 2 : 1;
    }
    void setFilter(int f) {
        auto plugins = group(QStringLiteral("kwinrc"), QStringLiteral("Plugins"));
        plugins.writeEntry("colorblindnesscorrectionEnabled", f > 0);
        plugins.sync();
        if (f > 0) {
            // KWin's modes: 0 for red that looks dark, 1 for green that looks dull (the most common), 2 for blue and yellow.
            auto mode = group(QStringLiteral("kwinrc"), QStringLiteral("Effect-colorblindnesscorrection"));
            mode.writeEntry("Mode", f == 2 ? 2 : 1);
            mode.sync();
        }
        // Unload first, so a change of mode is read again.
        effects(QStringLiteral("unloadEffect"));
        if (f > 0) effects(QStringLiteral("loadEffect"));
        Q_EMIT changed();
    }
    bool sticky() const { return keys().readEntry("StickyKeys", false); }
    void setSticky(bool on) { setKey("StickyKeys", on); }
    bool slow() const { return keys().readEntry("SlowKeys", false); }
    void setSlow(bool on) { setKey("SlowKeys", on); }
    bool bounce() const { return keys().readEntry("BounceKeys", false); }
    void setBounce(bool on) { setKey("BounceKeys", on); }
    bool hasReader() const { return QFile::exists(QStringLiteral("/usr/bin/orca")); }
    bool reader() const { return m_reader; }
    void setReader(bool on) {
        QProcess::execute(QStringLiteral("/usr/lib/nos/screen-reader"), {on ? QStringLiteral("on") : QStringLiteral("off")});
        m_reader = on;
        Q_EMIT changed();
    }
Q_SIGNALS:
    void changed();
private:
    static KConfigGroup group(const QString &file, const QString &name) {
        auto c = KSharedConfig::openConfig(file);
        c->reparseConfiguration();
        return KConfigGroup(c, name);
    }
    static KConfigGroup keys() { return group(QStringLiteral("kaccessrc"), QStringLiteral("Keyboard")); }
    void setKey(const char *key, bool on) {
        auto g = keys();
        g.writeEntry(key, on, KConfig::Persistent | KConfig::Notify); // KWin's keyboard plugins listen for the notice
        g.sync();
        Q_EMIT changed();
    }
    static void effects(const QString &call) {
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Effects"), QStringLiteral("org.kde.kwin.Effects"), call);
        m << QStringLiteral("colorblindnesscorrection");
        QDBusConnection::sessionBus().call(m);
    }
    static bool readReader() {
        QProcess p;
        p.start(QStringLiteral("gsettings"), {QStringLiteral("get"), QStringLiteral("org.gnome.desktop.a11y.applications"), QStringLiteral("screen-reader-enabled")});
        return p.waitForFinished(1000) && p.readAllStandardOutput().trimmed() == "true";
    }
    bool m_reader = false;
    QTimer m_poll;
};

class NosSystemPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
    template <typename T> static void one(const char *uri, const char *name) {
        qmlRegisterSingletonType<T>(uri, 1, 0, name, [](QQmlEngine *, QJSEngine *) -> QObject * { return new T; });
    }
public:
    void registerTypes(const char *uri) override {
        one<Display>(uri, "Display");
        one<Clock>(uri, "Clock");
        one<Input>(uri, "Input");
        one<Lock>(uri, "Lock");
        one<Password>(uri, "Password");
        one<People>(uri, "People");
        one<About>(uri, "About");
        one<Access>(uri, "Access");
    }
};
#include "system.moc"
