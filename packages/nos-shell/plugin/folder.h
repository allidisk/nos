#pragma once
#include <QCollator>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <QObject>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QVariant>

// What is in a folder, for FileSheet. Only looks; it changes nothing but making a new folder when asked.
class Folder : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY changed)
    Q_PROPERTY(QString name READ name NOTIFY changed)
    Q_PROPERTY(bool root READ root NOTIFY changed)
    Q_PROPERTY(bool writable READ writable NOTIFY changed)
    Q_PROPERTY(bool hidden MEMBER m_hidden WRITE setHidden NOTIFY changed)
    Q_PROPERTY(QStringList endings MEMBER m_endings WRITE setEndings NOTIFY changed)   // like "png"; none for every file
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
    Q_PROPERTY(QVariantList places READ places CONSTANT)
public:
    explicit Folder(QObject *parent = nullptr) : QObject(parent) {}
    QString path() const { return m_path; }
    QString name() const { return nameOf(m_path); }
    bool root() const { return m_path == QLatin1String("/"); }
    bool writable() const { return QFileInfo(m_path).isWritable(); }
    QVariantList entries() const { return m_entries; }
    void setPath(const QString &p) {
        QFileInfo i(p.isEmpty() ? QDir::homePath() : p);
        while (!i.isDir() && i.absoluteFilePath() != QLatin1String("/")) i = QFileInfo(i.path());   // the nearest that is there
        m_path = QDir::cleanPath(i.absoluteFilePath());
        refresh();
    }
    void setHidden(bool v) { m_hidden = v; refresh(); }
    void setEndings(const QStringList &e) { m_endings = e; refresh(); }
    Q_INVOKABLE void up() { if (!root()) setPath(QFileInfo(m_path).path()); }
    Q_INVOKABLE bool exists(const QString &file) const { return QFileInfo::exists(m_path + QLatin1Char('/') + file); }
    Q_INVOKABLE bool isFolder(const QString &file) const { return QFileInfo(m_path + QLatin1Char('/') + file).isDir(); }
    Q_INVOKABLE bool make(const QString &folder) { const QString n = folder.trimmed(); return fine(n) && QDir(m_path).mkdir(n); }
    Q_INVOKABLE bool fine(const QString &n) const { return !n.trimmed().isEmpty() && !n.contains(QLatin1Char('/')) && n != QLatin1String(".") && n != QLatin1String("..") && n.toUtf8().size() < 250; }
    Q_INVOKABLE void refresh() {
        m_entries.clear();
        if (m_path.isEmpty()) return;
        QFileInfoList all = QDir(m_path).entryInfoList(QDir::AllDirs | QDir::Files | QDir::NoDotAndDotDot | (m_hidden ? QDir::Hidden : QDir::Filter(0)), QDir::NoSort);
        QCollator c;
        c.setNumericMode(true);
        c.setCaseSensitivity(Qt::CaseInsensitive);
        std::sort(all.begin(), all.end(), [&](const QFileInfo &a, const QFileInfo &b) { return a.isDir() != b.isDir() ? a.isDir() : c.compare(a.fileName(), b.fileName()) < 0; });
        for (const QFileInfo &i : std::as_const(all)) {
            if (!i.isDir() && !m_endings.isEmpty() && !m_endings.contains(i.suffix().toLower())) continue;
            if (m_entries.size() >= 5000) break;
            m_entries << QVariantMap{{QStringLiteral("name"), i.fileName()}, {QStringLiteral("path"), i.absoluteFilePath()}, {QStringLiteral("folder"), i.isDir()},
                                     {QStringLiteral("when"), QLocale().toString(i.lastModified(), QStringLiteral("MMM d, yyyy"))}};
        }
        Q_EMIT changed();
    }
    QVariantList places() const {
        QVariantList out;
        const auto put = [&](const QString &p, const QString &n, const char *glyph, const char *color) {
            if (p.isEmpty() || !QFileInfo(p).isDir()) return;
            for (const QVariant &v : std::as_const(out)) if (v.toMap()[QStringLiteral("path")] == p) return;
            out << QVariantMap{{QStringLiteral("path"), p}, {QStringLiteral("name"), n}, {QStringLiteral("glyph"), QString::fromLatin1(glyph)}, {QStringLiteral("color"), QString::fromLatin1(color)}};
        };
        const auto at = [](QStandardPaths::StandardLocation l) { return QStandardPaths::writableLocation(l); };
        put(QDir::homePath(), QStringLiteral("Home"), "home", "#b9e28a");
        put(at(QStandardPaths::DesktopLocation), QStringLiteral("Desktop"), "desktop", "#c9ced8");
        put(at(QStandardPaths::DocumentsLocation), QStringLiteral("Documents"), "doc", "#ffd25e");
        put(at(QStandardPaths::DownloadLocation), QStringLiteral("Downloads"), "download", "#6fd3c5");
        put(at(QStandardPaths::PicturesLocation), QStringLiteral("Pictures"), "picture", "#ffa9bd");
        for (const QStorageInfo &s : QStorageInfo::mountedVolumes())
            if (s.rootPath().startsWith(QLatin1String("/run/media/"))) put(s.rootPath(), s.displayName().section(QLatin1Char('/'), -1), "drive", "#a9c8ff");
        return out;
    }
Q_SIGNALS:
    void changed();
private:
    static QString nameOf(const QString &p) { return p == QDir::homePath() ? QStringLiteral("Home") : p == QLatin1String("/") ? QStringLiteral("This computer") : QFileInfo(p).fileName(); }
    QString m_path;
    QStringList m_endings;
    QVariantList m_entries;
    bool m_hidden = false;
};
