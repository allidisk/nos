#pragma once
#include "cast.h"
#include "film.h"
#include <QFileSystemWatcher>
#include <QHash>
#include <QMutex>
#include <QQuickImageProvider>
#include <QSettings>
#include <QTimer>
#include <QWindow>
#include <memory>

// The pictures the picker shows: the screen as it was when the button was pressed.
class Frozen : public QQuickImageProvider {
public:
    Frozen() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &) override;
    static void put(const QString &id, const QImage &img);
    static QImage get(const QString &id);
    static void clear();
private:
    static QMutex s_lock;
    static QHash<QString, QImage> s_all;
};

class Studio : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.nos.Capture")
    Q_PROPERTY(QString stage READ stage NOTIFY changed)          // idle, freeze, pick, wait, count, record, save
    Q_PROPERTY(bool video READ video WRITE setVideo NOTIFY changed)
    Q_PROPERTY(QString shape READ shape WRITE setShape NOTIFY changed)   // area, window, screen
    Q_PROPERTY(QVariantList frozen READ frozen NOTIFY frozenChanged)     // name, url, and where
    Q_PROPERTY(QVariantList panes READ panes NOTIFY frozenChanged)
    Q_PROPERTY(int left READ left NOTIFY changed)                // seconds, while waiting or counting
    Q_PROPERTY(qreal since READ since NOTIFY changed)
    Q_PROPERTY(QVariantMap filmed READ filmed NOTIFY changed)    // what is being recorded: shape, screen, x, y, width, height
    Q_PROPERTY(QVariantMap saved READ saved NOTIFY savedChanged) // the last thing made, while its card is up
    Q_PROPERTY(QVariantList shelf READ shelf NOTIFY shelfChanged)
    Q_PROPERTY(bool open READ isOpen WRITE setOpen NOTIFY openChanged)   // the main window
    Q_PROPERTY(QVariantMap options READ options NOTIFY optionsChanged)
public:
    explicit Studio(QObject *parent = nullptr);
    ~Studio() override;
    QString stage() const { return m_stage; }
    bool video() const { return m_isVideo; }
    QString shape() const { return m_shape; }
    QVariantList frozen() const { return m_frozen; }
    QVariantList panes() const { return m_panesNow; }
    int left() const { return m_left; }
    qreal since() const { return m_since; }
    QVariantMap filmed() const { return m_filmed; }
    QVariantMap saved() const { return m_saved; }
    QVariantList shelf() const { return m_shelf; }
    bool isOpen() const { return m_open; }
    QVariantMap options() const;
    void setVideo(bool v);
    void setShape(const QString &s);
    void setOpen(bool v);

    void begin(const QString &what);      // from the command line or another copy of the program
    Q_INVOKABLE void pick(bool video);
    Q_INVOKABLE void later(int seconds);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void takeArea(const QString &screen, qreal x, qreal y, qreal w, qreal h);
    Q_INVOKABLE void takeScreen(const QString &screen);
    Q_INVOKABLE void takeWindow(const QString &uuid, const QString &screen);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void setOption(const QString &name, const QVariant &v);
    Q_INVOKABLE void openFile(const QString &path) const;
    Q_INVOKABLE void editFile(const QString &path) const;
    Q_INVOKABLE void showFile(const QString &path) const;
    Q_INVOKABLE void copyFile(const QString &path) const;
    Q_INVOKABLE bool trash(const QString &path);
    Q_INVOKABLE bool undoTrash();
    Q_INVOKABLE void dismissSaved();
    Q_INVOKABLE void place(QWindow *w, int anchors, int keyboard, int bottomMargin, int rightMargin) const;
    Q_INVOKABLE void keepAwake(QWindow *w, bool on) const;
    Q_INVOKABLE QString timeOf(const QString &path) const;
public Q_SLOTS:
    Q_SCRIPTABLE QString State() const;
    Q_SCRIPTABLE void Do(const QString &what) { begin(what); }
Q_SIGNALS:
    void changed();
    void frozenChanged();
    void savedChanged();
    void shelfChanged();
    void openChanged();
    void optionsChanged();
    void snapped();
    void said(const QString &text);
    void raiseWanted();
    Q_SCRIPTABLE void Changed(const QString &state);
private Q_SLOTS:
    void locked(bool on) { if (on) { if (m_stage == QLatin1String("record") || m_stage == QLatin1String("count")) stop(); else cancel(); } }
private:
    void set(const QString &stage);
    void freeze();
    void froze();
    void keep(const QImage &img);
    void film(const QVariantMap &what);
    void roll();
    void filmEnded(const QString &file, const QString &error, const QImage &first);
    void finishUp(const QString &file, bool video);
    void say(const QString &text);
    void scan();
    void settle();
    QString freshName(bool video) const;
    QString thumbOf(const QString &path) const;
    QString m_stage = QStringLiteral("idle"), m_shape = QStringLiteral("area");
    bool m_isVideo = false, m_open = false, m_cameFromWindow = false, m_stopSoon = false;
    QVariantList m_frozen, m_panesNow, m_shelf;
    QVariantMap m_filmed, m_saved;
    int m_left = 0, m_round = 0, m_waiting = 0;
    qreal m_since = 0;
    QTimer m_tick;
    std::function<void()> m_then;
    QString m_pictures, m_videos, m_file;
    QPair<QString, QString> m_trashed;
    QFileSystemWatcher m_watch;
    QTimer m_soon;
    QSettings m_set;
    Cast m_cast;
    Panes m_panes;
    Film m_film;
    Feed *m_feed = nullptr;
};
