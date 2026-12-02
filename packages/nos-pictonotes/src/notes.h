#pragma once
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>
#include <QVariant>

// All the notes, newest first. Each is two files in the app's own folder: <id>.json (words and color)
// and <id>.png (the drawing). A removed note waits in a "removed" folder until the app closes, so it can come back.
class Notes : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY listChanged)
public:
    Notes() {
        m_dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
        QDir().mkpath(m_dir + QStringLiteral("/removed"));
        reload();
    }
    ~Notes() override { QDir(m_dir + QStringLiteral("/removed")).removeRecursively(); }
    QVariantList list() const { return m_list; }

    Q_INVOKABLE QString create(int color) {
        const QString id = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-hhmmss-")) + QUuid::createUuid().toString(QUuid::Id128).left(6);
        write(id, {{"text", QString()}, {"color", color}});
        reload();
        return id;
    }
    Q_INVOKABLE void setText(const QString &id, const QString &text) { auto o = read(id); if (o.value("text").toString() == text) return; o["text"] = text; write(id, o); reload(); }
    Q_INVOKABLE void setColor(const QString &id, int color) { auto o = read(id); o["color"] = color; write(id, o); reload(); }
    Q_INVOKABLE void touched(const QString &id) { auto o = read(id); write(id, o); reload(); }
    Q_INVOKABLE QString inkFile(const QString &id) const { return m_dir + '/' + id + QStringLiteral(".png"); }
    Q_INVOKABLE QVariantMap note(const QString &id) const { for (const auto &v : m_list) if (v.toMap().value("id") == id) return v.toMap(); return {}; }
    Q_INVOKABLE void remove(const QString &id) {
        for (const char *end : {".json", ".png"}) QFile::rename(m_dir + '/' + id + end, m_dir + QStringLiteral("/removed/") + id + end);
        reload();
    }
    Q_INVOKABLE void restore(const QString &id) {
        for (const char *end : {".json", ".png"}) QFile::rename(m_dir + QStringLiteral("/removed/") + id + end, m_dir + '/' + id + end);
        reload();
    }
    // Empty notes are not worth keeping.
    Q_INVOKABLE void dropIfEmpty(const QString &id, bool drawn) { if (!drawn && read(id).value("text").toString().trimmed().isEmpty()) { QFile::remove(m_dir + '/' + id + ".json"); QFile::remove(inkFile(id)); reload(); } }
    Q_INVOKABLE QString pictureName(const QString &id) const {
        const QString d = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + QStringLiteral("/Pictonotes");
        QDir().mkpath(d);
        return d + QStringLiteral("/Note %1.png").arg(note(id).value("when").toDateTime().toString(QStringLiteral("yyyy-MM-dd hhmmss")));
    }

Q_SIGNALS:
    void listChanged();

private:
    QJsonObject read(const QString &id) const {
        QFile f(m_dir + '/' + id + QStringLiteral(".json"));
        return f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
    }
    void write(const QString &id, QJsonObject o) {
        o["when"] = QDateTime::currentDateTime().toString(Qt::ISODate);
        QSaveFile f(m_dir + '/' + id + QStringLiteral(".json"));
        if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(o).toJson(QJsonDocument::Compact)); f.commit(); }
    }
    void reload() {
        QList<QVariantMap> all;
        for (const QString &name : QDir(m_dir).entryList({QStringLiteral("*.json")}, QDir::Files)) {
            const QString id = name.chopped(5);
            const QJsonObject o = read(id);
            const QDateTime when = QDateTime::fromString(o.value("when").toString(), Qt::ISODate);
            const bool ink = QFile::exists(inkFile(id));
            all << QVariantMap{{"id", id}, {"text", o.value("text").toString()}, {"color", o.value("color").toInt()}, {"when", when},
                               {"picture", ink ? QStringLiteral("file://") + inkFile(id) + QStringLiteral("?v=") + QString::number(when.toMSecsSinceEpoch()) : QString()}};
        }
        std::sort(all.begin(), all.end(), [](const QVariantMap &a, const QVariantMap &b) { return a.value("id").toString() > b.value("id").toString(); });
        m_list.clear();
        for (const auto &m : all) m_list << m;
        Q_EMIT listChanged();
    }
    QString m_dir;
    QVariantList m_list;
};
