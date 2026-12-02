#include "events.h"
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimeZone>
#include <QUuid>
#include <algorithm>

Events::Events(QObject *parent) : QObject(parent) {
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    QDir().mkpath(dir);
    m_file = dir + QStringLiteral("/calendar.ics");
    load();
}

QString Events::documents() const {
    return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
}

void Events::touch() {
    ++m_revision;
    Q_EMIT changed();
}

// ---------- when things happen

bool Events::happens(const Event &e, QDate d) const {
    const int span = std::clamp(e.days, 1, 366);
    for (int k = 0; k < span; ++k) {
        const QDate c = d.addDays(-k);
        if (c < e.day) break;
        if (e.repeat.isEmpty()) { if (c == e.day) return true; }
        else if (e.repeat == QLatin1String("day")) return true;
        else if (e.repeat == QLatin1String("week")) { if (e.day.daysTo(c) % 7 == 0) return true; }
        else if (e.repeat == QLatin1String("month")) { if (c.day() == e.day.day()) return true; }
        else if (e.repeat == QLatin1String("year")) { if (c.day() == e.day.day() && c.month() == e.day.month()) return true; }
    }
    return false;
}

QVariantMap Events::toMap(const Event &e) const {
    return {{QStringLiteral("uid"), e.uid}, {QStringLiteral("title"), e.title}, {QStringLiteral("notes"), e.notes},
            {QStringLiteral("repeat"), e.repeat}, {QStringLiteral("allDay"), e.allDay}, {QStringLiteral("days"), e.days},
            {QStringLiteral("start"), e.start}, {QStringLiteral("end"), e.end}, {QStringLiteral("color"), e.color},
            {QStringLiteral("y"), e.day.year()}, {QStringLiteral("m"), e.day.month()}, {QStringLiteral("d"), e.day.day()},
            {QStringLiteral("dayOf"), 1}};
}

QVariantList Events::on(int y, int m, int d) const {
    const QDate day(y, m, d);
    QVector<const Event *> hits;
    for (const Event &e : m_list)
        if (happens(e, day)) hits << &e;
    std::sort(hits.begin(), hits.end(), [](const Event *a, const Event *b) {
        if (a->allDay != b->allDay) return a->allDay;
        if (a->start != b->start) return a->start < b->start;
        return a->title.localeAwareCompare(b->title) < 0;
    });
    QVariantList out;
    for (const Event *e : hits) {
        QVariantMap v = toMap(*e);
        // For an event lasting several days, which day of it this is.
        if (e->days > 1) {
            Event one = *e;
            one.days = 1;
            int k = 0;
            while (k < e->days - 1 && !happens(one, day.addDays(-k))) ++k;
            v[QStringLiteral("dayOf")] = k + 1;
        }
        out << v;
    }
    return out;
}

QVariantList Events::marks(int y, int m) const {
    const QDate first(y, m, 1);
    QVariantList out;
    for (int i = 0; i < first.daysInMonth(); ++i) {
        const QDate d = first.addDays(i);
        QVariantList colors;
        for (const Event &e : m_list) {
            if (colors.size() == 3) break;
            if (happens(e, d)) colors << e.color;
        }
        out << QVariant(colors);
    }
    return out;
}

// ---------- changes

QString Events::save(const QVariantMap &v) {
    Event e;
    e.uid = v.value(QStringLiteral("uid")).toString();
    if (e.uid.isEmpty()) e.uid = QUuid::createUuid().toString(QUuid::WithoutBraces) + QStringLiteral("@nos");
    e.title = v.value(QStringLiteral("title")).toString().trimmed();
    if (e.title.isEmpty()) e.title = QStringLiteral("Something");
    e.notes = v.value(QStringLiteral("notes")).toString();
    e.repeat = v.value(QStringLiteral("repeat")).toString();
    e.day = QDate(v.value(QStringLiteral("y")).toInt(), v.value(QStringLiteral("m")).toInt(), v.value(QStringLiteral("d")).toInt());
    if (!e.day.isValid()) e.day = QDate::currentDate();
    e.allDay = v.value(QStringLiteral("allDay")).toBool();
    e.days = std::clamp(v.value(QStringLiteral("days"), 1).toInt(), 1, 366);
    e.start = std::clamp(v.value(QStringLiteral("start")).toInt(), 0, 1439);
    e.end = std::clamp(v.value(QStringLiteral("end")).toInt(), e.start + 5, 1440);
    if (!e.allDay) e.days = 1;
    e.color = std::clamp(v.value(QStringLiteral("color")).toInt(), 0, 5);
    auto it = std::find_if(m_list.begin(), m_list.end(), [&](const Event &x) { return x.uid == e.uid; });
    if (it != m_list.end()) *it = e; else m_list << e;
    write();
    touch();
    return e.uid;
}

QVariantMap Events::remove(const QString &uid) {
    auto it = std::find_if(m_list.begin(), m_list.end(), [&](const Event &x) { return x.uid == uid; });
    if (it == m_list.end()) return {};
    QVariantMap gone = toMap(*it);
    m_list.erase(it);
    write();
    touch();
    return gone;
}

int Events::import(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly) || f.size() > 32 * 1024 * 1024) return -1;
    bool ok = false;
    const QVector<Event> in = parse(f.readAll(), &ok);
    if (!ok) return -1;
    for (const Event &e : in) {
        auto it = std::find_if(m_list.begin(), m_list.end(), [&](const Event &x) { return x.uid == e.uid; });
        if (it != m_list.end()) *it = e; else m_list << e;
    }
    if (!in.isEmpty()) { write(); touch(); }
    return in.size();
}

QString Events::exportTo(const QString &path) const {
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly)) return QStringLiteral("That folder can't be written to.");
    f.write(serialize(m_list));
    return f.commit() ? QString() : QStringLiteral("That didn't save.");
}

void Events::load() {
    QFile f(m_file);
    if (!f.open(QIODevice::ReadOnly)) return;
    bool ok = false;
    m_list = parse(f.readAll(), &ok);
}

void Events::write() {
    QSaveFile f(m_file);
    if (!f.open(QIODevice::WriteOnly)) return;
    f.write(serialize(m_list));
    f.commit();
}

// ---------- the iCalendar file (RFC 5545), the parts a personal calendar needs

static QString unescape(QString s) {
    QString out;
    for (int i = 0; i < s.size(); ++i) {
        if (s[i] == u'\\' && i + 1 < s.size()) {
            const QChar n = s[++i];
            out += (n == u'n' || n == u'N') ? QChar(u'\n') : n;
        } else out += s[i];
    }
    return out;
}

static QString escape(const QString &s) {
    QString out = s;
    out.replace(u'\\', QStringLiteral("\\\\")).replace(u';', QStringLiteral("\;")).replace(u',', QStringLiteral("\\,"))
       .replace(QStringLiteral("\r\n"), QStringLiteral("\\n")).replace(u'\n', QStringLiteral("\\n"));
    return out;
}

// A date or date-time value: the local day and minute it means.
static bool when(const QString &params, const QString &value, QDate *day, int *minute, bool *dateOnly) {
    *dateOnly = params.contains(QLatin1String("VALUE=DATE"), Qt::CaseInsensitive) && !params.contains(QLatin1String("DATE-TIME"), Qt::CaseInsensitive);
    if (value.size() == 8) *dateOnly = true;
    *day = QDate::fromString(value.left(8), QStringLiteral("yyyyMMdd"));
    if (!day->isValid()) return false;
    if (*dateOnly) { *minute = 0; return true; }
    QTime t = QTime::fromString(value.mid(9, 6), QStringLiteral("HHmmss"));
    if (!t.isValid()) t = QTime::fromString(value.mid(9, 4), QStringLiteral("HHmm"));
    if (!t.isValid()) t = QTime(0, 0);
    QDateTime dt(*day, t);
    if (value.endsWith(u'Z')) {
        dt = QDateTime(*day, t, QTimeZone::UTC).toLocalTime();
    } else {
        const int at = params.indexOf(QLatin1String("TZID="), 0, Qt::CaseInsensitive);
        if (at >= 0) {
            QString id = params.mid(at + 5).section(u';', 0, 0).remove(u'"');
            const QTimeZone zone(id.toUtf8());
            if (zone.isValid()) dt = QDateTime(*day, t, zone).toLocalTime();
        }
    }
    *day = dt.date();
    *minute = dt.time().hour() * 60 + dt.time().minute();
    return true;
}

QVector<Events::Event> Events::parse(const QByteArray &data, bool *ok) {
    // Long lines are folded: a line starting with a space continues the one before.
    QStringList lines;
    for (QString l : QString::fromUtf8(data).split(u'\n')) {
        if (l.endsWith(u'\r')) l.chop(1);
        if ((l.startsWith(u' ') || l.startsWith(u'\t')) && !lines.isEmpty()) lines.last() += l.mid(1);
        else lines << l;
    }
    *ok = std::any_of(lines.cbegin(), lines.cend(), [](const QString &l) { return l.trimmed().compare(QLatin1String("BEGIN:VCALENDAR"), Qt::CaseInsensitive) == 0; });
    QVector<Event> out;
    if (!*ok) return out;
    Event e;
    bool in = false, nested = false;
    QDate endDay;
    int endMinute = 0;
    bool hasEnd = false, endDateOnly = false;
    for (const QString &l : std::as_const(lines)) {
        const int colon = l.indexOf(u':');
        if (colon < 0) continue;
        const QString head = l.left(colon), value = l.mid(colon + 1);
        const QString name = head.section(u';', 0, 0).toUpper(), params = head.section(u';', 1);
        if (name == QLatin1String("BEGIN")) {
            if (value.trimmed().compare(QLatin1String("VEVENT"), Qt::CaseInsensitive) == 0) { e = Event(); in = true; hasEnd = false; }
            else if (in) nested = true;   // an alarm inside the event
            continue;
        }
        if (name == QLatin1String("END")) {
            if (nested) { nested = false; continue; }
            if (!in || value.trimmed().compare(QLatin1String("VEVENT"), Qt::CaseInsensitive) != 0) continue;
            in = false;
            if (!e.day.isValid()) continue;
            if (hasEnd) {
                if (e.allDay) e.days = std::clamp(int(e.day.daysTo(endDay)), 1, 366);
                else {
                    const qint64 span = e.day.daysTo(endDay);
                    if (span == 0) e.end = std::max(endMinute, e.start + 5);
                    else if (span == 1 && endMinute == 0) e.end = 1440;
                    else { e.end = endMinute ? endMinute : 1440; e.days = std::clamp(int(span) + (endMinute ? 1 : 0), 1, 366); }
                }
            } else if (!e.allDay) e.end = std::min(1440, e.start + 60);
            e.end = std::clamp(e.end, 0, 1440);
            if (e.uid.isEmpty()) e.uid = QUuid::createUuid().toString(QUuid::WithoutBraces) + QStringLiteral("@nos");
            if (e.title.isEmpty()) e.title = QStringLiteral("Something");
            out << e;
            continue;
        }
        if (!in || nested) continue;
        if (name == QLatin1String("UID")) e.uid = value.trimmed();
        else if (name == QLatin1String("SUMMARY")) e.title = unescape(value).trimmed();
        else if (name == QLatin1String("DESCRIPTION")) e.notes = unescape(value);
        else if (name == QLatin1String("X-NOS-COLOR")) e.color = std::clamp(value.toInt(), 0, 5);
        else if (name == QLatin1String("DTSTART")) {
            bool dateOnly = false;
            if (when(params, value.trimmed(), &e.day, &e.start, &dateOnly)) e.allDay = dateOnly;
        } else if (name == QLatin1String("DTEND")) {
            hasEnd = when(params, value.trimmed(), &endDay, &endMinute, &endDateOnly);
        } else if (name == QLatin1String("RRULE")) {
            const QString freq = value.section(QLatin1String("FREQ="), 1).section(u';', 0, 0).toUpper();
            static const QHash<QString, QString> kinds{{QStringLiteral("DAILY"), QStringLiteral("day")}, {QStringLiteral("WEEKLY"), QStringLiteral("week")},
                                                       {QStringLiteral("MONTHLY"), QStringLiteral("month")}, {QStringLiteral("YEARLY"), QStringLiteral("year")}};
            e.repeat = kinds.value(freq);
        }
    }
    return out;
}

// Lines longer than 75 bytes are folded, never inside a character.
static void line(QByteArray &out, const QString &text) {
    QByteArray l;
    for (const QChar c : text) {
        const QByteArray b = QString(c).toUtf8();
        if (l.size() + b.size() > 74) { out += l + "\r\n "; l.clear(); }
        l += b;
    }
    out += l + "\r\n";
}

QByteArray Events::serialize(const QVector<Event> &list) {
    QByteArray out;
    line(out, QStringLiteral("BEGIN:VCALENDAR"));
    line(out, QStringLiteral("VERSION:2.0"));
    line(out, QStringLiteral("PRODID:-//nOS//Calendar//EN"));
    const QString stamp = QDateTime::currentDateTimeUtc().toString(QStringLiteral("yyyyMMdd'T'HHmmss'Z'"));
    static const QHash<QString, QString> freq{{QStringLiteral("day"), QStringLiteral("DAILY")}, {QStringLiteral("week"), QStringLiteral("WEEKLY")},
                                              {QStringLiteral("month"), QStringLiteral("MONTHLY")}, {QStringLiteral("year"), QStringLiteral("YEARLY")}};
    for (const Event &e : list) {
        line(out, QStringLiteral("BEGIN:VEVENT"));
        line(out, QStringLiteral("UID:") + e.uid);
        line(out, QStringLiteral("DTSTAMP:") + stamp);
        line(out, QStringLiteral("SUMMARY:") + escape(e.title));
        if (e.allDay) {
            line(out, QStringLiteral("DTSTART;VALUE=DATE:") + e.day.toString(QStringLiteral("yyyyMMdd")));
            line(out, QStringLiteral("DTEND;VALUE=DATE:") + e.day.addDays(e.days).toString(QStringLiteral("yyyyMMdd")));
        } else {
            // Local time with no zone: it stays at the same hour wherever the computer is.
            auto at = [](QDate d, int minute) {
                d = d.addDays(minute / 1440);
                minute %= 1440;
                return d.toString(QStringLiteral("yyyyMMdd")) + QStringLiteral("T%1%2").arg(minute / 60, 2, 10, QLatin1Char('0')).arg(minute % 60, 2, 10, QLatin1Char('0')) + QStringLiteral("00");
            };
            line(out, QStringLiteral("DTSTART:") + at(e.day, e.start));
            line(out, QStringLiteral("DTEND:") + at(e.day.addDays(e.days - 1), e.end));
        }
        if (freq.contains(e.repeat)) line(out, QStringLiteral("RRULE:FREQ=") + freq.value(e.repeat));
        if (!e.notes.isEmpty()) line(out, QStringLiteral("DESCRIPTION:") + escape(e.notes));
        line(out, QStringLiteral("X-NOS-COLOR:") + QString::number(e.color));
        line(out, QStringLiteral("END:VEVENT"));
    }
    line(out, QStringLiteral("END:VCALENDAR"));
    return out;
}
