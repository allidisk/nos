#include "meter.h"
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStandardPaths>
#include <algorithm>
#include <csignal>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>

static const int Kept = 60;   // seconds of history in the charts

static QByteArray slurp(const QString &path, qint64 most = 1 << 20) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return f.read(most);
}
static QString text(const QString &path) { return QString::fromUtf8(slurp(path, 4096)).trimmed(); }
static qint64 number(const QString &path, qint64 otherwise = -1) {
    bool ok = false;
    const qint64 n = text(path).toLongLong(&ok);
    return ok ? n : otherwise;
}

Meter::Meter() {
    m_me = getuid();
    m_hz = qMax(1L, sysconf(_SC_CLK_TCK));
    m_cores = qMax(1L, sysconf(_SC_NPROCESSORS_ONLN));
    m_page = qMax(1L, sysconf(_SC_PAGESIZE));
    for (const QString &l : QString::fromUtf8(slurp(QStringLiteral("/proc/cpuinfo"), 1 << 16)).split(u'\n'))
        if (l.startsWith(QLatin1String("model name"))) { m_cpuName = l.section(u':', 1).trimmed(); break; }
    m_cpuName.replace(QRegularExpression(QStringLiteral("\\s*\\((R|TM)\\)|\\s+(\\d+-Core|Processor|CPU)\\b.*$")), QString());
    // The processor's own temperature sensor, if there is one we know.
    for (const QFileInfo &h : QDir(QStringLiteral("/sys/class/hwmon")).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString n = text(h.filePath() + QStringLiteral("/name"));
        if (n == QLatin1String("k10temp") || n == QLatin1String("coretemp") || n == QLatin1String("zenpower")) { m_cpuTemp = h.filePath() + QStringLiteral("/temp1_input"); break; }
    }
    findGpus();
    connect(&m_nvidia, &QProcess::finished, this, [this] {
        // index, pci.bus_id, utilization.gpu, memory.used, memory.total, temperature.gpu (MiB, °C)
        for (const QString &l : QString::fromUtf8(m_nvidia.readAllStandardOutput()).split(u'\n')) {
            const QStringList f = l.split(u',');
            if (f.size() < 5) continue;
            const QString bus = f[0].trimmed().toLower().right(12);
            m_nvidiaNow[bus] = {{QStringLiteral("busy"), f[1].trimmed().toDouble() / 100}, {QStringLiteral("used"), f[2].trimmed().toDouble() * 1048576},
                                {QStringLiteral("total"), f[3].trimmed().toDouble() * 1048576}, {QStringLiteral("temp"), f[4].trimmed().toDouble()}};
        }
    });
    m_tick.setInterval(1000);
    connect(&m_tick, &QTimer::timeout, this, &Meter::tick);
    m_list.setInterval(2000);
    connect(&m_list, &QTimer::timeout, this, &Meter::list);
    tick();
    list();
    m_tick.start();
    m_list.start();
}

void Meter::push(QList<double> &h, double v) {
    h << v;
    while (h.size() > Kept) h.removeFirst();
}
QVariantList Meter::asList(const QList<double> &h) {
    QVariantList r;
    r.reserve(h.size());
    for (double v : h) r << v;
    return r;
}

void Meter::tick() {
    m_uptime = int(text(QStringLiteral("/proc/uptime")).section(u' ', 0, 0).toDouble());
    readCpu();
    readMemory();
    readGpus();
    readDisks();
    readNetwork();
    Q_EMIT ticked();
}

void Meter::readCpu() {
    QList<quint64> busy, all;
    for (const QByteArray &l : slurp(QStringLiteral("/proc/stat"), 1 << 16).split('\n')) {
        if (!l.startsWith("cpu")) break;
        const QList<QByteArray> f = l.simplified().split(' ');
        if (f.size() < 8) continue;
        quint64 total = 0;
        for (int i = 1; i < qMin<qsizetype>(f.size(), 9); ++i) total += f[i].toULongLong();   // user..steal, not guest (already in user)
        const quint64 idle = f[4].toULongLong() + f[5].toULongLong();
        busy << total - idle;
        all << total;
    }
    QVariantList cores;
    double whole = 0;
    for (int i = 0; i < all.size(); ++i) {
        double use = 0;
        if (i < m_cpuAll.size() && all[i] > m_cpuAll[i]) use = qBound(0.0, double(busy[i] - m_cpuBusy[i]) / double(all[i] - m_cpuAll[i]), 1.0);
        if (i == 0) whole = use;
        else cores << use;
    }
    m_cpuBusy = busy;
    m_cpuAll = all;
    push(m_cpuHistory, whole);
    m_cpu = {{QStringLiteral("use"), whole}, {QStringLiteral("cores"), cores}, {QStringLiteral("name"), m_cpuName}, {QStringLiteral("history"), asList(m_cpuHistory)},
             {QStringLiteral("temp"), m_cpuTemp.isEmpty() ? -1.0 : number(m_cpuTemp, -1000) / 1000.0}};
}

void Meter::readMemory() {
    QHash<QByteArray, qint64> m;
    for (const QByteArray &l : slurp(QStringLiteral("/proc/meminfo"), 1 << 14).split('\n')) {
        const int c = l.indexOf(':');
        if (c > 0) m[l.left(c)] = l.mid(c + 1).simplified().split(' ').value(0).toLongLong() * 1024;
    }
    const qint64 total = m.value("MemTotal"), used = total - m.value("MemAvailable");
    push(m_memHistory, total ? double(used) / total : 0);
    m_memory = {{QStringLiteral("total"), double(total)}, {QStringLiteral("used"), double(used)}, {QStringLiteral("history"), asList(m_memHistory)},
                {QStringLiteral("swapTotal"), double(m.value("SwapTotal"))}, {QStringLiteral("swapUsed"), double(m.value("SwapTotal") - m.value("SwapFree"))}};
}

void Meter::findGpus() {
    for (const QFileInfo &c : QDir(QStringLiteral("/sys/class/drm")).entryInfoList({QStringLiteral("card*")}, QDir::Dirs | QDir::System)) {
        if (c.fileName().contains(u'-')) continue;          // card0-HDMI-A-1 and so on are its screens
        const QString dev = c.filePath() + QStringLiteral("/device");
        if (!text(dev + QStringLiteral("/class")).startsWith(QLatin1String("0x03"))) continue;
        GpuCard g;
        g.path = dev;
        g.vendor = text(dev + QStringLiteral("/vendor"));
        const QString bus = QFileInfo(dev).canonicalFilePath().section(u'/', -1);
        QProcess p;
        p.start(QStringLiteral("lspci"), {QStringLiteral("-mm"), QStringLiteral("-s"), bus});
        p.waitForFinished(2000);
        static const QRegularExpression quoted(QStringLiteral("\"([^\"]*)\""));
        QStringList q;
        for (auto it = quoted.globalMatch(QString::fromUtf8(p.readAllStandardOutput())); it.hasNext();) q << it.next().captured(1);
        const QString maker = g.vendor == QLatin1String("0x10de") ? QStringLiteral("NVIDIA") : g.vendor == QLatin1String("0x1002") ? QStringLiteral("AMD")
                            : g.vendor == QLatin1String("0x8086") ? QStringLiteral("Intel") : q.value(1).section(u' ', 0, 0);
        QString name = q.value(2);
        static const QRegularExpression bracket(QStringLiteral("\\[([^\\]]+)\\]\\s*$"));
        if (const auto m = bracket.match(name); m.hasMatch()) name = m.captured(1);
        if (!name.startsWith(maker)) name = maker + u' ' + name;
        g.name = name.trimmed().isEmpty() ? QStringLiteral("Graphics") : name.trimmed();
        m_cards << g;
    }
}

void Meter::readGpus() {
    if (std::any_of(m_cards.cbegin(), m_cards.cend(), [](const GpuCard &g) { return g.vendor == QLatin1String("0x10de"); })
        && m_nvidia.state() == QProcess::NotRunning && !QStandardPaths::findExecutable(QStringLiteral("nvidia-smi")).isEmpty())
        m_nvidia.start(QStringLiteral("nvidia-smi"), {QStringLiteral("--query-gpu=pci.bus_id,utilization.gpu,memory.used,memory.total,temperature.gpu"), QStringLiteral("--format=csv,noheader,nounits")});
    QVariantList out;
    for (GpuCard &g : m_cards) {
        double busy = -1, used = -1, total = -1, temp = -1;
        if (g.vendor == QLatin1String("0x1002")) {
            busy = number(g.path + QStringLiteral("/gpu_busy_percent")) / 100.0;
            used = number(g.path + QStringLiteral("/mem_info_vram_used"));
            total = number(g.path + QStringLiteral("/mem_info_vram_total"));
            for (const QFileInfo &h : QDir(g.path + QStringLiteral("/hwmon")).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) { temp = number(h.filePath() + QStringLiteral("/temp1_input"), -1000) / 1000.0; break; }
        } else if (g.vendor == QLatin1String("0x10de")) {
            const QVariantMap n = m_nvidiaNow.value(QFileInfo(g.path).canonicalFilePath().section(u'/', -1).toLower().right(12));
            if (!n.isEmpty()) { busy = n[QStringLiteral("busy")].toDouble(); used = n[QStringLiteral("used")].toDouble(); total = n[QStringLiteral("total")].toDouble(); temp = n[QStringLiteral("temp")].toDouble(); }
        }
        if (busy < 0) busy = -1;
        push(g.history, qMax(0.0, busy));
        out << QVariantMap{{QStringLiteral("name"), g.name}, {QStringLiteral("busy"), busy}, {QStringLiteral("used"), used}, {QStringLiteral("total"), total},
                           {QStringLiteral("temp"), temp}, {QStringLiteral("history"), busy < 0 ? QVariantList() : asList(g.history)}};
    }
    m_gpus = out;
}

void Meter::readDisks() {
    static const QRegularExpression whole(QStringLiteral("^(sd[a-z]+|nvme\\d+n\\d+|vd[a-z]+|mmcblk\\d+|xvd[a-z]+)$"));
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const double secs = m_diskAt ? qMax(0.2, (now - m_diskAt) / 1000.0) : 1;
    // Space: each disk's partitions that are in use, once each, by where they are.
    QHash<QString, QVariantList> spaces;
    QSet<QString> seen;
    for (const QByteArray &l : slurp(QStringLiteral("/proc/mounts"), 1 << 16).split('\n')) {
        const QList<QByteArray> f = l.split(' ');
        if (f.size() < 3 || !f[0].startsWith("/dev/")) continue;
        const QString dev = QFileInfo(QString::fromUtf8(f[0])).canonicalFilePath(), at = QString::fromUtf8(f[1]).replace(QLatin1String("\\040"), QLatin1String(" "));
        if (seen.contains(dev) || at == QLatin1String("/boot") || at == QLatin1String("/efi") || at.startsWith(QLatin1String("/boot/"))) continue;
        seen.insert(dev);
        struct statvfs v{};
        if (statvfs(f[1].constData(), &v) != 0 || !v.f_blocks) continue;
        // The disk a partition is on is the folder above it in /sys/class/block.
        const QString part = dev.section(u'/', -1);
        QString disk = QFileInfo(QStringLiteral("/sys/class/block/") + part).canonicalFilePath().section(u'/', -2, -2);
        if (!whole.match(disk).hasMatch()) disk = part;
        const double total = double(v.f_blocks) * v.f_frsize, free = double(v.f_bavail) * v.f_frsize;
        spaces[disk] << QVariantMap{{QStringLiteral("at"), at == QLatin1String("/") ? QStringLiteral("nOS") : at.section(u'/', -1)},
                                    {QStringLiteral("total"), total}, {QStringLiteral("used"), total - free}};
    }
    QVariantList out;
    for (const QByteArray &l : slurp(QStringLiteral("/proc/diskstats"), 1 << 16).split('\n')) {
        const QList<QByteArray> f = l.simplified().split(' ');
        if (f.size() < 10) continue;
        const QString name = QString::fromUtf8(f[2]);
        if (!whole.match(name).hasMatch() || number(QStringLiteral("/sys/block/") + name + QStringLiteral("/size"), 0) == 0) continue;
        Disk &d = m_diskState[name];
        const quint64 r = f[5].toULongLong() * 512, w = f[9].toULongLong() * 512;
        if (d.name.isEmpty()) {
            d.name = name;
            d.model = text(QStringLiteral("/sys/block/") + name + QStringLiteral("/device/model"));
            d.removable = number(QStringLiteral("/sys/block/") + name + QStringLiteral("/removable"), 0) == 1;
        } else {
            push(d.rh, (r - d.read) / secs);
            push(d.wh, (w - d.wrote) / secs);
        }
        d.read = r;
        d.wrote = w;
        out << QVariantMap{{QStringLiteral("name"), d.model.isEmpty() ? name : d.model}, {QStringLiteral("removable"), d.removable},
                           {QStringLiteral("size"), double(number(QStringLiteral("/sys/block/") + name + QStringLiteral("/size"), 0)) * 512},
                           {QStringLiteral("read"), d.rh.isEmpty() ? 0.0 : d.rh.last()}, {QStringLiteral("write"), d.wh.isEmpty() ? 0.0 : d.wh.last()},
                           {QStringLiteral("readHistory"), asList(d.rh)}, {QStringLiteral("writeHistory"), asList(d.wh)}, {QStringLiteral("spaces"), spaces.value(name)}};
    }
    m_diskAt = now;
    m_disks = out;
}

void Meter::readNetwork() {
    quint64 rx = 0, tx = 0;
    for (const QByteArray &l : slurp(QStringLiteral("/proc/net/dev"), 1 << 16).split('\n')) {
        const int c = l.indexOf(':');
        if (c < 0) continue;
        const QByteArray name = l.left(c).trimmed();
        if (name == "lo") continue;
        const QList<QByteArray> f = l.mid(c + 1).simplified().split(' ');
        if (f.size() < 9) continue;
        rx += f[0].toULongLong();
        tx += f[8].toULongLong();
    }
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (m_netAt) {
        const double secs = qMax(0.2, (now - m_netAt) / 1000.0);
        push(m_downHistory, rx >= m_rx ? (rx - m_rx) / secs : 0);
        push(m_upHistory, tx >= m_tx ? (tx - m_tx) / secs : 0);
    }
    m_rx = rx;
    m_tx = tx;
    m_netAt = now;
    m_network = {{QStringLiteral("down"), m_downHistory.isEmpty() ? 0.0 : m_downHistory.last()}, {QStringLiteral("up"), m_upHistory.isEmpty() ? 0.0 : m_upHistory.last()},
                 {QStringLiteral("downHistory"), asList(m_downHistory)}, {QStringLiteral("upHistory"), asList(m_upHistory)}};
}

// ---------- What is running

// Names and icons from the app list: each entry is known by the program it runs.
void Meter::readApps() {
    m_apps.clear();
    m_named.clear();
    QSet<QString> seen;
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        for (const QFileInfo &f : QDir(dir).entryInfoList({QStringLiteral("*.desktop")}, QDir::Files)) {
            if (seen.contains(f.fileName())) continue;
            seen.insert(f.fileName());
            QHash<QString, QString> e;
            bool inside = false;
            for (const QString &line : QString::fromUtf8(slurp(f.filePath(), 64 << 10)).split(u'\n')) {
                const QString l = line.trimmed();
                if (l.startsWith(u'[')) { inside = l == QLatin1String("[Desktop Entry]"); continue; }
                const int eq = l.indexOf(u'=');
                if (inside && eq > 0 && !e.contains(l.left(eq).trimmed())) e.insert(l.left(eq).trimmed(), l.mid(eq + 1).trimmed());
            }
            QStringList exec = e.value(QStringLiteral("Exec")).split(u' ', Qt::SkipEmptyParts);
            while (!exec.isEmpty() && (exec.first() == QLatin1String("env") || exec.first().contains(u'='))) exec.removeFirst();
            if (exec.isEmpty() || e.value(QStringLiteral("Type"), QStringLiteral("Application")) != QLatin1String("Application")) continue;
            // Hidden entries belong to helpers (portals, settings modules), not to programs someone opened.
            if (e.value(QStringLiteral("NoDisplay")) == QLatin1String("true") || e.value(QStringLiteral("Hidden")) == QLatin1String("true")) continue;
            const App app{e.value(QStringLiteral("Name"), f.completeBaseName()), e.value(QStringLiteral("Icon"))};
            m_apps.insert(QStringLiteral("id:") + f.completeBaseName(), app);
            QString prog = exec.first();
            prog.remove(u'"');
            const QString path = prog.contains(u'/') ? prog : QStandardPaths::findExecutable(prog);
            const QString base = prog.section(u'/', -1);
            // Two entries can run the same program (a launcher, a test entry). The one named after it wins.
            const auto flat = [](QString t) { return t.toLower().remove(QRegularExpression(QStringLiteral("[^a-z0-9]"))); };
            const bool named = flat(f.completeBaseName()).contains(flat(base));
            if (!m_apps.contains(base) || (named && !m_named.contains(base))) { m_apps.insert(base, app); if (named) m_named.insert(base); }
            if (const QString wm = e.value(QStringLiteral("StartupWMClass")); !wm.isEmpty() && !m_apps.contains(wm.toLower())) m_apps.insert(wm.toLower(), app);
            // nOS apps made with Quickshell start from a small script; it says which folder they are in.
            const QByteArray script = path.isEmpty() || QFileInfo(path).size() > 8192 ? QByteArray() : slurp(path, 8192);
            if (script.startsWith("#!")) {
                static const QRegularExpression qs(QStringLiteral("(?:--path|-p)\\s+\"?([^\"\\s]+)"));
                if (const auto m = qs.match(QString::fromUtf8(script)); m.hasMatch()) m_apps.insert(QStringLiteral("qs:") + m.captured(1).section(u'/', -1), app);
            }
        }
    }
}

Meter::App Meter::appFor(const Proc &p) const {
    if (!p.qsPath.isEmpty()) {
        // Quickshell apps say who they are at the top of their shell.qml: //@ pragma AppId org.nos.Settings
        static const QRegularExpression pragma(QStringLiteral("//@\\s*pragma\\s+AppId\\s+(\\S+)"));
        const auto m = pragma.match(QString::fromUtf8(slurp(p.qsPath + QStringLiteral("/shell.qml"), 2048)));
        if (m.hasMatch() && m_apps.contains(QStringLiteral("id:") + m.captured(1))) return m_apps.value(QStringLiteral("id:") + m.captured(1));
        return m_apps.value(QStringLiteral("qs:") + p.qsPath.section(u'/', -1));
    }
    static const QSet<QString> runners{QStringLiteral("python3"), QStringLiteral("python"), QStringLiteral("bash"), QStringLiteral("sh"), QStringLiteral("perl"), QStringLiteral("node")};
    const QString exe = p.exe.section(u'/', -1);
    for (const QString &k : {p.arg0.section(u'/', -1), exe, p.comm})
        if (m_apps.contains(k)) return m_apps.value(k);
    if (runners.contains(exe) || exe.startsWith(QLatin1String("python")))
        if (m_apps.contains(p.arg1.section(u'/', -1))) return m_apps.value(p.arg1.section(u'/', -1));
    // Programs made for Windows, running through Wine or Proton.
    for (const QString &k : {p.comm, p.arg0.section(u'\\', -1).section(u'/', -1)})
        if (k.endsWith(QLatin1String(".exe"), Qt::CaseInsensitive)) return {k.left(k.size() - 4), QStringLiteral("org.nos.Windows")};
    return {};
}

void Meter::list() {
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (!m_appsAt || now - m_appsAt > 30000) { readApps(); m_appsAt = now; }
    QHash<int, Proc> all;
    for (const QFileInfo &d : QDir(QStringLiteral("/proc")).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        bool ok = false;
        const int pid = d.fileName().toInt(&ok);
        if (!ok) continue;
        const QByteArray stat = slurp(d.filePath() + QStringLiteral("/stat"), 4096);
        const int open = stat.indexOf('('), close = stat.lastIndexOf(')');
        if (open < 0 || close < open) continue;
        const QList<QByteArray> f = stat.mid(close + 2).split(' ');   // from the state on: state is f[0], ppid f[1], utime f[11], stime f[12], start f[19]
        if (f.size() < 22) continue;
        Proc p;
        p.pid = pid;
        p.comm = QString::fromUtf8(stat.mid(open + 1, close - open - 1));
        p.ppid = f[1].toInt();
        p.ticks = f[11].toULongLong() + f[12].toULongLong();
        p.start = f[19].toULongLong();
        p.rss = f[21].toLongLong() * m_page;
        struct stat st{};
        if (::stat(d.filePath().toLocal8Bit().constData(), &st) == 0) p.uid = st.st_uid;
        if (p.uid == m_me) {
            p.exe = QFileInfo(d.filePath() + QStringLiteral("/exe")).symLinkTarget();
            const QList<QByteArray> args = slurp(d.filePath() + QStringLiteral("/cmdline"), 4096).split('\0');
            p.arg0 = QString::fromUtf8(args.value(0));
            p.arg1 = QString::fromUtf8(args.value(1));
            if (p.comm == QLatin1String("quickshell") || p.exe.endsWith(QLatin1String("/quickshell")) || p.exe.endsWith(QLatin1String("/qs")))
                for (int i = 1; i + 1 < args.size(); ++i)
                    if (args[i] == "--path" || args[i] == "-p") { p.qsPath = QString::fromUtf8(args[i + 1]); break; }
        }
        all.insert(pid, p);
    }
    const double secs = m_listAt ? qMax(0.2, (now - m_listAt) / 1000.0) : 0;
    const double perTick = secs ? 1.0 / (secs * m_hz * m_cores) : 0;   // a share of the whole processor
    QHash<int, quint64> ticks;
    for (const Proc &p : std::as_const(all)) ticks.insert(p.pid, p.ticks);

    // A program is a process and what it started. Climb to its first process, stopping at what starts programs
    // (the user's service manager, the nOS shell, the window manager).
    static const QSet<QString> starters{QStringLiteral("systemd"), QStringLiteral("kwin_wayland"), QStringLiteral("kwin_wayland_wr"), QStringLiteral("nos-session"),
                                        QStringLiteral("start-shell"), QStringLiteral("greetd"), QStringLiteral("dbus-broker"), QStringLiteral("dbus-daemon"), QStringLiteral("dbus-broker-lau")};
    const auto starts = [&](const Proc &p) { return starters.contains(p.comm) || (!p.qsPath.isEmpty() && p.qsPath.endsWith(QLatin1String("/nos/shell"))); };
    QHash<int, QList<int>> groups;
    for (const Proc &p : std::as_const(all)) {
        if (p.uid != m_me || starts(p)) continue;
        int top = p.pid;
        for (int guard = 0; guard < 64; ++guard) {
            const auto up = all.constFind(all.value(top).ppid);
            if (up == all.cend() || up->uid != m_me || starts(*up)) break;
            top = up->pid;
        }
        groups[top] << p.pid;
    }
    QVariantList programs, background, others;
    for (auto it = groups.cbegin(); it != groups.cend(); ++it) {
        const Proc &top = all.value(it.key());
        double use = 0;
        qint64 mem = 0;
        for (int pid : it.value()) {
            const Proc &p = all.value(pid);
            if (perTick && m_lastTicks.contains(pid) && p.ticks >= m_lastTicks.value(pid)) use += (p.ticks - m_lastTicks.value(pid)) * perTick;
            mem += p.rss;
        }
        App app = appFor(top);
        // Also look at what it started: a script may hand over to the real program.
        if (app.name.isEmpty())
            for (int pid : it.value()) if (pid != top.pid) { app = appFor(all.value(pid)); if (!app.name.isEmpty()) break; }
        const QString plain = top.exe.isEmpty() || top.exe.contains(QLatin1String(" (deleted)")) ? top.comm : top.exe.section(u'/', -1);
        QVariantMap row{{QStringLiteral("pid"), top.pid}, {QStringLiteral("name"), app.name.isEmpty() ? plain : app.name}, {QStringLiteral("icon"), app.icon},
                        {QStringLiteral("cpu"), qMin(1.0, use)}, {QStringLiteral("memory"), double(mem)}, {QStringLiteral("count"), it.value().size()},
                        {QStringLiteral("since"), double(top.start) / m_hz}};
        (app.name.isEmpty() ? background : programs) << row;
    }
    // Everything else: nOS itself, and other people signed in. Only shown, never ended from here.
    for (const Proc &p : std::as_const(all)) {
        if (p.uid == m_me && !starts(p)) continue;
        const double use = perTick && m_lastTicks.contains(p.pid) && p.ticks >= m_lastTicks.value(p.pid) ? (p.ticks - m_lastTicks.value(p.pid)) * perTick : 0;
        if (p.rss == 0 && use == 0) continue;   // the kernel's own helpers
        others << QVariantMap{{QStringLiteral("pid"), p.pid}, {QStringLiteral("name"), p.comm}, {QStringLiteral("cpu"), qMin(1.0, use)}, {QStringLiteral("memory"), double(p.rss)}};
    }
    const auto heavy = [](const QVariant &a, const QVariant &b) {
        const QVariantMap x = a.toMap(), y = b.toMap();
        const double cx = x[QStringLiteral("cpu")].toDouble(), cy = y[QStringLiteral("cpu")].toDouble();
        if (qAbs(cx - cy) > 0.002) return cx > cy;
        return x[QStringLiteral("memory")].toDouble() > y[QStringLiteral("memory")].toDouble();
    };
    std::sort(programs.begin(), programs.end(), heavy);
    std::sort(background.begin(), background.end(), heavy);
    std::sort(others.begin(), others.end(), heavy);
    m_programs = programs;
    m_background = background;
    m_others = others;
    m_groups = groups;
    m_lastTicks = ticks;
    m_listAt = now;
    Q_EMIT listed();
}

bool Meter::end(int pid, bool force) {
    const auto g = m_groups.constFind(pid);
    if (g == m_groups.cend()) return false;
    bool any = false;
    for (int p : *g) {
        struct stat st{};
        // Check again that it is still ours and still the same process.
        if (::stat(QStringLiteral("/proc/%1").arg(p).toLocal8Bit().constData(), &st) != 0 || st.st_uid != m_me) continue;
        if (::kill(p, force ? SIGKILL : SIGTERM) == 0) any = true;
    }
    QTimer::singleShot(400, this, &Meter::list);
    return any;
}

bool Meter::alive(int pid) const { return QFileInfo::exists(QStringLiteral("/proc/%1").arg(pid)); }
