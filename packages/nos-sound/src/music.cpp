#include "music.h"
#include "mpris.h"
#include <QCollator>
#include <QCryptographicHash>
#include <QDataStream>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QtConcurrentRun>
#include <atomic>

using namespace Qt::StringLiterals;

static bool sound(const QString &name) {
    static const QSet<QString> kinds{u"mp3"_s, u"flac"_s, u"ogg"_s, u"oga"_s, u"opus"_s, u"m4a"_s, u"m4b"_s, u"aac"_s, u"wav"_s, u"wma"_s, u"aif"_s, u"aiff"_s, u"ape"_s, u"wv"_s, u"mka"_s, u"mpc"_s, u"tta"_s, u"ac3"_s, u"amr"_s};
    return kinds.contains(QFileInfo(name).suffix().toLower());
}
bool Music::isSound(const QString &name) const { return sound(name); }

static QDataStream &operator<<(QDataStream &s, const Song &x) { return s << x.path << x.title << x.artist << x.album << x.albumArtist << qint32(x.track) << qint32(x.disc) << x.duration << x.mtime << x.sound; }
static QDataStream &operator>>(QDataStream &s, Song &x) { qint32 t = 0, d = 0; s >> x.path >> x.title >> x.artist >> x.album >> x.albumArtist >> t >> d >> x.duration >> x.mtime >> x.sound; x.track = t; x.disc = d; return s; }
static QString cacheFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/nos/music"_s; }
static QString heartsFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/nos/music-hearts"_s; }

static Song readSong(const QString &path, qint64 mtime) {
    const Tags t = readTags(path);
    Song s;
    s.path = path;
    s.title = t.title.isEmpty() ? QFileInfo(path).completeBaseName().replace(u'_', u' ') : t.title;
    s.artist = t.artist.isEmpty() ? t.albumArtist : t.artist;
    s.album = t.album;
    s.albumArtist = t.albumArtist.isEmpty() ? t.artist : t.albumArtist;
    s.track = t.track;
    s.disc = t.disc;
    s.duration = t.duration;
    s.mtime = mtime;
    s.sound = t.sound;
    return s;
}

Music::Music(QObject *parent) : QObject(parent) {
    m_home = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
    m_sounds = m_home + u"/Sounds"_s;
    QDir().mkpath(m_home);
    QFile f(heartsFile());
    if (f.open(QIODevice::ReadOnly))
        for (const QByteArray &l : f.readAll().split('\n')) if (!l.isEmpty()) m_hearts.insert(QString::fromUtf8(l));
    m_engine.setVolume(m_set.value(u"volume"_s, 0.8).toDouble());
    connect(&m_engine, &Engine::volumeChanged, this, [this] { m_set.setValue(u"volume"_s, m_engine.volume()); });
    m_shuffle = m_set.value(u"shuffle"_s, false).toBool();
    m_repeat = m_set.value(u"repeat"_s, 0).toInt();

    connect(&m_scan, &QFutureWatcher<Found>::finished, this, [this] {
        Found found = m_scan.result();
        m_songs = std::move(found.songs);
        m_at.clear();
        for (int i = 0; i < m_songs.size(); ++i) m_at.insert(m_songs[i].path, i);
        const QStringList had = m_watch.directories();
        const QSet<QString> now(found.dirs.begin(), found.dirs.end()), before(had.begin(), had.end());
        const QSet<QString> add = now - before, drop = before - now;
        if (!add.isEmpty()) m_watch.addPaths(QStringList(add.begin(), add.end()));
        if (!drop.isEmpty()) m_watch.removePaths(QStringList(drop.begin(), drop.end()));
        m_ready = true;
        refresh();
        Q_EMIT nowChanged();
        if (m_again) { m_again = false; rescan(); }
    });
    m_soon.setSingleShot(true);
    m_soon.setInterval(700);
    connect(&m_soon, &QTimer::timeout, this, &Music::rescan);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_soon.start(); });

    connect(&m_engine, &Engine::advanced, this, [this](const QString &p) {
        // The engine moved on by itself. Find where that is, from here forward.
        if (m_repeat != 2) {
            const int n = int(m_queue.size());
            for (int k = 1; k <= n; ++k) if (m_queue[(m_index + k) % n] == p) { m_index = (m_index + k) % n; break; }
        }
        m_misses = 0;
        line();
    });
    connect(&m_engine, &Engine::finished, this, [this] {
        const QString n = after();
        if (!n.isEmpty()) { next(); return; }
        // Kept at hand, to hear again or play with.
        m_engine.rewind();
        Q_EMIT nowChanged();
        tell();
    });
    connect(&m_engine, &Engine::failed, this, [this](const QString &p) {
        Q_EMIT failed(describe(p).value(u"title"_s).toString());
        // Skip it, but do not go round and round a folder full of broken files.
        if (++m_misses < 5 && m_index + 1 < m_queue.size()) next(); else { m_engine.stop(); Q_EMIT nowChanged(); tell(); }
    });
    connect(&m_engine, &Engine::rendered, this, [this](const QString &p, const QString &e) { Q_EMIT kept(p, e); rescan(); });
    connect(&m_recorder, &Recorder::changed, this, [this] { if (!m_recorder.recording()) rescan(); });
    connect(&m_engine, &Engine::playingChanged, this, &Music::tell);
    connect(&m_engine, &Engine::fileChanged, this, [this] { Q_EMIT nowChanged(); tell(); });

    m_mpris = new Mpris(u"nossound"_s, u"nOS Sound"_s, u"org.nos.Sound"_s, this);
    m_mpris->raise = [this] { Q_EMIT raiseWanted(); };
    m_mpris->quit = [this] { Q_EMIT quitWanted(); };
    m_mpris->play = [this] { m_engine.setPlaying(true); };
    m_mpris->pause = [this] { m_engine.setPlaying(false); };
    m_mpris->next = [this] { next(); };
    m_mpris->previous = [this] { previous(); };
    m_mpris->stop = [this] { m_engine.stop(); };
    m_mpris->skip = [this](double s) { m_engine.seek(m_engine.position() + s); };
    m_mpris->goTo = [this](double s) { m_engine.seek(s); };
    m_mpris->position = [this] { return m_engine.position(); };
    m_mpris->volume = [this] { return m_engine.volume(); };
    m_mpris->setVolume = [this](double v) { m_engine.setVolume(v); };
    // Another copy of the program, or the file manager, asking us to play something.
    m_mpris->open = [this](const QString &u) { const QString p = QUrl(u).toLocalFile(); if (QFileInfo(p).isFile()) { playOne(p); Q_EMIT raiseWanted(); } };
    connect(&m_engine, &Engine::sought, this, [this] { m_mpris->seeked(m_engine.position()); });
    QMetaObject::invokeMethod(this, &Music::rescan, Qt::QueuedConnection);
}
Music::~Music() { m_scan.waitForFinished(); }

void Music::rescan() {
    if (m_scan.isRunning()) { m_again = true; return; }
    const QString home = m_home, writing = m_recorder.path();
    m_scan.setFuture(QtConcurrent::run([home, writing] {
        Found out;
        QHash<QString, Song> known;
        QFile cache(cacheFile());
        if (cache.open(QIODevice::ReadOnly)) {
            QDataStream s(&cache);
            s >> known;
            if (s.status() != QDataStream::Ok) known.clear();
        }
        bool fresh = false;
        QHash<QString, Song> keep;
        QStringList todo;
        if (home != QDir::homePath()) todo << home;   // no Music folder: never index the whole home folder
        while (!todo.isEmpty() && out.dirs.size() < 6000) {
            const QString dir = todo.takeFirst();
            out.dirs << dir;
            QDirIterator it(dir, QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable);
            while (it.hasNext()) {
                const QFileInfo i = it.nextFileInfo();
                if (i.isDir()) { if (!i.isSymLink()) todo << i.absoluteFilePath(); continue; }
                if (!sound(i.fileName()) || i.absoluteFilePath() == writing) continue;   // still being recorded
                const QString p = i.absoluteFilePath();
                const qint64 m = i.lastModified().toMSecsSinceEpoch();
                const auto k = known.constFind(p);
                Song s;
                if (k != known.constEnd() && k->mtime == m) s = *k; else { s = readSong(p, m); fresh = true; }
                keep.insert(p, s);
                if (s.sound) out.songs << s;
            }
        }
        if (fresh || keep.size() != known.size()) {
            QDir().mkpath(QFileInfo(cacheFile()).path());
            QSaveFile f(cacheFile());
            if (f.open(QIODevice::WriteOnly)) { QDataStream s(&f); s << keep; f.commit(); }
        }
        return out;
    }));
}
void Music::setQuery(const QString &q) { if (q == m_query) return; m_query = q; refresh(); }
void Music::show(const QString &view, const QString &name, const QString &artist) {
    m_view = view;
    m_viewName = name;
    m_viewArtist = artist;
    m_query.clear();
    refresh();
}
void Music::refresh() {
    m_shown.clear();
    const QString q = m_query.trimmed();
    for (int i = 0; i < m_songs.size(); ++i) {
        const Song &s = m_songs[i];
        const bool sound = s.path.startsWith(m_sounds + u'/');
        bool in = false;
        if (m_view == "songs"_L1 || m_view == "albums"_L1 || m_view == "artists"_L1) in = !sound;
        else if (m_view == "hearts"_L1) in = m_hearts.contains(s.path);
        else if (m_view == "sounds"_L1) in = sound;
        else if (m_view == "album"_L1) in = !sound && s.album == m_viewName && s.albumArtist == m_viewArtist;
        else if (m_view == "artist"_L1) in = !sound && (s.artist == m_viewName || s.albumArtist == m_viewName);
        if (in && !q.isEmpty()) in = s.title.contains(q, Qt::CaseInsensitive) || s.artist.contains(q, Qt::CaseInsensitive) || s.album.contains(q, Qt::CaseInsensitive);
        if (in) m_shown << i;
    }
    QCollator c;
    c.setNumericMode(true);
    c.setCaseSensitivity(Qt::CaseInsensitive);
    const bool album = m_view == "album"_L1, artist = m_view == "artist"_L1, sounds = m_view == "sounds"_L1;
    std::sort(m_shown.begin(), m_shown.end(), [&](int x, int y) {
        const Song &a = m_songs[x], &b = m_songs[y];
        if (sounds) return a.mtime != b.mtime ? a.mtime > b.mtime : a.path < b.path;
        if (artist) if (const int r = c.compare(a.album, b.album)) return r < 0;
        if (album || artist) {
            if (a.disc != b.disc) return a.disc < b.disc;
            if (a.track != b.track) return a.track < b.track;
        }
        const int r = c.compare(a.title, b.title);
        return r ? r < 0 : a.path < b.path;
    });
    ++m_revision;
    Q_EMIT changed();
}
QString Music::cover(const QString &path) const {
    if (path.isEmpty()) return {};
    return u"image://covers/%1/%2"_s.arg(QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals))).arg(QFileInfo(path).lastModified().toSecsSinceEpoch());
}
QVariantMap Music::describe(const QString &path) const {
    Song other;
    const Song *s = find(path);
    if (!s) {
        // Something opened from outside the Music folder.
        static QHash<QString, Song> seen;
        if (!seen.contains(path)) { if (seen.size() > 200) seen.clear(); seen.insert(path, readSong(path, 0)); }
        other = seen.value(path);
        s = &other;
    }
    return {{u"path"_s, path}, {u"title"_s, s->title}, {u"artist"_s, s->artist}, {u"album"_s, s->album}, {u"track"_s, s->track}, {u"duration"_s, s->duration},
            {u"heart"_s, m_hearts.contains(path)}, {u"sound"_s, path.startsWith(m_sounds + u'/')}, {u"when"_s, QFileInfo(path).lastModified()}};
}
QVariantList Music::albums() const {
    QMap<QPair<QString, QString>, QPair<QString, int>> found;
    for (const Song &s : m_songs) {
        if (s.album.isEmpty() || s.path.startsWith(m_sounds + u'/')) continue;
        if (!m_query.isEmpty() && !s.album.contains(m_query, Qt::CaseInsensitive) && !s.albumArtist.contains(m_query, Qt::CaseInsensitive)) continue;
        auto &e = found[{s.album, s.albumArtist}];
        if (e.first.isEmpty() || s.path < e.first) e.first = s.path;
        ++e.second;
    }
    QVariantList out;
    for (auto it = found.cbegin(); it != found.cend(); ++it) out << QVariantMap{{u"name"_s, it.key().first}, {u"artist"_s, it.key().second}, {u"cover"_s, it->first}, {u"many"_s, it->second}};
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) { return a.toMap()[u"name"_s].toString().localeAwareCompare(b.toMap()[u"name"_s].toString()) < 0; });
    return out;
}
QVariantList Music::artists() const {
    QMap<QString, QPair<QString, int>> found;
    for (const Song &s : m_songs) {
        const QString who = s.albumArtist.isEmpty() ? s.artist : s.albumArtist;
        if (who.isEmpty() || s.path.startsWith(m_sounds + u'/')) continue;
        if (!m_query.isEmpty() && !who.contains(m_query, Qt::CaseInsensitive)) continue;
        auto &e = found[who];
        if (e.first.isEmpty()) e.first = s.path;
        ++e.second;
    }
    QVariantList out;
    for (auto it = found.cbegin(); it != found.cend(); ++it) out << QVariantMap{{u"name"_s, it.key()}, {u"cover"_s, it->first}, {u"many"_s, it->second}};
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) { return a.toMap()[u"name"_s].toString().localeAwareCompare(b.toMap()[u"name"_s].toString()) < 0; });
    return out;
}

// --- What plays

void Music::start(const QStringList &list, int i) {
    m_queue = list;
    m_index = i;
    if (m_shuffle && list.size() > 1) {
        const QString first = m_queue.takeAt(i);
        for (int k = int(m_queue.size()) - 1; k > 0; --k) m_queue.swapItemsAt(k, QRandomGenerator::global()->bounded(k + 1));
        m_queue.prepend(first);
        m_index = 0;
    }
    m_misses = 0;
    m_engine.open(m_queue[m_index]);
    line();
}
void Music::playShown(int i) {
    if (i < 0 || i >= m_shown.size()) return;
    // A sound plays by itself; a song brings the rest of the list along.
    if (m_view == "sounds"_L1) { start({path(i)}, 0); return; }
    QStringList all;
    for (int k : std::as_const(m_shown)) all << m_songs[k].path;
    start(all, i);
}
void Music::playOne(const QString &path) {
    const QFileInfo f(path);
    QStringList names;
    for (const QString &n : f.dir().entryList(QDir::Files | QDir::Readable)) if (sound(n)) names << n;
    if (!names.contains(f.fileName())) { start({f.absoluteFilePath()}, 0); return; }
    QCollator c;
    c.setNumericMode(true);
    c.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(names.begin(), names.end(), [&](const QString &a, const QString &b) { return c.compare(a, b) < 0; });
    const int i = int(names.indexOf(f.fileName()));
    for (QString &n : names) n = f.absolutePath() + u'/' + n;
    const bool shuffled = m_shuffle;
    m_shuffle = false;
    start(names, i);
    m_shuffle = shuffled;
}
QString Music::after() const {
    if (m_queue.isEmpty() || m_index < 0) return {};
    if (m_index + 1 < m_queue.size()) return m_queue[m_index + 1];
    return m_repeat == 1 ? m_queue.first() : QString();
}
void Music::line() {
    m_engine.setFollowing(m_repeat == 2 ? m_engine.file() : after());
    Q_EMIT nowChanged();
    tell();
}
void Music::next() {
    if (m_queue.isEmpty()) return;
    if (m_index + 1 >= m_queue.size()) { if (m_repeat != 1) return; m_index = -1; }
    m_engine.open(m_queue[++m_index]);
    line();
}
void Music::previous() {
    if (m_queue.isEmpty()) return;
    // Back to the start first, the way players do.
    if (m_engine.position() > 4 || m_index <= 0) { m_engine.seek(m_engine.backwards() ? m_engine.duration() : 0); return; }
    m_engine.open(m_queue[--m_index]);
    line();
}
void Music::toggle() {
    if (m_engine.file().isEmpty()) { if (m_index >= 0 && m_index < m_queue.size()) { m_engine.open(m_queue[m_index]); line(); } else playShown(0); }
    else m_engine.setPlaying(!m_engine.playing());
}
void Music::playNext(const QString &p) { if (m_queue.isEmpty()) { start({p}, 0); return; } m_queue.insert(m_index + 1, p); line(); }
void Music::addLast(const QString &p) { if (m_queue.isEmpty()) { start({p}, 0); return; } m_queue << p; line(); }
void Music::jump(int i) { const int to = m_index + 1 + i; if (to < 0 || to >= m_queue.size()) return; m_index = to; m_engine.open(m_queue[to]); line(); }
QVariantList Music::upNext() const {
    QVariantList out;
    for (int i = m_index + 1; i < m_queue.size() && out.size() < 30; ++i) out << describe(m_queue[i]);
    return out;
}
void Music::setShuffle(bool v) {
    if (v == m_shuffle) return;
    m_shuffle = v;
    m_set.setValue(u"shuffle"_s, v);
    // What is still to come is mixed, or put back in order.
    if (m_index >= 0 && m_index + 1 < m_queue.size()) {
        QStringList rest = m_queue.mid(m_index + 1);
        if (v) for (int k = int(rest.size()) - 1; k > 0; --k) rest.swapItemsAt(k, QRandomGenerator::global()->bounded(k + 1));
        else {
            QCollator c;
            c.setNumericMode(true);
            c.setCaseSensitivity(Qt::CaseInsensitive);
            std::sort(rest.begin(), rest.end(), [&](const QString &a, const QString &b) {
                const Song *x = find(a), *y = find(b);
                if (!x || !y) return c.compare(a, b) < 0;
                if (x->album != y->album) return c.compare(x->album, y->album) < 0;
                if (x->track != y->track) return x->track < y->track;
                return c.compare(x->title, y->title) < 0;
            });
        }
        m_queue = m_queue.mid(0, m_index + 1) + rest;
    }
    line();
}
void Music::setRepeat(int v) { m_repeat = ((v % 3) + 3) % 3; m_set.setValue(u"repeat"_s, m_repeat); line(); }
void Music::tell() {
    if (!m_mpris) return;
    MprisState s;
    const QString f = m_engine.file();
    if (!f.isEmpty()) {
        const QVariantMap n = describe(f);
        s.status = m_engine.playing() ? u"Playing"_s : u"Paused"_s;
        s.metadata = Mpris::describe(n[u"title"_s].toString(), n[u"artist"_s].toString(), n[u"album"_s].toString(), QString(), n[u"duration"_s].toDouble(),
                                     QString::fromLatin1(QCryptographicHash::hash(f.toUtf8(), QCryptographicHash::Md5).toHex()));
        s.next = hasNext();
        s.previous = true;
    }
    m_mpris->update(s);
}

// --- Looking after files

void Music::setHeart(const QString &path, bool on) {
    if (on) m_hearts.insert(path); else m_hearts.remove(path);
    saveHearts();
    if (m_view == "hearts"_L1) refresh(); else { ++m_revision; Q_EMIT changed(); }
    Q_EMIT nowChanged();
}
void Music::saveHearts() const {
    QDir().mkpath(QFileInfo(heartsFile()).path());
    QSaveFile f(heartsFile());
    if (!f.open(QIODevice::WriteOnly)) return;
    for (const QString &h : m_hearts) f.write(h.toUtf8() + '\n');
    f.commit();
}
bool Music::rename(const QString &path, const QString &name) {
    QString n = name.trimmed();
    n.replace(u'/', u'-');
    if (n.isEmpty() || n.startsWith(u'.')) return false;
    const QFileInfo f(path);
    const QString to = f.path() + u'/' + n + u'.' + f.suffix();
    if (to == path) return true;
    if (QFile::exists(to) || !QFile::rename(path, to)) return false;
    if (m_hearts.remove(path)) { m_hearts.insert(to); saveHearts(); }
    for (QString &q : m_queue) if (q == path) q = to;
    rescan();
    return true;
}
bool Music::trash(const QString &path) {
    if (path == m_engine.file()) { m_engine.stop(); m_queue.clear(); m_index = -1; Q_EMIT nowChanged(); }
    QFile f(path);
    if (!f.moveToTrash()) return false;
    m_trashed = {path, f.fileName()};
    const int at = int(m_queue.indexOf(path));
    if (at >= 0) { m_queue.removeAt(at); if (at < m_index) --m_index; line(); }
    rescan();
    return true;
}
bool Music::undoTrash() {
    const auto [was, is] = m_trashed;
    m_trashed = {};
    if (is.isEmpty() || QFile::exists(was) || !QFile::rename(is, was)) return false;
    const QFileInfo i(is);
    QFile::remove(QFileInfo(i.path()).path() + u"/info/"_s + i.fileName() + u".trashinfo"_s);
    rescan();
    return true;
}
void Music::showInFolder(const QString &path) const { QProcess::startDetached(u"toadstool"_s, {QFileInfo(path).path()}); }
void Music::keepVersion(const QString &path) {
    QDir().mkpath(m_sounds);
    QString base = describe(path)[u"title"_s].toString().replace(u'/', u'-').left(60);
    base += m_engine.backwards() ? u" backwards"_s : QString();
    if (m_engine.flavor()) base += u' ' + m_engine.flavors().value(m_engine.flavor()).toLower();
    if (base == describe(path)[u"title"_s].toString()) base += u" remix"_s;
    m_engine.render(path, freeName(m_sounds, base.trimmed().isEmpty() ? u"Sound"_s : base, u".wav"_s));
}

// --- Covers

namespace {
class Response : public QQuickImageResponse {
public:
    Response(const QString &id, const QSize &want, QThreadPool *pool) : m_id(id), m_want(want) { pool->start([this] { run(); }); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return {}; }
    void cancel() override { m_stop = true; }
private:
    void run() {
        if (!m_stop) {
            const QString path = QString::fromUtf8(QByteArray::fromBase64(m_id.section(u'/', 0, 0).toLatin1(), QByteArray::Base64UrlEncoding));
            const QImage i = readCover(path);
            // None: a single empty dot, which the page takes to mean that.
            if (i.isNull()) { m_image = QImage(1, 1, QImage::Format_ARGB32_Premultiplied); m_image.fill(Qt::transparent); }
            if (!i.isNull()) {
                const int side = qBound(48, m_want.width(), 600), s = qMin(i.width(), i.height());
                QImage out(side, side, QImage::Format_ARGB32_Premultiplied);
                out.fill(Qt::transparent);
                QPainter p(&out);
                p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
                QPainterPath round;
                round.addRoundedRect(0, 0, side, side, side * 0.14, side * 0.14);
                p.setClipPath(round);
                p.drawImage(out.rect(), i.scaled(side * i.width() / s, side * i.height() / s, Qt::IgnoreAspectRatio, Qt::SmoothTransformation),
                            QRect((side * i.width() / s - side) / 2, (side * i.height() / s - side) / 2, side, side));
                p.end();
                m_image = out;
            }
        }
        Q_EMIT finished();
    }
    QString m_id;
    QSize m_want;
    QImage m_image;
    std::atomic_bool m_stop = false;
};
}
QQuickImageResponse *Covers::requestImageResponse(const QString &id, const QSize &want) { return new Response(id, want, &m_pool); }
