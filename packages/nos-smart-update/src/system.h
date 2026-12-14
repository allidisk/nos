#pragma once
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QObject>
#include <QProcess>
#include <QRegularExpression>
#include <QTimer>
#include <QVariant>

// nOS itself: its updates and its snapshots. The work is done by /usr/lib/nos/system, as the administrator.
class System : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool installed READ installed CONSTANT)               // false on the live disc
    Q_PROPERTY(QString trying READ trying CONSTANT)                  // the snapshot we are in, if any
    Q_PROPERTY(QVariantList updates READ updates NOTIFY changed)
    Q_PROPERTY(QString size READ size NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)              // "", "offline" or "live"
    Q_PROPERTY(bool looked READ looked NOTIFY changed)
    Q_PROPERTY(bool looking READ looking NOTIFY changed)
    Q_PROPERTY(QVariantMap job READ job NOTIFY jobChanged)           // how the update is doing
    Q_PROPERTY(QVariantList snapshots READ snapshots NOTIFY snapshotsChanged)
    Q_PROPERTY(QString busy READ busy NOTIFY busyChanged)            // what we are waiting for: take, drop, keep, update, from-image, nvidia
    Q_PROPERTY(QVariantMap found READ found NOTIFY changed)          // everything update-check said: news, cards, checks, restart
    Q_PROPERTY(QVariantList firmware READ firmware NOTIFY firmwareChanged)   // devices with newer firmware
    Q_PROPERTY(bool firmwareLooked READ firmwareLooked NOTIFY firmwareChanged)
    Q_PROPERTY(QString firmwareBusy READ firmwareBusy NOTIFY firmwareChanged)  // the device being updated
    Q_PROPERTY(int apps READ apps NOTIFY appsChanged)                // apps and games from the Market with updates
    Q_PROPERTY(bool appsBusy READ appsBusy NOTIFY appsChanged)
public:
    explicit System(QObject *parent = nullptr) : QObject(parent) {
        static const QRegularExpression id(QStringLiteral("(?:^|\\s)nos\\.snapshot=(\\d{8}-\\d{6})(?:\\s|$)"));
        QFile c(QStringLiteral("/proc/cmdline"));
        if (c.open(QIODevice::ReadOnly)) m_trying = id.match(QString::fromUtf8(c.readAll())).captured(1);
        connect(&m_check, &QProcess::finished, this, [this] {
            const QJsonObject o = QJsonDocument::fromJson(m_check.readAllStandardOutput()).object();
            m_updates = o[QStringLiteral("updates")].toArray().toVariantList();
            const double b = o[QStringLiteral("size")].toDouble();
            m_size = b > 0 ? QLocale().formattedDataSize(qint64(b), 0, QLocale::DataSizeSIFormat) : QString();
            m_error = o.isEmpty() ? QStringLiteral("offline") : o[QStringLiteral("error")].toString();
            m_found = o.toVariantMap();
            m_looked = true;
            Q_EMIT changed();
        });
        connect(&m_check, &QProcess::errorOccurred, this, [this] { m_error = QStringLiteral("offline"); m_looked = true; Q_EMIT changed(); });
        connect(&m_do, &QProcess::finished, this, [this](int code) {
            const QString what = m_busy, why = QString::fromUtf8(m_do.readAllStandardError()).trimmed();
            m_busy.clear();
            Q_EMIT busyChanged();
            readSnapshots();
            readJob();
            // 126: closed the password question. 127: not allowed.
            Q_EMIT finished(what, code == 0, code == 126 ? QStringLiteral("cancelled") : code == 127 ? QStringLiteral("That needs the password of someone who looks after this computer.") : why.section('\n', -1));
        });
        connect(&m_do, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e != QProcess::FailedToStart) return; const QString w = m_busy; m_busy.clear(); Q_EMIT busyChanged(); Q_EMIT finished(w, false, QStringLiteral("It could not be started.")); });
        connect(&m_fw, &QProcess::finished, this, [this](int code) {
            if (m_fwStep == 1) {   // fresh list from the firmware service, now ask it what is newer
                m_fwStep = 2;
                m_fw.start(QStringLiteral("fwupdmgr"), {QStringLiteral("get-updates"), QStringLiteral("--json"), QStringLiteral("--no-unreported-check")});
                return;
            }
            QVariantList out;
            if (m_fwStep == 2) {
                for (const auto &d : QJsonDocument::fromJson(m_fw.readAllStandardOutput()).object()[QStringLiteral("Devices")].toArray()) {
                    const QJsonObject o = d.toObject();
                    const QJsonArray rel = o[QStringLiteral("Releases")].toArray();
                    if (rel.isEmpty()) continue;
                    const QJsonObject r = rel.first().toObject();
                    out << QVariantMap{{QStringLiteral("id"), o[QStringLiteral("DeviceId")].toString()}, {QStringLiteral("name"), o[QStringLiteral("Name")].toString()},
                        {QStringLiteral("vendor"), o[QStringLiteral("Vendor")].toString()}, {QStringLiteral("old"), o[QStringLiteral("Version")].toString()},
                        {QStringLiteral("new"), r[QStringLiteral("Version")].toString()}, {QStringLiteral("what"), r[QStringLiteral("Summary")].toString()}};
                }
                m_firmware = out;
                m_fwLooked = true;
            } else {   // an update finished
                const QString who = m_fwBusy;
                m_fwBusy.clear();
                Q_EMIT finished(QStringLiteral("firmware"), code == 0, code == 0 ? who : QString::fromUtf8(m_fw.readAllStandardError() + m_fw.readAllStandardOutput()).trimmed().section(QLatin1Char('\n'), -1));
                if (code == 0) { m_firmware.removeIf([&](const QVariant &v) { return v.toMap()[QStringLiteral("id")] == who; }); }
            }
            Q_EMIT firmwareChanged();
        });
        connect(&m_fw, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { m_fwLooked = true; m_fwBusy.clear(); Q_EMIT firmwareChanged(); } });
        connect(&m_flat, &QProcess::finished, this, [this](int code) {
            if (m_flatUpdating) {
                m_flatError = code == 0 ? QString() : QString::fromUtf8(m_flat.readAllStandardError()).trimmed().section(QLatin1Char('\n'), -1);
                if (code != 0 && m_flatError.isEmpty()) m_flatError = QStringLiteral("The apps couldn't be updated.");
                if (code == 0) m_flats = 0;
                updateNative();
                return;
            } else {
                m_flats = QString::fromUtf8(m_flat.readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts).size();
            }
            Q_EMIT appsChanged();
        });
        // Games under nOS Native in the Market, which come from their makers.
        connect(&m_native, &QProcess::finished, this, [this] {
            const QByteArray said = m_native.readAllStandardOutput().trimmed();
            const QJsonObject o = QJsonDocument::fromJson(said.mid(said.lastIndexOf('\n') + 1)).object();
            if (m_flatUpdating) {
                const bool ok = o[QStringLiteral("ok")].toBool();
                if (ok) m_natives = 0;
                appsDone(m_flatError.isEmpty() && ok, !m_flatError.isEmpty() ? m_flatError : o[QStringLiteral("error")].toString());
                return;
            }
            m_natives = 0;
            for (const auto &g : o[QStringLiteral("games")].toArray()) m_natives += g.toObject()[QStringLiteral("update")].toBool();
            Q_EMIT appsChanged();
        });
        connect(&m_native, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart && m_flatUpdating) appsDone(false, QStringLiteral("The games couldn't be updated.")); });
        m_poll.setInterval(700);
        connect(&m_poll, &QTimer::timeout, this, [this] { readJob(); });
        m_poll.start();
        readSnapshots();
        readJob();
    }
    ~System() override { m_check.disconnect(); m_do.disconnect(); m_fw.disconnect(); m_flat.disconnect(); m_native.disconnect(); if (m_check.state() != QProcess::NotRunning) { m_check.kill(); m_check.waitForFinished(500); } }
    bool installed() const { return QFile::exists(QStringLiteral("/etc/nos/boot.json")) && QFile::exists(QStringLiteral("/usr/lib/nos/system")); }
    QString trying() const { return m_trying; }
    QVariantList updates() const { return m_updates; }
    QString size() const { return m_size; }
    QString error() const { return m_error; }
    bool looked() const { return m_looked; }
    bool looking() const { return m_check.state() != QProcess::NotRunning; }
    QVariantMap job() const { return m_job; }
    QVariantList snapshots() const { return m_snaps; }
    QString busy() const { return m_busy; }
    QVariantMap found() const { return m_found; }
    QVariantList firmware() const { return m_firmware; }
    bool firmwareLooked() const { return m_fwLooked; }
    QString firmwareBusy() const { return m_fwBusy; }
    int apps() const { return m_flats + m_natives; }
    bool appsBusy() const { return m_flatUpdating; }
    // Device firmware comes from the makers, through LVFS. Asked for separately: it is slow and not always there.
    Q_INVOKABLE void lookFirmware() {
        if (m_fw.state() != QProcess::NotRunning) return;
        m_fwStep = 1;
        m_fw.start(QStringLiteral("fwupdmgr"), {QStringLiteral("refresh"), QStringLiteral("--no-unreported-check")});
    }
    Q_INVOKABLE void updateFirmware(const QString &id) {
        if (m_fw.state() != QProcess::NotRunning || id.isEmpty()) return;
        m_fwStep = 3;
        m_fwBusy = id;
        Q_EMIT firmwareChanged();
        m_fw.start(QStringLiteral("fwupdmgr"), {QStringLiteral("update"), id, QStringLiteral("--assume-yes"), QStringLiteral("--no-reboot-check"), QStringLiteral("--no-unreported-check")});
    }
    Q_INVOKABLE void lookApps() {
        if (m_flat.state() != QProcess::NotRunning || m_flatUpdating) return;
        if (m_native.state() == QProcess::NotRunning) m_native.start(QStringLiteral("/usr/lib/nos/native"), {QStringLiteral("list"), QStringLiteral("--look")});
        m_flat.start(QStringLiteral("flatpak"), {QStringLiteral("remote-ls"), QStringLiteral("--user"), QStringLiteral("--updates"), QStringLiteral("--columns=application")});
    }
    Q_INVOKABLE void updateApps() {
        if (m_flat.state() != QProcess::NotRunning || m_native.state() != QProcess::NotRunning || m_flatUpdating) return;
        m_flatUpdating = true;
        Q_EMIT appsChanged();
        m_flat.start(QStringLiteral("flatpak"), {QStringLiteral("update"), QStringLiteral("--user"), QStringLiteral("--assumeyes"), QStringLiteral("--noninteractive")});
    }
    Q_INVOKABLE void openLink(const QString &url) const { if (url.startsWith(QStringLiteral("https://"))) QProcess::startDetached(QStringLiteral("xdg-open"), {url}); }
    Q_INVOKABLE void look() {
        if (looking()) return;
        m_check.start(QStringLiteral("/usr/lib/nos/update-check"), QStringList());
        Q_EMIT changed();
    }
    Q_INVOKABLE void act(const QString &what, const QString &arg = QString()) {
        if (!m_busy.isEmpty()) return;
        m_busy = what;
        Q_EMIT busyChanged();
        QStringList a{QStringLiteral("/usr/lib/nos/system"), what};
        if (!arg.isEmpty()) a << arg;
        m_do.start(QStringLiteral("pkexec"), a);
    }
    Q_INVOKABLE void restart() const { QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot")}); }
    Q_INVOKABLE QString home() const { return QDir::homePath(); }
    Q_INVOKABLE QString when(double secs) const {
        const QDateTime t = QDateTime::fromSecsSinceEpoch(qint64(secs));
        const int days = int(t.date().daysTo(QDate::currentDate()));
        const QString day = days == 0 ? QStringLiteral("Today") : days == 1 ? QStringLiteral("Yesterday") : QLocale::system().toString(t.date(), QStringLiteral("MMMM d"));
        return day + QStringLiteral(", ") + QLocale::system().toString(t.time(), QLocale::ShortFormat);
    }
Q_SIGNALS:
    void changed();
    void jobChanged();
    void snapshotsChanged();
    void busyChanged();
    void finished(const QString &what, bool ok, const QString &why);
    void firmwareChanged();
    void appsChanged();
private:
    void updateNative() {
        if (!m_natives) { appsDone(m_flatError.isEmpty(), m_flatError); return; }
        m_native.start(QStringLiteral("/usr/lib/nos/native"), {QStringLiteral("update-all")});
    }
    void appsDone(bool ok, const QString &why) {
        m_flatUpdating = false;
        Q_EMIT finished(QStringLiteral("apps"), ok, why);
        Q_EMIT appsChanged();
    }
    void readJob() {
        QFile f(QStringLiteral("/run/nos/update.json"));
        const QVariantMap j = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object().toVariantMap() : QVariantMap();
        if (j == m_job) return;
        const QString was = m_job[QStringLiteral("state")].toString(), now = j[QStringLiteral("state")].toString();
        m_job = j;
        Q_EMIT jobChanged();
        if (was == QStringLiteral("running") && now != was) { readSnapshots(); look(); }
    }
    void readSnapshots() {
        QVariantList out;
        const QDir d(QStringLiteral("/.snapshots"));
        const QStringList files = d.entryList({QStringLiteral("*.json")}, QDir::Files, QDir::Name | QDir::Reversed);
        for (const QString &n : files) {
            QFile f(d.filePath(n));
            if (f.open(QIODevice::ReadOnly)) if (const auto o = QJsonDocument::fromJson(f.readAll()).object(); !o.isEmpty()) out << o.toVariantMap();
        }
        m_snaps = out;
        Q_EMIT snapshotsChanged();
    }
    QProcess m_check, m_do, m_fw, m_flat, m_native;
    QString m_flatError;
    QVariantMap m_found;
    QVariantList m_firmware;
    QString m_fwBusy;
    int m_fwStep = 0, m_flats = 0, m_natives = 0;
    bool m_fwLooked = false, m_flatUpdating = false;
    QTimer m_poll;
    QVariantList m_updates, m_snaps;
    QVariantMap m_job;
    QString m_size, m_error, m_trying, m_busy;
    bool m_looked = false;
};
