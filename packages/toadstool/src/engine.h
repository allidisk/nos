#pragma once
#include <KIO/AskUserActionInterface>
#include <KIO/CopyJob>
#include <QObject>
#include <QPointer>
#include <QQueue>
#include <QSettings>
#include <QUrl>
#include <QVariant>
#include <functional>

class KJob;

// Routes KDE's questions (conflicts, errors, deletions) to our own dialogs.
class Asker : public KIO::AskUserActionInterface {
    Q_OBJECT
public:
    explicit Asker(class Engine *engine, QObject *parent);
    void askUserRename(KJob *job, const QString &title, const QUrl &src, const QUrl &dest, KIO::RenameDialog_Options options,
                       KIO::filesize_t sizeSrc, KIO::filesize_t sizeDest, const QDateTime &ctimeSrc, const QDateTime &ctimeDest,
                       const QDateTime &mtimeSrc, const QDateTime &mtimeDest) override;
    void askUserSkip(KJob *job, KIO::SkipDialog_Options options, const QString &errorText) override;
    void askUserDelete(const QList<QUrl> &urls, DeletionType type, ConfirmationType confirm, QWidget *parent) override;
    void requestUserMessageBox(MessageDialogType type, const QString &text, const QString &title, const QString &primary, const QString &secondary,
                               const QString &, const QString &, const QString &, const QString &details, QWidget *) override;
    void askIgnoreSslErrors(const QVariantMap &, QWidget *) override;
private:
    QPointer<Engine> m_engine;
};

class JobItem : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString text MEMBER text CONSTANT)
    Q_PROPERTY(int percent MEMBER percent NOTIFY changed)
public:
    using QObject::QObject;
    QString text;
    int percent = 0;
    QPointer<KJob> job;
    Q_INVOKABLE void cancel();
Q_SIGNALS:
    void changed();
};

class Engine : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList places READ places NOTIFY placesChanged)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(QList<QObject *> jobs READ jobs NOTIFY jobsChanged)
    Q_PROPERTY(QVariantMap question READ question NOTIFY questionChanged)
    Q_PROPERTY(bool canPaste READ canPaste NOTIFY clipboardChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)
    Q_PROPERTY(QString undoText READ undoText NOTIFY undoChanged)
    Q_PROPERTY(bool trashFull READ trashFull NOTIFY placesChanged)
public:
    Engine();
    QVariantList places() const;
    QVariantList devices() const;
    QList<QObject *> jobs() const { return m_jobs; }
    QVariantMap question() const { return m_questions.isEmpty() ? QVariantMap() : m_questions.head().data; }
    bool canPaste() const;
    bool canUndo() const;
    QString undoText() const;
    bool trashFull() const;

    // A question with buttons; the answer is the button's id, plus whether it applies to everything.
    void ask(const QVariantMap &data, std::function<void(const QString &, bool)> reply);
    Q_INVOKABLE void answer(const QString &id, bool all = false);

    Q_INVOKABLE void open(const QUrl &url);
    Q_INVOKABLE void copyToClipboard(const QList<QUrl> &urls, bool cut);
    Q_INVOKABLE void paste(const QUrl &folder);
    Q_INVOKABLE void drop(const QVariantList &urls, const QUrl &folder, bool copy);
    Q_INVOKABLE void newFolder(const QUrl &folder);
    Q_INVOKABLE bool rename(const QUrl &url, const QString &name);
    Q_INVOKABLE void trash(const QList<QUrl> &urls);
    Q_INVOKABLE void deleteForever(const QList<QUrl> &urls);
    Q_INVOKABLE void putBack(const QList<QUrl> &urls);
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void undo();
    Q_INVOKABLE void showInfo(const QList<QUrl> &urls);
    Q_INVOKABLE void openDevice(const QString &udi);
    Q_INVOKABLE void ejectDevice(const QString &udi);
    Q_INVOKABLE QString freeSpace(const QUrl &url) const;
    Q_INVOKABLE QVariant setting(const QString &key, const QVariant &fallback) const { return m_settings.value(key, fallback); }
    Q_INVOKABLE void setSetting(const QString &key, const QVariant &v) { m_settings.setValue(key, v); }

Q_SIGNALS:
    void placesChanged();
    void devicesChanged();
    void jobsChanged();
    void questionChanged();
    void clipboardChanged();
    void undoChanged();
    void created(const QUrl &url);   // a new item the view should select
    void navigate(const QUrl &url);
    void sound(const QString &name);

private:
    struct Q { QVariantMap data; std::function<void(const QString &, bool)> reply; };
    void start(KJob *job, const QString &text);
    void fail(const QString &text);
    static QString count(const QList<QUrl> &urls);
    QQueue<Q> m_questions;
    QList<QObject *> m_jobs;
    QSettings m_settings;
    Asker *m_undoAsker;
};
