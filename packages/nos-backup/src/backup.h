#pragma once
#include <QDateTime>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariant>

// Talks to /usr/lib/nos/backup, which runs as the administrator.
class Backup : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList disks READ disks NOTIFY changed)
    Q_PROPERTY(QVariantMap conf READ conf NOTIFY changed)
    Q_PROPERTY(bool looking READ looking NOTIFY changed)
    Q_PROPERTY(QVariantMap job READ job NOTIFY jobChanged)        // what the last or current backup is doing
    Q_PROPERTY(QString busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QStringList list READ list NOTIFY listChanged)     // the backups on the disk, oldest first, once opened
    Q_PROPERTY(QString folder READ folder NOTIFY listChanged)
    Q_PROPERTY(bool installed READ installed CONSTANT)
public:
    Backup() {
        connect(&m_look, &QProcess::finished, this, [this] {
            const QJsonObject o = QJsonDocument::fromJson(m_look.readAllStandardOutput()).object();
            m_disks = o[QStringLiteral("disks")].toArray().toVariantList();
            m_conf = o[QStringLiteral("conf")].toObject().toVariantMap();
            Q_EMIT changed();
        });
        connect(&m_do, &QProcess::finished, this, [this](int code) {
            const QString what = m_busy, out = QString::fromUtf8(m_do.readAllStandardOutput()), why = QString::fromUtf8(m_do.readAllStandardError()).trimmed();
            m_busy.clear();
            Q_EMIT busyChanged();
            if (what == QStringLiteral("open") && code == 0) {
                const QJsonObject o = QJsonDocument::fromJson(out.toUtf8()).object();
                m_folder = o[QStringLiteral("at")].toString();
                m_list.clear();
                for (const auto &v : o[QStringLiteral("backups")].toArray()) m_list << v.toString();
                Q_EMIT listChanged();
            }
            look();
            readJob();
            Q_EMIT finished(what, code == 0, code == 126 ? QStringLiteral("cancelled") : code == 127 ? QStringLiteral("That needs the password of someone who looks after this computer.") : why.section(QLatin1Char('\n'), -1));
        });
        m_poll.setInterval(800);
        connect(&m_poll, &QTimer::timeout, this, [this] { readJob(); });
        m_poll.start();
        readJob();
        look();
    }
    ~Backup() override { m_look.disconnect(); m_do.disconnect(); }
    QVariantList disks() const { return m_disks; }
    QVariantMap conf() const { return m_conf; }
    bool looking() const { return m_look.state() != QProcess::NotRunning; }
    QVariantMap job() const { return m_job; }
    QString busy() const { return m_busy; }
    QStringList list() const { return m_list; }
    QString folder() const { return m_folder; }
    bool installed() const { return QFile::exists(QStringLiteral("/etc/nos/boot.json")); }
    Q_INVOKABLE void look() {
        if (looking()) return;
        m_look.start(QStringLiteral("/usr/lib/nos/backup"), {QStringLiteral("disks")});
        Q_EMIT changed();
    }
    Q_INVOKABLE void act(const QString &what, const QStringList &args = {}) {
        if (!m_busy.isEmpty()) return;
        m_busy = what;
        Q_EMIT busyChanged();
        // A backup can take a while: run it apart from this window, so closing the window does not stop it.
        QStringList a{QStringLiteral("/usr/lib/nos/backup"), what};
        a << args;
        m_do.start(QStringLiteral("pkexec"), a);
    }
    Q_INVOKABLE void show(const QString &sub = QString()) const { QProcess::startDetached(QStringLiteral("toadstool"), {m_folder + (sub.isEmpty() ? QString() : QStringLiteral("/") + sub)}); }
    Q_INVOKABLE QString me() const { return qEnvironmentVariable("USER"); }
    Q_INVOKABLE QString size(double b) const { return QLocale().formattedDataSize(qint64(b), b >= 1e12 ? 1 : 0, QLocale::DataSizeSIFormat); }
    Q_INVOKABLE QString when(double secs) const {
        if (secs <= 0) return QString();
        const QDateTime t = QDateTime::fromSecsSinceEpoch(qint64(secs));
        const int days = int(t.date().daysTo(QDate::currentDate()));
        const QString day = days == 0 ? QStringLiteral("today") : days == 1 ? QStringLiteral("yesterday") : QLocale::system().toString(t.date(), QStringLiteral("MMMM d"));
        return day + QStringLiteral(" at ") + QLocale::system().toString(t.time(), QLocale::ShortFormat);
    }
    Q_INVOKABLE QString named(const QString &stamp) const {   // "2026-12-02 0300" in words
        const QDateTime t = QDateTime::fromString(stamp, QStringLiteral("yyyy-MM-dd HHmm"));
        return t.isValid() ? when(double(t.toSecsSinceEpoch())) : stamp;
    }
Q_SIGNALS:
    void changed();
    void jobChanged();
    void busyChanged();
    void listChanged();
    void finished(const QString &what, bool ok, const QString &why);
private:
    void readJob() {
        QFile f(QStringLiteral("/run/nos/backup.json"));
        const QVariantMap j = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object().toVariantMap() : QVariantMap();
        if (j == m_job) return;
        const bool was = m_job[QStringLiteral("state")] == QStringLiteral("running");
        m_job = j;
        Q_EMIT jobChanged();
        if (was && j[QStringLiteral("state")] != QStringLiteral("running")) look();
    }
    QProcess m_look, m_do;
    QTimer m_poll;
    QVariantList m_disks;
    QVariantMap m_conf, m_job;
    QString m_busy, m_folder;
    QStringList m_list;
};
