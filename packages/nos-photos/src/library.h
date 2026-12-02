#pragma once
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QHash>
#include <QObject>
#include <QQuickAsyncImageProvider>
#include <QSet>
#include <QThreadPool>
#include <QTimer>
#include <QVariant>

struct Photo {
    QString path;
    qint64 when = 0;   // when it was taken, or last changed
    qint64 mtime = 0;
};

// The pictures in the Pictures folder, or in one folder somebody opened a file from.
class Library : public QObject {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(int revision MEMBER m_revision NOTIFY changed)
    Q_PROPERTY(bool ready MEMBER m_ready NOTIFY changed)
    Q_PROPERTY(QVariantList folders READ folders NOTIFY changed)
    Q_PROPERTY(QString view READ view WRITE setView NOTIFY changed)   // "all", "hearts" or a folder
    Q_PROPERTY(QString home READ home CONSTANT)
    Q_PROPERTY(QString startFile MEMBER startFile CONSTANT)
public:
    explicit Library(QObject *parent = nullptr);
    ~Library() override;
    QString startFile;

    int count() const { return int(m_shown.size()); }
    QString view() const { return m_view; }
    void setView(const QString &v);
    QString home() const { return m_home; }
    QVariantList folders() const;

    Q_INVOKABLE QString path(int i) const { return i >= 0 && i < m_shown.size() ? m_shown[i].path : QString(); }
    Q_INVOKABLE int indexOf(const QString &path) const;
    Q_INVOKABLE QVariantList rows(int columns) const;
    Q_INVOKABLE QString thumb(const QString &path) const { return address(QStringLiteral("thumb"), path); }
    Q_INVOKABLE QString full(const QString &path) const { return address(QStringLiteral("full"), path); }
    Q_INVOKABLE QString title(const QString &path) const;
    Q_INVOKABLE QString fileUrl(const QString &path) const;
    Q_INVOKABLE bool moves(const QString &path) const;
    Q_INVOKABLE QVariantList info(const QString &path) const;
    Q_INVOKABLE bool heart(const QString &path) const { return m_hearts.contains(path); }
    Q_INVOKABLE void setHeart(const QString &path, bool on);
    Q_INVOKABLE int trash(const QStringList &paths);   // how many went
    Q_INVOKABLE bool undoTrash();
    Q_INVOKABLE void copy(const QStringList &paths) const;
    Q_INVOKABLE void showInFolder(const QString &path) const;
    Q_INVOKABLE void rescan();
    Q_INVOKABLE int mods() const { return int(QGuiApplication::keyboardModifiers()); }

    static bool isPicture(const QString &name);

Q_SIGNALS:
    void changed();

private:
    struct Found { QList<Photo> photos; QStringList dirs; };
    QString address(const QString &kind, const QString &path) const;
    void finished();
    void refresh();
    void saveHearts() const;

    QString m_home, m_view = QStringLiteral("all"), m_outside;   // m_outside: a folder not under Pictures
    QList<Photo> m_all, m_shown;
    QHash<QString, int> m_at;
    QSet<QString> m_hearts;
    QList<QPair<QString, QString>> m_trashed;   // where it was, where it is
    QFutureWatcher<Found> m_scan;
    bool m_again = false, m_ready = false;
    int m_revision = 0;
    QFileSystemWatcher m_watch;
    QTimer m_soon;
};

// image://photos/thumb/<path>/<time> and image://photos/full/<path>/<time>
class Pictures : public QQuickAsyncImageProvider {
public:
    Pictures() { m_small.setMaxThreadCount(3); m_big.setMaxThreadCount(2); }
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &want) override;
private:
    QThreadPool m_small, m_big;
};

// Reads a picture the right way up and no larger than asked.
QImage readPicture(const QString &path, int longest, QString *error = nullptr);
