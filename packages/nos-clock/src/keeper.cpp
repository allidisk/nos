#include "keeper.h"
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QSaveFile>
#include <algorithm>

using namespace Qt::StringLiterals;

static constexpr qint64 Minute = 60 * 1000, Day = 24 * 60 * Minute;
static const QStringList Tunes{u"sunrise"_s, u"woodblocks"_s, u"musicbox"_s, u"bubbles"_s, u"skip"_s, u"beeps"_s};

static QString words(const QJsonValue &v) { return v.toString().simplified().left(60); }
static qint64 whole(const QJsonValue &v, qint64 low, qint64 high) { const double d = v.toDouble(); return d != d ? low : qint64(std::clamp(d, double(low), double(high))); }
static QString tuneOf(const QJsonValue &v) { const QString t = v.toString(); return Tunes.contains(t) ? t : Tunes.first(); }

Keeper::Keeper(const QString &file, QObject *parent) : QObject(parent), m_file(file) {}

Keeper::Alarm *Keeper::alarm(const QString &id) { for (Alarm &a : m_alarms) if (a.id == id) return &a; return nullptr; }
Keeper::Timer *Keeper::timer(const QString &id) { for (Timer &t : m_timers) if (t.id == id) return &t; return nullptr; }

// The next time it goes off. Worked out from the calendar each time, so it stays right when the clocks change for summer.
qint64 Keeper::following(const Alarm &a, qint64 after) const {
    const QDate today = QDateTime::fromMSecsSinceEpoch(after).date();
    // Unless that was noted under a clock that was far ahead.
    const bool rang = !a.rang.isEmpty() && a.rang <= today.addDays(1).toString(Qt::ISODate);
    for (int d = 0; d <= 8; ++d) {
        const QDate date = today.addDays(d);
        if (a.days && !(a.days & (1 << (date.dayOfWeek() - 1)))) continue;
        // Never twice for the same morning, even if the clock was put back.
        if (rang && date.toString(Qt::ISODate) <= a.rang) continue;
        // A time the spring change skips rings as if the clock had not moved yet; one that comes twice rings the first time.
        const qint64 t = QDateTime(date, QTime(a.hour, a.minute), QDateTime::TransitionResolution::RelativeToBefore).toMSecsSinceEpoch();
        if (t > after) return t;
    }
    return 0;
}
void Keeper::ring(const Ring &r) {
    unring(r.id);
    m_rings << r;
    Q_EMIT ringing();
}
void Keeper::unring(const QString &id) { m_rings.removeIf([&](const Ring &r) { return r.id == id; }); }
void Keeper::missed(const QString &kind, const QString &label, qint64 at) {
    const QString when = QLocale().toString(QDateTime::fromMSecsSinceEpoch(at).time(), QLocale::ShortFormat);
    Q_EMIT notice(kind == u"alarm"_s ? u"You missed an alarm"_s : u"A timer finished"_s, label.isEmpty() ? when : label + u", "_s + when);
}

void Keeper::tick() {
    const qint64 now = wall(), up = steady();
    bool any = false;
    for (Alarm &a : m_alarms) {
        if (a.snoozed && a.snoozed <= now) {
            const qint64 at = a.snoozed;
            a.snoozed = 0;
            any = true;
            if (now - at > Late) missed(u"alarm"_s, a.label, at);
            else ring({a.id, u"alarm"_s, a.label, a.tune, now, at});
        }
        if (a.on && a.due && a.due <= now) {
            const qint64 at = a.due;
            any = true;
            a.snoozed = 0;
            a.rang = QDateTime::fromMSecsSinceEpoch(at).date().toString(Qt::ISODate);
            if (a.days) a.due = following(a, now); else { a.on = false; a.due = 0; }
            if (now - at > Late) missed(u"alarm"_s, a.label, at);
            else ring({a.id, u"alarm"_s, a.label, a.tune, now, at});
        }
    }
    for (Timer &t : m_timers) {
        if (!t.running || t.end > up) continue;
        const qint64 late = up - t.end;
        t.running = false;
        t.left = 0;
        t.fired = true;
        any = true;
        if (late > Late) { missed(u"timer"_s, t.name, now - late); t.fired = false; t.left = t.total; }
        else ring({t.id, u"timer"_s, t.name, u"timer"_s, now, now - late});
    }
    // Nobody is coming.
    for (Ring &r : m_rings) r.since = std::min(r.since, now);   // the clock was put back
    for (const Ring &r : QList<Ring>(m_rings)) {
        if (now - r.since < (r.kind == u"alarm"_s ? 10 : 3) * Minute) continue;
        unring(r.id);
        if (Timer *t = timer(r.id)) { t->fired = false; t->left = t->total; }
        missed(r.kind, r.label, r.at);
        any = true;
    }
    if (any) done();
}
void Keeper::moved() {
    tick();
    const qint64 now = wall();
    for (Alarm &a : m_alarms) if (a.on) a.due = following(a, now);
    done();
}
qint64 Keeper::nextWall() const {
    qint64 n = 0;
    const auto take = [&](qint64 t) { if (t && (!n || t < n)) n = t; };
    for (const Alarm &a : m_alarms) { if (a.on) take(a.due); take(a.snoozed); }
    for (const Ring &r : m_rings) take(r.since + (r.kind == u"alarm"_s ? 10 : 3) * Minute);
    return n;
}
qint64 Keeper::nextSteady() const {
    qint64 n = 0;
    for (const Timer &t : m_timers) if (t.running && (!n || t.end < n)) n = t.end;
    return n;
}

bool Keeper::act(const QString &what, const QJsonObject &w) {
    tick();   // what is already due comes first
    const qint64 now = wall(), up = steady();
    const QString id = w[u"id"_s].toString();
    if (what == u"alarm"_s) {          // add one, or change one
        Alarm *a = alarm(id);
        if (!a) {
            if (!id.isEmpty() || m_alarms.size() >= 50) return false;
            m_alarms << Alarm{};
            a = &m_alarms.last();
            a->id = fresh();
        }
        a->hour = int(whole(w[u"hour"_s], 0, 23));
        a->minute = int(whole(w[u"minute"_s], 0, 59));
        a->days = int(whole(w[u"days"_s], 0, 127));
        a->label = words(w[u"label"_s]);
        a->tune = tuneOf(w[u"tune"_s]);
        a->on = true;
        a->snoozed = 0;
        a->rang.clear();
        a->due = following(*a, now);
        unring(a->id);
    } else if (what == u"switch"_s) {
        Alarm *a = alarm(id);
        if (!a) return false;
        a->on = w[u"on"_s].toBool();
        a->snoozed = 0;
        a->rang.clear();
        a->due = a->on ? following(*a, now) : 0;
        unring(id);
    } else if (what == u"drop"_s) {    // an alarm or a timer
        const qsizetype n = m_alarms.removeIf([&](const Alarm &a) { return a.id == id; }) + m_timers.removeIf([&](const Timer &t) { return t.id == id; });
        if (!n) return false;
        unring(id);
    } else if (what == u"timer"_s) {   // add one, running
        if (m_timers.size() >= 20) return false;
        Timer t;
        t.id = fresh();
        t.name = words(w[u"name"_s]);
        t.total = whole(w[u"ms"_s], 1000, 100 * 60 * Minute - 1000);
        t.left = t.total;
        t.running = true;
        t.end = up + t.total;
        m_timers << t;
    } else if (what == u"run"_s) {
        Timer *t = timer(id);
        if (!t) return false;
        const bool on = w[u"on"_s].toBool();
        if (t->fired) { unring(id); t->fired = false; t->left = t->total; }
        if (on && !t->running) { if (t->left <= 0) t->left = t->total; t->end = up + t->left; }
        if (!on && t->running) t->left = std::max<qint64>(0, t->end - up);
        t->running = on;
    } else if (what == u"more"_s) {    // a bit longer
        Timer *t = timer(id);
        if (!t) return false;
        const qint64 by = whole(w[u"ms"_s], 1000, 60 * Minute);
        if (t->fired) { unring(id); t->fired = false; t->left = by; t->end = up + by; t->running = true; }
        else if (t->running) { t->end += by; t->total = std::max(t->total, t->end - up); }
        else { t->left += by; t->total = std::max(t->total, t->left); }
    } else if (what == u"reset"_s) {
        Timer *t = timer(id);
        if (!t) return false;
        unring(id);
        t->fired = t->running = false;
        t->left = t->total;
    } else if (what == u"stop"_s) {    // whatever is ringing
        const qsizetype before = m_rings.size();
        unring(id);
        if (Timer *t = timer(id); t && t->fired) { t->fired = false; t->left = t->total; }
        if (Alarm *a = alarm(id)) a->snoozed = 0;   // also while it waits
        else if (m_rings.size() == before) return false;
    } else if (what == u"snooze"_s) {
        Alarm *a = alarm(id);
        if (!a || std::none_of(m_rings.cbegin(), m_rings.cend(), [&](const Ring &r) { return r.id == id; })) return false;
        unring(id);
        a->snoozed = now + m_snooze * Minute;
    } else if (what == u"snoozing"_s) {
        m_snooze = int(whole(w[u"minutes"_s], 1, 30));
    } else if (what == u"watch"_s) {
        const bool on = w[u"on"_s].toBool();
        if (on == m_watchOn) return true;
        if (on) m_watchFrom = up; else m_watchHeld += up - m_watchFrom;
        m_watchOn = on;
    } else if (what == u"lap"_s) {
        if (!m_watchOn || m_laps.size() >= 999) return false;
        m_laps << m_watchHeld + up - m_watchFrom;
    } else if (what == u"clear"_s) {
        m_watchOn = false;
        m_watchHeld = 0;
        m_laps.clear();
    } else return false;
    done();
    return true;
}

QJsonObject Keeper::state() const {
    const qint64 now = wall(), up = steady();
    QJsonArray alarms, timers, rings, laps, tunes;
    for (const Alarm &a : m_alarms)
        alarms << QJsonObject{{u"id"_s, a.id}, {u"hour"_s, a.hour}, {u"minute"_s, a.minute}, {u"days"_s, a.days}, {u"label"_s, a.label}, {u"tune"_s, a.tune},
                              {u"on"_s, a.on}, {u"due"_s, a.due}, {u"snoozed"_s, a.snoozed}, {u"rang"_s, a.rang}};
    for (const Timer &t : m_timers)
        timers << QJsonObject{{u"id"_s, t.id}, {u"name"_s, t.name}, {u"total"_s, t.total}, {u"left"_s, t.running ? std::max<qint64>(0, t.end - up) : t.left},
                              {u"running"_s, t.running}, {u"fired"_s, t.fired}, {u"end"_s, t.running ? now + t.end - up : 0}};
    for (const Ring &r : m_rings)
        rings << QJsonObject{{u"id"_s, r.id}, {u"kind"_s, r.kind}, {u"label"_s, r.label}, {u"tune"_s, r.tune}, {u"since"_s, r.since}, {u"at"_s, r.at}};
    for (qint64 l : m_laps) laps << l;
    for (const QString &t : Tunes) tunes << t;
    return {{u"alarms"_s, alarms}, {u"timers"_s, timers}, {u"rings"_s, rings}, {u"tunes"_s, tunes}, {u"snooze"_s, m_snooze}, {u"canWake"_s, canWake},
            {u"watch"_s, QJsonObject{{u"on"_s, m_watchOn}, {u"held"_s, m_watchHeld}, {u"from"_s, m_watchOn ? now - (up - m_watchFrom) : 0}, {u"laps"_s, laps}}}};
}
void Keeper::save() const {
    QJsonObject o = state();
    o.remove(u"tunes"_s);
    o.remove(u"canWake"_s);
    o[u"last"_s] = m_last;
    QDir().mkpath(QFileInfo(m_file).path());
    QSaveFile f(m_file);
    if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(o).toJson()); f.commit(); }
}
void Keeper::load() {
    QFile f(m_file);
    if (!f.open(QIODevice::ReadOnly)) return;
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    f.close();
    if (!doc.isObject()) {             // keep it, in case somebody can still read it
        QFile::remove(m_file + u".bad"_s);
        QFile::rename(m_file, m_file + u".bad"_s);
        return;
    }
    const QJsonObject o = doc.object();
    const qint64 now = wall(), up = steady();
    m_last = int(whole(o[u"last"_s], 0, 2000000000));
    m_snooze = int(whole(o[u"snooze"_s].toDouble() ? o[u"snooze"_s] : QJsonValue(10), 1, 30));
    for (const QJsonValue &v : o[u"alarms"_s].toArray()) {
        Alarm a;
        a.id = v[u"id"_s].toString();
        if (a.id.isEmpty() || alarm(a.id) || m_alarms.size() >= 50) continue;
        a.hour = int(whole(v[u"hour"_s], 0, 23));
        a.minute = int(whole(v[u"minute"_s], 0, 59));
        a.days = int(whole(v[u"days"_s], 0, 127));
        a.label = words(v[u"label"_s]);
        a.tune = tuneOf(v[u"tune"_s]);
        a.rang = v[u"rang"_s].toString();
        a.on = v[u"on"_s].toBool();
        a.due = a.on ? qint64(v[u"due"_s].toDouble()) : 0;
        a.snoozed = qint64(v[u"snoozed"_s].toDouble());
        // Long ago or nonsense: nobody wants to hear about that.
        if (a.on && (a.due <= 0 || a.due < now - Day || a.due > now + 9 * Day)) {
            if (a.days || a.due <= 0 || a.due > now) a.due = following(a, now);
            else { a.on = false; a.due = 0; }
        }
        // The time zone may have changed since.
        if (a.on && a.due > now) a.due = following(a, now);
        if (a.snoozed < now - Day || a.snoozed > now + Day) a.snoozed = 0;
        m_alarms << a;
    }
    for (const QJsonValue &v : o[u"timers"_s].toArray()) {
        Timer t;
        t.id = v[u"id"_s].toString();
        if (t.id.isEmpty() || timer(t.id) || alarm(t.id) || m_timers.size() >= 20) continue;
        t.name = words(v[u"name"_s]);
        t.total = whole(v[u"total"_s], 1000, 200 * 60 * Minute);
        t.left = whole(v[u"left"_s], 0, t.total);
        t.running = v[u"running"_s].toBool();
        // The steady clock starts over with the computer, so go by the time of day here.
        if (t.running) t.end = up + std::min<qint64>(qint64(v[u"end"_s].toDouble()) - now, t.total);
        else if (v[u"fired"_s].toBool() || t.left <= 0) t.left = t.total;
        m_timers << t;
    }
    for (const QJsonValue &v : o[u"rings"_s].toArray()) {   // stopped in the middle of ringing
        Ring r{v[u"id"_s].toString(), v[u"kind"_s].toString(), words(v[u"label"_s]), v[u"tune"_s].toString(), qint64(v[u"since"_s].toDouble()), qint64(v[u"at"_s].toDouble())};
        if (Timer *t = timer(r.id)) { t->fired = true; t->left = 0; r.kind = u"timer"_s; r.tune = u"timer"_s; }
        else if (alarm(r.id)) { r.kind = u"alarm"_s; r.tune = tuneOf(v[u"tune"_s]); }
        else continue;
        m_rings << r;
    }
    const QJsonObject s = o[u"watch"_s].toObject();
    m_watchOn = s[u"on"_s].toBool();
    m_watchHeld = whole(s[u"held"_s], 0, 1000 * Day);
    m_watchFrom = up - std::max<qint64>(0, now - qint64(s[u"from"_s].toDouble()));
    for (const QJsonValue &l : s[u"laps"_s].toArray()) if (m_laps.size() < 999) m_laps << whole(l, 0, 1000 * Day);
    if (!m_rings.isEmpty()) Q_EMIT ringing();
    tick();
}
