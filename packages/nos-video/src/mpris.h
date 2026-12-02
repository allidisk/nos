#pragma once
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QObject>
#include <QVariantMap>
#include <functional>

// Lets the shell and keyboard keys control a player (the MPRIS standard). The same file is in nos-sound and nos-video.
struct MprisState {
    QString status = QStringLiteral("Stopped");   // Playing, Paused or Stopped
    QVariantMap metadata;
    bool next = false, previous = false, seek = true;
    bool operator==(const MprisState &o) const { return status == o.status && metadata == o.metadata && next == o.next && previous == o.previous && seek == o.seek; }
};
class Mpris : public QObject {
    Q_OBJECT
public:
    Mpris(const QString &id, const QString &name, const QString &desktop, QObject *parent);
    void update(const MprisState &s);
    void seeked(double seconds);
    static QVariantMap describe(const QString &title, const QString &artist, const QString &album, const QString &art, double seconds, const QString &key);
    MprisState state;
    QString name, desktop;
    std::function<void()> raise, quit, play, pause, next, previous, stop;
    std::function<void(double)> skip, goTo;
    std::function<double()> position;
    std::function<double()> volume = [] { return 1.0; };
    std::function<void(double)> setVolume = [](double) {};
    std::function<void(const QString &)> open = [](const QString &) {};
};
class MprisRoot : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(bool CanQuit READ yes)
    Q_PROPERTY(bool CanRaise READ yes)
    Q_PROPERTY(bool HasTrackList READ no)
    Q_PROPERTY(QString Identity READ identity)
    Q_PROPERTY(QString DesktopEntry READ desktop)
    Q_PROPERTY(QStringList SupportedUriSchemes READ schemes)
    Q_PROPERTY(QStringList SupportedMimeTypes READ none)
public:
    explicit MprisRoot(Mpris *m) : QDBusAbstractAdaptor(m), m(m) {}
    bool yes() const { return true; }
    bool no() const { return false; }
    QString identity() const { return m->name; }
    QString desktop() const { return m->desktop; }
    QStringList schemes() const { return {QStringLiteral("file")}; }
    QStringList none() const { return {}; }
public Q_SLOTS:
    void Raise() { if (m->raise) m->raise(); }
    void Quit() { if (m->quit) m->quit(); }
private:
    Mpris *m;
};
class MprisPlayer : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ status)
    Q_PROPERTY(double Rate READ one WRITE setRate)
    Q_PROPERTY(double MinimumRate READ one)
    Q_PROPERTY(double MaximumRate READ one)
    Q_PROPERTY(QVariantMap Metadata READ metadata)
    Q_PROPERTY(double Volume READ volume WRITE setVolume)
    Q_PROPERTY(qlonglong Position READ position)
    Q_PROPERTY(bool CanGoNext READ canNext)
    Q_PROPERTY(bool CanGoPrevious READ canPrevious)
    Q_PROPERTY(bool CanPlay READ canPlay)
    Q_PROPERTY(bool CanPause READ canPlay)
    Q_PROPERTY(bool CanSeek READ canSeek)
    Q_PROPERTY(bool CanControl READ yes)
public:
    explicit MprisPlayer(Mpris *m) : QDBusAbstractAdaptor(m), m(m) {}
    QString status() const { return m->state.status; }
    double one() const { return 1; }
    void setRate(double) {}
    QVariantMap metadata() const { return m->state.metadata; }
    double volume() const { return m->volume(); }
    void setVolume(double v) { m->setVolume(v); }
    qlonglong position() const { return m->position ? qlonglong(m->position() * 1e6) : 0; }
    bool canNext() const { return m->state.next; }
    bool canPrevious() const { return m->state.previous; }
    bool canPlay() const { return m->state.status != QLatin1String("Stopped"); }
    bool canSeek() const { return m->state.seek; }
    bool yes() const { return true; }
public Q_SLOTS:
    void Next() { if (m->next) m->next(); }
    void Previous() { if (m->previous) m->previous(); }
    void Pause() { if (m->pause) m->pause(); }
    void Play() { if (m->play) m->play(); }
    void PlayPause() { if (m->state.status == QLatin1String("Playing")) Pause(); else Play(); }
    void Stop() { if (m->stop) m->stop(); }
    void Seek(qlonglong by) { if (m->skip) m->skip(by / 1e6); }
    void SetPosition(const QDBusObjectPath &, qlonglong to) { if (m->goTo) m->goTo(to / 1e6); }
    void OpenUri(const QString &uri) { m->open(uri); }
Q_SIGNALS:
    void Seeked(qlonglong Position);
private:
    Mpris *m;
};
inline Mpris::Mpris(const QString &id, const QString &name, const QString &desktop, QObject *parent) : QObject(parent), name(name), desktop(desktop) {
    new MprisRoot(this);
    new MprisPlayer(this);
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.registerObject(QStringLiteral("/org/mpris/MediaPlayer2"), this);
    bus.registerService(QStringLiteral("org.mpris.MediaPlayer2.") + id);
}
inline void Mpris::update(const MprisState &s) {
    if (s == state) return;
    state = s;
    QDBusMessage sig = QDBusMessage::createSignal(QStringLiteral("/org/mpris/MediaPlayer2"), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"));
    const bool can = s.status != QLatin1String("Stopped");
    sig << QStringLiteral("org.mpris.MediaPlayer2.Player")
        << QVariantMap{{QStringLiteral("PlaybackStatus"), s.status}, {QStringLiteral("Metadata"), s.metadata}, {QStringLiteral("CanGoNext"), s.next}, {QStringLiteral("CanGoPrevious"), s.previous},
                       {QStringLiteral("CanPlay"), can}, {QStringLiteral("CanPause"), can}, {QStringLiteral("CanSeek"), s.seek}}
        << QStringList();
    QDBusConnection::sessionBus().send(sig);
}
inline void Mpris::seeked(double s) { Q_EMIT findChild<MprisPlayer *>()->Seeked(qlonglong(s * 1e6)); }
inline QVariantMap Mpris::describe(const QString &title, const QString &artist, const QString &album, const QString &art, double seconds, const QString &key) {
    QVariantMap m{{QStringLiteral("mpris:trackid"), QVariant::fromValue(QDBusObjectPath(QStringLiteral("/org/nos/track/") + key))}, {QStringLiteral("xesam:title"), title}};
    if (seconds > 0) m[QStringLiteral("mpris:length")] = qlonglong(seconds * 1e6);
    if (!artist.isEmpty()) m[QStringLiteral("xesam:artist")] = QStringList{artist};
    if (!album.isEmpty()) m[QStringLiteral("xesam:album")] = album;
    if (!art.isEmpty()) m[QStringLiteral("mpris:artUrl")] = art;
    return m;
}
