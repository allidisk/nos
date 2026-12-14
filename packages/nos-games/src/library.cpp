#include "library.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>
#include <utility>

namespace {

QString fileUrl(const QString &path) { return path.isEmpty() ? QString() : QUrl::fromLocalFile(path).toString(); }

QByteArray slurp(const QString &path, qint64 most = 64 << 20) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly) || f.size() > most) return {};
    return f.readAll();
}

QJsonDocument json(const QString &path) { return QJsonDocument::fromJson(slurp(path)); }

// Steam's text files: "key" "value" pairs in braces. Only the first of each key is wanted here.
QHash<QString, QString> vdf(const QByteArray &text) {
    QHash<QString, QString> out;
    static const QRegularExpression pair(QStringLiteral("\"([^\"]+)\"\\s+\"((?:[^\"\\\\]|\\\\.)*)\""));
    for (auto m = pair.globalMatch(QString::fromUtf8(text)); m.hasNext();) {
        const auto x = m.next();
        const QString k = x.captured(1).toLower();
        if (!out.contains(k)) out.insert(k, x.captured(2).replace(QStringLiteral("\\\\"), QStringLiteral("\\")));
    }
    return out;
}

bool flatpakApp(const QString &id) {
    return QDir(QDir::homePath() + QStringLiteral("/.local/share/flatpak/app/") + id).exists() || QDir(QStringLiteral("/var/lib/flatpak/app/") + id).exists();
}

// Steam's own helpers show up as installed "games". They aren't.
bool steamTool(const QString &id, const QString &name) {
    static const QSet<QString> ids{QStringLiteral("228980"), QStringLiteral("1070560"), QStringLiteral("1391110"), QStringLiteral("1628350"), QStringLiteral("1493710"), QStringLiteral("2180100"), QStringLiteral("2805730")};
    return ids.contains(id) || name.startsWith(QLatin1String("Proton")) || name.startsWith(QLatin1String("Steam Linux Runtime")) || name.startsWith(QLatin1String("Steamworks"));
}

// The cover Steam already downloaded for its own library. Tall if there is one, else the wide header.
QPair<QString, bool> steamArt(const QString &root, const QString &id) {
    const QString cache = root + QStringLiteral("/appcache/librarycache/");
    for (const QString &f : {id + QStringLiteral("_library_600x900.jpg"), id + QStringLiteral("/library_600x900.jpg")})
        if (QFileInfo::exists(cache + f)) return {cache + f, false};
    for (const auto &[pattern, wide] : {std::pair{QStringLiteral("library_600x900*.jpg"), false}, std::pair{QStringLiteral("library_capsule*.jpg"), false}, std::pair{QStringLiteral("header*.jpg"), true}}) {
        QDirIterator it(cache + id, {pattern}, QDir::Files, QDirIterator::Subdirectories);
        if (it.hasNext()) return {it.next(), wide};
    }
    if (QFileInfo::exists(cache + id + QStringLiteral("_header.jpg"))) return {cache + id + QStringLiteral("_header.jpg"), true};
    return {};
}

QString cleanName(QString s) {
    s.replace(QRegularExpression(QStringLiteral("[_.]+")), QStringLiteral(" "));
    return s.simplified();
}

bool windowsFile(const QString &path) {
    const QString e = QFileInfo(path).suffix().toLower();
    return e == QLatin1String("exe") || e == QLatin1String("bat");
}

} // namespace

Library::Library(QObject *parent) : QObject(parent) {
    m_job.setProcessChannelMode(QProcess::MergedChannels);
    connect(&m_job, &QProcess::finished, this, [this](int code) {
        const QString what = m_getting;
        m_getting.clear();
        Q_EMIT gettingChanged();
        reload();
        const QString said = QString::fromUtf8(m_job.readAll()).trimmed().section(u'\n', -1);
        const QString after = std::exchange(m_after, QString());
        if (code == 0 && !after.isEmpty()) {
            const QString r = play(after);
            if (!r.isEmpty()) Q_EMIT done(false, r);
        } else if (code == 0) Q_EMIT done(true, what == QLatin1String("steam") ? QStringLiteral("Steam is ready. Sign in, and the games you install show up here.") : QStringLiteral("Proton is ready. Games made for Windows can play now."));
        else if (code == 126 || code == 127) Q_EMIT done(false, QString());   // the password was not given
        else Q_EMIT done(false, said.isEmpty() ? QStringLiteral("That didn't work.") : said);
    });
    connect(&m_game, &QProcess::finished, this, [this](int code) {
        const qint64 ran = m_clock.elapsed() / 1000;
        for (auto &v : m_mine) {
            QVariantMap g = v.toMap();
            if (g.value(QStringLiteral("id")).toString() != m_playing) continue;
            g[QStringLiteral("seconds")] = g.value(QStringLiteral("seconds")).toLongLong() + ran;
            v = g;
            if (ran < 4 && code != 0) Q_EMIT done(false, QStringLiteral("%1 stopped right away.").arg(g.value(QStringLiteral("name")).toString()));
        }
        saveMine();
        m_playing.clear();
        m_space.clear();
        m_look.stop();
        Q_EMIT playingChanged();
        reload();
    });
    // The first time a Windows game plays, Proton is downloaded and its space made. Done once the game
    // itself runs: a process whose command line is its Windows-style path.
    m_look.setInterval(1500);
    connect(&m_look, &QTimer::timeout, this, [this] {
        const QString exe = QFileInfo(find(m_playing).value(QStringLiteral("path")).toString()).fileName();
        bool running = false;
        for (const QString &pid : QDir(QStringLiteral("/proc")).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            if (!pid.front().isDigit()) continue;
            const QString first = QString::fromUtf8(slurp(QStringLiteral("/proc/") + pid + QStringLiteral("/cmdline"), 1 << 16)).section(QChar(0), 0, 0);
            if (first.size() > 3 && first.at(1) == u':' && first.endsWith(u'\\' + exe, Qt::CaseInsensitive)) { running = true; break; }
        }
        if (!running) return;
        m_space.clear();
        m_look.stop();
        Q_EMIT playingChanged();
    });
    connect(&m_game, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        m_playing.clear();
        m_space.clear();
        m_look.stop();
        Q_EMIT playingChanged();
        Q_EMIT done(false, QStringLiteral("That game couldn't start."));
    });
    m_table = json(QStringLiteral(":/games/emulators.json")).object().value(QStringLiteral("emulators")).toArray();
    m_settings = json(dataDir() + QStringLiteral("/emulators.json")).object();
    reload();
}

// ---------- emulators

QJsonObject Library::known(const QVariantMap &emu) const {
    const QString file = QFileInfo(emu.value(QStringLiteral("id")).toString().mid(4)).completeBaseName();
    const QStringList exec = QProcess::splitCommand(emu.value(QStringLiteral("exec")).toString());
    const QString bin = exec.isEmpty() ? QString() : QFileInfo(exec.first()).fileName();
    for (const auto &v : m_table) {
        const QJsonObject e = v.toObject();
        for (const auto &x : e.value(QStringLiteral("ids")).toArray())
            if (x.toString().compare(file, Qt::CaseInsensitive) == 0 || exec.contains(x.toString())) return e;   // a Flatpak runs its app ID
        for (const auto &x : e.value(QStringLiteral("bins")).toArray())
            if (x.toString() == bin) return e;
    }
    return {};
}

QString Library::settingsKey(const QVariantMap &emu) const {
    const QString k = known(emu).value(QStringLiteral("key")).toString();
    return k.isEmpty() ? QStringLiteral("desktop:") + QFileInfo(emu.value(QStringLiteral("id")).toString()).fileName() : k;
}

void Library::saveSettings() const {
    QDir().mkpath(dataDir());
    QFile f(dataDir() + QStringLiteral("/emulators.json"));
    if (f.open(QIODevice::WriteOnly)) f.write(QJsonDocument(m_settings).toJson());
}

QVariantList Library::options(const QString &emu) const {
    const QVariantMap e = find(emu);
    const QJsonObject chosen = m_settings.value(settingsKey(e)).toObject();
    QVariantList out;
    for (const auto &v : known(e).value(QStringLiteral("options")).toArray()) {
        QVariantMap o = v.toObject().toVariantMap();
        o[QStringLiteral("value")] = chosen.value(o.value(QStringLiteral("k")).toString()).toVariant();
        out << o;
    }
    // Anything else, typed the way the emulator takes it. Every emulator has this.
    out << QVariantMap{{QStringLiteral("k"), QStringLiteral("_extra")}, {QStringLiteral("t"), QStringLiteral("text")}, {QStringLiteral("l"), QStringLiteral("More options")},
                       {QStringLiteral("h"), QStringLiteral("Typed as the emulator's own documentation gives them")}, {QStringLiteral("value"), chosen.value(QStringLiteral("_extra")).toVariant()}};
    return out;
}

QString Library::note(const QString &emu) const {
    const QJsonObject k = known(find(emu));
    if (k.isEmpty()) return QStringLiteral("nOS doesn't know this emulator's options yet. Type any you want below.");
    return k.value(QStringLiteral("note")).toString();
}

void Library::setOption(const QString &emu, const QString &key, const QVariant &value) {
    const QString sk = settingsKey(find(emu));
    QJsonObject chosen = m_settings.value(sk).toObject();
    const QJsonValue v = QJsonValue::fromVariant(value);
    if (v.isNull() || v.isUndefined() || (v.isString() && v.toString().isEmpty()) || (v.isBool() && !v.toBool())) chosen.remove(key);
    else chosen.insert(key, v);
    m_settings.insert(sk, chosen);
    saveSettings();
}

void Library::resetOptions(const QString &emu) {
    m_settings.remove(settingsKey(find(emu)));
    saveSettings();
}

QStringList Library::command(const QVariantMap &emu, const QString &game) const {
    // The emulator's own launch line, less the places a desktop file would put files.
    static const QRegularExpression code(QStringLiteral("^(%[fFuUdDnNickvm]|@@u?)$"));
    QStringList args = QProcess::splitCommand(emu.value(QStringLiteral("exec")).toString());
    args.removeIf([](const QString &a) { return code.match(a).hasMatch(); });
    for (QString &a : args) a.replace(QStringLiteral("%%"), QStringLiteral("%"));
    if (args.isEmpty()) return {};
    const QJsonObject k = known(emu), chosen = m_settings.value(settingsKey(emu)).toObject();
    auto join = [](const QString &flag, const QString &value) {
        return flag.endsWith(u'=') ? QStringList{flag + value} : QStringList{flag, value};
    };
    QStringList before, after;
    for (const auto &ov : k.value(QStringLiteral("options")).toArray()) {
        const QJsonObject o = ov.toObject();
        const QString key = o.value(QStringLiteral("k")).toString(), type = o.value(QStringLiteral("t")).toString(), flag = o.value(QStringLiteral("f")).toString();
        const QJsonValue v = chosen.value(key);
        if (v.isUndefined() || v.isNull()) continue;
        const QString needs = o.value(QStringLiteral("needs")).toString();
        if (!needs.isEmpty() && !chosen.value(needs).toBool()) continue;
        QStringList &to = o.value(QStringLiteral("after")).toBool() ? after : before;
        if (type == QLatin1String("switch")) {
            if (v.toBool()) for (const auto &a : o.value(QStringLiteral("on")).toArray()) to << a.toString();
        } else if (type == QLatin1String("choice")) {
            for (const auto &c : o.value(QStringLiteral("v")).toArray())
                if (c.toArray().at(0).toString() == v.toString()) for (const auto &a : c.toArray().at(1).toArray()) to << a.toString();
        } else if (type == QLatin1String("number")) {
            const double step = o.value(QStringLiteral("step")).toDouble(1);
            to << join(flag, step < 1 ? QString::number(v.toDouble(), 'f', 1) : QString::number(qRound64(v.toDouble())));
        } else {
            const QString text = v.toString().trimmed();
            if (text.isEmpty()) continue;
            if (o.value(QStringLiteral("many")).toBool()) {
                for (const QString &line : text.split(QRegularExpression(QStringLiteral("[\\n;]")), Qt::SkipEmptyParts)) if (!line.trimmed().isEmpty()) to << join(flag, line.trimmed());
            } else if (flag.isEmpty()) to << text;
            else to << join(flag, text);
        }
    }
    before << QProcess::splitCommand(chosen.value(QStringLiteral("_extra")).toString());
    if (!game.isEmpty()) {
        const QJsonObject how = k.value(QStringLiteral("game")).toObject();
        const QString style = how.value(QStringLiteral("style")).toString(QStringLiteral("last"));
        const QFileInfo f(game);
        if (style == QLatin1String("dashdash")) before << QStringLiteral("--") << game;
        else if (style == QLatin1String("flag")) before << how.value(QStringLiteral("flag")).toString() << game;
        else if (style == QLatin1String("mame")) before << QStringLiteral("-rompath") << f.absolutePath() << f.completeBaseName();
        else if (style == QLatin1String("folder")) before << QStringLiteral("-p") << f.absolutePath() << QStringLiteral("--auto-detect");
        else before << game;
    }
    return args + before + after;
}

QString Library::preview(const QString &emu, const QString &game) const {
    QStringList shown;
    for (const QString &a : command(find(emu), game))
        shown << (a.contains(u' ') || a.isEmpty() ? u'"' + a + u'"' : a);
    return shown.join(u' ');
}

QString Library::playWith(const QString &emu, const QString &game) {
    const QVariantMap e = find(emu);
    QStringList args = command(e, game);
    if (args.isEmpty() || !QProcess::startDetached(args.takeFirst(), args, game.isEmpty() ? QDir::homePath() : QFileInfo(game).absolutePath()))
        return QStringLiteral("%1 couldn't start.").arg(e.value(QStringLiteral("name")).toString());
    return {};
}

QString Library::addWith(const QString &path, const QString &emu) {
    const QFileInfo f(path);
    if (!f.isFile() || find(emu).isEmpty()) return {};
    for (const QVariant &v : std::as_const(m_mine))
        if (v.toMap().value(QStringLiteral("path")).toString() == f.absoluteFilePath()) return v.toMap().value(QStringLiteral("id")).toString();
    // ScummVM and MAME games are known by their folder; anything else by the file's own name.
    const QString style = known(find(emu)).value(QStringLiteral("game")).toObject().value(QStringLiteral("style")).toString();
    const QString name = cleanName(style == QLatin1String("folder") ? f.absoluteDir().dirName() : f.completeBaseName());
    const QString id = QStringLiteral("mine:") + QString::fromLatin1(QCryptographicHash::hash(f.absoluteFilePath().toUtf8(), QCryptographicHash::Sha1).toHex().left(10));
    m_mine << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("name"), name.left(60)}, {QStringLiteral("path"), f.absoluteFilePath()}, {QStringLiteral("art"), QString()},
                          {QStringLiteral("last"), QDateTime::currentSecsSinceEpoch()}, {QStringLiteral("seconds"), 0}, {QStringLiteral("emu"), emu}};
    saveMine();
    reload();
    return id;
}

QString Library::dataDir() const {
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/nos/games");
}

QString Library::home() const { return QDir::homePath(); }

void Library::reload() {
    m_games.clear();
    m_emulators.clear();
    m_steam = !QStandardPaths::findExecutable(QStringLiteral("steam")).isEmpty() || flatpakApp(QStringLiteral("com.valvesoftware.Steam"));
    m_heroic = !QStandardPaths::findExecutable(QStringLiteral("heroic")).isEmpty() || flatpakApp(QStringLiteral("com.heroicgameslauncher.hgl"));
    m_proton = !QStandardPaths::findExecutable(QStringLiteral("umu-run")).isEmpty();
    readSteam();
    readHeroic();
    readOurs();
    joinVersions();
    readMine();
    readEmulators();
    std::sort(m_games.begin(), m_games.end(), [](const QVariant &a, const QVariant &b) {
        const auto x = a.toMap(), y = b.toMap();
        const qint64 lx = x.value(QStringLiteral("last")).toLongLong(), ly = y.value(QStringLiteral("last")).toLongLong();
        if (lx != ly) return lx > ly;
        return x.value(QStringLiteral("name")).toString().compare(y.value(QStringLiteral("name")).toString(), Qt::CaseInsensitive) < 0;
    });
    Q_EMIT changed();
}

void Library::readSteam() {
    const QString h = QDir::homePath();
    QSet<QString> seenRoots, seenGames;
    for (const QString &r : {h + QStringLiteral("/.local/share/Steam"), h + QStringLiteral("/.steam/steam"), h + QStringLiteral("/.var/app/com.valvesoftware.Steam/.local/share/Steam")}) {
        const QString root = QFileInfo(r).canonicalFilePath();
        if (root.isEmpty() || seenRoots.contains(root)) continue;
        seenRoots.insert(root);
        QStringList libraries{root};
        static const QRegularExpression path(QStringLiteral("\"path\"\\s+\"([^\"]+)\""));
        for (auto m = path.globalMatch(QString::fromUtf8(slurp(root + QStringLiteral("/steamapps/libraryfolders.vdf")))); m.hasNext();)
            libraries << m.next().captured(1).replace(QStringLiteral("\\\\"), QStringLiteral("\\"));
        for (const QString &lib : libraries) {
            const QDir apps(lib + QStringLiteral("/steamapps"));
            for (const QString &f : apps.entryList({QStringLiteral("appmanifest_*.acf")}, QDir::Files)) {
                const auto a = vdf(slurp(apps.filePath(f), 1 << 20));
                const QString id = a.value(QStringLiteral("appid")), name = a.value(QStringLiteral("name"));
                if (id.isEmpty() || name.isEmpty() || seenGames.contains(id) || steamTool(id, name)) continue;
                if (!(a.value(QStringLiteral("stateflags")).toInt() & 4)) continue;   // still downloading
                seenGames.insert(id);
                const auto [art, wide] = steamArt(root, id);
                m_games << QVariantMap{{QStringLiteral("id"), QStringLiteral("steam:") + id}, {QStringLiteral("name"), name}, {QStringLiteral("source"), QStringLiteral("steam")},
                                       {QStringLiteral("art"), fileUrl(art)}, {QStringLiteral("wide"), wide}, {QStringLiteral("last"), a.value(QStringLiteral("lastplayed")).toLongLong()},
                                       {QStringLiteral("dir"), apps.filePath(QStringLiteral("common/") + a.value(QStringLiteral("installdir")))}};
            }
        }
    }
}

void Library::readHeroic() {
    const QString h = QDir::homePath();
    QSet<QString> seen;
    for (const QString &root : {h + QStringLiteral("/.config/heroic"), h + QStringLiteral("/.var/app/com.heroicgameslauncher.hgl/config/heroic")}) {
        if (!QDir(root).exists()) continue;
        // What Heroic knows about each game it can show: its title and where its cover came from.
        QHash<QString, QPair<QString, QString>> known;
        for (const auto &[file, key] : {std::pair{QStringLiteral("legendary_library.json"), QStringLiteral("library")}, std::pair{QStringLiteral("gog_library.json"), QStringLiteral("games")}, std::pair{QStringLiteral("nile_library.json"), QStringLiteral("library")}}) {
            for (const auto &v : json(root + QStringLiteral("/store_cache/") + file).object().value(key).toArray()) {
                const QJsonObject g = v.toObject();
                const QString url = g.value(QStringLiteral("art_square")).toString(g.value(QStringLiteral("art_cover")).toString());
                known.insert(g.value(QStringLiteral("app_name")).toString(), {g.value(QStringLiteral("title")).toString(), url});
            }
        }
        // Heroic keeps the pictures it downloaded under a hash of where they came from.
        const QDir images(root + QStringLiteral("/images-cache"));
        auto art = [&](const QString &url) -> QString {
            if (url.isEmpty()) return {};
            const QString hash = QString::fromLatin1(QCryptographicHash::hash(url.toUtf8(), QCryptographicHash::Sha256).toHex());
            const QStringList hit = images.entryList({hash, hash + QStringLiteral(".*")}, QDir::Files);
            return hit.isEmpty() ? QString() : images.filePath(hit.first());
        };
        auto put = [&](const QString &runner, const QString &app, QString title, const QString &dir) {
            if (app.isEmpty() || seen.contains(runner + app)) return;
            seen.insert(runner + app);
            const auto k = known.value(app);
            if (title.isEmpty()) title = k.first;
            if (title.isEmpty()) title = QFileInfo(dir).fileName();
            m_games << QVariantMap{{QStringLiteral("id"), QStringLiteral("heroic:%1:%2").arg(runner, app)}, {QStringLiteral("name"), title}, {QStringLiteral("source"), QStringLiteral("heroic")},
                                   {QStringLiteral("art"), fileUrl(art(k.second))}, {QStringLiteral("wide"), false}, {QStringLiteral("last"), 0}, {QStringLiteral("dir"), dir}};
        };
        const QJsonObject epic = json(root + QStringLiteral("/legendaryConfig/legendary/installed.json")).object();
        for (auto it = epic.begin(); it != epic.end(); ++it) {
            const QJsonObject g = it.value().toObject();
            if (!g.value(QStringLiteral("is_dlc")).toBool()) put(QStringLiteral("legendary"), it.key(), g.value(QStringLiteral("title")).toString(), g.value(QStringLiteral("install_path")).toString());
        }
        for (const auto &v : json(root + QStringLiteral("/gog_store/installed.json")).object().value(QStringLiteral("installed")).toArray()) {
            const QJsonObject g = v.toObject();
            if (!g.value(QStringLiteral("is_dlc")).toBool()) put(QStringLiteral("gog"), g.value(QStringLiteral("appName")).toString(), {}, g.value(QStringLiteral("install_path")).toString());
        }
        for (const auto &v : json(root + QStringLiteral("/nile_config/nile/installed.json")).array()) {
            const QJsonObject g = v.toObject();
            put(QStringLiteral("nile"), g.value(QStringLiteral("id")).toString(), {}, g.value(QStringLiteral("path")).toString());
        }
    }
}

void Library::readEmulators() {
    QSet<QString> seen;
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        for (const QFileInfo &f : QDir(dir).entryInfoList({QStringLiteral("*.desktop")}, QDir::Files)) {
            if (seen.contains(f.fileName())) continue;     // the first one found is the one in use
            seen.insert(f.fileName());
            if (f.fileName().startsWith(QLatin1String("org.nos.")) || f.fileName().contains(QLatin1String("wine"), Qt::CaseInsensitive)) continue;
            QHash<QString, QString> e;
            bool inside = false;
            for (const QString &line : QString::fromUtf8(slurp(f.filePath(), 256 << 10)).split(u'\n')) {
                const QString l = line.trimmed();
                if (l.startsWith(u'[')) { inside = l == QLatin1String("[Desktop Entry]"); continue; }
                const int eq = l.indexOf(u'=');
                if (inside && eq > 0 && !e.contains(l.left(eq).trimmed())) e.insert(l.left(eq).trimmed(), l.mid(eq + 1).trimmed());
            }
            if (!e.value(QStringLiteral("Categories")).split(u';').contains(QLatin1String("Emulator"))) continue;
            if (e.value(QStringLiteral("NoDisplay")) == QLatin1String("true") || e.value(QStringLiteral("Hidden")) == QLatin1String("true")) continue;
            if (e.value(QStringLiteral("Type"), QStringLiteral("Application")) != QLatin1String("Application") || e.value(QStringLiteral("Exec")).isEmpty()) continue;
            const QString icon = e.value(QStringLiteral("Icon"));
            m_emulators << QVariantMap{{QStringLiteral("id"), QStringLiteral("emu:") + f.filePath()}, {QStringLiteral("name"), e.value(QStringLiteral("Name"), f.baseName())},
                                       {QStringLiteral("source"), QStringLiteral("emulator")}, {QStringLiteral("text"), e.value(QStringLiteral("Comment"))},
                                       {QStringLiteral("art"), icon.startsWith(u'/') ? fileUrl(icon) : icon.isEmpty() ? QString() : QStringLiteral("image://icon/") + icon},
                                       {QStringLiteral("exec"), e.value(QStringLiteral("Exec"))}};
        }
    }
    std::sort(m_emulators.begin(), m_emulators.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("name")).toString().compare(b.toMap().value(QStringLiteral("name")).toString(), Qt::CaseInsensitive) < 0;
    });
}

// Games that come with nOS, and those from nOS Native in the Market: programs under org.nos whose desktop file says Game.
void Library::readOurs() {
    QSet<QString> seen;
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        for (const QFileInfo &f : QDir(dir).entryInfoList({QStringLiteral("org.nos.*.desktop")}, QDir::Files)) {
            if (seen.contains(f.fileName())) continue;
            if (f.fileName() == QLatin1String("org.nos.Games.desktop")) continue;      // not itself
            seen.insert(f.fileName());
            QHash<QString, QString> e;
            bool inside = false;
            for (const QString &line : QString::fromUtf8(slurp(f.filePath(), 64 << 10)).split(u'\n')) {
                const QString l = line.trimmed();
                if (l.startsWith(u'[')) { inside = l == QLatin1String("[Desktop Entry]"); continue; }
                const int eq = l.indexOf(u'=');
                if (inside && eq > 0 && !e.contains(l.left(eq).trimmed())) e.insert(l.left(eq).trimmed(), l.mid(eq + 1).trimmed());
            }
            if (!e.value(QStringLiteral("Categories")).split(u';').contains(QLatin1String("Game")) || e.value(QStringLiteral("Exec")).isEmpty()) continue;
            // Its own cover (tall, 2:3) if it has one, else a wide header, else its icon.
            const QString icon = e.value(QStringLiteral("Icon")), cover = e.value(QStringLiteral("X-Nos-Cover")), header = e.value(QStringLiteral("X-Nos-Header"));
            const bool tall = !cover.isEmpty() && QFileInfo::exists(cover), wide = !tall && !header.isEmpty() && QFileInfo::exists(header);
            const QString art = tall ? fileUrl(cover) : wide ? fileUrl(header) : icon.isEmpty() ? QString() : QStringLiteral("image://icon/") + icon;
            m_games << QVariantMap{{QStringLiteral("id"), QStringLiteral("nos:") + f.completeBaseName()}, {QStringLiteral("name"), e.value(QStringLiteral("Name"), f.baseName())},
                                   {QStringLiteral("source"), QStringLiteral("nos")}, {QStringLiteral("text"), e.value(QStringLiteral("Comment"))},
                                   {QStringLiteral("art"), art}, {QStringLiteral("wide"), wide},
                                   {QStringLiteral("exec"), e.value(QStringLiteral("X-Nos-Run"), e.value(QStringLiteral("Exec")).section(u' ', 0, 0))}, {QStringLiteral("dir"), e.value(QStringLiteral("Path"))},
                                   {QStringLiteral("native"), e.value(QStringLiteral("X-Nos-Native")) == QLatin1String("true")}, {QStringLiteral("note"), e.value(QStringLiteral("X-Nos-Note"))}};
        }
    }
}

void Library::readMine() {
    m_mine = json(dataDir() + QStringLiteral("/games.json")).array().toVariantList();
    for (const QVariant &v : std::as_const(m_mine)) {
        QVariantMap g = v.toMap();
        const QString art = g.value(QStringLiteral("art")).toString();
        g[QStringLiteral("source")] = QStringLiteral("mine");
        g[QStringLiteral("art")] = QFileInfo::exists(art) ? fileUrl(art) + QStringLiteral("?") + QString::number(QFileInfo(art).lastModified().toSecsSinceEpoch()) : QString();
        g[QStringLiteral("wide")] = false;
        g[QStringLiteral("dir")] = QFileInfo(g.value(QStringLiteral("path")).toString()).absolutePath();
        g[QStringLiteral("missing")] = !QFileInfo::exists(g.value(QStringLiteral("path")).toString());
        m_games << g;
    }
}

// The list of nOS Native games comes with nOS Market. Until a game has its number there, Steam's is known by its name.
void Library::joinVersions() {
    const QJsonObject picked = json(dataDir() + QStringLiteral("/versions.json")).object();
    auto at = [this](auto &&is) {
        for (int i = 0; i < m_games.size(); i++) if (is(m_games[i].toMap())) return i;
        return -1;
    };
    for (const auto &v : json(QStringLiteral("/usr/share/nos/native/games.json")).array()) {
        const QJsonObject n = v.toObject();
        const QString id = n.value(QStringLiteral("id")).toString(), app = n.value(QStringLiteral("steam_app")).toString(), name = n.value(QStringLiteral("name")).toString();
        const int s = at([&](const QVariantMap &g) {
            if (g.value(QStringLiteral("source")) != QLatin1String("steam")) return false;
            return app.isEmpty() ? g.value(QStringLiteral("name")).toString().compare(name, Qt::CaseInsensitive) == 0 : g.value(QStringLiteral("id")).toString() == QStringLiteral("steam:") + app;
        });
        if (id.isEmpty() || s < 0) continue;
        QVariantMap steam = m_games[s].toMap();
        const int o = at([&](const QVariantMap &g) { return g.value(QStringLiteral("id")).toString() == QStringLiteral("nos:") + id; });
        if (o < 0) { steam[QStringLiteral("trophies")] = id; m_games[s] = steam; continue; }
        QVariantMap ours = m_games[o].toMap();
        const bool onSteam = picked.value(id).toString() == steam.value(QStringLiteral("id")).toString();
        ours[QStringLiteral("twin")] = steam.value(QStringLiteral("id"));
        ours[QStringLiteral("version")] = onSteam ? QStringLiteral("steam") : QStringLiteral("nos");
        ours[QStringLiteral("last")] = steam.value(QStringLiteral("last"));
        if (onSteam) ours[QStringLiteral("dir")] = steam.value(QStringLiteral("dir"));
        m_games[o] = ours;
        m_games.removeAt(s);
    }
    for (auto &v : m_games) {
        QVariantMap g = v.toMap();
        const QJsonObject all = trophies(g);
        if (all.isEmpty()) continue;
        int got = 0;
        for (const auto &a : all) got += a.toObject().value(QStringLiteral("unlocked")).toDouble() > 0;
        g[QStringLiteral("got")] = got;
        g[QStringLiteral("total")] = all.size();
        v = g;
    }
}

void Library::choose(const QString &id, const QString &version) {
    const QVariantMap g = find(id);
    if (g.value(QStringLiteral("twin")).toString().isEmpty()) return;
    const QString file = dataDir() + QStringLiteral("/versions.json");
    QJsonObject all = json(file).object();
    if (version == QLatin1String("steam")) all.insert(id.mid(4), g.value(QStringLiteral("twin")).toString());
    else all.remove(id.mid(4));
    QDir().mkpath(dataDir());
    QFile f(file);
    if (f.open(QIODevice::WriteOnly)) f.write(QJsonDocument(all).toJson());
    f.close();
    reload();
}

// Games write these themselves; see docs/bingit-hockey/nos_achievements.gd.
QJsonObject Library::trophies(const QVariantMap &g) const {
    const QString id = g.value(QStringLiteral("source")) == QLatin1String("nos") ? g.value(QStringLiteral("id")).toString().mid(4) : g.value(QStringLiteral("trophies")).toString();
    if (id.isEmpty() || id.contains(u'/')) return {};
    const QJsonObject o = json(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/nos/achievements/") + id + QStringLiteral(".json")).object();
    return o.value(QStringLiteral("format")).toInt() == 1 ? o.value(QStringLiteral("achievements")).toObject() : QJsonObject();
}

QVariantList Library::achievements(const QString &id) const {
    const QString folder = QFileInfo(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/nos/achievements")).canonicalFilePath() + u'/';
    QVariantList out;
    for (const auto &v : trophies(find(id))) {
        const QJsonObject a = v.toObject();
        const qint64 when = a.value(QStringLiteral("unlocked")).toInteger();
        const bool secret = when <= 0 && a.value(QStringLiteral("hidden")).toBool();
        const QString icon = QFileInfo(a.value(QStringLiteral("icon")).toString()).canonicalFilePath();
        out << QVariantMap{{QStringLiteral("name"), secret ? QStringLiteral("???") : a.value(QStringLiteral("name")).toString()},
                           {QStringLiteral("description"), secret ? QStringLiteral("Hidden until you get it.") : a.value(QStringLiteral("description")).toString()},
                           {QStringLiteral("unlocked"), when > 0}, {QStringLiteral("time"), when}, {QStringLiteral("secret"), secret},
                           {QStringLiteral("when"), when > 0 ? QLocale().toString(QDateTime::fromSecsSinceEpoch(when).date(), QStringLiteral("MMMM d, yyyy")) : QString()},
                           {QStringLiteral("progress"), a.value(QStringLiteral("progress")).toDouble()}, {QStringLiteral("goal"), secret ? 0 : a.value(QStringLiteral("goal")).toDouble()},
                           {QStringLiteral("icon"), !secret && icon.startsWith(folder) ? fileUrl(icon) : QString()}};
    }
    std::stable_sort(out.begin(), out.end(), [](const QVariant &x, const QVariant &y) {
        const auto a = x.toMap(), b = y.toMap();
        const qint64 ta = a.value(QStringLiteral("time")).toLongLong(), tb = b.value(QStringLiteral("time")).toLongLong();
        return ta != tb ? ta > tb : a.value(QStringLiteral("secret")).toBool() < b.value(QStringLiteral("secret")).toBool();
    });
    return out;
}

void Library::saveMine() const {
    QDir().mkpath(dataDir());
    QFile f(dataDir() + QStringLiteral("/games.json"));
    if (f.open(QIODevice::WriteOnly)) f.write(QJsonDocument(QJsonArray::fromVariantList(m_mine)).toJson());
}

QVariantMap Library::find(const QString &id) const {
    for (const auto *list : {&m_games, &m_emulators})
        for (const QVariant &v : *list)
            if (v.toMap().value(QStringLiteral("id")).toString() == id) return v.toMap();
    return {};
}

bool Library::windowsGame(const QString &id) const {
    const QVariantMap g = find(id);
    return id.startsWith(QLatin1String("mine:")) && g.value(QStringLiteral("emu")).toString().isEmpty() && windowsFile(g.value(QStringLiteral("path")).toString());
}

QString Library::play(const QString &id) {
    const QVariantMap g = find(id);
    if (g.isEmpty()) return QStringLiteral("That game isn't here any more.");
    const QString source = g.value(QStringLiteral("source")).toString(), twin = g.value(QStringLiteral("version")) == QLatin1String("steam") ? g.value(QStringLiteral("twin")).toString() : QString();
    if (source == QLatin1String("steam") || !twin.isEmpty()) {
        if (!m_steam) return QStringLiteral("Steam isn't installed.");
        QDesktopServices::openUrl(QUrl(QStringLiteral("steam://rungameid/") + (twin.isEmpty() ? id : twin).mid(6)));
        return {};
    }
    if (source == QLatin1String("heroic")) {
        const QStringList p = id.split(u':');
        QUrl url(QStringLiteral("heroic://launch"));
        url.setQuery(QStringLiteral("appName=%1&runner=%2").arg(QString::fromUtf8(QUrl::toPercentEncoding(p.value(2))), p.value(1)));
        QDesktopServices::openUrl(url);
        return {};
    }
    if (source == QLatin1String("emulator")) return playWith(id, {});
    if (source == QLatin1String("nos")) {
        if (!QProcess::startDetached(g.value(QStringLiteral("exec")).toString(), {}, g.value(QStringLiteral("dir")).toString())) return QStringLiteral("%1 couldn't start.").arg(g.value(QStringLiteral("name")).toString());
        return {};
    }
    // One of yours.
    if (m_game.state() != QProcess::NotRunning) return QStringLiteral("One of your games is still running.");
    const QString path = g.value(QStringLiteral("path")).toString();
    if (!QFileInfo::exists(path)) return QStringLiteral("Its file isn't there any more. Was it moved?");
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    m_game.setWorkingDirectory(QFileInfo(path).absolutePath());   // games look for their files next to them
    const QString emuId = g.value(QStringLiteral("emu")).toString();
    if (!emuId.isEmpty()) {
        // A game file that an emulator plays, with the options chosen for that emulator.
        const QVariantMap emu = find(emuId);
        if (emu.isEmpty()) return QStringLiteral("The emulator it plays with isn't installed any more.");
        QStringList args = command(emu, path);
        if (args.isEmpty()) return QStringLiteral("%1 couldn't start.").arg(emu.value(QStringLiteral("name")).toString());
        m_game.setProgram(args.takeFirst());
        m_game.setArguments(args);
    } else if (windowsFile(path)) {
        if (!m_proton) return QStringLiteral("proton");
        const QString space = dataDir() + QStringLiteral("/spaces/") + id.mid(5);
        QDir().mkpath(space);
        env.insert(QStringLiteral("WINEPREFIX"), space);
        env.insert(QStringLiteral("GAMEID"), QStringLiteral("umu-default"));
        if (!QFileInfo(space + QStringLiteral("/drive_c/windows/system32")).isDir()) { m_space = space; m_look.start(); }
        m_game.setProgram(QStringLiteral("umu-run"));
        m_game.setArguments({path});
    } else if (QFileInfo(path).suffix().toLower() == QLatin1String("sh")) {
        m_game.setProgram(QStringLiteral("sh"));
        m_game.setArguments({path});
    } else {
        // An AppImage or a game made for Linux. Added as a game, so it may run.
        QFile f(path);
        if (!f.permissions().testFlag(QFileDevice::ExeOwner)) f.setPermissions(f.permissions() | QFileDevice::ExeOwner);
        m_game.setProgram(path);
        m_game.setArguments({});
    }
    m_game.setProcessEnvironment(env);
    m_game.setStandardOutputFile(QProcess::nullDevice());
    m_game.setStandardErrorFile(QProcess::nullDevice());
    for (auto &v : m_mine) {
        QVariantMap x = v.toMap();
        if (x.value(QStringLiteral("id")).toString() == id) { x[QStringLiteral("last")] = QDateTime::currentSecsSinceEpoch(); v = x; }
    }
    saveMine();
    m_playing = id;
    Q_EMIT playingChanged();
    m_clock.start();
    m_game.start();
    return {};
}

QString Library::add(const QString &path) {
    const QFileInfo f(path);
    const QString e = f.suffix().toLower();
    if (!f.isFile() || !(windowsFile(path) || e == QLatin1String("sh") || e == QLatin1String("appimage") || f.isExecutable())) return {};
    for (const QVariant &v : std::as_const(m_mine))
        if (v.toMap().value(QStringLiteral("path")).toString() == f.absoluteFilePath()) return v.toMap().value(QStringLiteral("id")).toString();
    // A game's folder usually has its name; a file sitting in Downloads has its own.
    const QString folder = f.absoluteDir().absolutePath();
    QStringList plain{QDir::homePath()};
    for (auto l : {QStandardPaths::DownloadLocation, QStandardPaths::DesktopLocation, QStandardPaths::DocumentsLocation}) plain << QStandardPaths::writableLocation(l);
    const QString name = cleanName(plain.contains(folder) || f.absoluteDir().dirName().isEmpty() ? f.completeBaseName() : f.absoluteDir().dirName());
    const QString id = QStringLiteral("mine:") + QString::fromLatin1(QCryptographicHash::hash(f.absoluteFilePath().toUtf8(), QCryptographicHash::Sha1).toHex().left(10));
    m_mine << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("name"), name.left(60)}, {QStringLiteral("path"), f.absoluteFilePath()}, {QStringLiteral("art"), QString()},
                          {QStringLiteral("last"), QDateTime::currentSecsSinceEpoch()}, {QStringLiteral("seconds"), 0}};
    saveMine();
    reload();
    return id;
}

void Library::rename(const QString &id, const QString &name) {
    const QString n = name.simplified().left(60);
    if (n.isEmpty()) return;
    for (auto &v : m_mine) {
        QVariantMap x = v.toMap();
        if (x.value(QStringLiteral("id")).toString() == id) { x[QStringLiteral("name")] = n; v = x; }
    }
    saveMine();
    reload();
}

bool Library::setArt(const QString &id, const QString &picture) {
    const QString e = QFileInfo(picture).suffix().toLower();
    if (!QStringList{QStringLiteral("png"), QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("webp")}.contains(e)) return false;
    const QString dir = dataDir() + QStringLiteral("/art");
    QDir().mkpath(dir);
    const QString to = dir + u'/' + id.mid(5) + u'.' + e;
    for (const QFileInfo &old : QDir(dir).entryInfoList({id.mid(5) + QStringLiteral(".*")}, QDir::Files)) QFile::remove(old.filePath());
    if (!QFile::copy(picture, to)) return false;
    for (auto &v : m_mine) {
        QVariantMap x = v.toMap();
        if (x.value(QStringLiteral("id")).toString() == id) { x[QStringLiteral("art")] = to; v = x; }
    }
    saveMine();
    reload();
    return true;
}

void Library::remove(const QString &id) {
    if (!id.startsWith(QLatin1String("mine:")) || id == m_playing) return;
    m_mine.removeIf([&](const QVariant &v) { return v.toMap().value(QStringLiteral("id")).toString() == id; });
    QDir(dataDir() + QStringLiteral("/spaces/") + id.mid(5)).removeRecursively();
    for (const QFileInfo &old : QDir(dataDir() + QStringLiteral("/art")).entryInfoList({id.mid(5) + QStringLiteral(".*")}, QDir::Files)) QFile::remove(old.filePath());
    saveMine();
    reload();
}

void Library::showFiles(const QString &id) const {
    const QString dir = find(id).value(QStringLiteral("dir")).toString();
    if (QFileInfo(dir).isDir()) QDesktopServices::openUrl(QUrl::fromLocalFile(dir));
}

void Library::get(const QString &what, const QString &then) {
    if (m_job.state() != QProcess::NotRunning || (what != QLatin1String("steam") && what != QLatin1String("proton"))) return;
    m_getting = what;
    m_after = then;
    Q_EMIT gettingChanged();
    m_job.start(QStringLiteral("pkexec"), {QStringLiteral("/usr/lib/nos/system"), QStringLiteral("games"), what});
}

void Library::openMarket() const { QProcess::startDetached(QStringLiteral("nos-market"), {}); }
