#pragma once
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>
#include <QVariantMap>

// Talks to the alarm and timer keeper (nos-clock's clockd). Used by the desktop, the lock screen and nOS Clock.
class Chime : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)
    Q_PROPERTY(bool ready READ ready NOTIFY changed)
public:
    explicit Chime(QObject *parent = nullptr) : QObject(parent) {
        QDBusConnection bus = QDBusConnection::sessionBus();
        bus.connect(name(), path(), name(), QStringLiteral("Changed"), this, SLOT(take(QString)));
        auto *w = new QDBusServiceWatcher(name(), bus, QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(w, &QDBusServiceWatcher::serviceRegistered, this, &Chime::ask);
        // Gone for some reason: asking brings it back, so alarms do not stop quietly.
        connect(w, &QDBusServiceWatcher::serviceUnregistered, this, [this] { QTimer::singleShot(1500, this, &Chime::ask); });
        ask();
    }
    QVariantMap state() const { return m_state; }
    bool ready() const { return m_ready; }
    Q_INVOKABLE void act(const QString &what, const QVariantMap &with = {}) {
        QDBusMessage m = QDBusMessage::createMethodCall(name(), path(), name(), QStringLiteral("Do"));
        m << what << QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(with)).toJson(QJsonDocument::Compact));
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
            w->deleteLater();
            const QDBusPendingReply<bool> r = *w;
            if (r.isError() || !r.value()) Q_EMIT refused();
        });
    }
Q_SIGNALS:
    void changed();
    void refused();
private Q_SLOTS:
    void take(const QString &json) {
        m_state = QJsonDocument::fromJson(json.toUtf8()).object().toVariantMap();
        m_ready = true;
        Q_EMIT changed();
    }
private:
    static QString name() { return QStringLiteral("org.nos.Clock"); }
    static QString path() { return QStringLiteral("/org/nos/Clock"); }
    void ask() {
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(name(), path(), name(), QStringLiteral("State"))), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
            w->deleteLater();
            const QDBusPendingReply<QString> r = *w;
            if (!r.isError()) take(r.value());
        });
    }
    QVariantMap m_state;
    bool m_ready = false;
};
