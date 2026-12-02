#include "world.h"
#include <QDBusConnection>
#include <QDateTime>
#include <QLocale>
#include <QSet>
#include <QTimeZone>
#include <algorithm>
#include <ctime>

using namespace Qt::StringLiterals;

// Big places the time zone list has no line for.
static const char *const More[][2] = {
    {"Beijing", "Asia/Shanghai"}, {"Shenzhen", "Asia/Shanghai"}, {"Guangzhou", "Asia/Shanghai"}, {"Mumbai", "Asia/Kolkata"}, {"New Delhi", "Asia/Kolkata"},
    {"Bangalore", "Asia/Kolkata"}, {"Chennai", "Asia/Kolkata"}, {"Osaka", "Asia/Tokyo"}, {"Kyoto", "Asia/Tokyo"}, {"Busan", "Asia/Seoul"}, {"Hanoi", "Asia/Bangkok"},
    {"Abu Dhabi", "Asia/Dubai"}, {"Tel Aviv", "Asia/Jerusalem"}, {"San Francisco", "America/Los_Angeles"}, {"Seattle", "America/Los_Angeles"},
    {"Las Vegas", "America/Los_Angeles"}, {"San Diego", "America/Los_Angeles"}, {"Portland", "America/Los_Angeles"}, {"Boston", "America/New_York"},
    {"Washington", "America/New_York"}, {"Miami", "America/New_York"}, {"Atlanta", "America/New_York"}, {"Philadelphia", "America/New_York"},
    {"Houston", "America/Chicago"}, {"Dallas", "America/Chicago"}, {"Austin", "America/Chicago"}, {"New Orleans", "America/Chicago"}, {"Nashville", "America/Chicago"},
    {"Salt Lake City", "America/Denver"}, {"Montreal", "America/Toronto"}, {"Ottawa", "America/Toronto"}, {"Quebec City", "America/Toronto"},
    {"Calgary", "America/Edmonton"}, {"Victoria", "America/Vancouver"}, {"Rio de Janeiro", "America/Sao_Paulo"}, {"Barcelona", "Europe/Madrid"},
    {"Milan", "Europe/Rome"}, {"Florence", "Europe/Rome"}, {"Munich", "Europe/Berlin"}, {"Frankfurt", "Europe/Berlin"}, {"Hamburg", "Europe/Berlin"},
    {"Cologne", "Europe/Berlin"}, {"Geneva", "Europe/Zurich"}, {"Edinburgh", "Europe/London"}, {"Manchester", "Europe/London"}, {"Liverpool", "Europe/London"},
    {"Lyon", "Europe/Paris"}, {"Marseille", "Europe/Paris"}, {"Krakow", "Europe/Warsaw"}, {"Saint Petersburg", "Europe/Moscow"}, {"Cape Town", "Africa/Johannesburg"},
    {"Canberra", "Australia/Sydney"}, {"Gold Coast", "Australia/Brisbane"}, {"Wellington", "Pacific/Auckland"}, {"Christchurch", "Pacific/Auckland"}};

// For comparing: no accents, no capitals.
static QString plain(const QString &s) {
    QString out;
    for (QChar c : s.normalized(QString::NormalizationForm_KD)) if (c.category() != QChar::Mark_NonSpacing) out += c.toLower();
    return out;
}
static QString countryOf(const QTimeZone &z) { return z.territory() == QLocale::AnyTerritory ? QString() : QLocale::territoryToString(z.territory()); }

World::World(QObject *parent) : QObject(parent), m_set(u"nos"_s, u"clock"_s) {
    static const QSet<QString> areas{u"Africa"_s, u"America"_s, u"Antarctica"_s, u"Arctic"_s, u"Asia"_s, u"Atlantic"_s, u"Australia"_s, u"Europe"_s, u"Indian"_s, u"Pacific"_s};
    QSet<QString> seen;
    const auto put = [&](const QString &city, const QString &zone) {
        const QTimeZone z(zone.toLatin1());
        if (!z.isValid()) return;
        const QString country = countryOf(z), key = city + u'|' + country;
        if (seen.contains(key)) return;
        seen.insert(key);
        m_all << Place{city, country, zone};
    };
    for (const auto &m : More) put(QString::fromLatin1(m[0]), QString::fromLatin1(m[1]));
    for (const QByteArray &id : QTimeZone::availableTimeZoneIds()) {
        const QString z = QString::fromLatin1(id);
        const qsizetype a = z.indexOf(u'/'), b = z.lastIndexOf(u'/');
        if (a < 0 || !areas.contains(z.left(a))) continue;
        put(z.mid(b + 1).replace(u'_', u' '), z);
    }
    std::sort(m_all.begin(), m_all.end(), [](const Place &a, const Place &b) { return QString::localeAwareCompare(a.city, b.city) < 0; });
    const QStringList kept = m_set.value(u"places"_s, QStringList{u"London|Europe/London"_s, u"New York|America/New_York"_s, u"Tokyo|Asia/Tokyo"_s}).toStringList();
    for (const QString &p : kept) if (m_places.size() < 24 && QTimeZone(p.section(u'|', 1).toLatin1()).isValid()) m_places << p;
    connect(&m_try, &QProcess::finished, this, [this] { if (!m_trying.isEmpty()) { m_trying.clear(); Q_EMIT tryingChanged(); } });
    connect(&m_ask, &QProcess::finished, this, [this] {
        const QString out = QString::fromUtf8(m_ask.readAllStandardOutput());   // "Volume: 0.40 [MUTED]"
        const bool s = out.contains(u"[MUTED]"_s) || (out.startsWith(u"Volume:"_s) && out.section(u' ', 1, 1).toDouble() < 0.02);
        if (s != m_silent) { m_silent = s; Q_EMIT silentChanged(); }
    });
    QDBusConnection::systemBus().connect(u"org.freedesktop.timedate1"_s, u"/org/freedesktop/timedate1"_s, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s, this, SLOT(zoneMoved()));
}
World::~World() {
    m_trying.clear();
    m_try.disconnect(this);
    m_ask.disconnect(this);
    for (QProcess *p : {&m_try, &m_ask}) if (p->state() != QProcess::NotRunning) { p->kill(); p->waitForFinished(300); }
}
void World::zoneMoved() { tzset(); Q_EMIT hereChanged(); }
QString World::here() const {
    const QString z = QString::fromLatin1(QTimeZone::systemTimeZoneId());
    return z.contains(u'/') ? z.section(u'/', -1).replace(u'_', u' ') : u"Here"_s;
}
QVariantList World::find(const QString &text) const {
    const QString t = plain(text.simplified());
    QVariantList first, rest;
    if (t.isEmpty()) return first;
    for (const Place &p : m_all) {
        const QString city = plain(p.city), country = plain(p.country);
        const QVariantMap m{{u"city"_s, p.city}, {u"country"_s, p.country}, {u"place"_s, QString(p.city + u'|' + p.zone)}};
        if (city.startsWith(t)) first << m; else if (city.contains(t) || country.startsWith(t)) rest << m;
    }
    return (first + rest).mid(0, 40);
}
bool World::add(const QString &place) {
    if (m_places.contains(place)) return true;
    if (m_places.size() >= 24 || !QTimeZone(place.section(u'|', 1).toLatin1()).isValid()) return false;
    m_places << place;
    save();
    return true;
}
void World::remove(const QString &place) { if (m_places.removeAll(place)) save(); }
void World::move(int from, int to) { if (from >= 0 && to >= 0 && from < m_places.size() && to < m_places.size() && from != to) { m_places.move(from, to); save(); } }
void World::save() { m_set.setValue(u"places"_s, m_places); Q_EMIT placesChanged(); }

QVariantMap World::look(const QString &place, double when) const {
    const QString city = place.section(u'|', 0, 0);
    const QTimeZone z(place.section(u'|', 1).toLatin1());
    const QDateTime here = QDateTime::fromMSecsSinceEpoch(qint64(when));
    const QDateTime there = z.isValid() ? here.toTimeZone(z) : here;
    const int apart = (there.offsetFromUtc() - here.offsetFromUtc()) / 60;
    const int h = std::abs(apart) / 60, m = std::abs(apart) % 60;
    QString diff = u"Same time"_s;
    if (apart) diff = (h ? QString::number(h) + (h == 1 && !m ? u" hour"_s : m ? u" h"_s : u" hours"_s) : QString()) + (h && m ? u" "_s : QString())
                      + (m ? QString::number(m) + u" min"_s : QString()) + (apart > 0 ? u" ahead"_s : u" behind"_s);
    const qint64 days = here.date().daysTo(there.date());
    return {{u"city"_s, city}, {u"country"_s, countryOf(z)}, {u"time"_s, QLocale().toString(there.time(), QLocale::ShortFormat)}, {u"diff"_s, diff},
            {u"day"_s, days > 0 ? u"Tomorrow"_s : days < 0 ? u"Yesterday"_s : u"Today"_s}, {u"date"_s, QLocale().toString(there.date(), u"dddd, MMMM d"_s)},
            {u"hour"_s, there.time().hour()}, {u"minute"_s, there.time().minute()}, {u"second"_s, there.time().second()}};
}
void World::checkSound() {
    if (m_ask.state() == QProcess::NotRunning) m_ask.start(u"wpctl"_s, {u"get-volume"_s, u"@DEFAULT_AUDIO_SINK@"_s});
}
void World::tryTune(const QString &tune) {
    const QString want = tune == m_trying ? QString() : tune;
    m_trying.clear();
    if (m_try.state() != QProcess::NotRunning) { m_try.kill(); m_try.waitForFinished(300); }
    m_trying = want;
    if (!want.isEmpty()) m_try.start(u"pw-play"_s, {u"--volume"_s, u"0.6"_s, u"/usr/share/nos/clock/"_s + want + u".wav"_s});
    Q_EMIT tryingChanged();
}
