#include <flatpak.h> // before Qt

#include "flatpak.h"
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QProcess>
#include <QSettings>
#include <QTemporaryFile>

static const char *Remote = "flathub";
static const char *RepoFile = "/usr/share/flatpak/remotes.d/flathub.flatpakrepo"; // from the flatpak package, with its signing key

template <typename T> struct Ref { // frees a GObject at the end of the scope
    T *p = nullptr;
    ~Ref() { if (p) g_object_unref(p); }
    operator T *() const { return p; }
};
struct Err {
    GError *e = nullptr;
    ~Err() { if (e) g_error_free(e); }
    GError **operator&() { g_clear_error(&e); return &e; }
    QString text() const {
        if (!e) return QStringLiteral("Something went wrong.");
        if (g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_OUT_OF_SPACE)) return QStringLiteral("There isn't enough space for it.");
        if (e->domain == G_RESOLVER_ERROR || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_HOST_UNREACHABLE) || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_NETWORK_UNREACHABLE)
            || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_TIMED_OUT) || QByteArray(e->message).contains("resolve host")) return QStringLiteral("Couldn't reach Flathub. Check your connection.");
        return QString::fromUtf8(e->message);
    }
    bool cancelled() const { return e && g_error_matches(e, G_IO_ERROR, G_IO_ERROR_CANCELLED); }
};
static QString size(guint64 b) { return QLocale().formattedDataSize(qint64(b), b < 1000000 ? 0 : 1, QLocale::DataSizeSIFormat); }

// ---------- worker
void FlatpakWorker::cancel() { if (auto *c = m_cancel) g_cancellable_cancel(c); }

void FlatpakWorker::setup() {
    Err err;
    Ref<FlatpakInstallation> inst{flatpak_installation_new_user(nullptr, &err)};
    if (!inst.p) { Q_EMIT failed(QStringLiteral("setup"), err.text()); return; }
    Ref<FlatpakRemote> have{flatpak_installation_get_remote_by_name(inst, Remote, nullptr, nullptr)};
    if (!have.p) {
        QFile f(QString::fromLatin1(RepoFile));
        if (!f.open(QIODevice::ReadOnly)) { Q_EMIT failed(QStringLiteral("setup"), QStringLiteral("The Flathub description is missing from this system.")); return; }
        const QByteArray data = f.readAll();
        GBytes *bytes = g_bytes_new(data.constData(), gsize(data.size()));
        Ref<FlatpakRemote> remote{flatpak_remote_new_from_file(Remote, bytes, &err)};
        g_bytes_unref(bytes);
        if (!remote.p || !flatpak_installation_add_remote(inst, remote, TRUE, nullptr, &err)) { Q_EMIT failed(QStringLiteral("setup"), err.text()); return; }
        flatpak_installation_drop_caches(inst, nullptr, nullptr);
    }
    Ref<FlatpakRemote> remote{flatpak_installation_get_remote_by_name(inst, Remote, nullptr, &err)};
    if (!remote.p) { Q_EMIT failed(QStringLiteral("setup"), err.text()); return; }

    auto catalogDir = [&]() -> QString {
        Ref<GFile> d{flatpak_remote_get_appstream_dir(remote, nullptr)};
        if (!d.p) return {};
        char *p = g_file_get_path(d);
        const QString s = QString::fromUtf8(p);
        g_free(p);
        return QFile::exists(s + QStringLiteral("/appstream.xml.gz")) ? s : QString();
    };
    // Show what we have at once, and refresh it once a day.
    const QString before = catalogDir();
    Ref<GFile> stamp{flatpak_remote_get_appstream_timestamp(remote, nullptr)};
    char *sp = stamp.p ? g_file_get_path(stamp) : nullptr;
    const QDateTime when = sp ? QFileInfo(QString::fromUtf8(sp)).lastModified() : QDateTime();
    g_free(sp);
    const bool old = before.isEmpty() || !when.isValid() || when.secsTo(QDateTime::currentDateTime()) > 24 * 3600;
    if (!before.isEmpty()) Q_EMIT catalogReady(before, !old);
    if (!old) return;

    auto cb = +[](const char *, guint percent, gboolean, gpointer self) { Q_EMIT static_cast<FlatpakWorker *>(self)->catalogProgress(int(percent)); };
    gboolean changed = FALSE;
    if (!flatpak_installation_update_appstream_full_sync(inst, Remote, nullptr, cb, this, &changed, nullptr, &err)) {
        if (before.isEmpty()) Q_EMIT failed(QStringLiteral("setup"), err.text());
        else Q_EMIT catalogReady(before, true); // offline: the older catalog will do
        return;
    }
    const QString after = catalogDir();
    if (after.isEmpty()) Q_EMIT failed(QStringLiteral("setup"), QStringLiteral("Flathub's catalog came back empty."));
    else Q_EMIT catalogReady(after, true);
}

void FlatpakWorker::list() {
    Err err;
    Ref<FlatpakInstallation> inst{flatpak_installation_new_user(nullptr, &err)};
    if (!inst.p) return;
    QVariantList apps;
    if (GPtrArray *a = flatpak_installation_list_installed_refs_by_kind(inst, FLATPAK_REF_KIND_APP, nullptr, &err)) {
        for (guint i = 0; i < a->len; ++i) {
            auto *r = static_cast<FlatpakInstalledRef *>(g_ptr_array_index(a, i));
            char *ref = flatpak_ref_format_ref(FLATPAK_REF(r));
            apps << QVariantMap{{"id", QString::fromUtf8(flatpak_ref_get_name(FLATPAK_REF(r)))}, {"ref", QString::fromUtf8(ref)},
                                {"name", QString::fromUtf8(flatpak_installed_ref_get_appdata_name(r))}, {"version", QString::fromUtf8(flatpak_installed_ref_get_appdata_version(r))},
                                {"size", size(flatpak_installed_ref_get_installed_size(r))}};
            g_free(ref);
        }
        g_ptr_array_unref(a);
    }
    QStringList updates;
    int runtimes = 0;
    if (GPtrArray *a = flatpak_installation_list_installed_refs_for_update(inst, nullptr, &err)) {
        for (guint i = 0; i < a->len; ++i) {
            auto *r = FLATPAK_REF(g_ptr_array_index(a, i));
            if (flatpak_ref_get_kind(r) == FLATPAK_REF_KIND_APP) updates << QString::fromUtf8(flatpak_ref_get_name(r)); else ++runtimes;
        }
        g_ptr_array_unref(a);
    }
    Q_EMIT listed(apps, updates, runtimes);
}

namespace {
// Progress across a whole transaction, weighted by what each part downloads.
struct Tally {
    FlatpakWorker *worker;
    quint64 total = 0, done = 0, current = 0;
    int last = -1;
    QString error;
    void say(int opPercent) {
        const int p = total ? int((done + current * quint64(opPercent) / 100) * 100 / total) : opPercent;
        if (p != last) { last = p; Q_EMIT worker->progress(qBound(0, p, 100)); }
    }
};
quint64 weight(FlatpakTransactionOperation *op) { return quint64(flatpak_transaction_operation_get_download_size(op)) + 1000000; } // small parts count too
gboolean onReady(FlatpakTransaction *t, gpointer d) {
    auto *tally = static_cast<Tally *>(d);
    GList *ops = flatpak_transaction_get_operations(t);
    for (GList *l = ops; l; l = l->next) tally->total += weight(FLATPAK_TRANSACTION_OPERATION(l->data));
    g_list_free_full(ops, g_object_unref);
    return TRUE;
}
void onChanged(FlatpakTransactionProgress *p, gpointer d) { static_cast<Tally *>(d)->say(flatpak_transaction_progress_get_progress(p)); }
void onNew(FlatpakTransaction *, FlatpakTransactionOperation *op, FlatpakTransactionProgress *p, gpointer d) {
    auto *tally = static_cast<Tally *>(d);
    tally->current = weight(op);
    flatpak_transaction_progress_set_update_frequency(p, 200);
    g_signal_connect(p, "changed", G_CALLBACK(onChanged), d);
    tally->say(0);
}
void onDone(FlatpakTransaction *, FlatpakTransactionOperation *, const char *, FlatpakTransactionResult, gpointer d) {
    auto *tally = static_cast<Tally *>(d);
    tally->done += tally->current;
    tally->current = 0;
    tally->say(0);
}
gboolean onError(FlatpakTransaction *, FlatpakTransactionOperation *, const GError *e, FlatpakTransactionErrorDetails details, gpointer d) {
    if (details & FLATPAK_TRANSACTION_ERROR_DETAILS_NON_FATAL) return TRUE;
    Err copy;
    copy.e = g_error_copy(e);
    static_cast<Tally *>(d)->error = copy.text();
    return FALSE;
}
// Never add other sources or take over other installs on an app's say-so.
gboolean onRemote(FlatpakTransaction *, int, const char *, const char *, const char *, gpointer) { return FALSE; }
}

void FlatpakWorker::run(const QString &action, const QString &ref) {
    Err err;
    GMainContext *ctx = g_main_context_new();
    g_main_context_push_thread_default(ctx);
    m_cancel = g_cancellable_new();
    bool ok = false;
    QString why;
    {
        Tally tally{this};
        Ref<FlatpakInstallation> inst{flatpak_installation_new_user(nullptr, &err)};
        Ref<FlatpakTransaction> t{inst.p ? flatpak_transaction_new_for_installation(inst, nullptr, &err) : nullptr};
        if (t.p) {
            flatpak_transaction_set_no_interaction(t, TRUE);
            g_signal_connect(t, "ready", G_CALLBACK(onReady), &tally);
            g_signal_connect(t, "new-operation", G_CALLBACK(onNew), &tally);
            g_signal_connect(t, "operation-done", G_CALLBACK(onDone), &tally);
            g_signal_connect(t, "operation-error", G_CALLBACK(onError), &tally);
            g_signal_connect(t, "add-new-remote", G_CALLBACK(onRemote), nullptr);
            gboolean added = TRUE;
            const QByteArray r = ref.toUtf8();
            if (action == QLatin1String("install")) added = flatpak_transaction_add_install(t, Remote, r.constData(), nullptr, &err);
            else if (action == QLatin1String("remove")) added = flatpak_transaction_add_uninstall(t, r.constData(), &err);
            else if (!ref.isEmpty()) added = flatpak_transaction_add_update(t, r.constData(), nullptr, nullptr, &err);
            else if (GPtrArray *a = flatpak_installation_list_installed_refs_for_update(inst, m_cancel, &err)) {
                for (guint i = 0; i < a->len; ++i) {
                    char *one = flatpak_ref_format_ref(FLATPAK_REF(g_ptr_array_index(a, i)));
                    Err skip;
                    flatpak_transaction_add_update(t, one, nullptr, nullptr, &skip);
                    g_free(one);
                }
                g_ptr_array_unref(a);
            } else added = FALSE;
            ok = added && (flatpak_transaction_is_empty(t) || flatpak_transaction_run(t, m_cancel, &err));
            if (!ok) why = err.cancelled() || g_cancellable_is_cancelled(m_cancel) ? QStringLiteral("cancelled") : (tally.error.isEmpty() ? err.text() : tally.error);
            // Leave nothing behind that only the removed app was using.
            if (ok && action == QLatin1String("remove")) {
                if (GPtrArray *unused = flatpak_installation_list_unused_refs(inst, nullptr, nullptr, nullptr)) {
                    if (unused->len) {
                        Err e2;
                        Ref<FlatpakTransaction> t2{flatpak_transaction_new_for_installation(inst, nullptr, &e2)};
                        if (t2.p) {
                            flatpak_transaction_set_no_interaction(t2, TRUE);
                            for (guint i = 0; i < unused->len; ++i) { char *one = flatpak_ref_format_ref(FLATPAK_REF(g_ptr_array_index(unused, i))); flatpak_transaction_add_uninstall(t2, one, &e2); g_free(one); }
                            flatpak_transaction_run(t2, nullptr, &e2);
                        }
                    }
                    g_ptr_array_unref(unused);
                }
            }
        } else why = err.text();
    }
    GCancellable *c = m_cancel;
    m_cancel = nullptr;
    g_object_unref(c);
    g_main_context_pop_thread_default(ctx);
    g_main_context_unref(ctx);
    Q_EMIT finished(action, ref, ok, why);
}

void FlatpakWorker::details(const QString &ref) {
    Err err;
    Ref<FlatpakInstallation> inst{flatpak_installation_new_user(nullptr, &err)};
    if (!inst.p) return;
    const QByteArray id = ref.section('/', 1, 1).toUtf8(), arch = ref.section('/', 2, 2).toUtf8(), branch = ref.section('/', 3, 3).toUtf8();
    Ref<FlatpakRemoteRef> r{flatpak_installation_fetch_remote_ref_sync(inst, Remote, FLATPAK_REF_KIND_APP, id, arch, branch, nullptr, &err)};
    QVariantMap out;
    if (!r.p) { out["error"] = err.text(); Q_EMIT detailed(ref, out); return; }
    out["download"] = size(flatpak_remote_ref_get_download_size(r));
    out["installed"] = size(flatpak_remote_ref_get_installed_size(r));
    if (const char *eol = flatpak_remote_ref_get_eol(r)) out["eol"] = QString::fromUtf8(eol);
    QStringList can; // in plain words
    if (GBytes *meta = flatpak_remote_ref_get_metadata(r)) {
        GKeyFile *k = g_key_file_new();
        if (g_key_file_load_from_bytes(k, meta, G_KEY_FILE_NONE, nullptr)) {
            auto has = [&](const char *key) {
                gsize n = 0;
                QStringList l;
                if (char **v = g_key_file_get_string_list(k, "Context", key, &n, nullptr)) { for (gsize i = 0; i < n; ++i) l << QString::fromUtf8(v[i]); g_strfreev(v); }
                return l;
            };
            const QStringList fs = has("filesystems"), sock = has("sockets"), dev = has("devices"), shared = has("shared");
            auto covers = [&](std::initializer_list<const char *> names) { for (const char *n : names) for (const QString &f : fs) if (f == QLatin1String(n) || f.startsWith(QLatin1String(n) + QLatin1Char(':'))) return true; return false; };
            if (shared.contains(QLatin1String("network"))) can << QStringLiteral("Use the internet");
            if (covers({"host", "host-os", "/"})) can << QStringLiteral("See and change all your files");
            else if (covers({"home", "~"})) can << QStringLiteral("See and change your home folder");
            else {
                QStringList some;
                for (const QString &f : fs) if (f.startsWith(QLatin1String("xdg-")) && !f.startsWith(QLatin1String("xdg-config")) && !f.startsWith(QLatin1String("xdg-run")) && !f.startsWith(QLatin1String("xdg-data")) && !f.startsWith(QLatin1String("xdg-cache"))) some << f.section(':', 0, 0).mid(4).section('/', 0, 0);
                some.removeDuplicates();
                if (!some.isEmpty()) can << QStringLiteral("Use these folders: ") + some.join(QStringLiteral(", "));
            }
            if (dev.contains(QLatin1String("all"))) can << QStringLiteral("Use your cameras, controllers and other devices");
            if (sock.contains(QLatin1String("pulseaudio"))) can << QStringLiteral("Play and record sound");
            if (sock.contains(QLatin1String("x11"))) can << QStringLiteral("Use older windows that can see each other");
            gsize n = 0;
            if (char **names = g_key_file_get_keys(k, "Session Bus Policy", &n, nullptr)) {
                for (gsize i = 0; i < n; ++i) if (QByteArray(names[i]) == "org.freedesktop.Flatpak") can << QStringLiteral("Run programs outside its box");
                g_strfreev(names);
            }
        }
        g_key_file_free(k);
    }
    out["can"] = can;
    Q_EMIT detailed(ref, out);
}

// ---------- front
Flatpak::Flatpak(QObject *parent) : QObject(parent), m_worker(new FlatpakWorker) {
    m_worker->moveToThread(&m_thread);
    connect(&m_thread, &QThread::finished, m_worker, &QObject::deleteLater);
    connect(this, &Flatpak::doSetup, m_worker, &FlatpakWorker::setup);
    connect(this, &Flatpak::doList, m_worker, &FlatpakWorker::list);
    connect(this, &Flatpak::doRun, m_worker, &FlatpakWorker::run);
    connect(this, &Flatpak::doDetails, m_worker, &FlatpakWorker::details);
    connect(m_worker, &FlatpakWorker::detailed, this, &Flatpak::detailed);
    connect(m_worker, &FlatpakWorker::catalogProgress, this, [this](int p) { m_startPercent = p; Q_EMIT startingChanged(); });
    connect(m_worker, &FlatpakWorker::catalogReady, this, [this](const QString &dir, bool fresh) {
        Q_UNUSED(fresh);
        m_starting = false;
        m_problem.clear();
        Q_EMIT startingChanged();
        Q_EMIT catalogReady(dir);
    });
    connect(m_worker, &FlatpakWorker::failed, this, [this](const QString &, const QString &text) { m_starting = false; m_problem = text; Q_EMIT startingChanged(); });
    connect(m_worker, &FlatpakWorker::listed, this, [this](const QVariantList &apps, const QStringList &updates, int runtimes) {
        m_list = apps;
        m_installed.clear();
        for (const QVariant &a : apps) m_installed.insert(a.toMap().value(QStringLiteral("id")).toString(), a);
        m_updates = updates;
        m_runtimes = runtimes;
        Q_EMIT listChanged();
    });
    connect(m_worker, &FlatpakWorker::progress, this, [this](int p) { m_percent = p; Q_EMIT jobsChanged(); });
    connect(m_worker, &FlatpakWorker::finished, this, [this](const QString &action, const QString &ref, bool ok, const QString &error) {
        m_busy = false;
        m_now = {};
        m_percent = 0;
        Q_EMIT jobsChanged();
        Q_EMIT done(action, idOf(ref), ok, error);
        Q_EMIT doList();
        next();
    });
    m_thread.start();
    Q_EMIT doList();
    Q_EMIT doSetup();
}
Flatpak::~Flatpak() { m_worker->cancel(); m_thread.quit(); m_thread.wait(8000); }

void Flatpak::retry() { m_starting = true; m_startPercent = 0; m_problem.clear(); Q_EMIT startingChanged(); Q_EMIT doSetup(); }
bool Flatpak::updatingAll() const { return m_busy && m_now.action == QLatin1String("update") && m_now.ref.isEmpty(); }
QVariantMap Flatpak::jobs() const {
    QVariantMap out;
    if (m_busy && !m_now.ref.isEmpty()) out.insert(idOf(m_now.ref), QVariantMap{{"action", m_now.action}, {"percent", m_percent}, {"stopping", m_stopping}});
    for (const Job &j : m_queue) if (!j.ref.isEmpty()) out.insert(idOf(j.ref), QVariantMap{{"action", j.action}, {"percent", -1}});
    return out;
}
void Flatpak::add(const QString &action, const QString &ref) {
    if (m_busy && m_now.ref == ref) return;
    for (const Job &j : std::as_const(m_queue)) if (j.ref == ref) return;
    m_queue.enqueue({action, ref});
    Q_EMIT jobsChanged();
    next();
}
void Flatpak::next() {
    if (m_busy || m_queue.isEmpty()) return;
    m_now = m_queue.dequeue();
    m_busy = true;
    m_stopping = false;
    m_percent = 0;
    Q_EMIT jobsChanged();
    Q_EMIT doRun(m_now.action, m_now.ref);
}
void Flatpak::cancel(const QString &ref) {
    for (int i = 0; i < m_queue.size(); ++i) if (m_queue[i].ref == ref) { m_queue.removeAt(i); Q_EMIT jobsChanged(); return; }
    if (m_busy && m_now.ref == ref) { m_stopping = true; m_worker->cancel(); Q_EMIT jobsChanged(); }
}
void Flatpak::open(const QString &id) { QProcess::startDetached(QStringLiteral("flatpak"), {QStringLiteral("run"), QStringLiteral("--user"), id}); }
void Flatpak::details(const QString &ref) { Q_EMIT doDetails(ref); }
