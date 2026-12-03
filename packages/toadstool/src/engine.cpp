#include "engine.h"
#include "foldermodel.h"
#include <KApplicationTrader>
#include <KCoreDirLister>
#include <KFileItem>
#include <KFileUtils>
#include <KIO/ApplicationLauncherJob>
#include <KIO/DeleteJob>
#include <KService>
#include <KIO/DirectorySizeJob>
#include <KIO/EmptyTrashJob>
#include <KIO/FileUndoManager>
#include <KIO/Global>
#include <KIO/MkdirJob>
#include <KIO/OpenUrlJob>
#include <KIO/Paste>
#include <KIO/RestoreJob>
#include <KJobUiDelegate>
#include <QClipboard>
#include <algorithm>
#include <QDateTime>
#include <QDir>
#include <QGuiApplication>
#include <QLocale>
#include <QMimeData>
#include <QStandardPaths>
#include <QStorageInfo>
#include <Solid/Device>
#include <Solid/DeviceNotifier>
#include <Solid/OpticalDrive>
#include <Solid/StorageAccess>
#include <Solid/StorageDrive>
#include <Solid/StorageVolume>

static QVariantMap button(const char *id, const QString &text) { return {{"id", QString::fromLatin1(id)}, {"text", text}}; }
// The one way to name something inside a folder: exactly one slash between them, whatever the folder URL looks like.
static QUrl childUrl(const QUrl &folder, const QString &name) {
    QUrl u = folder;
    QString p = u.path();
    while (p.size() > 1 && p.endsWith(QLatin1Char('/'))) p.chop(1);
    u.setPath(p == QLatin1String("/") ? p + name : p + QLatin1Char('/') + name);
    return u;
}
static QString niceName(const QUrl &u) { return u.fileName().isEmpty() ? u.toDisplayString() : u.fileName(); }

// ---------- questions from KIO
Asker::Asker(Engine *engine, QObject *parent) : KIO::AskUserActionInterface(parent), m_engine(engine) {}

void Asker::askUserRename(KJob *job, const QString &, const QUrl &src, const QUrl &dest, KIO::RenameDialog_Options options,
                          KIO::filesize_t sizeSrc, KIO::filesize_t sizeDest, const QDateTime &, const QDateTime &, const QDateTime &mtimeSrc, const QDateTime &mtimeDest) {
    QPointer<KJob> j(job);
    const QUrl folder = KIO::upUrl(dest);
    const QUrl other = childUrl(folder, KFileUtils::suggestName(folder, dest.fileName()));
    if (options & KIO::RenameDialog_OverwriteItself) { // copying onto itself: just make a second one
        QMetaObject::invokeMethod(this, [this, j, other] { Q_EMIT askUserRenameResult(KIO::Result_Rename, other, j); }, Qt::QueuedConnection);
        return;
    }
    const bool dir = options & KIO::RenameDialog_DestIsDirectory;
    auto line = [](const QString &label, KIO::filesize_t size, const QDateTime &when, bool isDir) {
        QString s = label;
        if (when.isValid()) s += QLocale().toString(when, QLocale::ShortFormat);
        if (!isDir && size != KIO::filesize_t(-1)) s += QStringLiteral(", ") + FolderModel::sizeText(size);
        return s;
    };
    QVariantList buttons{button("cancel", QStringLiteral("Stop")), button("skip", QStringLiteral("Skip")), button("both", QStringLiteral("Keep both"))};
    if (options & KIO::RenameDialog_Overwrite) buttons << button("replace", dir ? QStringLiteral("Combine") : QStringLiteral("Replace"));
    m_engine->ask({{"title", QStringLiteral("\"%1\" is already here").arg(dest.fileName())},
                   {"text", dir ? QStringLiteral("Both are folders. Combining puts everything in one.")
                                : line(QStringLiteral("New: "), sizeSrc, mtimeSrc, false) + '\n' + line(QStringLiteral("Already here: "), sizeDest, mtimeDest, false)},
                   {"buttons", buttons},
                   {"all", bool(options & KIO::RenameDialog_MultipleItems)}},
                  [this, j, dest, other, src](const QString &id, bool all) {
                      auto r = KIO::Result_Cancel;
                      QUrl u;
                      if (id == "skip") r = all ? KIO::Result_AutoSkip : KIO::Result_Skip;
                      else if (id == "replace") r = all ? KIO::Result_OverwriteAll : KIO::Result_Overwrite;
                      else if (id == "both") { r = all ? KIO::Result_AutoRename : KIO::Result_Rename; u = other; }
                      Q_EMIT askUserRenameResult(r, u, j);
                  });
}
void Asker::askUserSkip(KJob *job, KIO::SkipDialog_Options options, const QString &errorText) {
    QPointer<KJob> j(job);
    QVariantList buttons{button("cancel", QStringLiteral("Stop"))};
    if (!(options & KIO::SkipDialog_Hide_Retry)) buttons << button("retry", QStringLiteral("Try again"));
    buttons << button("skip", QStringLiteral("Skip"));
    m_engine->ask({{"title", QStringLiteral("That one didn't work")}, {"text", errorText}, {"buttons", buttons}, {"all", bool(options & KIO::SkipDialog_MultipleItems)}},
                  [this, j](const QString &id, bool all) {
                      Q_EMIT askUserSkipResult(id == "skip" ? (all ? KIO::Result_AutoSkip : KIO::Result_Skip) : id == "retry" ? KIO::Result_Retry : KIO::Result_Cancel, j);
                  });
}
void Asker::askUserDelete(const QList<QUrl> &urls, DeletionType type, ConfirmationType, QWidget *parent) {
    const QString what = urls.size() == 1 ? QStringLiteral("\"%1\"").arg(niceName(urls.first())) : QStringLiteral("%1 things").arg(urls.size());
    const bool soft = type == Trash;
    m_engine->ask({{"title", soft ? QStringLiteral("Move %1 to the trash?").arg(what) : QStringLiteral("Delete %1 for good?").arg(what)},
                   {"text", soft ? QString() : QStringLiteral("You can't get it back afterwards.")},
                   {"buttons", QVariantList{button("cancel", QStringLiteral("Keep")), button("yes", soft ? QStringLiteral("Move") : QStringLiteral("Delete"))}}},
                  [this, urls, type, parent](const QString &id, bool) { Q_EMIT askUserDeleteResult(id == "yes", urls, type, parent); });
}
void Asker::requestUserMessageBox(MessageDialogType type, const QString &text, const QString &title, const QString &primary, const QString &secondary,
                                  const QString &, const QString &, const QString &, const QString &details, QWidget *) {
    // Result codes follow KMessageBox::ButtonCode.
    QVariantList b;
    switch (type) {
    case QuestionTwoActions: case WarningTwoActions: b << button("4", secondary) << button("3", primary); break;
    case QuestionTwoActionsCancel: case WarningTwoActionsCancel: b << button("2", QStringLiteral("Cancel")) << button("4", secondary) << button("3", primary); break;
    case WarningContinueCancel: b << button("2", QStringLiteral("Cancel")) << button("5", primary.isEmpty() ? QStringLiteral("Continue") : primary); break;
    default: b << button("1", QStringLiteral("OK"));
    }
    m_engine->ask({{"title", title.isEmpty() ? QStringLiteral("One question") : title}, {"text", details.isEmpty() ? text : text + '\n' + details}, {"buttons", b}},
                  [this](const QString &id, bool) { Q_EMIT messageBoxResult(id == "cancel" ? 2 : id.toInt()); });
}
void Asker::askIgnoreSslErrors(const QVariantMap &, QWidget *) {
    QMetaObject::invokeMethod(this, [this] { Q_EMIT askIgnoreSslErrorsResult(0); }, Qt::QueuedConnection); // never ignore
}

namespace {
class UndoUi : public KIO::FileUndoManager::UiInterface {
public:
    UndoUi(Engine *e, Asker *a) : m_engine(e), m_asker(a) { setShowProgressInfo(false); }
    void jobError(KIO::Job *job) override {
        m_engine->ask({{"title", QStringLiteral("Couldn't undo that")}, {"text", job->errorString()}, {"buttons", QVariantList{button("ok", QStringLiteral("OK"))}}}, {});
    }
    // Undoing a copy deletes the copy. If it was edited since, keep it.
    bool copiedFileWasModified(const QUrl &, const QUrl &, const QDateTime &, const QDateTime &) override { return false; }
    void virtual_hook(int id, void *data) override {
        if (id == HookGetAskUserActionInterface) *static_cast<KIO::AskUserActionInterface **>(data) = m_asker;
    }
private:
    Engine *m_engine;
    Asker *m_asker;
};
}

void JobItem::cancel() { if (job) job->kill(KJob::EmitResult); }

// ---------- engine
Engine::Engine() : m_settings(QStringLiteral("nos"), QStringLiteral("toadstool")), m_undoAsker(new Asker(this, this)) {
    auto *undo = KIO::FileUndoManager::self();
    undo->setUiInterface(new UndoUi(this, m_undoAsker));
    connect(undo, &KIO::FileUndoManager::undoAvailable, this, &Engine::undoChanged);
    connect(undo, &KIO::FileUndoManager::undoTextChanged, this, &Engine::undoChanged);
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &Engine::clipboardChanged);
    connect(Solid::DeviceNotifier::instance(), &Solid::DeviceNotifier::deviceAdded, this, &Engine::devicesChanged);
    connect(Solid::DeviceNotifier::instance(), &Solid::DeviceNotifier::deviceRemoved, this, &Engine::devicesChanged);
    auto *trash = new KCoreDirLister(this);
    trash->setAutoUpdate(true);
    connect(trash, &KCoreDirLister::itemsAdded, this, &Engine::placesChanged);
    connect(trash, &KCoreDirLister::itemsDeleted, this, &Engine::placesChanged);
    connect(trash, &KCoreDirLister::completed, this, &Engine::placesChanged);
    connect(trash, &KCoreDirLister::clear, this, &Engine::placesChanged);
    trash->setObjectName(QStringLiteral("trash"));
    trash->openUrl(QUrl(QStringLiteral("trash:/")));
}
bool Engine::trashFull() const {
    auto *t = findChild<KCoreDirLister *>(QStringLiteral("trash"));
    return t && !t->items().isEmpty();
}

QVariantList Engine::places() const {
    QVariantList out;
    auto add = [&](const QString &name, const QUrl &url, const char *glyph, const char *color) {
        out << QVariantMap{{"name", name}, {"url", url}, {"glyph", QString::fromLatin1(glyph)}, {"color", QString::fromLatin1(color)}};
    };
    const QString home = QDir::homePath();
    add(QStringLiteral("Home"), QUrl::fromLocalFile(home), "home", "#a9c8ff");
    auto std = [&](QStandardPaths::StandardLocation l, const QString &name, const char *glyph, const char *color) {
        const QString p = QStandardPaths::writableLocation(l);
        if (!p.isEmpty() && QDir::cleanPath(p) != home && QDir(p).exists()) add(name, QUrl::fromLocalFile(p), glyph, color);
    };
    std(QStandardPaths::DesktopLocation, QStringLiteral("Desktop"), "desktop", "#c9ced8");
    std(QStandardPaths::DocumentsLocation, QStringLiteral("Documents"), "doc", "#ffd25e");
    std(QStandardPaths::DownloadLocation, QStringLiteral("Downloads"), "download", "#6fd3c5");
    std(QStandardPaths::MusicLocation, QStringLiteral("Music"), "note", "#cbb8ff");
    std(QStandardPaths::PicturesLocation, QStringLiteral("Pictures"), "picture", "#ffa9bd");
    std(QStandardPaths::MoviesLocation, QStringLiteral("Videos"), "video", "#ffbf9b");
    add(QStringLiteral("Trash"), QUrl(QStringLiteral("trash:/")), "trash", "#b9e28a");
    return out;
}

QVariantList Engine::devices() const {
    QVariantList out;
    const auto all = Solid::Device::listFromType(Solid::DeviceInterface::StorageAccess);
    for (const Solid::Device &d : all) {
        const auto *volume = d.as<Solid::StorageVolume>();
        const auto *access = d.as<Solid::StorageAccess>();
        if (!access || !volume || volume->isIgnored() || volume->usage() != Solid::StorageVolume::FileSystem) continue;
        const QString path = access->filePath();
        if (access->isAccessible() && (path == QLatin1String("/") || path.startsWith(QLatin1String("/boot")) || path.startsWith(QLatin1String("/run/archiso")))) continue;
        Solid::Device drive = d;
        while (drive.isValid() && !drive.is<Solid::StorageDrive>()) drive = drive.parent();
        const auto *sd = drive.as<Solid::StorageDrive>();
        out << QVariantMap{{"udi", d.udi()}, {"name", d.displayName()}, {"mounted", access->isAccessible()}, {"url", access->isAccessible() ? QUrl::fromLocalFile(path) : QUrl()},
                           {"removable", sd && (sd->isRemovable() || sd->isHotpluggable())}};
    }
    return out;
}
void Engine::openDevice(const QString &udi) {
    Solid::Device d(udi);
    auto *access = d.as<Solid::StorageAccess>();
    if (!access) return;
    if (access->isAccessible()) { Q_EMIT navigate(QUrl::fromLocalFile(access->filePath())); return; }
    connect(access, &Solid::StorageAccess::setupDone, this, [this, udi](Solid::ErrorType e, const QVariant &data, const QString &) {
        Q_EMIT devicesChanged();
        Solid::Device again(udi);
        auto *a = again.as<Solid::StorageAccess>();
        if (e == Solid::NoError && a) Q_EMIT navigate(QUrl::fromLocalFile(a->filePath()));
        else if (e != Solid::UserCanceled) fail(data.toString());
    }, Qt::SingleShotConnection);
    access->setup();
}
void Engine::ejectDevice(const QString &udi) {
    Solid::Device d(udi);
    auto *access = d.as<Solid::StorageAccess>();
    if (!access) return;
    connect(access, &Solid::StorageAccess::teardownDone, this, [this](Solid::ErrorType e, const QVariant &data, const QString &) {
        Q_EMIT devicesChanged();
        if (e != Solid::NoError && e != Solid::UserCanceled) fail(data.toString().isEmpty() ? QStringLiteral("Something is still using it.") : data.toString());
        else Q_EMIT sound(QStringLiteral("close"));
    }, Qt::SingleShotConnection);
    access->teardown();
}
QString Engine::freeSpace(const QUrl &url) const {
    if (!url.isLocalFile()) return {};
    const QStorageInfo s(url.toLocalFile());
    return s.isValid() ? FolderModel::sizeText(s.bytesAvailable()) + QStringLiteral(" free") : QString();
}

// ---------- our own questions
void Engine::ask(const QVariantMap &data, std::function<void(const QString &, bool)> reply) {
    m_questions.enqueue({data, std::move(reply)});
    if (m_questions.size() == 1) { Q_EMIT sound(QStringLiteral("oops")); Q_EMIT questionChanged(); }
}
void Engine::answer(const QString &id, bool all) {
    if (m_questions.isEmpty()) return;
    const auto q = m_questions.dequeue();
    Q_EMIT questionChanged();
    if (q.reply) q.reply(id, all);
}
void Engine::fail(const QString &text) {
    ask({{"title", QStringLiteral("That didn't work")}, {"text", text}, {"buttons", QVariantList{button("ok", QStringLiteral("OK"))}}}, {});
}

// ---------- jobs
QString Engine::count(const QList<QUrl> &urls) { return urls.size() == 1 ? QStringLiteral("\"%1\"").arg(niceName(urls.first())) : QStringLiteral("%1 things").arg(urls.size()); }

void Engine::start(KJob *job, const QString &text) {
    auto *ui = new KJobUiDelegate;
    new Asker(this, ui);
    job->setUiDelegate(ui);
    auto *item = new JobItem(this);
    item->text = text;
    item->job = job;
    m_jobs << item;
    Q_EMIT jobsChanged();
    connect(job, &KJob::percentChanged, item, [item](KJob *, unsigned long p) { item->percent = int(p); Q_EMIT item->changed(); });
    connect(job, &KJob::result, this, [this, item](KJob *j) {
        m_jobs.removeAll(item);
        Q_EMIT jobsChanged();
        item->deleteLater();
        if (j->error() && j->error() != KJob::KilledJobError && j->error() != KIO::ERR_USER_CANCELED) fail(j->errorString());
    });
}

void Engine::open(const QUrl &url) {
    const QString nobody = QStringLiteral("There's no app here yet that opens \"%1\".").arg(niceName(url));
    // Programs made for Windows are the one kind of program a double-click hands to an app:
    // Windows programs runs them through Wine, each in a space of its own. KDE never offers
    // executables to apps, so this goes to it by name.
    const QMimeType type = KFileItem(url).determineMimeType();
    static const QStringList windows{QStringLiteral("application/vnd.microsoft.portable-executable"), QStringLiteral("application/x-msdownload"),
                                     QStringLiteral("application/x-ms-dos-executable"), QStringLiteral("application/x-msi")};
    if (std::any_of(windows.cbegin(), windows.cend(), [&](const QString &w) { return type.inherits(w); })) {
        const KService::Ptr app = KService::serviceByDesktopName(QStringLiteral("org.nos.Windows"));
        if (!app) { fail(QStringLiteral("\"%1\" is a program made for Windows. Windows programs isn't installed.").arg(niceName(url))); return; }
        auto *job = new KIO::ApplicationLauncherJob(app);
        job->setUrls({url});
        connect(job, &KJob::result, this, [this, nobody](KJob *j) { if (j->error()) fail(nobody); });
        Q_EMIT sound(QStringLiteral("open"));
        job->start();
        return;
    }
    // Ask first: with nothing to open it, KIO would quietly cancel.
    if (!KApplicationTrader::preferredService(type.name())) { fail(nobody); return; }
    auto *job = new KIO::OpenUrlJob(url);
    job->setRunExecutables(false); // opening a file never runs it
    auto *ui = new KJobUiDelegate;
    new Asker(this, ui);
    job->setUiDelegate(ui);
    connect(job, &KJob::result, this, [this, nobody](KJob *j) {
        if (j->error() && j->error() != KIO::ERR_USER_CANCELED && j->error() != KJob::KilledJobError) fail(nobody);
    });
    Q_EMIT sound(QStringLiteral("open"));
    job->start();
}
void Engine::copyToClipboard(const QList<QUrl> &urls, bool cut) {
    if (urls.isEmpty()) return;
    auto *mime = new QMimeData;
    mime->setUrls(urls);
    KIO::setClipboardDataCut(mime, cut);
    QGuiApplication::clipboard()->setMimeData(mime);
    Q_EMIT sound(QStringLiteral("tap"));
}
bool Engine::canPaste() const {
    const auto *m = QGuiApplication::clipboard()->mimeData();
    return m && m->hasUrls();
}
void Engine::paste(const QUrl &folder) {
    const auto *m = QGuiApplication::clipboard()->mimeData();
    if (!m || !m->hasUrls()) return;
    const QList<QUrl> urls = m->urls();
    const bool cut = m->data(QStringLiteral("application/x-kde-cutselection")).startsWith('1');
    auto *job = cut ? KIO::move(urls, folder, KIO::HideProgressInfo) : KIO::copy(urls, folder, KIO::HideProgressInfo);
    KIO::FileUndoManager::self()->recordCopyJob(job);
    start(job, (cut ? QStringLiteral("Moving ") : QStringLiteral("Copying ")) + count(urls));
    if (cut) connect(job, &KJob::result, this, [](KJob *j) { if (!j->error()) QGuiApplication::clipboard()->clear(); });
    Q_EMIT sound(QStringLiteral("open"));
}
void Engine::drop(const QVariantList &list, const QUrl &folder, bool copy) {
    QList<QUrl> urls;
    for (const QVariant &v : list) {
        const QUrl u = v.toUrl();
        // Dropping something where it already is, or a folder into itself, does nothing.
        if (u.isEmpty() || u == folder || KIO::upUrl(u).matches(folder, QUrl::StripTrailingSlash)) continue;
        if (folder.path().startsWith(u.path() + '/') && u.scheme() == folder.scheme()) continue;
        urls << u;
    }
    if (urls.isEmpty()) return;
    if (folder.scheme() == QLatin1String("trash")) { trash(urls); return; }
    if (urls.first().isLocalFile() && folder.isLocalFile() && QStorageInfo(QFileInfo(urls.first().toLocalFile()).absolutePath()).device() != QStorageInfo(folder.toLocalFile()).device())
        copy = true; // to another drive: copy, so nothing is lost if it is pulled out
    auto *job = copy ? KIO::copy(urls, folder, KIO::HideProgressInfo) : KIO::move(urls, folder, KIO::HideProgressInfo);
    KIO::FileUndoManager::self()->recordCopyJob(job);
    start(job, (copy ? QStringLiteral("Copying ") : QStringLiteral("Moving ")) + count(urls));
    Q_EMIT sound(QStringLiteral("open"));
}
void Engine::newFolder(const QUrl &folder) {
    QString name = QStringLiteral("New folder");
    if (folder.isLocalFile() && QFileInfo::exists(folder.toLocalFile() + '/' + name)) name = KFileUtils::suggestName(folder, name);
    const QUrl url = childUrl(folder, name);
    auto *job = KIO::mkdir(url);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, url, job);
    start(job, QStringLiteral("Making a folder"));
    connect(job, &KJob::result, this, [this, url](KJob *j) { if (!j->error()) Q_EMIT created(url); });
}
bool Engine::rename(const QUrl &url, const QString &raw) {
    const QString name = raw.trimmed();
    if (name == url.fileName()) return true;
    if (name.isEmpty() || name == QLatin1String(".") || name == QLatin1String("..") || name.contains('/') || name.toUtf8().size() > 255) {
        fail(name.contains('/') ? QStringLiteral("A name can't have a / in it.") : QStringLiteral("That name won't work. Try another one."));
        return false;
    }
    const QUrl dest = childUrl(KIO::upUrl(url), name);
    if (dest.isLocalFile() && QFileInfo::exists(dest.toLocalFile()) && dest.path().compare(url.path(), Qt::CaseInsensitive) != 0) {
        fail(QStringLiteral("There's already something called \"%1\" here.").arg(name));
        return false;
    }
    auto *job = KIO::moveAs(url, dest, KIO::HideProgressInfo);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Rename, {url}, dest, job);
    start(job, QStringLiteral("Renaming"));
    connect(job, &KJob::result, this, [this, dest](KJob *j) { if (!j->error()) Q_EMIT created(dest); });
    return true;
}
void Engine::trash(const QList<QUrl> &urls) {
    if (urls.isEmpty()) return;
    auto *job = KIO::trash(urls, KIO::HideProgressInfo);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Trash, urls, QUrl(QStringLiteral("trash:/")), job);
    start(job, QStringLiteral("Moving %1 to the trash").arg(count(urls)));
    Q_EMIT sound(QStringLiteral("close"));
}
void Engine::deleteForever(const QList<QUrl> &urls) {
    if (urls.isEmpty()) return;
    ask({{"title", QStringLiteral("Delete %1 for good?").arg(count(urls))}, {"text", QStringLiteral("You can't get it back afterwards.")},
         {"buttons", QVariantList{button("cancel", QStringLiteral("Keep")), button("yes", QStringLiteral("Delete"))}}},
        [this, urls](const QString &id, bool) { if (id == "yes") start(KIO::del(urls, KIO::HideProgressInfo), QStringLiteral("Deleting ") + count(urls)); });
}
void Engine::putBack(const QList<QUrl> &urls) {
    if (urls.isEmpty()) return;
    start(KIO::restoreFromTrash(urls, KIO::HideProgressInfo), QStringLiteral("Putting back ") + count(urls));
    Q_EMIT sound(QStringLiteral("open"));
}
void Engine::emptyTrash() {
    ask({{"title", QStringLiteral("Empty the trash?")}, {"text", QStringLiteral("Everything in it will be gone for good.")},
         {"buttons", QVariantList{button("cancel", QStringLiteral("Keep")), button("yes", QStringLiteral("Empty"))}}},
        [this](const QString &id, bool) { if (id == "yes") { start(KIO::emptyTrash(), QStringLiteral("Emptying the trash")); Q_EMIT sound(QStringLiteral("close")); } });
}
bool Engine::canUndo() const { return KIO::FileUndoManager::self()->isUndoAvailable(); }
QString Engine::undoText() const { return KIO::FileUndoManager::self()->undoText().remove('&'); }
void Engine::undo() { if (canUndo()) { KIO::FileUndoManager::self()->undo(); Q_EMIT sound(QStringLiteral("tap")); } }

void Engine::showInfo(const QList<QUrl> &urls) {
    if (urls.isEmpty()) return;
    KFileItemList items;
    bool dirs = false;
    for (const QUrl &u : urls) { KFileItem i(u); dirs |= i.isDir(); items << i; }
    const KFileItem first = items.first();
    const bool one = urls.size() == 1;
    auto show = [this, one, first, urls](const QString &size) {
        QStringList lines;
        if (one) {
            lines << (first.isDir() ? QStringLiteral("Folder") : first.mimeComment());
            lines << QStringLiteral("Where: ") + KIO::upUrl(first.url()).toDisplayString(QUrl::PreferLocalFile);
            lines << QStringLiteral("Changed: ") + QLocale().toString(first.time(KFileItem::ModificationTime), QLocale::LongFormat);
            if (first.isLink()) lines << QStringLiteral("Points to: ") + first.linkDest();
        }
        lines << QStringLiteral("Size: ") + size;
        ask({{"title", one ? first.text() : count(urls)}, {"text", lines.join('\n')}, {"info", true}, {"buttons", QVariantList{button("ok", QStringLiteral("OK"))}}}, {});
    };
    auto *job = KIO::directorySize(items);
    connect(job, &KJob::result, this, [show](KJob *j) {
        auto *s = static_cast<KIO::DirectorySizeJob *>(j);
        show(j->error() ? QStringLiteral("unknown") : FolderModel::sizeText(s->totalSize()) + (s->totalFiles() > 1 ? QStringLiteral(" in %1 files").arg(s->totalFiles()) : QString()));
    });
    Q_UNUSED(dirs);
}
