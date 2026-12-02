#include "studio.h"
#include "grab.h"
#include <LayerShellQt/window.h>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLibrary>
#include <QLocale>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>
#include <QtConcurrentRun>

using namespace Qt::StringLiterals;

QMutex Frozen::s_lock;
QHash<QString, QImage> Frozen::s_all;
QImage Frozen::requestImage(const QString &id, QSize *size, const QSize &) { const QImage i = get(id.section(u'/', 0, 0)); if (size) *size = i.size(); return i; }
void Frozen::put(const QString &id, const QImage &img) { QMutexLocker l(&s_lock); s_all.insert(id, img); }
QImage Frozen::get(const QString &id) { QMutexLocker l(&s_lock); return s_all.value(id); }
void Frozen::clear() { QMutexLocker l(&s_lock); s_all.clear(); }

Studio::Studio(QObject *parent) : QObject(parent), m_set(u"nos"_s, u"capture"_s) {
    m_pictures = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + u"/Captures"_s;
    m_videos = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation) + u"/Captures"_s;
    m_shape = m_set.value(u"shape"_s, u"area"_s).toString();
    if (m_shape != u"window"_s && m_shape != u"screen"_s) m_shape = u"area"_s;
    m_tick.setInterval(1000);
    connect(&m_tick, &QTimer::timeout, this, [this] {
        if (--m_left > 0) { Q_EMIT changed(); return; }
        m_tick.stop();
        const auto then = std::exchange(m_then, nullptr);
        if (then) then();
    });
    m_soon.setSingleShot(true);
    m_soon.setInterval(400);
    connect(&m_soon, &QTimer::timeout, this, &Studio::scan);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_soon.start(); });
    connect(&m_film, &Film::began, this, [this] { m_since = qreal(QDateTime::currentMSecsSinceEpoch()); set(u"record"_s); });
    connect(&m_film, &Film::ended, this, &Studio::filmEnded);
    for (const char *path : {"/org/freedesktop/ScreenSaver", "/ScreenSaver"})
        QDBusConnection::sessionBus().connect(u"org.freedesktop.ScreenSaver"_s, QString::fromLatin1(path), u"org.freedesktop.ScreenSaver"_s, u"ActiveChanged"_s, this, SLOT(locked(bool)));
    // Videos a crash left unfinished
    const QDir d(m_videos);
    for (const QString &n : d.entryList({u".recording-*.mkv"_s}, QDir::Files | QDir::Hidden)) {
        const QString base = d.filePath(n.mid(11).chopped(4));
        (void)QtConcurrent::run([part = d.filePath(n), base] { QString to = base + u".mp4"_s; for (int i = 2; QFile::exists(to); ++i) to = base + u" %1.mp4"_s.arg(i); Film::finish(part, to); });
    }
}
Studio::~Studio() { delete m_feed; }

QString Studio::State() const {
    return QString::fromUtf8(QJsonDocument(QJsonObject{{u"stage"_s, m_stage}, {u"since"_s, m_since}, {u"left"_s, m_left}}).toJson(QJsonDocument::Compact));
}
void Studio::set(const QString &stage) {
    m_stage = stage;
    Q_EMIT changed();
    Q_EMIT Changed(State());
    if (stage == u"idle"_s) settle();
}
// Nothing to show and nothing to do: leave.
void Studio::settle() {
    QTimer::singleShot(600, this, [this] { if (m_stage == u"idle"_s && !m_open && m_saved.isEmpty()) QCoreApplication::quit(); });
}
QVariantMap Studio::options() const {
    return {{u"pointer"_s, m_set.value(u"pointer"_s, false).toBool()}, {u"videoPointer"_s, m_set.value(u"videoPointer"_s, true).toBool()}, {u"sound"_s, m_set.value(u"sound"_s, true).toBool()},
            {u"mic"_s, m_set.value(u"mic"_s, false).toBool()}, {u"smooth"_s, m_set.value(u"smooth"_s, false).toBool()}, {u"copy"_s, m_set.value(u"copy"_s, true).toBool()},
            {u"count"_s, m_set.value(u"count"_s, true).toBool()}};
}
void Studio::setOption(const QString &name, const QVariant &v) { if (options().contains(name)) { m_set.setValue(name, v.toBool()); Q_EMIT optionsChanged(); } }
void Studio::setVideo(bool v) { if (v != m_isVideo) { m_isVideo = v; Q_EMIT changed(); } }
void Studio::setShape(const QString &s) { if (s != m_shape) { m_shape = s; m_set.setValue(u"shape"_s, s); Q_EMIT changed(); } }
void Studio::setOpen(bool v) {
    if (v == m_open) return;
    m_open = v;
    if (v) { for (const QString &d : {m_pictures, m_videos}) { QDir().mkpath(d); m_watch.addPath(d); } scan(); }
    Q_EMIT openChanged();
    if (!v) settle();
}
void Studio::say(const QString &text) {
    if (m_open) { Q_EMIT said(text); return; }
    QDBusMessage m = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s, u"org.freedesktop.Notifications"_s, u"Notify"_s);
    m << u"nOS Capture"_s << 0u << u"org.nos.Capture"_s << text << QString() << QStringList{} << QVariantMap{{u"desktop-entry"_s, u"org.nos.Capture"_s}} << -1;
    QDBusConnection::sessionBus().asyncCall(m);
}

void Studio::begin(const QString &what) {
    const bool busy = m_stage != u"idle"_s;
    if (what == u"stop"_s) stop();
    else if (what == u"toggle"_s) { if (m_stage == u"record"_s || m_stage == u"count"_s) stop(); else if (!busy) pick(true); }
    else if (what == u"pick"_s) { if (!busy) pick(false); }
    else if (what == u"video"_s) { if (!busy) pick(true); }
    else if (what == u"screen"_s || what == u"window"_s) {
        if (busy && m_stage != u"record"_s) return;
        dismissSaved();
        const auto done = [this, what](const QImage &i) {
            if (i.isNull() && what == u"window"_s) { begin(u"screen"_s); return; }     // nothing is in front
            if (i.isNull()) { say(u"The screen could not be captured."_s); settle(); return; }
            Q_EMIT snapped();
            keep(i);
        };
        const bool p = options()[u"pointer"_s].toBool();
        if (what == u"screen"_s) grab::activeScreen(p, done); else grab::activeWindow(p, done);
    } else { setOpen(true); Q_EMIT raiseWanted(); }
}
void Studio::pick(bool video) {
    if (m_stage != u"idle"_s) return;
    m_isVideo = video;
    m_cameFromWindow = m_open;
    dismissSaved();
    set(u"freeze"_s);
    // Our own window steps out of the picture first.
    if (m_open) QTimer::singleShot(450, this, &Studio::freeze); else freeze();
}
void Studio::freeze() {
    if (m_stage != u"freeze"_s) return;
    Frozen::clear();
    m_frozen.clear();
    ++m_round;
    const auto screens = QGuiApplication::screens();
    m_waiting = int(screens.size());
    for (QScreen *s : screens) {
        const QString name = s->name(), id = QString::number(m_round) + u'-' + name;
        const QRect g = s->geometry();
        grab::screen(name, options()[u"pointer"_s].toBool(), [this, name, id, g, round = m_round](const QImage &i) {
            if (round != m_round || m_stage != u"freeze"_s) return;
            if (!i.isNull()) {
                Frozen::put(id, i.convertToFormat(QImage::Format_RGB32));
                m_frozen << QVariantMap{{u"name"_s, name}, {u"id"_s, id}, {u"url"_s, u"image://frozen/"_s + QString::fromLatin1(QUrl::toPercentEncoding(id))}, {u"x"_s, g.x()}, {u"y"_s, g.y()}, {u"width"_s, g.width()}, {u"height"_s, g.height()}};
            }
            if (--m_waiting == 0) froze();
        });
    }
}
void Studio::froze() {
    if (m_frozen.isEmpty()) { set(u"idle"_s); say(u"The screen could not be captured."_s); if (m_cameFromWindow) Q_EMIT raiseWanted(); return; }
    m_panesNow = m_panes.shown();
    Q_EMIT frozenChanged();
    set(u"pick"_s);
    // Only for build/test-capture.sh, which has no mouse.
    if (const QString t = qEnvironmentVariable("NOS_TEST_FILM"); !t.isEmpty()) {
        const QString s = m_frozen.first().toMap()[u"name"_s].toString();
        if (t == u"area"_s) takeArea(s, 101, 100, 301, 203);
        else if (t == u"screen"_s) takeScreen(s);
        else if (!m_panesNow.isEmpty()) takeWindow(m_panesNow.first().toMap()[u"uuid"_s].toString(), s);
    }
}
void Studio::later(int seconds) {
    if (m_stage != u"pick"_s) return;
    m_left = seconds;
    m_then = [this] { set(u"freeze"_s); QTimer::singleShot(250, this, &Studio::freeze); };   // until the counter is off the screen
    set(u"wait"_s);
    m_tick.start();
}
void Studio::cancel() {
    if (m_stage != u"pick"_s && m_stage != u"wait"_s && m_stage != u"count"_s && m_stage != u"freeze"_s) return;
    m_tick.stop();
    m_then = nullptr;
    m_filmed.clear();
    Frozen::clear();
    set(u"idle"_s);
    if (m_cameFromWindow) Q_EMIT raiseWanted();
}
void Studio::takeArea(const QString &screen, qreal x, qreal y, qreal w, qreal h) {
    if (m_stage != u"pick"_s) return;
    for (const QVariant &v : std::as_const(m_frozen)) {
        const QVariantMap f = v.toMap();
        if (f[u"name"_s].toString() != screen) continue;
        const QRect r = QRectF(x, y, w, h).toAlignedRect().intersected(QRect(0, 0, f[u"width"_s].toInt(), f[u"height"_s].toInt()));
        if (r.width() < 4 || r.height() < 4) return;
        if (m_isVideo) { film({{u"shape"_s, u"area"_s}, {u"screen"_s, screen}, {u"x"_s, r.x()}, {u"y"_s, r.y()}, {u"width"_s, r.width()}, {u"height"_s, r.height()}}); return; }
        const QImage i = Frozen::get(f[u"id"_s].toString());
        const double k = double(i.width()) / f[u"width"_s].toInt();
        Q_EMIT snapped();
        keep(i.copy(QRectF(x * k, y * k, w * k, h * k).toRect().intersected(i.rect())));
        set(u"idle"_s);
        return;
    }
}
void Studio::takeScreen(const QString &screen) {
    if (m_stage != u"pick"_s) return;
    if (m_isVideo) { film({{u"shape"_s, u"screen"_s}, {u"screen"_s, screen}}); return; }
    for (const QVariant &v : std::as_const(m_frozen)) if (v.toMap()[u"name"_s].toString() == screen) {
        Q_EMIT snapped();
        keep(Frozen::get(v.toMap()[u"id"_s].toString()));
        set(u"idle"_s);
        return;
    }
}
void Studio::takeWindow(const QString &uuid, const QString &screen) {
    if (m_stage != u"pick"_s) return;
    if (m_isVideo) { film({{u"shape"_s, u"window"_s}, {u"screen"_s, screen}, {u"uuid"_s, uuid}}); return; }
    Q_EMIT snapped();
    set(u"save"_s);
    grab::window(uuid, options()[u"pointer"_s].toBool(), [this](const QImage &i) {
        if (i.isNull()) say(u"That window could not be captured."_s); else keep(i);
        set(u"idle"_s);
    });
}

// --- Pictures

QString Studio::freshName(bool video) const {
    const QString dir = video ? m_videos : m_pictures, ext = video ? u".mp4"_s : u".png"_s;
    QDir().mkpath(dir);
    const QString base = dir + u"/Capture "_s + QDateTime::currentDateTime().toString(u"yyyy-MM-dd HH.mm.ss"_s);
    QString f = base + ext;
    for (int i = 2; QFile::exists(f); ++i) f = base + u" (%1)"_s.arg(i) + ext;
    return f;
}
void Studio::keep(const QImage &img) {
    const QString file = freshName(false);
    Frozen::clear();
    auto *w = new QFutureWatcher<bool>(this);
    connect(w, &QFutureWatcher<bool>::finished, this, [this, w, file] {
        w->deleteLater();
        if (w->result()) { if (options()[u"copy"_s].toBool()) copyFile(file); finishUp(file, false); }
        else { say(u"The picture could not be saved. Is the disk full?"_s); settle(); }
    });
    m_saved = {{u"path"_s, QString()}};   // keeps us here until it is written
    w->setFuture(QtConcurrent::run([img, file] {
        const QString part = file + u".part"_s;
        if (img.save(part, "PNG", 70) && QFile::rename(part, file)) return true;
        QFile::remove(part);
        return false;
    }));
}
void Studio::finishUp(const QString &file, bool video) {
    m_saved = {{u"path"_s, file}, {u"video"_s, video}, {u"thumb"_s, video ? thumbOf(file) : QUrl::fromLocalFile(file).toString()}, {u"copied"_s, !video && options()[u"copy"_s].toBool()}};
    Q_EMIT savedChanged();
    if (m_cameFromWindow) { m_cameFromWindow = false; Q_EMIT raiseWanted(); }
}
void Studio::dismissSaved() { if (m_saved.isEmpty()) return; m_saved.clear(); Q_EMIT savedChanged(); settle(); }

// --- Videos

void Studio::film(const QVariantMap &what) {
    m_filmed = what;
    Frozen::clear();
    m_stopSoon = false;
    if (!options()[u"count"_s].toBool()) { set(u"count"_s); QTimer::singleShot(250, this, &Studio::roll); return; }
    m_left = 3;
    m_then = [this] { Q_EMIT changed(); QTimer::singleShot(200, this, &Studio::roll); };
    set(u"count"_s);
    m_tick.start();
}
void Studio::roll() {
    if (m_stage != u"count"_s) return;
    QScreen *on = QGuiApplication::primaryScreen();
    for (QScreen *s : QGuiApplication::screens()) if (s->name() == m_filmed[u"screen"_s].toString()) on = s;
    const bool pointer = options()[u"videoPointer"_s].toBool();
    const QString shape = m_filmed[u"shape"_s].toString();
    delete m_feed;
    if (shape == u"window"_s) m_feed = m_cast.window(m_filmed[u"uuid"_s].toString(), pointer);
    else if (shape == u"area"_s) m_feed = m_cast.area(QRect(m_filmed[u"x"_s].toInt(), m_filmed[u"y"_s].toInt(), m_filmed[u"width"_s].toInt(), m_filmed[u"height"_s].toInt()).translated(on->geometry().topLeft()), pointer);
    else m_feed = m_cast.screen(on, pointer);
    if (!m_feed) { filmEnded({}, u"The screen could not be recorded."_s, {}); return; }
    const QSize size = (shape == u"area"_s ? QSize(m_filmed[u"width"_s].toInt(), m_filmed[u"height"_s].toInt()) : on->geometry().size()) * on->devicePixelRatio();
    connect(m_feed, &Feed::ready, this, [this, size](quint32 node) {
        const QVariantMap o = options();
        if (!m_film.start({node, o[u"smooth"_s].toBool() ? 60 : 30, o[u"sound"_s].toBool(), o[u"mic"_s].toBool(), freshName(true), size})) filmEnded({}, u"The screen could not be recorded."_s, {});
        else if (m_stopSoon) m_film.stop();
    });
    // The window was closed, or the screen unplugged.
    connect(m_feed, &Feed::broken, this, [this] { if (m_film.running()) m_film.stop(); else if (m_stage == u"count"_s) filmEnded({}, u"The screen could not be recorded."_s, {}); });
}
void Studio::stop() {
    if (m_stage == u"count"_s) {
        if (!m_feed) { cancel(); return; }
        m_stopSoon = true;
        if (m_film.running()) m_film.stop();
    } else if (m_stage == u"record"_s) {
        set(u"save"_s);
        m_film.stop();
    }
}
void Studio::filmEnded(const QString &file, const QString &error, const QImage &first) {
    // Not from inside one of its own events.
    if (m_feed) { m_feed->disconnect(this); m_feed->deleteLater(); m_feed = nullptr; }
    m_filmed.clear();
    if (!error.isEmpty()) say(error);
    if (!file.isEmpty()) {
        const QString t = thumbOf(file);
        if (!first.isNull()) { QDir().mkpath(QFileInfo(QUrl(t).toLocalFile()).path()); first.save(QUrl(t).toLocalFile(), "JPG", 85); }
        finishUp(file, true);
    } else if (m_cameFromWindow) { m_cameFromWindow = false; Q_EMIT raiseWanted(); }
    set(u"idle"_s);
}

// --- The shelf

QString Studio::thumbOf(const QString &path) const {
    return QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/nos/captures/"_s
                               + QString::fromLatin1(QCryptographicHash::hash(path.toUtf8(), QCryptographicHash::Md5).toHex()) + u".jpg"_s).toString();
}
void Studio::scan() {
    QFileInfoList all = QDir(m_pictures).entryInfoList({u"*.png"_s}, QDir::Files | QDir::Readable) + QDir(m_videos).entryInfoList({u"*.mp4"_s, u"*.mkv"_s}, QDir::Files | QDir::Readable);
    std::sort(all.begin(), all.end(), [](const QFileInfo &a, const QFileInfo &b) { return a.lastModified() > b.lastModified(); });
    m_shelf.clear();
    for (const QFileInfo &f : std::as_const(all)) {
        if (m_shelf.size() >= 200) break;
        const bool video = f.suffix() != u"png"_s;
        const QString t = video ? thumbOf(f.absoluteFilePath()) : QString();
        m_shelf << QVariantMap{{u"path"_s, f.absoluteFilePath()}, {u"video"_s, video}, {u"thumb"_s, !video ? QUrl::fromLocalFile(f.absoluteFilePath()).toString() : QFile::exists(QUrl(t).toLocalFile()) ? t : QString()}};
    }
    Q_EMIT shelfChanged();
}
QString Studio::timeOf(const QString &path) const { const QDateTime t = QFileInfo(path).lastModified(); return QLocale().toString(t, t.date() == QDate::currentDate() ? u"'Today,' h:mm AP"_s : u"MMMM d, h:mm AP"_s); }
void Studio::openFile(const QString &path) const { QProcess::startDetached(u"xdg-open"_s, {path}); }
void Studio::editFile(const QString &path) const { QProcess::startDetached(u"nos-photos"_s, {path}); }
void Studio::showFile(const QString &path) const { QProcess::startDetached(u"toadstool"_s, {QFileInfo(path).path()}); }
void Studio::copyFile(const QString &path) const {
    QProcess p;
    p.setProgram(u"wl-copy"_s);
    if (path.endsWith(u".png"_s)) { p.setArguments({u"--type"_s, u"image/png"_s}); p.setStandardInputFile(path); }
    else { p.setArguments({u"--type"_s, u"text/uri-list"_s, QString::fromLatin1(QUrl::fromLocalFile(path).toEncoded()) + u"\r\n"_s}); }
    p.setStandardOutputFile(QProcess::nullDevice());
    p.setStandardErrorFile(QProcess::nullDevice());
    p.startDetached();
}
bool Studio::trash(const QString &path) {
    QFile f(path);
    if (!f.moveToTrash()) return false;
    m_trashed = {path, f.fileName()};
    if (m_saved[u"path"_s].toString() == path) dismissSaved();
    m_soon.start();
    return true;
}
bool Studio::undoTrash() {
    const auto [was, is] = m_trashed;
    m_trashed = {};
    if (is.isEmpty() || QFile::exists(was) || !QFile::rename(is, was)) return false;
    const QFileInfo i(is);
    QFile::remove(QFileInfo(i.path()).path() + u"/info/"_s + i.fileName() + u".trashinfo"_s);
    m_soon.start();
    return true;
}

// --- Windows above everything

void Studio::place(QWindow *w, int anchors, int keyboard, int bottom, int right) const {
    auto *l = LayerShellQt::Window::get(w);
    if (!l) return;
    l->setScope(u"nos-capture"_s);
    l->setLayer(LayerShellQt::Window::LayerOverlay);
    l->setExclusiveZone(-1);
    l->setAnchors(LayerShellQt::Window::Anchors::fromInt(anchors));
    l->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivity(keyboard));
    l->setMargins(QMargins(0, 0, right, bottom));
    if (w->screen()) l->setScreen(w->screen());
}
void Studio::keepAwake(QWindow *w, bool on) const {
    using Ask = bool (*)(QWindow *, bool);
    static const Ask ask = reinterpret_cast<Ask>(QLibrary::resolve(u"/usr/lib/nos/libnosawake.so"_s, "nos_awake"));
    if (ask && w) ask(w, on);
}
