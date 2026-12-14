#pragma once
#include <QObject>
#include <QProcess>
#include <QQueue>
#include <QVariant>

// The games under nOS Native. /usr/lib/nos/native does the work; this asks it, and says how far it is.
class Native : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList games READ games NOTIFY changed)
    Q_PROPERTY(bool online READ online NOTIFY changed)      // GitHub answered
    Q_PROPERTY(bool steam READ steam NOTIFY changed)        // Steam is on this computer
    Q_PROPERTY(int updates READ updates NOTIFY changed)
    Q_PROPERTY(QVariantMap jobs READ jobs NOTIFY jobsChanged)     // id -> { action, percent (-1 waiting), stopping }
public:
    explicit Native(QObject *parent = nullptr);
    ~Native() override;
    QVariantList games() const { return m_games; }
    bool online() const { return m_online; }
    bool steam() const { return m_steam; }
    int updates() const;
    QVariantMap jobs() const;

    Q_INVOKABLE void look(bool ask = true);                 // ask: GitHub too, not only this computer
    Q_INVOKABLE QVariantMap game(const QString &id) const;
    Q_INVOKABLE QVariantList search(const QString &text) const;
    Q_INVOKABLE void run(const QString &action, const QString &id);     // install, update, remove
    Q_INVOKABLE void updateAll();
    Q_INVOKABLE void cancel(const QString &id);
    Q_INVOKABLE void open(const QString &id);
    Q_INVOKABLE void getSteam() const;                      // the Game Manager installs it, with the drivers it needs

Q_SIGNALS:
    void changed();
    void jobsChanged();
    void done(const QString &action, const QString &id, bool ok, const QString &error);

private:
    struct Job { QString action, id; };
    void next();
    void read();
    QProcess m_look, m_do;
    QVariantList m_games;
    QQueue<Job> m_queue;
    Job m_now;
    QString m_error;
    int m_percent = 0;
    bool m_online = true, m_steam = false, m_asking = false, m_started = false, m_againAsk = false, m_again = false, m_stopping = false, m_ok = false;
};
