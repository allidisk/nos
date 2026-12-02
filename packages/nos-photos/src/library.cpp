#include "library.h"
#include <QClipboard>
#include <QCollator>
#include <QCryptographicHash>
#include <QDataStream>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QLocale>
#include <QMimeData>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QtConcurrentRun>
#include <atomic>
#include <libexif/exif-data.h>

using namespace Qt::StringLiterals;

static QString text(ExifData *d, ExifIfd ifd, ExifTag tag) {
    ExifEntry *e = exif_content_get_entry(d->ifd[ifd], tag);
    if (!e) return {};
    char buf[256] = {};
    exif_entry_get_value(e, buf, sizeof buf);
    return QString::fromUtf8(buf).trimmed();
}
static bool isJpeg(const QString &path) { return path.endsWith(".jpg"_L1, Qt::CaseInsensitive) || path.endsWith(".jpeg"_L1, Qt::CaseInsensitive); }
static qint64 takenAt(const QString &path) {
    if (!isJpeg(path)) return 0;
    ExifData *d = exif_data_new_from_file(QFile::encodeName(path).constData());
    if (!d) return 0;
    const QDateTime t = QDateTime::fromString(text(d, EXIF_IFD_EXIF, EXIF_TAG_DATE_TIME_ORIGINAL).left(19), u"yyyy:MM:dd HH:mm:ss"_s);
    exif_data_unref(d);
    return t.isValid() && t.date().year() > 1900 ? t.toSecsSinceEpoch() : 0;
}

bool Library::isPicture(const QString &name) {
    static const QSet<QString> kinds{u"jpg"_s, u"jpeg"_s, u"png"_s, u"gif"_s, u"webp"_s, u"bmp"_s, u"svg"_s, u"tif"_s, u"tiff"_s, u"heic"_s, u"heif"_s, u"avif"_s, u"jxl"_s,
                                     u"qoi"_s, u"ico"_s, u"tga"_s, u"xcf"_s, u"psd"_s, u"dng"_s, u"cr2"_s, u"cr3"_s, u"nef"_s, u"arw"_s, u"raf"_s, u"orf"_s, u"rw2"_s};
    return kinds.contains(QFileInfo(name).suffix().toLower());
}

static QString cacheFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/nos/photos"_s; }
static QString heartsFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/nos/photos-hearts"_s; }

Library::Library(QObject *parent) : QObject(parent) {
    m_home = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    QDir().mkpath(m_home);
    QFile f(heartsFile());
    if (f.open(QIODevice::ReadOnly))
        for (const QByteArray &l : f.readAll().split('\n'))
            if (!l.isEmpty()) m_hearts.insert(QString::fromUtf8(l));
    connect(&m_scan, &QFutureWatcher<Found>::finished, this, &Library::finished);
    m_soon.setSingleShot(true);
    m_soon.setInterval(500);
    connect(&m_soon, &QTimer::timeout, this, &Library::rescan);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_soon.start(); });
    QMetaObject::invokeMethod(this, &Library::rescan, Qt::QueuedConnection);
}
Library::~Library() { m_scan.waitForFinished(); }

void Library::rescan() {
    if (m_scan.isRunning()) { m_again = true; return; }
    const QString home = m_home, outside = m_outside;
    m_scan.setFuture(QtConcurrent::run([home, outside] {
        Found out;
        // Remember when each picture was taken, so later starts need not open every file.
        QHash<QString, QPair<qint64, qint64>> known;
        QFile cache(cacheFile());
        if (cache.open(QIODevice::ReadOnly)) {
            QDataStream s(&cache);
            s >> known;
            if (s.status() != QDataStream::Ok) known.clear();
        }
        bool fresh = false;
        auto add = [&](const QFileInfo &i) {
            if (!Library::isPicture(i.fileName())) return;
            Photo p{i.absoluteFilePath(), 0, i.lastModified().toSecsSinceEpoch()};
            const auto k = known.constFind(p.path);
            if (k != known.constEnd() && k->first == p.mtime) p.when = k->second;
            else { p.when = takenAt(p.path); known.insert(p.path, {p.mtime, p.when}); fresh = true; }
            if (!p.when) p.when = p.mtime;
            out.photos << p;
        };
        QStringList todo;
        // The home folder itself stands in when there is no Pictures folder. Never index all of that.
        if (home != QDir::homePath()) todo << home;
        while (!todo.isEmpty() && out.dirs.size() < 4000) {
            const QString dir = todo.takeFirst();
            out.dirs << dir;
            QDirIterator it(dir, QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable);
            while (it.hasNext()) {
                const QFileInfo i = it.nextFileInfo();
                if (i.isDir()) { if (!i.isSymLink()) todo << i.absoluteFilePath(); }
                else add(i);
            }
        }
        if (!outside.isEmpty()) {
            out.dirs << outside;
            QDirIterator it(outside, QDir::Files | QDir::Readable);
            while (it.hasNext()) add(it.nextFileInfo());
        }
        if (fresh) {
            // Forget pictures that are gone from the folders just read.
            QHash<QString, QPair<qint64, qint64>> keep;
            for (const Photo &p : std::as_const(out.photos)) keep.insert(p.path, known.value(p.path));
            QDir().mkpath(QFileInfo(cacheFile()).path());
            QSaveFile f(cacheFile());
            if (f.open(QIODevice::WriteOnly)) { QDataStream s(&f); s << keep; f.commit(); }
        }
        return out;
    }));
}
void Library::finished() {
    Found f = m_scan.result();
    m_all = std::move(f.photos);
    const QStringList had = m_watch.directories();
    const QSet<QString> now(f.dirs.begin(), f.dirs.end()), before(had.begin(), had.end());
    const QSet<QString> add = now - before, drop = before - now;
    if (!add.isEmpty()) m_watch.addPaths(QStringList(add.begin(), add.end()));
    if (!drop.isEmpty()) m_watch.removePaths(QStringList(drop.begin(), drop.end()));
    m_ready = true;
    refresh();
    if (m_again) { m_again = false; rescan(); }
}
void Library::setView(const QString &v) {
    if (v == m_view) return;
    m_view = v;
    const bool folder = v != "all"_L1 && v != "hearts"_L1;
    const QString outside = folder && v != m_home && !v.startsWith(m_home + u'/') ? v : m_outside;
    if (outside != m_outside) { m_outside = outside; m_ready = false; rescan(); }
    refresh();
}
void Library::refresh() {
    m_shown.clear();
    const bool all = m_view == "all"_L1, hearts = m_view == "hearts"_L1, folder = !all && !hearts;
    for (const Photo &p : std::as_const(m_all)) {
        const bool outside = !m_outside.isEmpty() && QFileInfo(p.path).path() == m_outside;
        if (all ? !outside : hearts ? m_hearts.contains(p.path) : QFileInfo(p.path).path() == m_view) m_shown << p;
    }
    if (folder && m_view == m_outside) {
        // The order the file manager shows.
        QCollator c;
        c.setNumericMode(true);
        c.setCaseSensitivity(Qt::CaseInsensitive);
        std::sort(m_shown.begin(), m_shown.end(), [&](const Photo &a, const Photo &b) { return c.compare(a.path, b.path) < 0; });
    } else {
        std::sort(m_shown.begin(), m_shown.end(), [](const Photo &a, const Photo &b) { return a.when != b.when ? a.when > b.when : a.path < b.path; });
    }
    m_at.clear();
    for (int i = 0; i < m_shown.size(); ++i) m_at.insert(m_shown[i].path, i);
    ++m_revision;
    Q_EMIT changed();
}
int Library::indexOf(const QString &path) const { return m_at.value(path, -1); }

QVariantList Library::folders() const {
    QHash<QString, int> n;
    QHash<QString, qint64> newest;
    QHash<QString, QString> cover;
    for (const Photo &p : m_all) {
        const QString d = QFileInfo(p.path).path();
        ++n[d];
        if (!cover.contains(d) || p.when > newest[d]) { newest[d] = p.when; cover[d] = p.path; }
    }
    QStringList dirs = n.keys();
    std::sort(dirs.begin(), dirs.end(), [](const QString &a, const QString &b) { return QFileInfo(a).fileName().localeAwareCompare(QFileInfo(b).fileName()) < 0; });
    QVariantList out;
    for (const QString &d : std::as_const(dirs))
        out << QVariantMap{{u"path"_s, d}, {u"name"_s, QFileInfo(d).fileName().isEmpty() ? d : QFileInfo(d).fileName()}, {u"count"_s, n[d]}, {u"cover"_s, cover[d]}};
    return out;
}
// What the wall shows: month titles, and rows of pictures given as [first, how many].
QVariantList Library::rows(int columns) const {
    QVariantList out;
    const bool dated = m_outside.isEmpty() || m_view != m_outside;
    const QLocale loc;
    const int year = QDate::currentDate().year();
    QDate month;
    for (int i = 0; i < m_shown.size();) {
        int end = int(m_shown.size());
        if (dated) {
            const QDate d = QDateTime::fromSecsSinceEpoch(m_shown[i].when).date();
            month = QDate(d.year(), d.month(), 1);
            end = i;
            while (end < m_shown.size()) {
                const QDate e = QDateTime::fromSecsSinceEpoch(m_shown[end].when).date();
                if (e.year() != month.year() || e.month() != month.month()) break;
                ++end;
            }
            out << QVariantMap{{u"title"_s, loc.toString(month, month.year() == year ? u"MMMM"_s : u"MMMM yyyy"_s)}, {u"many"_s, end - i}};
        }
        for (; i < end; i += columns) out << QVariantMap{{u"first"_s, i}, {u"many"_s, qMin(columns, end - i)}};
        i = end;
    }
    return out;
}

QString Library::address(const QString &kind, const QString &path) const {
    if (path.isEmpty()) return {};
    return u"image://photos/%1/%2/%3"_s.arg(kind, QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)))
        .arg(QFileInfo(path).lastModified().toMSecsSinceEpoch());
}
QString Library::title(const QString &path) const { return QFileInfo(path).fileName(); }
QString Library::fileUrl(const QString &path) const { return QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded); }
bool Library::moves(const QString &path) const {
    if (!path.endsWith(".gif"_L1, Qt::CaseInsensitive)) return false;
    QImageReader r(path);
    return r.supportsAnimation() && r.imageCount() != 1;
}

QVariantList Library::info(const QString &path) const {
    QVariantList out;
    auto add = [&](const QString &k, const QString &v) { if (!v.isEmpty()) out << QVariantMap{{u"name"_s, k}, {u"value"_s, v}}; };
    const QFileInfo f(path);
    const int at = indexOf(path);
    add(u"Name"_s, f.fileName());
    add(at >= 0 && m_shown[at].when != m_shown[at].mtime ? u"Taken"_s : u"Changed"_s,
        QLocale().toString(QDateTime::fromSecsSinceEpoch(at >= 0 ? m_shown[at].when : f.lastModified().toSecsSinceEpoch()), QLocale::ShortFormat));
    QImageReader r(path);
    QSize s = r.size();
    if (r.transformation() & QImageIOHandler::TransformationRotate90) s.transpose();
    if (s.isValid()) add(u"Size"_s, u"%1 x %2"_s.arg(s.width()).arg(s.height()));
    add(u"On disk"_s, QLocale().formattedDataSize(f.size(), 1, QLocale::DataSizeSIFormat));
    if (isJpeg(path)) {
        if (ExifData *d = exif_data_new_from_file(QFile::encodeName(path).constData())) {
            const QString make = text(d, EXIF_IFD_0, EXIF_TAG_MAKE), model = text(d, EXIF_IFD_0, EXIF_TAG_MODEL);
            add(u"Camera"_s, model.startsWith(make.section(u' ', 0, 0)) ? model : (make + u' ' + model).trimmed());
            QStringList shot{text(d, EXIF_IFD_EXIF, EXIF_TAG_FNUMBER), text(d, EXIF_IFD_EXIF, EXIF_TAG_EXPOSURE_TIME), text(d, EXIF_IFD_EXIF, EXIF_TAG_FOCAL_LENGTH)};
            const QString iso = text(d, EXIF_IFD_EXIF, EXIF_TAG_ISO_SPEED_RATINGS);
            if (!iso.isEmpty()) shot << u"ISO "_s + iso;
            shot.removeAll(QString());
            add(u"Shot"_s, shot.join(u", "_s));
            if (exif_content_get_entry(d->ifd[EXIF_IFD_GPS], ExifTag(EXIF_TAG_GPS_LATITUDE))) add(u"Place"_s, u"Saved in this picture"_s);
            exif_data_unref(d);
        }
    }
    QString dir = f.path();
    if (dir.startsWith(QDir::homePath() + u'/')) dir = dir.mid(QDir::homePath().size() + 1);
    add(u"Folder"_s, dir);
    return out;
}

void Library::setHeart(const QString &path, bool on) {
    if (on) m_hearts.insert(path); else m_hearts.remove(path);
    saveHearts();
    if (m_view == "hearts"_L1) refresh();
    else { ++m_revision; Q_EMIT changed(); }
}
void Library::saveHearts() const {
    QDir().mkpath(QFileInfo(heartsFile()).path());
    QSaveFile f(heartsFile());
    if (!f.open(QIODevice::WriteOnly)) return;
    for (const QString &h : m_hearts) f.write(h.toUtf8() + '\n');
    f.commit();
}

int Library::trash(const QStringList &paths) {
    QList<QPair<QString, QString>> gone;
    QSet<QString> names;
    for (const QString &p : paths) {
        QFile f(p);
        if (f.moveToTrash()) { gone << qMakePair(p, f.fileName()); names.insert(p); }
    }
    if (gone.isEmpty()) return 0;
    m_trashed = gone;
    m_all.removeIf([&](const Photo &p) { return names.contains(p.path); });
    refresh();
    return int(gone.size());
}
bool Library::undoTrash() {
    bool all = true;
    for (const auto &[was, is] : std::as_const(m_trashed)) {
        // Never over something that has taken its place since.
        if (is.isEmpty() || QFile::exists(was) || !QFile::rename(is, was)) { all = false; continue; }
        const QFileInfo i(is);
        QFile::remove(QFileInfo(i.path()).path() + u"/info/"_s + i.fileName() + u".trashinfo"_s);
    }
    m_trashed.clear();
    rescan();
    return all;
}
void Library::copy(const QStringList &paths) const {
    auto *m = new QMimeData;
    QList<QUrl> urls;
    for (const QString &p : paths) urls << QUrl::fromLocalFile(p);
    m->setUrls(urls);
    if (paths.size() == 1) { const QImage i = readPicture(paths.first(), 6000); if (!i.isNull()) m->setImageData(i); }
    QGuiApplication::clipboard()->setMimeData(m);
}
void Library::showInFolder(const QString &path) const { QProcess::startDetached(u"toadstool"_s, {QFileInfo(path).path()}); }

QImage readPicture(const QString &path, int longest, QString *error) {
    QImageReader r(path);
    r.setAutoTransform(true);
    const QSize s = r.size();
    const bool drawing = path.endsWith(".svg"_L1, Qt::CaseInsensitive);
    if (s.isValid() && (qMax(s.width(), s.height()) > longest || drawing))
        r.setScaledSize(s.scaled(longest, longest, Qt::KeepAspectRatio).expandedTo(QSize(1, 1)));
    QImage i = r.read();
    if (i.isNull()) { if (error) *error = r.errorString(); return i; }
    if (qMax(i.width(), i.height()) > longest) i = i.scaled(longest, longest, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return i;
}

// Small pictures are kept where every Linux app looks for them.
static QImage thumbnail(const QString &path) {
    const QFileInfo f(path);
    const QByteArray uri = QUrl::fromLocalFile(f.absoluteFilePath()).toEncoded();
    const QString mtime = QString::number(f.lastModified().toSecsSinceEpoch());
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/thumbnails/x-large"_s;
    const QString file = dir + u'/' + QString::fromLatin1(QCryptographicHash::hash(uri, QCryptographicHash::Md5).toHex()) + u".png"_s;
    QImageReader r(file, "png");
    if (r.canRead() && r.text(u"Thumb::MTime"_s) == mtime) { const QImage i = r.read(); if (!i.isNull()) return i; }
    QImage i = readPicture(path, 512);
    if (i.isNull() || f.absoluteFilePath().startsWith(dir)) return i;
    QImage out = i;
    out.setText(u"Thumb::URI"_s, QString::fromLatin1(uri));
    out.setText(u"Thumb::MTime"_s, mtime);
    out.setText(u"Software"_s, u"nOS Photos"_s);
    QDir().mkpath(dir);
    QFile::setPermissions(dir, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    QSaveFile s(file);
    if (s.open(QIODevice::WriteOnly) && out.save(&s, "PNG")) { s.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner); s.commit(); }
    return i;
}

namespace {
class Response : public QQuickImageResponse {
public:
    Response(const QString &id, const QSize &want, QThreadPool *pool) : m_id(id), m_want(want) {
        pool->start([this] { run(); });
    }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_error; }
    void cancel() override { m_stop = true; }
private:
    void run() {
        if (!m_stop) {
            const QStringList bits = m_id.split(u'/');
            const QString path = QString::fromUtf8(QByteArray::fromBase64(bits.value(1).toLatin1(), QByteArray::Base64UrlEncoding));
            if (bits.first() == "thumb"_L1) {
                const QImage i = thumbnail(path);
                if (!i.isNull()) m_image = tile(i, qBound(64, m_want.width(), 512));
            } else {
                m_image = readPicture(path, 6000, &m_error);
            }
            if (m_image.isNull() && m_error.isEmpty()) m_error = u"unreadable"_s;
        }
        Q_EMIT finished();
    }
    // A square from the middle, with round corners.
    static QImage tile(const QImage &i, int side) {
        const int s = qMin(i.width(), i.height());
        QImage out(side, side, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        QPainterPath round;
        round.addRoundedRect(0, 0, side, side, side * 0.09, side * 0.09);
        p.setClipPath(round);
        p.fillRect(out.rect(), QColor(0xf1, 0xf2, 0xf4));
        p.drawImage(out.rect(), i, QRect((i.width() - s) / 2, (i.height() - s) / 2, s, s));
        return out;
    }
    QString m_id, m_error;
    QSize m_want;
    QImage m_image;
    std::atomic_bool m_stop = false;
};
}
QQuickImageResponse *Pictures::requestImageResponse(const QString &id, const QSize &want) {
    return new Response(id, want, id.startsWith("thumb"_L1) ? &m_small : &m_big);
}
