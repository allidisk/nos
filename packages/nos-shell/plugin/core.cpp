// Settings shared by the shell and the window frames, stored in ~/.config/nos/settings.conf.
#include <QFile>
#include "chime.h"
#include "folder.h"
#include "reel.h"
#include "users.h"
#include <QBuffer>
#include <QDir>
#include <QElapsedTimer>
#include <QFileSystemWatcher>
#include <QQmlEngine>
#include <QQmlExtensionPlugin>
#include <QImageReader>
#include <QProcess>
#include <QQuickImageProvider>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>

class Settings : public QObject {
    Q_OBJECT
    Q_PROPERTY(int duo READ duo WRITE setDuo NOTIFY changed)
    Q_PROPERTY(bool dark READ dark WRITE setDark NOTIFY changed)
    Q_PROPERTY(bool sound READ sound WRITE setSound NOTIFY changed)
    Q_PROPERTY(bool motion READ motion WRITE setMotion NOTIFY changed)
    Q_PROPERTY(QString name READ name WRITE setName NOTIFY changed)
    Q_PROPERTY(QStringList pinned READ pinned WRITE setPinned NOTIFY changed)
    Q_PROPERTY(bool welcomed READ welcomed WRITE setWelcomed NOTIFY changed)
    Q_PROPERTY(int avatarShape READ avatarShape WRITE setAvatarShape NOTIFY changed)
    Q_PROPERTY(int avatarColor READ avatarColor WRITE setAvatarColor NOTIFY changed)
    Q_PROPERTY(int avatarFace READ avatarFace WRITE setAvatarFace NOTIFY changed)
public:
    explicit Settings(QObject *parent = nullptr) : QObject(parent) {
        const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/nos";
        QDir().mkpath(dir);
        m_path = dir + "/settings.conf";
        m_store = new QSettings(m_path, QSettings::IniFormat, this);
        // Watch the folder too: the file is replaced on every save, which drops a file watch.
        m_watch.addPath(dir);
        if (QFile::exists(m_path)) m_watch.addPath(m_path);
        m_debounce.setSingleShot(true);
        m_debounce.setInterval(40);
        connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_debounce.start(); });
        connect(&m_watch, &QFileSystemWatcher::fileChanged, this, [this] { m_debounce.start(); });
        connect(&m_debounce, &QTimer::timeout, this, [this] {
            if (QFile::exists(m_path) && !m_watch.files().contains(m_path)) m_watch.addPath(m_path);
            m_store->sync();
            Q_EMIT changed();
        });
    }
    // The address our image provider draws this SVG under.
    Q_INVOKABLE QString drawing(const QString &svg) const {
        return QStringLiteral("image://nos/") + QString::fromLatin1(svg.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
    }
    // Icons of apps installed after the desktop started, which the icon theme has not noticed yet.
    Q_INVOKABLE QString iconFile(const QString &name) const {
        if (name.isEmpty() || name.contains('/')) return {};
        const QStringList roots = QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation);
        for (const QString &r : roots)
            for (const char *s : {"256x256", "128x128", "scalable", "64x64", "48x48"})
                for (const char *e : {".png", ".svg"}) {
                    const QString f = r + "/icons/hicolor/" + QLatin1String(s) + "/apps/" + name + QLatin1String(e);
                    if (QFile::exists(f)) return QStringLiteral("file://") + f;
                }
        return {};
    }
    int duo() const { return m_store->value("duo", 0).toInt(); }
    bool dark() const { return m_store->value("dark", false).toBool(); }
    bool sound() const { return m_store->value("sound", true).toBool(); }
    bool motion() const { return m_store->value("motion", true).toBool(); }
    QString name() const { return m_store->value("name", "Player").toString(); }
    QStringList pinned() const {
        // Started as Recovery: repairing comes first.
        static const bool recovery = [] { QFile f(QStringLiteral("/proc/cmdline")); return f.open(QIODevice::ReadOnly) && f.readAll().contains("nos.recovery=1"); }();
        return m_store->value("pinned", recovery ? QStringList{"org.nos.Repair", "org.nos.Installer", "org.nos.Toadstool", "firefox", "org.nos.Tinker"}
                                                 : QStringList{"org.nos.Installer", "org.nos.Toadstool", "firefox", "org.nos.Market", "org.nos.Settings", "org.nos.Tinker"}).toStringList();
    }
    int avatarShape() const { return m_store->value("avatar/shape", 0).toInt(); }
    int avatarColor() const { return m_store->value("avatar/color", 0).toInt(); }
    int avatarFace() const { return m_store->value("avatar/face", 0).toInt(); }
    bool welcomed() const { return m_store->value("welcomed", false).toBool(); }
    void setWelcomed(bool v) { put("welcomed", v); }
    void setAvatarShape(int v) { put("avatar/shape", v); }
    void setAvatarColor(int v) { put("avatar/color", v); }
    void setAvatarFace(int v) { put("avatar/face", v); }
    void setDuo(int v) { put("duo", v); }
    void setDark(bool v) { put("dark", v); }
    void setSound(bool v) { put("sound", v); }
    void setMotion(bool v) { put("motion", v); }
    void setName(const QString &v) { put("name", v); }
    void setPinned(const QStringList &v) { put("pinned", v); }
Q_SIGNALS:
    void changed();
private:
    void put(const char *key, const QVariant &v) {
        const QString k = QString::fromLatin1(key);
        if (m_store->contains(k) && m_store->value(k) == v) return;
        m_store->setValue(k, v);
        m_store->sync();
        if (getuid() >= 1000 && getuid() < 60000)
            profiles::publish({{"name", name()}, {"shape", avatarShape()}, {"color", avatarColor()}, {"face", avatarFace()}, {"duo", duo()}, {"dark", dark()}});
        Q_EMIT changed();
    }
    QString m_path;
    QSettings *m_store;
    QFileSystemWatcher m_watch;
    QTimer m_debounce;
};

class Sound : public QObject {
    Q_OBJECT
public:
    // Interface sounds. Hover ticks are quieter and limited, so sweeping the mouse is not a drum roll.
    Q_INVOKABLE void play(const QString &name) {
        QSettings s(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/nos/settings.conf", QSettings::IniFormat);
        if (!s.value("sound", true).toBool()) return;
        const bool tick = name == QLatin1String("tick");
        if (tick && m_last.isValid() && m_last.elapsed() < 60) return;
        m_last.restart();
        QProcess::startDetached("pw-play", {"--volume", tick ? "0.35" : "0.6", "/usr/share/nos/sounds/" + name + ".wav"});
    }
private:
    QElapsedTimer m_last;
};

// Draws the small SVGs our QML composes. Data URLs would do, but the screen locker rightly blocks every URL load.
class Drawings : public QQuickImageProvider {
public:
    Drawings() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &want) override {
        QByteArray svg = QByteArray::fromBase64(id.toLatin1(), QByteArray::Base64UrlEncoding);
        QBuffer buf(&svg);
        buf.open(QIODevice::ReadOnly);
        QImageReader r(&buf, "svg");
        if (want.width() > 0 && want.height() > 0) r.setScaledSize(want.boundedTo(QSize(2048, 2048)));
        const QImage img = r.read();
        if (size) *size = img.size();
        return img;
    }
};

class NosCorePlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void initializeEngine(QQmlEngine *engine, const char *uri) override {
        Q_UNUSED(uri);
        if (!engine->imageProvider(QStringLiteral("nos"))) engine->addImageProvider(QStringLiteral("nos"), new Drawings);
    }
    void registerTypes(const char *uri) override {
        qmlRegisterSingletonType<Settings>(uri, 1, 0, "Settings", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Settings; });
        qmlRegisterSingletonType<Users>(uri, 1, 0, "Users", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Users; });
        qmlRegisterSingletonType<Chime>(uri, 1, 0, "Chime", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Chime; });   // only where QML asks for it
        qmlRegisterType<Folder>(uri, 1, 0, "Folder");
        qmlRegisterSingletonType<Reel>(uri, 1, 0, "Reel", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Reel; });
        qmlRegisterSingletonType<Sound>(uri, 1, 0, "Sound", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Sound; });
    }
};
#include "core.moc"
