#pragma once
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QJsonDocument>
#include <QJsonObject>
#include <QVariantMap>

// Whether nOS Capture is recording, so the desktop can always say so. Never starts it.
class Reel : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString stage READ stage NOTIFY changed)
    Q_PROPERTY(qreal since READ since NOTIFY changed)
    Q_PROPERTY(bool recording READ recording NOTIFY changed)
public:
    explicit Reel(QObject *parent = nullptr) : QObject(parent) {
        QDBusConnection bus = QDBusConnection::sessionBus();
        bus.connect(name(), path(), name(), QStringLiteral("Changed"), this, SLOT(take(QString)));
        auto *w = new QDBusServiceWatcher(name(), bus, QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(w, &QDBusServiceWatcher::serviceUnregistered, this, [this] { take({}); });
        auto *c = new QDBusPendingCallWatcher(bus.asyncCall(QDBusMessage::createMethodCall(name(), path(), name(), QStringLiteral("State"))), this);
        connect(c, &QDBusPendingCallWatcher::finished, this, [this, c] { c->deleteLater(); const QDBusPendingReply<QString> r = *c; if (!r.isError()) take(r.value()); });
    }
    QString stage() const { return m_state[QStringLiteral("stage")].toString(QStringLiteral("idle")); }
    qreal since() const { return m_state[QStringLiteral("since")].toDouble(); }
    bool recording() const { return stage() == QLatin1String("record"); }
    Q_INVOKABLE void act(const QString &what) {
        QDBusMessage m = QDBusMessage::createMethodCall(name(), path(), name(), QStringLiteral("Do"));
        m << what;
        QDBusConnection::sessionBus().asyncCall(m);
    }
Q_SIGNALS:
    void changed();
private Q_SLOTS:
    void take(const QString &json) { m_state = QJsonDocument::fromJson(json.toUtf8()).object(); Q_EMIT changed(); }
private:
    static QString name() { return QStringLiteral("org.nos.Capture"); }
    static QString path() { return QStringLiteral("/org/nos/Capture"); }
    QJsonObject m_state;
};
