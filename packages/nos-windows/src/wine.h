#pragma once
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariant>

// Programs made for Windows, through Wine. Each gets a space of its own (a Wine prefix) under
// ~/.local/share/nos/windows, so one program can never break another, and removing one removes all of it.
class Wine : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList programs READ programs NOTIFY programsChanged)
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)        // "", "preparing", "starting", "failed"
    Q_PROPERTY(QString name READ name NOTIFY stateChanged)          // what is being opened
    Q_PROPERTY(QString details READ details NOTIFY stateChanged)    // the last lines Wine said, when it failed
public:
    explicit Wine(QObject *parent = nullptr);
    QVariantList programs() const;
    QString state() const { return m_state; }
    QString name() const { return m_name; }
    QString details() const { return m_details; }

    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void settings(const QString &id);
    Q_INVOKABLE void showFiles(const QString &id);
    Q_INVOKABLE QString downloads() const;

Q_SIGNALS:
    void programsChanged();
    void stateChanged();
    void running();      // the program is up: the window can go
    void finished();     // it ended normally

private:
    struct Choice { QString id, name, kind; };
    Choice choose(const QString &path) const;
    QString root() const;
    QProcessEnvironment env(const QString &id) const;
    void launch();
    void fail(const QString &why);
    void setState(const QString &s);

    QString m_state, m_name, m_details, m_path, m_id;
    QProcess m_proc;
    QTimer m_settle;
    QByteArray m_said;
};
