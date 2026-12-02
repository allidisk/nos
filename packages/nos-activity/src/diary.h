#pragma once
#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariant>

// What the desktop wrote down: for each day, how long each app was in front, and in which hours.
// The file lives in ~/.local/share/nos/activity.json and never leaves this computer.
class Diary : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap days READ days NOTIFY changed)
public:
    explicit Diary(QObject *parent = nullptr);
    QVariantMap days() const { return m_days; }
    Q_INVOKABLE QString appName(const QString &id);
    Q_INVOKABLE QString appIcon(const QString &id);
    Q_INVOKABLE void forget();

Q_SIGNALS:
    void changed();

private:
    void load();
    void lookUp(const QString &id);
    QString m_file;
    QVariantMap m_days;
    QHash<QString, QPair<QString, QString>> m_apps;   // name and icon
    QFileSystemWatcher m_watch;
    QTimer m_soon;
};
