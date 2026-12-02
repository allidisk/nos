#pragma once
#include "decoder.h"
#include "engine.h"
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QHash>
#include <QObject>
#include <QQuickAsyncImageProvider>
#include <QSet>
#include <QSettings>
#include <QThreadPool>
#include <QTimer>
#include <QVariant>

struct Song {
    QString path, title, artist, album, albumArtist;
    int track = 0, disc = 0;
    double duration = 0;
    qint64 mtime = 0;
    bool sound = true;
};
class Mpris;

// The Music folder, what is shown from it, and what plays next.
class Music : public QObject {
    Q_OBJECT
    Q_PROPERTY(Engine *engine READ engine CONSTANT)
    Q_PROPERTY(Recorder *recorder READ recorder CONSTANT)
    Q_PROPERTY(int revision MEMBER m_revision NOTIFY changed)
    Q_PROPERTY(bool ready MEMBER m_ready NOTIFY changed)
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(int total READ total NOTIFY changed)
    Q_PROPERTY(QString view READ view NOTIFY changed)          // songs, hearts, sounds, album, artist
    Q_PROPERTY(QString viewName READ viewName NOTIFY changed)
    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY changed)
    Q_PROPERTY(QVariantMap now READ now NOTIFY nowChanged)
    Q_PROPERTY(bool shuffle READ shuffle WRITE setShuffle NOTIFY nowChanged)
    Q_PROPERTY(int repeat READ repeat WRITE setRepeat NOTIFY nowChanged)   // 0 no, 1 everything, 2 this one
    Q_PROPERTY(bool hasNext READ hasNext NOTIFY nowChanged)
    Q_PROPERTY(QVariantList upNext READ upNext NOTIFY nowChanged)
public:
    explicit Music(QObject *parent = nullptr);
    ~Music() override;
    Engine *engine() { return &m_engine; }
    Recorder *recorder() { return &m_recorder; }
    int count() const { return int(m_shown.size()); }
    int total() const { return int(m_songs.size()); }
    QString view() const { return m_view; }
    QString viewName() const { return m_viewName; }
    QString query() const { return m_query; }
    void setQuery(const QString &q);
    QVariantMap now() const { return m_engine.file().isEmpty() ? QVariantMap() : describe(m_engine.file()); }
    bool shuffle() const { return m_shuffle; }
    void setShuffle(bool v);
    int repeat() const { return m_repeat; }
    void setRepeat(int v);
    bool hasNext() const { return !after().isEmpty(); }
    QVariantList upNext() const;

    Q_INVOKABLE void show(const QString &view, const QString &name = {}, const QString &artist = {});
    Q_INVOKABLE QVariantMap song(int i) const { return i >= 0 && i < m_shown.size() ? describe(m_songs[m_shown[i]].path) : QVariantMap(); }
    Q_INVOKABLE QString path(int i) const { return i >= 0 && i < m_shown.size() ? m_songs[m_shown[i]].path : QString(); }
    Q_INVOKABLE QVariantList albums() const;
    Q_INVOKABLE QVariantList artists() const;
    Q_INVOKABLE QString cover(const QString &path) const;

    Q_INVOKABLE void playShown(int i);
    Q_INVOKABLE void playOne(const QString &path);          // only this, with its folder after it
    Q_INVOKABLE void playNext(const QString &path);
    Q_INVOKABLE void addLast(const QString &path);
    Q_INVOKABLE void jump(int upNextIndex);
    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    Q_INVOKABLE void toggle();

    Q_INVOKABLE void setHeart(const QString &path, bool on);
    Q_INVOKABLE bool rename(const QString &path, const QString &name);
    Q_INVOKABLE bool trash(const QString &path);
    Q_INVOKABLE bool undoTrash();
    Q_INVOKABLE void showInFolder(const QString &path) const;
    Q_INVOKABLE void keepVersion(const QString &path);      // a new sound, with the effects in it
    Q_INVOKABLE QString local(const QUrl &u) const { return u.toLocalFile(); }
    Q_INVOKABLE bool isSound(const QString &name) const;
    Q_INVOKABLE QVariant setting(const QString &k, const QVariant &d) const { return m_set.value(k, d); }
    Q_INVOKABLE void setSetting(const QString &k, const QVariant &v) { m_set.setValue(k, v); }
    Q_INVOKABLE void rescan();

Q_SIGNALS:
    void changed();
    void nowChanged();
    void kept(const QString &path, const QString &error);
    void failed(const QString &title);
    void raiseWanted();
    void quitWanted();

private:
    struct Found { QList<Song> songs; QStringList dirs; };
    QVariantMap describe(const QString &path) const;
    const Song *find(const QString &path) const { const auto i = m_at.constFind(path); return i == m_at.constEnd() ? nullptr : &m_songs[*i]; }
    void refresh();
    void start(const QStringList &list, int i);
    QString after() const;
    void line();                // tell the engine what follows
    void tell();                // tell the rest of the desktop
    void saveHearts() const;
    Engine m_engine;
    Recorder m_recorder;
    QString m_home, m_sounds, m_view = QStringLiteral("songs"), m_viewName, m_viewArtist, m_query;
    QList<Song> m_songs;
    QHash<QString, int> m_at;
    QList<int> m_shown;
    QSet<QString> m_hearts;
    QStringList m_queue;
    int m_index = -1, m_repeat = 0, m_revision = 0, m_misses = 0;
    bool m_shuffle = false, m_ready = false, m_again = false;
    QPair<QString, QString> m_trashed;
    QFutureWatcher<Found> m_scan;
    QFileSystemWatcher m_watch;
    QTimer m_soon;
    QSettings m_set{QStringLiteral("nos"), QStringLiteral("sound")};
    Mpris *m_mpris = nullptr;
};

// image://covers/<path>/<time>
class Covers : public QQuickAsyncImageProvider {
public:
    Covers() { m_pool.setMaxThreadCount(2); }
    ~Covers() override { m_pool.clear(); m_pool.waitForDone(); }
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &want) override;
private:
    QThreadPool m_pool;
};
