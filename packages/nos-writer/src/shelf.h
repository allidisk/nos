#pragma once
#include <QObject>
#include <QStringList>
#include <QUrl>
#include <QVariant>

// What was open lately, what was never saved, and the few settings.
class Shelf : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.nos.Writer")
    Q_PROPERTY(QVariantList recent READ recent NOTIFY recentChanged)
public:
    explicit Shelf(QObject *parent = nullptr);
    QVariantList recent() const;
    static void note(const QString &path);
    static QString draftFolder();
    static QString nextName();
    Q_INVOKABLE QStringList drafts() const;        // left by a crash
    Q_INVOKABLE void clearRecent();
    Q_INVOKABLE QVariant setting(const QString &name, const QVariant &otherwise) const;
    Q_INVOKABLE void setSetting(const QString &name, const QVariant &value);
    Q_INVOKABLE QString local(const QUrl &url) const;
    Q_INVOKABLE QString pretty(const QString &path) const;
public Q_SLOTS:
    Q_SCRIPTABLE void Open(const QStringList &paths) { QMetaObject::invokeMethod(this, [this, paths] { Q_EMIT asked(paths); }, Qt::QueuedConnection); }   // answers at once, however long the file takes
Q_SIGNALS:
    void recentChanged();
    void asked(const QStringList &paths);
private:
    static Shelf *s_me;
};
