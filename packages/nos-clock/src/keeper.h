#pragma once
#include <QJsonObject>
#include <QList>
#include <QObject>
#include <functional>

// Everything that has to keep time while no window is open: alarms, timers and the stopwatch.
// Knows nothing of D-Bus or sound, so it can be tested with a pretend clock.
class Keeper : public QObject {
    Q_OBJECT
public:
    struct Alarm { QString id, label, tune, rang; int hour = 7, minute = 0, days = 0; bool on = true; qint64 due = 0, snoozed = 0; };   // days: bit 0 is Monday
    struct Timer { QString id, name; qint64 total = 0, left = 0, end = 0; bool running = false, fired = false; };   // end: on the steady clock
    struct Ring { QString id, kind, label, tune; qint64 since = 0, at = 0; };   // at: when it was meant for

    explicit Keeper(const QString &file, QObject *parent = nullptr);
    std::function<qint64()> wall;     // the time of day, which people and servers change
    std::function<qint64()> steady;   // only ever counts up, also while asleep

    void load();
    QJsonObject state() const;
    bool act(const QString &what, const QJsonObject &with);
    void tick();                      // do whatever is due
    void moved();                     // the clock or the time zone was changed
    qint64 nextWall() const;          // 0 for nothing
    qint64 nextSteady() const;
    const QList<Ring> &rings() const { return m_rings; }
    bool canWake = false;
    static constexpr qint64 Late = 15 * 60 * 1000;

Q_SIGNALS:
    void changed();
    void ringing();
    void notice(const QString &title, const QString &text);

private:
    qint64 following(const Alarm &a, qint64 after) const;
    void ring(const Ring &r);
    void missed(const QString &kind, const QString &label, qint64 at);
    void unring(const QString &id);
    void save() const;
    void done() { save(); Q_EMIT changed(); }
    QString fresh() { return QString::number(++m_last); }
    Alarm *alarm(const QString &id);
    Timer *timer(const QString &id);
    QString m_file;
    int m_last = 0, m_snooze = 10;
    QList<Alarm> m_alarms;
    QList<Timer> m_timers;
    QList<Ring> m_rings;
    bool m_watchOn = false;
    qint64 m_watchFrom = 0, m_watchHeld = 0;   // steady clock; what was counted before the last start
    QList<qint64> m_laps;
};
