#pragma once
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QQuickAsyncImageProvider>
#include <QSettings>
#include <QThreadPool>
#include <QTimer>
#include <QVariant>

struct Clip {
    QString path;
    qint64 mtime = 0;
};

// The videos in the Videos folder, and how far into each one we got.
class Shelf : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList clips READ clips NOTIFY changed)
    Q_PROPERTY(QVariantList going READ going NOTIFY changed)   // started, not finished
    Q_PROPERTY(bool ready MEMBER m_ready NOTIFY changed)
    Q_PROPERTY(QString startFile MEMBER startFile CONSTANT)
public:
    explicit Shelf(QObject *parent = nullptr);
    ~Shelf() override;
    QString startFile;
    QVariantList clips() const { return m_list; }
    QVariantList going() const;

    Q_INVOKABLE QString title(const QString &path) const;
    Q_INVOKABLE double placeIn(const QString &path) const;      // seconds
    Q_INVOKABLE void remember(const QString &path, double position, double duration);
    Q_INVOKABLE void forget(const QString &path);
    Q_INVOKABLE QString neighbor(const QString &path, int by) const;
    Q_INVOKABLE bool trash(const QString &path);
    Q_INVOKABLE bool undoTrash();
    Q_INVOKABLE void showInFolder(const QString &path) const;
    Q_INVOKABLE QString local(const QUrl &url) const { return url.toLocalFile(); }
    Q_INVOKABLE bool isVideo(const QString &name) const;
    Q_INVOKABLE QVariant setting(const QString &k, const QVariant &d) const { return m_set.value(k, d); }
    Q_INVOKABLE void setSetting(const QString &k, const QVariant &v) { m_set.setValue(k, v); }
    Q_INVOKABLE void rescan();
public Q_SLOTS:
    void learned(const QString &path, double seconds);          // how long a video is
Q_SIGNALS:
    void changed();
private:
    struct Found { QList<Clip> clips; QStringList dirs; };
    QVariantMap describe(const QString &path, qint64 mtime) const;
    void rebuild();
    void store();
    QString m_home;
    QList<Clip> m_clips;
    QVariantList m_list;
    QHash<QString, double> m_length;
    QJsonObject m_places;
    QFutureWatcher<Found> m_scan;
    bool m_again = false, m_ready = false;
    QPair<QString, QString> m_trashed;
    QFileSystemWatcher m_watch;
    QTimer m_soon, m_tidy;
    QSettings m_set{QStringLiteral("nos"), QStringLiteral("video")};
};

// image://clips/<path>/<time>: a picture from partway in.
class Frames : public QQuickAsyncImageProvider {
public:
    explicit Frames(Shelf *s) : m_shelf(s) { m_pool.setMaxThreadCount(2); }
    ~Frames() override { m_pool.clear(); m_pool.waitForDone(); }
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &want) override;
private:
    Shelf *m_shelf;
    QThreadPool m_pool;
};
