#pragma once
#include <QHash>
#include <QObject>
#include <QQueue>
#include <QThread>
#include <QVariant>

typedef struct _GCancellable GCancellable;

// Runs every Flatpak call on its own thread. Apps are installed for this person only, so no admin is needed.
class FlatpakWorker : public QObject {
    Q_OBJECT
public Q_SLOTS:
    void setup();                                       // add Flathub and fetch its catalog
    void list();                                        // what is installed, what has updates
    void run(const QString &action, const QString &ref); // install, remove, update ("" updates everything)
    void details(const QString &ref);                   // sizes and permissions, before installing
public:
    void cancel();
Q_SIGNALS:
    void catalogReady(const QString &dir, bool fresh);
    void catalogProgress(int percent);
    void failed(const QString &what, const QString &text);
    void listed(const QVariantList &apps, const QStringList &updates, int runtimeUpdates);
    void progress(int percent);
    void finished(const QString &action, const QString &ref, bool ok, const QString &error);
    void detailed(const QString &ref, const QVariantMap &info);
private:
    GCancellable *m_cancel = nullptr;
};

class Flatpak : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap installed READ installed NOTIFY listChanged)   // id -> details
    Q_PROPERTY(QVariantList installedList READ installedList NOTIFY listChanged)
    Q_PROPERTY(QStringList updates READ updates NOTIFY listChanged)
    Q_PROPERTY(int runtimeUpdates READ runtimeUpdates NOTIFY listChanged)
    Q_PROPERTY(QVariantMap jobs READ jobs NOTIFY jobsChanged)             // id -> { action, percent (-1 waiting) }
    Q_PROPERTY(bool updatingAll READ updatingAll NOTIFY jobsChanged)
    Q_PROPERTY(int allPercent READ allPercent NOTIFY jobsChanged)
    Q_PROPERTY(bool starting READ starting NOTIFY startingChanged)
    Q_PROPERTY(int startPercent READ startPercent NOTIFY startingChanged)
    Q_PROPERTY(QString problem READ problem NOTIFY startingChanged)
public:
    explicit Flatpak(QObject *parent = nullptr);
    ~Flatpak() override;
    QVariantMap installed() const { return m_installed; }
    QVariantList installedList() const { return m_list; }
    QStringList updates() const { return m_updates; }
    int runtimeUpdates() const { return m_runtimes; }
    QVariantMap jobs() const;
    bool updatingAll() const;
    int allPercent() const { return m_percent; }
    bool starting() const { return m_starting; }
    int startPercent() const { return m_startPercent; }
    QString problem() const { return m_problem; }
    static QString idOf(const QString &ref) { return ref.section('/', 1, 1); }

    Q_INVOKABLE void retry();
    Q_INVOKABLE void install(const QString &ref) { add(QStringLiteral("install"), ref); }
    Q_INVOKABLE void remove(const QString &ref) { add(QStringLiteral("remove"), ref); }
    Q_INVOKABLE void update(const QString &ref) { add(QStringLiteral("update"), ref); }
    Q_INVOKABLE void updateAll() { add(QStringLiteral("update"), QString()); }
    Q_INVOKABLE void cancel(const QString &ref);
    Q_INVOKABLE void open(const QString &id);
    Q_INVOKABLE void details(const QString &ref);

Q_SIGNALS:
    void listChanged();
    void jobsChanged();
    void startingChanged();
    void catalogReady(const QString &dir);
    void done(const QString &action, const QString &id, bool ok, const QString &error);
    void detailed(const QString &ref, const QVariantMap &info);
    // to the worker
    void doSetup();
    void doList();
    void doRun(const QString &action, const QString &ref);
    void doDetails(const QString &ref);

private:
    struct Job { QString action, ref; };
    void add(const QString &action, const QString &ref);
    void next();
    QThread m_thread;
    FlatpakWorker *m_worker;
    QVariantMap m_installed;
    QVariantList m_list;
    QStringList m_updates;
    int m_runtimes = 0, m_percent = 0, m_startPercent = 0;
    bool m_starting = true, m_busy = false, m_stopping = false;
    QString m_problem;
    Job m_now;
    QQueue<Job> m_queue;
};
