#pragma once
#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QObject>
#include <QProcess>
#include <QVariant>
#include <ctime>

// Talks to /usr/lib/nos/repair, which runs as the administrator.
class Repair : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList found READ found NOTIFY foundChanged)
    Q_PROPERTY(bool looking READ looking NOTIFY foundChanged)
    Q_PROPERTY(QString busy READ busy NOTIFY busyChanged)     // back, startup, check, files, reinstall
    Q_PROPERTY(QString step READ step NOTIFY busyChanged)     // how a reinstall is going
    Q_PROPERTY(qreal part READ part NOTIFY busyChanged)
public:
    Repair() {
        connect(&m_find, &QProcess::finished, this, [this] {
            m_found = QJsonDocument::fromJson(m_find.readAllStandardOutput()).array().toVariantList();
            // Times read the way the installed nOS reads them, not in the time of this spare system
            const QString zone = m_found.value(0).toMap().value(QStringLiteral("zone")).toString();
            if (!zone.isEmpty()) { qputenv("TZ", zone.toUtf8()); tzset(); }
            Q_EMIT foundChanged();
        });
        connect(&m_do, &QProcess::readyReadStandardOutput, this, [this] {
            if (m_busy != QStringLiteral("reinstall")) return;
            while (m_do.canReadLine()) {
                const QJsonObject o = QJsonDocument::fromJson(m_do.readLine()).object();
                if (o.contains(QStringLiteral("error"))) { m_error = o[QStringLiteral("error")].toString(); continue; }
                if (o.contains(QStringLiteral("step"))) { m_step = o[QStringLiteral("step")].toString(); m_part = o.value(QStringLiteral("part")).toDouble(-1); Q_EMIT busyChanged(); }
            }
        });
        connect(&m_do, &QProcess::finished, this, [this](int code) {
            const QString what = m_busy;
            const QByteArray out = m_busy == QStringLiteral("reinstall") ? QByteArray() : m_do.readAllStandardOutput();
            QString why = m_error.isEmpty() ? QString::fromUtf8(m_do.readAllStandardError()).trimmed().section(QLatin1Char('\n'), -1) : m_error;
            m_busy.clear();
            m_step.clear();
            Q_EMIT busyChanged();
            const QJsonObject o = QJsonDocument::fromJson(out).object();
            if (what == QStringLiteral("files") && code == 0) QProcess::startDetached(QStringLiteral("toadstool"), {QStringLiteral("/run/nos-repair/files")});
            if (what == QStringLiteral("check") && code == 0 && !o[QStringLiteral("ok")].toBool()) { code = 1; why = QStringLiteral("Damage was found: ") + o[QStringLiteral("what")].toString(); }
            Q_EMIT finished(what, code == 0, why);
            if (what != QStringLiteral("files")) look();
        });
        look();
    }
    ~Repair() override { m_find.disconnect(); m_do.disconnect(); QProcess::execute(QStringLiteral("sudo"), {QStringLiteral("-n"), QStringLiteral("/usr/lib/nos/repair"), QStringLiteral("close")}); }
    QVariantList found() const { return m_found; }
    bool looking() const { return m_find.state() != QProcess::NotRunning; }
    QString busy() const { return m_busy; }
    QString step() const { return m_step; }
    qreal part() const { return m_part; }
    Q_INVOKABLE void look() {
        if (looking() || !m_busy.isEmpty()) return;
        m_find.start(QStringLiteral("sudo"), {QStringLiteral("-n"), QStringLiteral("/usr/lib/nos/repair"), QStringLiteral("find")});
        Q_EMIT foundChanged();
    }
    Q_INVOKABLE void act(const QString &what, const QString &root, const QString &arg = QString()) {
        if (!m_busy.isEmpty()) return;
        m_busy = what;
        m_error.clear();
        m_step = what == QStringLiteral("reinstall") ? QStringLiteral("check") : QString();
        m_part = -1;
        Q_EMIT busyChanged();
        QStringList a{QStringLiteral("-n"), QStringLiteral("/usr/lib/nos/repair"), what, root};
        if (!arg.isEmpty()) a << arg;
        m_do.start(QStringLiteral("sudo"), a);
    }
    Q_INVOKABLE void restart() const { QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot")}); }
    Q_INVOKABLE QString when(double secs) const {
        const QDateTime t = QDateTime::fromSecsSinceEpoch(qint64(secs));
        return QLocale::system().toString(t.date(), QStringLiteral("MMMM d")) + QStringLiteral(", ") + QLocale::system().toString(t.time(), QLocale::ShortFormat);
    }
    Q_INVOKABLE QString size(double b) const { return QLocale().formattedDataSize(qint64(b), 0, QLocale::DataSizeSIFormat); }
Q_SIGNALS:
    void foundChanged();
    void busyChanged();
    void finished(const QString &what, bool ok, const QString &why);
private:
    QProcess m_find, m_do;
    QVariantList m_found;
    QString m_busy, m_step, m_error;
    qreal m_part = -1;
};
