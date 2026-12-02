#include "diary.h"
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>

Diary::Diary(QObject *parent) : QObject(parent) {
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/nos");
    QDir().mkpath(dir);
    m_file = dir + QStringLiteral("/activity.json");
    // The desktop replaces the file each minute; watching the folder catches that.
    m_watch.addPath(dir);
    m_soon.setSingleShot(true);
    m_soon.setInterval(300);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_soon, qOverload<>(&QTimer::start));
    connect(&m_soon, &QTimer::timeout, this, &Diary::load);
    load();
}

void Diary::load() {
    QFile f(m_file);
    QVariantMap days;
    if (f.open(QIODevice::ReadOnly) && f.size() < 8 * 1024 * 1024)
        days = QJsonDocument::fromJson(f.readAll()).object().value(QStringLiteral("days")).toObject().toVariantMap();
    if (days == m_days) return;
    m_days = days;
    Q_EMIT changed();
}

void Diary::forget() {
    QFile::remove(m_file);
    m_days.clear();
    Q_EMIT changed();
}

void Diary::lookUp(const QString &id) {
    if (m_apps.contains(id)) return;
    QString name = id, icon;
    const QString file = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id + QStringLiteral(".desktop"));
    QFile f(file);
    if (!file.isEmpty() && f.open(QIODevice::ReadOnly)) {
        bool entry = false;
        for (const QByteArray &raw : f.readAll().split('\n')) {
            const QString l = QString::fromUtf8(raw).trimmed();
            if (l.startsWith(u'[')) { if (entry) break; entry = l == QLatin1String("[Desktop Entry]"); continue; }
            if (!entry) continue;
            if (l.startsWith(QLatin1String("Name="))) name = l.mid(5);
            else if (l.startsWith(QLatin1String("Icon="))) icon = l.mid(5);
        }
    }
    m_apps.insert(id, {name, icon});
}

QString Diary::appName(const QString &id) { lookUp(id); return m_apps.value(id).first; }
QString Diary::appIcon(const QString &id) { lookUp(id); return m_apps.value(id).second; }
