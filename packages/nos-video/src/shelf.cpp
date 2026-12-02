#include "shelf.h"
#include <QCollator>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QImageReader>
#include <QJsonDocument>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QProcess>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>
#include <QtConcurrentRun>
#include <atomic>

using namespace Qt::StringLiterals;

static bool video(const QString &name) {
    static const QSet<QString> kinds{u"mp4"_s, u"m4v"_s, u"mkv"_s, u"webm"_s, u"mov"_s, u"avi"_s, u"wmv"_s, u"flv"_s, u"mpg"_s, u"mpeg"_s, u"m2ts"_s, u"mts"_s, u"ts"_s, u"ogv"_s, u"3gp"_s, u"vob"_s, u"divx"_s};
    return kinds.contains(QFileInfo(name).suffix().toLower());
}
bool Shelf::isVideo(const QString &name) const { return video(name); }
static QString placesFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/nos/video-places.json"_s; }

Shelf::Shelf(QObject *parent) : QObject(parent) {
    m_home = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
    QDir().mkpath(m_home);
    QFile f(placesFile());
    if (f.open(QIODevice::ReadOnly)) m_places = QJsonDocument::fromJson(f.readAll()).object();
    connect(&m_scan, &QFutureWatcher<Found>::finished, this, [this] {
        const Found f = m_scan.result();
        m_clips = f.clips;
        const QStringList had = m_watch.directories();
        const QSet<QString> now(f.dirs.begin(), f.dirs.end()), before(had.begin(), had.end());
        const QSet<QString> add = now - before, drop = before - now;
        if (!add.isEmpty()) m_watch.addPaths(QStringList(add.begin(), add.end()));
        if (!drop.isEmpty()) m_watch.removePaths(QStringList(drop.begin(), drop.end()));
        m_ready = true;
        rebuild();
        if (m_again) { m_again = false; rescan(); }
    });
    m_soon.setSingleShot(true);
    m_soon.setInterval(700);
    connect(&m_soon, &QTimer::timeout, this, &Shelf::rescan);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_soon.start(); });
    m_tidy.setSingleShot(true);
    m_tidy.setInterval(150);
    connect(&m_tidy, &QTimer::timeout, this, &Shelf::rebuild);
    QMetaObject::invokeMethod(this, &Shelf::rescan, Qt::QueuedConnection);
}
Shelf::~Shelf() { m_scan.waitForFinished(); }

void Shelf::rescan() {
    if (m_scan.isRunning()) { m_again = true; return; }
    const QString home = m_home;
    m_scan.setFuture(QtConcurrent::run([home] {
        Found out;
        QStringList todo;
        if (home != QDir::homePath()) todo << home;   // no Videos folder: never index the whole home folder
        while (!todo.isEmpty() && out.dirs.size() < 4000) {
            const QString dir = todo.takeFirst();
            out.dirs << dir;
            QDirIterator it(dir, QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable);
            while (it.hasNext()) {
                const QFileInfo i = it.nextFileInfo();
                if (i.isDir()) { if (!i.isSymLink()) todo << i.absoluteFilePath(); }
                else if (video(i.fileName())) out.clips << Clip{i.absoluteFilePath(), i.lastModified().toSecsSinceEpoch()};
            }
        }
        std::sort(out.clips.begin(), out.clips.end(), [](const Clip &a, const Clip &b) { return a.mtime != b.mtime ? a.mtime > b.mtime : a.path < b.path; });
        return out;
    }));
}
QVariantMap Shelf::describe(const QString &path, qint64 mtime) const {
    const QJsonObject p = m_places.value(path).toObject();
    const double len = m_length.value(path, p.value(u"of"_s).toDouble());
    QString folder = QFileInfo(path).path();
    folder = folder == m_home ? QString() : QFileInfo(folder).fileName();
    return {{u"path"_s, path}, {u"title"_s, title(path)}, {u"folder"_s, folder}, {u"length"_s, len},
            {u"progress"_s, len > 0 ? qBound(0.0, p.value(u"at"_s).toDouble() / len, 1.0) : 0.0}, {u"seen"_s, p.value(u"seen"_s).toBool()},
            {u"picture"_s, u"image://clips/%1/%2"_s.arg(QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals))).arg(mtime)}};
}
void Shelf::rebuild() {
    m_list.clear();
    for (const Clip &c : std::as_const(m_clips)) m_list << describe(c.path, c.mtime);
    Q_EMIT changed();
}
QVariantList Shelf::going() const {
    QList<QPair<double, QString>> found;
    for (auto it = m_places.begin(); it != m_places.end(); ++it) {
        const QJsonObject p = it.value().toObject();
        if (p.value(u"at"_s).toDouble() > 0 && QFile::exists(it.key())) found << qMakePair(p.value(u"when"_s).toDouble(), it.key());
    }
    std::sort(found.begin(), found.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QVariantList out;
    for (const auto &f : std::as_const(found).mid(0, 8)) out << describe(f.second, QFileInfo(f.second).lastModified().toSecsSinceEpoch());
    return out;
}
QString Shelf::title(const QString &path) const { return QFileInfo(path).completeBaseName().replace(u'_', u' '); }
double Shelf::placeIn(const QString &path) const { return m_places.value(path).toObject().value(u"at"_s).toDouble(); }
void Shelf::remember(const QString &path, double at, double of) {
    if (path.isEmpty() || of <= 0) return;
    QJsonObject p;
    // The very start is not a place worth keeping, and the credits are the end.
    const bool done = at > of * 0.95 || of - at < 8;
    p[u"at"_s] = of < 60 || at < 10 || done ? 0 : at;
    p[u"of"_s] = of;
    p[u"when"_s] = double(QDateTime::currentSecsSinceEpoch());
    p[u"seen"_s] = done || m_places.value(path).toObject().value(u"seen"_s).toBool();
    m_places[path] = p;
    while (m_places.size() > 500) {
        QString oldest;
        double when = 1e18;
        for (auto it = m_places.begin(); it != m_places.end(); ++it) { const double w = it.value().toObject().value(u"when"_s).toDouble(); if (w < when) { when = w; oldest = it.key(); } }
        m_places.remove(oldest);
    }
    store();
}
void Shelf::forget(const QString &path) { m_places.remove(path); store(); }
void Shelf::store() {
    QDir().mkpath(QFileInfo(placesFile()).path());
    QSaveFile f(placesFile());
    if (f.open(QIODevice::WriteOnly)) {
        f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        f.write(QJsonDocument(m_places).toJson(QJsonDocument::Compact));
        f.commit();
    }
    m_tidy.start();
}
// The next or previous video in the same folder, in name order.
QString Shelf::neighbor(const QString &path, int by) const {
    const QFileInfo f(path);
    QStringList names;
    for (const QString &n : QDir(f.path()).entryList(QDir::Files | QDir::Readable)) if (video(n)) names << n;
    QCollator c;
    c.setNumericMode(true);
    c.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(names.begin(), names.end(), [&](const QString &a, const QString &b) { return c.compare(a, b) < 0; });
    const int i = names.indexOf(f.fileName());
    return i < 0 || i + by < 0 || i + by >= names.size() ? QString() : f.path() + u'/' + names[i + by];
}
bool Shelf::trash(const QString &path) {
    QFile f(path);
    if (!f.moveToTrash()) return false;
    m_trashed = {path, f.fileName()};
    m_clips.removeIf([&](const Clip &c) { return c.path == path; });
    rebuild();
    return true;
}
bool Shelf::undoTrash() {
    const auto [was, is] = m_trashed;
    m_trashed = {};
    if (is.isEmpty() || QFile::exists(was) || !QFile::rename(is, was)) return false;
    const QFileInfo i(is);
    QFile::remove(QFileInfo(i.path()).path() + u"/info/"_s + i.fileName() + u".trashinfo"_s);
    rescan();
    return true;
}
void Shelf::showInFolder(const QString &path) const { QProcess::startDetached(u"toadstool"_s, {QFileInfo(path).path()}); }
void Shelf::learned(const QString &path, double seconds) {
    if (seconds <= 0 || m_length.value(path) == seconds) return;
    m_length[path] = seconds;
    m_tidy.start();
}

static QByteArray runTool(const QString &program, const QStringList &args, int limit) {
    QProcess p;
    p.setStandardInputFile(QProcess::nullDevice());
    p.start(program, args);
    if (!p.waitForFinished(limit)) { p.kill(); p.waitForFinished(1000); return {}; }
    return p.readAllStandardOutput();
}
namespace {
class Response : public QQuickImageResponse {
public:
    Response(const QString &id, const QSize &want, Shelf *shelf, QThreadPool *pool) : m_id(id), m_want(want), m_shelf(shelf) { pool->start([this] { run(); }); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_image.isNull() ? u"no picture"_s : QString(); }
    void cancel() override { m_stop = true; }
private:
    void run() {
        if (!m_stop) {
            const QString path = QString::fromUtf8(QByteArray::fromBase64(m_id.section(u'/', 0, 0).toLatin1(), QByteArray::Base64UrlEncoding));
            const QImage i = picture(path);
            if (!i.isNull()) m_image = round(i, QSize(qBound(120, m_want.width(), 640), qBound(68, m_want.height(), 360)));
        }
        Q_EMIT finished();
    }
    QImage picture(const QString &path) {
        const QFileInfo f(path);
        const QByteArray uri = QUrl::fromLocalFile(f.absoluteFilePath()).toEncoded();
        const QString mtime = QString::number(f.lastModified().toSecsSinceEpoch());
        const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/thumbnails/x-large"_s;
        const QString file = dir + u'/' + QString::fromLatin1(QCryptographicHash::hash(uri, QCryptographicHash::Md5).toHex()) + u".png"_s;
        QImageReader r(file, "png");
        if (r.canRead() && r.text(u"Thumb::MTime"_s) == mtime) {
            const double len = r.text(u"Thumb::Movie::Length"_s).toDouble();
            const QImage i = r.read();
            if (!i.isNull() && len > 0) { tell(path, len); return i; }
        }
        // Only files on this computer: a list of web addresses dressed up as a video fetches nothing.
        const QString input = u"file:"_s + f.absoluteFilePath();
        const double len = runTool(u"ffprobe"_s, {u"-v"_s, u"error"_s, u"-protocol_whitelist"_s, u"file,crypto,data"_s, u"-show_entries"_s, u"format=duration"_s, u"-of"_s, u"csv=p=0"_s, input}, 8000).trimmed().toDouble();
        if (len > 0) tell(path, len);
        if (m_stop) return {};
        const QByteArray png = runTool(u"ffmpeg"_s, {u"-v"_s, u"error"_s, u"-nostdin"_s, u"-threads"_s, u"2"_s, u"-protocol_whitelist"_s, u"file,crypto,data"_s, u"-ss"_s, QString::number(len * 0.2, 'f', 2), u"-i"_s, input,
                                         u"-map"_s, u"0:v:0"_s, u"-frames:v"_s, u"1"_s, u"-vf"_s, u"scale=512:512:force_original_aspect_ratio=decrease"_s, u"-f"_s, u"image2pipe"_s, u"-c:v"_s, u"png"_s, u"-"_s}, 15000);
        QImage i = QImage::fromData(png, "png");
        if (i.isNull()) return i;
        QImage out = i;
        out.setText(u"Thumb::URI"_s, QString::fromLatin1(uri));
        out.setText(u"Thumb::MTime"_s, mtime);
        out.setText(u"Thumb::Movie::Length"_s, QString::number(len, 'f', 1));
        QDir().mkpath(dir);
        QSaveFile s(file);
        if (s.open(QIODevice::WriteOnly) && out.save(&s, "PNG")) { s.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner); s.commit(); }
        return i;
    }
    void tell(const QString &path, double len) { QMetaObject::invokeMethod(m_shelf, "learned", Qt::QueuedConnection, Q_ARG(QString, path), Q_ARG(double, len)); }
    static QImage round(const QImage &i, const QSize &size) {
        QImage out(size, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        QPainterPath path;
        path.addRoundedRect(out.rect(), size.width() * 0.065, size.width() * 0.065);
        p.setClipPath(path);
        p.fillRect(out.rect(), QColor(0x16, 0x18, 0x1c));
        const QSizeF s = QSizeF(i.size()).scaled(size, i.width() >= i.height() ? Qt::KeepAspectRatioByExpanding : Qt::KeepAspectRatio);
        p.drawImage(QRectF((size.width() - s.width()) / 2, (size.height() - s.height()) / 2, s.width(), s.height()), i);
        return out;
    }
    QString m_id;
    QSize m_want;
    Shelf *m_shelf;
    QImage m_image;
    std::atomic_bool m_stop = false;
};
}
QQuickImageResponse *Frames::requestImageResponse(const QString &id, const QSize &want) { return new Response(id, want, m_shelf, &m_pool); }
