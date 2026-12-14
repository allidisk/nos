#include "native.h"
#include <QDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QStandardPaths>
#include <algorithm>

static const QString Engine = QStringLiteral("/usr/lib/nos/native");

Native::Native(QObject *parent) : QObject(parent) {
    connect(&m_look, &QProcess::finished, this, [this] {
        const QVariantMap o = QJsonDocument::fromJson(m_look.readAllStandardOutput()).object().toVariantMap();
        if (o.contains(QStringLiteral("games"))) {
            m_games = o.value(QStringLiteral("games")).toList();
            if (m_asking) m_online = o.value(QStringLiteral("online")).toBool();
            m_steam = o.value(QStringLiteral("steam")).toBool();
        }
        Q_EMIT changed();
        // What is here shows at once. What is new follows.
        const bool ask = m_againAsk || !m_started;
        if (m_again || ask) { m_started = true; m_again = m_againAsk = false; look(ask); }
    });
    connect(&m_do, &QProcess::readyReadStandardOutput, this, &Native::read);
    const auto ended = [this] {
        if (m_now.id.isEmpty()) return;
        read();
        const Job j = m_now;
        const bool ok = m_ok;
        const QString why = ok ? QString() : m_stopping ? QStringLiteral("cancelled") : !m_error.isEmpty() ? m_error : QStringLiteral("That didn't work. Try again.");
        m_now = {};
        m_stopping = false;
        look(false);
        Q_EMIT jobsChanged();
        Q_EMIT done(j.action, j.id, ok, why);
        next();
    };
    connect(&m_do, &QProcess::finished, this, ended);
    connect(&m_do, &QProcess::errorOccurred, this, [ended](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) ended(); });
    look(false);
}
// Closing the Market stops a download. The engine clears up after itself.
Native::~Native() {
    m_look.disconnect();
    m_do.disconnect();
    if (m_do.state() != QProcess::NotRunning) { m_do.terminate(); m_do.waitForFinished(4000); }
    if (m_look.state() != QProcess::NotRunning) { m_look.kill(); m_look.waitForFinished(500); }
}
void Native::look(bool ask) {
    if (m_look.state() != QProcess::NotRunning) { (ask ? m_againAsk : m_again) = true; return; }
    m_asking = ask;
    m_look.start(Engine, ask ? QStringList{QStringLiteral("list"), QStringLiteral("--look")} : QStringList{QStringLiteral("list")});
}
void Native::read() {
    while (m_do.canReadLine()) {
        const QJsonObject o = QJsonDocument::fromJson(m_do.readLine()).object();
        if (o.contains(QStringLiteral("percent"))) { m_percent = o.value(QStringLiteral("percent")).toInt(); Q_EMIT jobsChanged(); }
        if (o.value(QStringLiteral("ok")).toBool()) m_ok = true;
        if (o.contains(QStringLiteral("error"))) m_error = o.value(QStringLiteral("error")).toString();
    }
}
int Native::updates() const {
    return int(std::count_if(m_games.begin(), m_games.end(), [](const QVariant &g) { return g.toMap().value(QStringLiteral("update")).toBool(); }));
}
QVariantMap Native::jobs() const {
    QVariantMap out;
    for (const Job &j : m_queue) out.insert(j.id, QVariantMap{{QStringLiteral("action"), j.action}, {QStringLiteral("percent"), -1}, {QStringLiteral("stopping"), false}});
    if (!m_now.id.isEmpty()) out.insert(m_now.id, QVariantMap{{QStringLiteral("action"), m_now.action}, {QStringLiteral("percent"), m_percent}, {QStringLiteral("stopping"), m_stopping}});
    return out;
}
QVariantMap Native::game(const QString &id) const {
    for (const QVariant &g : m_games) if (g.toMap().value(QStringLiteral("id")).toString() == id) return g.toMap();
    return {};
}
QVariantList Native::search(const QString &text) const {
    const QStringList words = text.split(u' ', Qt::SkipEmptyParts);
    QVariantList out;
    for (const QVariant &v : m_games) {
        const QVariantMap g = v.toMap();
        const QString all = g.value(QStringLiteral("name")).toString() + u' ' + g.value(QStringLiteral("maker")).toString() + u' ' + g.value(QStringLiteral("words")).toString();
        if (!words.isEmpty() && std::all_of(words.begin(), words.end(), [&](const QString &w) { return all.contains(w, Qt::CaseInsensitive); })) out << v;
    }
    return out;
}
void Native::run(const QString &action, const QString &id) {
    if (jobs().contains(id) || game(id).isEmpty()) return;
    m_queue.enqueue({action, id});
    next();
    Q_EMIT jobsChanged();
}
void Native::updateAll() {
    const QVariantList all = m_games;
    for (const QVariant &v : all) if (v.toMap().value(QStringLiteral("update")).toBool()) run(QStringLiteral("update"), v.toMap().value(QStringLiteral("id")).toString());
}
void Native::next() {
    if (!m_now.id.isEmpty() || m_queue.isEmpty() || m_do.state() != QProcess::NotRunning) return;
    m_now = m_queue.dequeue();
    m_percent = 0;
    m_ok = false;
    m_error.clear();
    m_do.start(Engine, {m_now.action, m_now.id});
    Q_EMIT jobsChanged();
}
void Native::cancel(const QString &id) {
    if (m_now.id == id) { m_stopping = true; m_do.terminate(); }
    else m_queue.removeIf([&](const Job &j) { return j.id == id; });
    Q_EMIT jobsChanged();
}
// This version, also when the one from Steam was picked in the Game Manager: this is its page.
void Native::open(const QString &id) {
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/applications/") + id + QStringLiteral(".desktop"));
    if (game(id).isEmpty() || !f.open(QIODevice::ReadOnly)) return;
    QString exec, dir;
    for (const QString &l : QString::fromUtf8(f.readAll()).split(u'\n')) {
        if (l.startsWith(QLatin1String("X-Nos-Run="))) exec = l.mid(10);
        if (l.startsWith(QLatin1String("Path="))) dir = l.mid(5);
    }
    if (exec.isEmpty() || !QProcess::startDetached(exec, {}, dir)) Q_EMIT done(QStringLiteral("open"), id, false, QStringLiteral("It couldn't start."));
}
void Native::getSteam() const { QProcess::startDetached(QStringLiteral("nos-games"), {}); }
