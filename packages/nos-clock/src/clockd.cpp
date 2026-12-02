// nOS Clock's quiet half: rings alarms and timers while no window is open. Started over D-Bus when the desktop asks for it.
#include "keeper.h"
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QElapsedTimer>
#include <QJsonDocument>
#include <QProcess>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QTimer>
#include <sys/timerfd.h>
#include <cerrno>
#include <ctime>
#include <unistd.h>

using namespace Qt::StringLiterals;

static qint64 clockNow(clockid_t c) { timespec t; clock_gettime(c, &t); return qint64(t.tv_sec) * 1000 + t.tv_nsec / 1000000; }

// A timer the kernel keeps. With the right to, it also wakes the computer up.
class Fd : public QObject {
    Q_OBJECT
public:
    Fd(clockid_t waking, clockid_t plain, bool cancel, QObject *parent) : QObject(parent), m_cancel(cancel), m_clock(plain) {
        m_fd = timerfd_create(waking, TFD_NONBLOCK | TFD_CLOEXEC);
        wakes = m_fd >= 0;
        if (!wakes) m_fd = timerfd_create(plain, TFD_NONBLOCK | TFD_CLOEXEC);
        if (m_fd < 0) return;
        connect(new QSocketNotifier(m_fd, QSocketNotifier::Read, this), &QSocketNotifier::activated, this, [this] {
            quint64 n;
            if (::read(m_fd, &n, sizeof n) < 0 && errno == ECANCELED) Q_EMIT moved(); else Q_EMIT due();
        });
    }
    ~Fd() override { if (m_fd >= 0) close(m_fd); }
    void set(qint64 at) {
        if (m_fd < 0) return;
        // Nothing to wait for: far away, so that a changed clock is still noticed.
        if (!at) at = m_cancel ? clockNow(m_clock) + 365LL * 86400000 : 0;
        itimerspec s{};
        s.it_value.tv_sec = at / 1000;
        s.it_value.tv_nsec = at % 1000 * 1000000;
        if (timerfd_settime(m_fd, TFD_TIMER_ABSTIME | (m_cancel ? TFD_TIMER_CANCEL_ON_SET : 0), &s, nullptr) < 0 && errno == ECANCELED) Q_EMIT moved();
    }
    bool wakes = false;
Q_SIGNALS:
    void due();
    void moved();
private:
    bool m_cancel;
    clockid_t m_clock;
    int m_fd = -1;
};

// Plays the tune of the first thing ringing, over and over.
class Player : public QObject {
    Q_OBJECT
public:
    explicit Player(QObject *parent) : QObject(parent) {
        connect(&m_p, &QProcess::finished, this, [this] { again(); });
        connect(&m_p, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) again(); });
        m_wait.setSingleShot(true);
        connect(&m_wait, &QTimer::timeout, this, &Player::once);
    }
    void follow(const QList<Keeper::Ring> &rings) {
        const QString t = rings.isEmpty() ? QString() : rings.first().tune;
        if (t == m_tune) return;
        m_tune = t;
        m_rounds = 0;
        m_wait.stop();
        if (m_p.state() != QProcess::NotRunning) { m_p.kill(); m_p.waitForFinished(500); }
        m_wait.stop();
        if (!t.isEmpty()) once();
    }
private:
    void once() {
        if (m_tune.isEmpty()) return;
        m_took.start();
        // Alarms begin softly. Timers are meant to be heard at once.
        const double loud = m_tune == u"timer"_s ? 0.8 : std::min(1.0, 0.3 + 0.12 * m_rounds);
        ++m_rounds;
        m_p.start(u"pw-play"_s, {u"--volume"_s, QString::number(loud), u"/usr/share/nos/clock/"_s + m_tune + u".wav"_s});
    }
    void again() { if (!m_tune.isEmpty()) m_wait.start(m_took.elapsed() < 800 ? 2000 : 0); }   // no way to make sound: do not go round in circles
    QProcess m_p;
    QTimer m_wait;
    QElapsedTimer m_took;
    QString m_tune;
    int m_rounds = 0;
};

class Service : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.nos.Clock")
public:
    Service() : m_keeper(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/nos/clock.json"_s) {
        m_keeper.wall = [] { return clockNow(CLOCK_REALTIME); };
        m_keeper.steady = [] { return clockNow(CLOCK_BOOTTIME); };
        m_keeper.canWake = m_wall.wakes && m_steady.wakes;
        connect(&m_wall, &Fd::due, this, [this] { m_keeper.tick(); arm(); });
        connect(&m_steady, &Fd::due, this, [this] { m_keeper.tick(); arm(); });
        connect(&m_wall, &Fd::moved, &m_keeper, &Keeper::moved);
        connect(&m_keeper, &Keeper::changed, this, [this] { arm(); Q_EMIT Changed(State()); });
        connect(&m_keeper, &Keeper::notice, this, &Service::tell);
        QDBusConnection::systemBus().connect(u"org.freedesktop.timedate1"_s, u"/org/freedesktop/timedate1"_s, u"org.freedesktop.DBus.Properties"_s,
                                             u"PropertiesChanged"_s, this, SLOT(zone()));
    }
    void begin() { m_keeper.load(); arm(); }
public Q_SLOTS:
    Q_SCRIPTABLE QString State() { return QString::fromUtf8(QJsonDocument(m_keeper.state()).toJson(QJsonDocument::Compact)); }
    Q_SCRIPTABLE bool Do(const QString &what, const QString &with) {
        if (with.size() > 4096) return false;
        const bool ok = m_keeper.act(what, QJsonDocument::fromJson(with.toUtf8()).object());
        arm();
        return ok;
    }
    void zone() { tzset(); m_keeper.moved(); }
Q_SIGNALS:
    Q_SCRIPTABLE void Changed(const QString &state);
private:
    void arm() {
        m_wall.set(m_keeper.nextWall());
        m_steady.set(m_keeper.nextSteady());
        m_player.follow(m_keeper.rings());
    }
    // The desktop may still be starting, so try for a while.
    void tell(const QString &title, const QString &text) { send(title, text, 15); }
    void send(const QString &title, const QString &text, int tries) {
        QDBusMessage m = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s, u"org.freedesktop.Notifications"_s, u"Notify"_s);
        m << u"nOS Clock"_s << 0u << u"org.nos.Clock"_s << title << text << QStringList{} << QVariantMap{{u"desktop-entry"_s, u"org.nos.Clock"_s}} << 0;
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [=, this] {
            w->deleteLater();
            if (w->isError() && tries > 0) QTimer::singleShot(4000, this, [=, this] { send(title, text, tries - 1); });
        });
    }
    Keeper m_keeper;
    Fd m_wall{CLOCK_REALTIME_ALARM, CLOCK_REALTIME, true, this};
    Fd m_steady{CLOCK_BOOTTIME_ALARM, CLOCK_BOOTTIME, false, this};
    Player m_player{this};
};

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    Service s;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.registerObject(u"/org/nos/Clock"_s, &s, QDBusConnection::ExportScriptableContents) || !bus.registerService(u"org.nos.Clock"_s)) return 1;
    s.begin();
    return app.exec();
}
#include "clockd.moc"
