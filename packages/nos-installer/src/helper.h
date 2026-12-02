#pragma once
#include <QDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QProcess>
#include <QSettings>
#include <QTimeZone>
#include <QVariant>

// Talks to the part that does the work (install-nos), which runs as the administrator.
class Helper : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap found READ found NOTIFY foundChanged)
    Q_PROPERTY(bool looking READ looking NOTIFY foundChanged)
    Q_PROPERTY(QString step READ step NOTIFY moved)
    Q_PROPERTY(qreal part READ part NOTIFY moved)
    Q_PROPERTY(bool working READ working NOTIFY moved)
    Q_PROPERTY(QStringList zones READ zones CONSTANT)
public:
    QVariantMap found() const { return m_found; }
    bool looking() const { return m_probe.state() != QProcess::NotRunning; }
    QString step() const { return m_step; }
    qreal part() const { return m_part; }
    bool working() const { return m_work.state() != QProcess::NotRunning; }
    Helper() {
        connect(&m_probe, &QProcess::finished, this, [this] {
            m_found = QJsonDocument::fromJson(m_probe.readAllStandardOutput()).object().toVariantMap();
            if (!m_found.contains(QStringLiteral("disks")) && !m_found.contains(QStringLiteral("error"))) m_found[QStringLiteral("error")] = QStringLiteral("The disks could not be looked at.");
            Q_EMIT foundChanged();
        });
        connect(&m_probe, &QProcess::errorOccurred, this, [this] { m_found[QStringLiteral("error")] = QStringLiteral("The disks could not be looked at."); Q_EMIT foundChanged(); });
        connect(&m_work, &QProcess::readyReadStandardOutput, this, [this] {
            while (m_work.canReadLine()) {
                const QVariantMap m = QJsonDocument::fromJson(m_work.readLine()).object().toVariantMap();
                if (m.contains(QStringLiteral("error"))) { m_error = m[QStringLiteral("error")].toString(); continue; }
                m_step = m[QStringLiteral("step")].toString();
                m_part = m.value(QStringLiteral("part"), -1).toDouble();
                Q_EMIT moved();
            }
        });
        connect(&m_work, &QProcess::finished, this, [this](int code) {
            Q_EMIT moved();
            if (m_step == QStringLiteral("done") && code == 0) Q_EMIT done();
            else Q_EMIT failed(m_error.isEmpty() ? QStringLiteral("It stopped before it was finished.") : m_error);
        });
    }
    Q_INVOKABLE void look() { if (looking() || working()) return; m_found.clear(); m_probe.start(QStringLiteral("sudo"), {QStringLiteral("-n"), QStringLiteral("/usr/lib/nos/install-nos"), QStringLiteral("probe")}); Q_EMIT foundChanged(); }
    Q_INVOKABLE void install(const QVariantMap &plan) {
        if (working()) return;
        m_error.clear();
        m_step = QStringLiteral("check");
        m_part = -1;
        m_work.start(QStringLiteral("sudo"), {QStringLiteral("-n"), QStringLiteral("/usr/lib/nos/install-nos"), QStringLiteral("install")});
        m_work.write(QJsonDocument(QJsonObject::fromVariantMap(plan)).toJson(QJsonDocument::Compact));
        m_work.closeWriteChannel();
        Q_EMIT moved();
    }
    Q_INVOKABLE void restart() const { QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot")}); }
    Q_INVOKABLE QString userFor(const QString &name) const {
        QString out;
        for (const QChar c : name.normalized(QString::NormalizationForm_KD).toLower()) if ((c >= u'a' && c <= u'z') || (!out.isEmpty() && c >= u'0' && c <= u'9')) out += c;
        return out.left(24);
    }
    Q_INVOKABLE QString keyboard() const {
        const QString k = QSettings(QDir::homePath() + QStringLiteral("/.config/kxkbrc"), QSettings::IniFormat).value(QStringLiteral("Layout/LayoutList")).toStringList().value(0);
        return k.isEmpty() ? QStringLiteral("us") : k;
    }
    Q_INVOKABLE QString size(qreal bytes) const { return bytes >= 1e12 ? QString::number(bytes / 1e12, 'f', 1) + QStringLiteral(" TB") : bytes >= 1e9 ? QString::number(qRound64(bytes / 1e9)) + QStringLiteral(" GB") : QString::number(qRound64(bytes / 1e6)) + QStringLiteral(" MB"); }
    QStringList zones() const {
        QStringList out;
        for (const QByteArray &z : QTimeZone::availableTimeZoneIds())
            for (const char *a : {"Africa/", "America/", "Antarctica/", "Asia/", "Atlantic/", "Australia/", "Europe/", "Indian/", "Pacific/"}) if (z.startsWith(a)) out << QString::fromLatin1(z);
        out << QStringLiteral("UTC");
        return out;
    }
Q_SIGNALS:
    void foundChanged();
    void moved();
    void done();
    void failed(const QString &why);
private:
    QProcess m_probe, m_work;
    QVariantMap m_found;
    QString m_step, m_error;
    qreal m_part = -1;
};
