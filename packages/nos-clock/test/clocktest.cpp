// The alarm and timer rules against a pretend clock. Run with TZ=America/Toronto.
#include "keeper.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QFile>
#include <QJsonArray>
#include <QTemporaryDir>
#include <cstdio>
#include <memory>

static int bad = 0;
#define CHECK(x) do { if (!(x)) { ++bad; std::printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)

static qint64 wallNow, steadyNow;
static QStringList notes;
static QTemporaryDir dir;
static qint64 at(const char *s) { return QDateTime::fromString(QString::fromLatin1(s), QStringLiteral("yyyy-MM-dd HH:mm")).toMSecsSinceEpoch(); }
static std::unique_ptr<Keeper> make(bool keep = false) {
    const QString f = dir.filePath(QStringLiteral("clock.json"));
    if (!keep) QFile::remove(f);
    auto k = std::make_unique<Keeper>(f);
    k->wall = [] { return wallNow; };
    k->steady = [] { return steadyNow; };
    QObject::connect(k.get(), &Keeper::notice, [](const QString &a, const QString &b) { notes << a + QLatin1Char('|') + b; });
    k->load();
    return k;
}
static void pass(qint64 ms) { wallNow += ms; steadyNow += ms; }
// Lets time go by the way the kernel timers would: straight to each next thing.
static void until(Keeper &k, qint64 to) {
    while (true) {
        const qint64 w = k.nextWall(), s = k.nextSteady();
        qint64 step = to - wallNow;
        if (w) step = std::min(step, std::max<qint64>(0, w - wallNow));
        if (s) step = std::min(step, std::max<qint64>(0, s - steadyNow));
        pass(step);
        k.tick();
        if (wallNow >= to) return;
    }
}
static QJsonObject alarm(const Keeper &k, int i = 0) { return k.state()["alarms"].toArray()[i].toObject(); }
static QJsonObject timer(const Keeper &k, int i = 0) { return k.state()["timers"].toArray()[i].toObject(); }
static qint64 due(const Keeper &k, int i = 0) { return qint64(alarm(k, i)["due"].toDouble()); }
static QJsonObject with(int h, int m, int days = 0) { return {{"hour", h}, {"minute", m}, {"days", days}, {"label", "  Up\n now "}, {"tune", "skip"}}; }

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    steadyNow = 5000;

    // Once: later today, then off
    wallNow = at("2026-12-01 10:00");
    auto k = make();
    CHECK(k->act("alarm", with(11, 30)));
    CHECK(due(*k) == at("2026-12-01 11:30") && alarm(*k)["label"] == "Up now");
    until(*k, at("2026-12-01 11:29"));
    CHECK(k->rings().isEmpty());
    until(*k, at("2026-12-01 11:30"));
    CHECK(k->rings().size() == 1 && !alarm(*k)["on"].toBool() && due(*k) == 0);
    const QString id = alarm(*k)["id"].toString();
    // Snooze, twice, then stop
    CHECK(k->act("snooze", {{"id", id}}) && k->rings().isEmpty());
    CHECK(!k->act("snooze", {{"id", id}}));
    until(*k, at("2026-12-01 11:39"));
    CHECK(k->rings().isEmpty());
    until(*k, at("2026-12-01 11:40"));
    CHECK(k->rings().size() == 1);
    k->act("snooze", {{"id", id}});
    CHECK(k->act("stop", {{"id", id}}));
    until(*k, at("2026-12-03 12:00"));
    CHECK(k->rings().isEmpty() && notes.isEmpty());
    // Already past today means tomorrow
    CHECK(k->act("switch", {{"id", id}, {"on", true}}) && due(*k) == at("2026-12-04 11:30"));
    CHECK(k->act("drop", {{"id", id}}) && !k->act("drop", {{"id", id}}));

    // Monday and Wednesday (2026-12-01 is a Tuesday)
    wallNow = at("2026-12-01 10:00");
    k = make();
    k->act("alarm", with(7, 0, 0b101));
    CHECK(due(*k) == at("2026-12-02 07:00"));
    until(*k, at("2026-12-02 07:00"));
    CHECK(k->rings().size() == 1 && due(*k) == at("2026-12-07 07:00"));
    // Nobody comes
    until(*k, at("2026-12-02 07:09"));
    CHECK(k->rings().size() == 1);
    until(*k, at("2026-12-02 07:11"));
    CHECK(k->rings().isEmpty() && notes.size() == 1 && notes[0].contains("Up now"));
    notes.clear();
    // A weekly one
    k->act("alarm", with(7, 0, 0b100));
    until(*k, at("2026-12-09 07:00"));
    CHECK(due(*k, 1) == at("2026-12-16 07:00"));

    // Summer time, Toronto: 2027-03-14 02:30 does not exist, 2027-11-07 01:30 comes twice
    wallNow = at("2027-03-13 12:00");
    k = make();
    k->act("alarm", with(2, 30, 127));
    CHECK(due(*k) == at("2027-03-14 03:30"));
    until(*k, at("2027-03-14 04:00"));
    CHECK(due(*k) == at("2027-03-15 02:30"));
    k = make();
    k->act("alarm", with(7, 0, 127));
    until(*k, at("2027-03-14 06:59"));
    CHECK(due(*k) == at("2027-03-15 07:00") || due(*k) == at("2027-03-14 07:00"));
    wallNow = at("2027-11-06 12:00");
    k = make();
    k->act("alarm", with(1, 30, 127));
    const qint64 first = due(*k);
    int times = 0;
    while (wallNow < at("2027-11-07 12:00")) { pass(60000); k->tick(); if (!k->rings().isEmpty()) { ++times; k->act("stop", {{"id", "1"}}); } }
    CHECK(times == 1 && first < at("2027-11-07 02:30") && due(*k) == at("2027-11-08 01:30"));

    // The clock put back a minute just after ringing does not ring it again
    notes.clear();
    wallNow = at("2026-12-01 06:59");
    k = make();
    k->act("alarm", with(7, 0, 127));
    until(*k, at("2026-12-01 07:00"));
    wallNow -= 30000;
    k->moved();
    CHECK(k->rings().size() == 1);             // still ringing
    k->act("stop", {{"id", "1"}});
    until(*k, at("2026-12-01 07:05"));
    CHECK(k->rings().isEmpty() && due(*k) == at("2026-12-02 07:00"));
    // Rung under a clock years ahead, then corrected
    wallNow = at("2030-01-01 06:59"); k->moved();
    notes.clear();
    until(*k, at("2030-01-01 07:00"));
    CHECK(k->rings().size() == 1);
    k->act("stop", {{"id", "1"}});
    wallNow = at("2026-12-01 08:00"); k->moved();
    CHECK(due(*k) == at("2026-12-02 07:00"));
    // Forward past it, by a little and by a lot
    notes.clear();
    wallNow = at("2026-12-02 07:05"); k->moved();
    CHECK(k->rings().size() == 1 && notes.isEmpty());
    k->act("stop", {{"id", "1"}});
    wallNow = at("2026-12-03 09:00"); k->moved();
    CHECK(k->rings().isEmpty() && notes.size() == 1 && due(*k) == at("2026-12-04 07:00"));

    // Away and back: missed while off, and ringing when it died
    notes.clear();
    wallNow = at("2026-12-04 06:00"); k->moved();
    k = make(true);
    CHECK(k->state()["alarms"].toArray().size() == 1 && due(*k) == at("2026-12-04 07:00"));
    wallNow = at("2026-12-04 09:00");
    k = make(true);
    CHECK(k->rings().isEmpty() && notes.size() == 1 && due(*k) == at("2026-12-05 07:00"));
    until(*k, at("2026-12-05 07:00"));
    pass(20000);
    k = make(true);
    CHECK(k->rings().size() == 1);
    k->act("stop", {{"id", "1"}});
    wallNow = at("2026-12-20 12:00"); notes.clear();
    k = make(true);
    CHECK(notes.isEmpty() && due(*k) == at("2026-12-21 07:00"));   // weeks ago: not a word

    // Timers keep to the steady clock
    notes.clear();
    k = make();
    CHECK(k->act("timer", {{"ms", 60000}, {"name", "Tea"}}));
    const QString t = timer(*k)["id"].toString();
    pass(20000);
    wallNow += 5 * 3600000; k->moved();
    CHECK(timer(*k)["left"].toDouble() == 40000 && k->rings().isEmpty());
    k->act("run", {{"id", t}, {"on", false}});
    pass(600000); k->tick();
    CHECK(timer(*k)["left"].toDouble() == 40000);
    k->act("run", {{"id", t}, {"on", true}});
    k->act("more", {{"id", t}, {"ms", 60000}});
    CHECK(timer(*k)["left"].toDouble() == 100000 && timer(*k)["total"].toDouble() == 100000);
    pass(30000);
    k = make(true);                             // the keeper restarted
    CHECK(timer(*k)["left"].toDouble() == 70000);
    steadyNow = 100;                            // the computer restarted, and took ten seconds
    wallNow += 10000;
    k = make(true);
    CHECK(timer(*k)["left"].toDouble() == 60000);
    until(*k, wallNow + 60000);
    CHECK(k->rings().size() == 1 && k->rings()[0].kind == "timer");
    k->act("more", {{"id", t}, {"ms", 60000}});
    CHECK(k->rings().isEmpty() && timer(*k)["running"].toBool());
    until(*k, wallNow + 60000);
    k = make(true);
    CHECK(k->rings().size() == 1);
    k->act("stop", {{"id", t}});
    CHECK(k->rings().isEmpty() && timer(*k)["left"].toDouble() == timer(*k)["total"].toDouble() && !timer(*k)["running"].toBool());
    k->act("run", {{"id", t}, {"on", true}});
    until(*k, wallNow + 600000);                // rings, nobody comes
    CHECK(k->rings().isEmpty() && notes.size() == 1 && !timer(*k)["fired"].toBool());
    k->act("run", {{"id", t}, {"on", true}});
    pass(3600000); k->tick();                   // slept through it
    CHECK(k->rings().isEmpty() && notes.size() == 2);

    // Stopwatch
    k = make();
    k->act("watch", {{"on", true}});
    pass(1500); k->act("lap", {});
    pass(500); wallNow += 99999999; k->moved();
    k->act("watch", {{"on", false}});
    CHECK(k->state()["watch"].toObject()["held"].toDouble() == 2000 && k->state()["watch"].toObject()["laps"].toArray()[0].toDouble() == 1500);
    CHECK(!k->act("lap", {}));
    k->act("watch", {{"on", true}});
    pass(1000);
    k = make(true);
    CHECK(qint64(k->state()["watch"].toObject()["from"].toDouble()) == wallNow - 1000);
    k->act("clear", {});
    CHECK(k->state()["watch"].toObject()["held"].toDouble() == 0 && k->state()["watch"].toObject()["laps"].toArray().isEmpty());

    // Nonsense
    CHECK(!k->act("what", {}) && !k->act("alarm", {{"id", "99"}}) && !k->act("run", {}) && !k->act("stop", {{"id", "7"}}));
    k->act("alarm", {{"hour", 1e300}, {"minute", -4}, {"days", 9999}, {"label", QString(500, 'x')}, {"tune", "../../etc/passwd"}});
    CHECK(alarm(*k)["hour"] == 23 && alarm(*k)["minute"] == 0 && alarm(*k)["days"] == 127 && alarm(*k)["label"].toString().size() == 60 && alarm(*k)["tune"] == "sunrise");
    for (int i = 0; i < 100; ++i) { k->act("alarm", with(1, 1)); k->act("timer", {{"ms", 5000}}); }
    CHECK(k->state()["alarms"].toArray().size() == 50 && k->state()["timers"].toArray().size() == 20);
    QFile f(dir.filePath("clock.json"));
    f.open(QIODevice::WriteOnly); f.write("{oh no"); f.close();
    k = make(true);
    CHECK(k->state()["alarms"].toArray().isEmpty() && QFile::exists(dir.filePath("clock.json.bad")));
    f.open(QIODevice::WriteOnly); f.write(R"({"alarms":[5,{"id":"1"},{"id":"1"},{"id":"2","on":true,"due":1e18}],"timers":["x",{"id":"3","running":true,"end":-5}],"rings":[{"id":"77"}],"last":-3})"); f.close();
    k = make(true);
    CHECK(k->state()["alarms"].toArray().size() == 2 && k->rings().isEmpty() && due(*k, 1) > wallNow);

    std::printf("%d failed\n", bad);
    return bad ? 1 : 0;
}
