// libsecret comes before Qt: GLib has a member called "signals", which Qt turns into a keyword.
#include <libsecret/secret.h>
#include "keyring.h"

namespace {
const SecretSchema *schema() {
    static const SecretSchema s = {"org.nos.Fae", SECRET_SCHEMA_NONE, {{"what", SECRET_SCHEMA_ATTRIBUTE_STRING}, {nullptr, SecretSchemaAttributeType(0)}},
                                   0, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr};
    return &s;
}
using Loaded = std::function<void(bool, QString)>;
using Done = std::function<void(bool)>;
}

void Keyring::load(Loaded done) {
    secret_password_lookup(schema(), nullptr, [](GObject *, GAsyncResult *r, gpointer p) {
        auto *done = static_cast<Loaded *>(p);
        GError *e = nullptr;
        gchar *got = secret_password_lookup_finish(r, &e);
        const bool ok = !e;
        if (e) g_error_free(e);
        const QString key = QString::fromUtf8(got ? got : "");
        secret_password_free(got);
        (*done)(ok, key);
        delete done;
    }, new Loaded(std::move(done)), "what", "api-key", nullptr);
}

void Keyring::save(const QString &key, Done done) {
    const QByteArray raw = key.toUtf8();
    secret_password_store(schema(), SECRET_COLLECTION_DEFAULT, "Fae: Anthropic API key", raw.constData(), nullptr, [](GObject *, GAsyncResult *r, gpointer p) {
        auto *done = static_cast<Done *>(p);
        GError *e = nullptr;
        const bool ok = secret_password_store_finish(r, &e) && !e;
        if (e) g_error_free(e);
        (*done)(ok);
        delete done;
    }, new Done(std::move(done)), "what", "api-key", nullptr);
}

void Keyring::forget(Done done) {
    secret_password_clear(schema(), nullptr, [](GObject *, GAsyncResult *r, gpointer p) {
        auto *done = static_cast<Done *>(p);
        GError *e = nullptr;
        secret_password_clear_finish(r, &e);
        const bool ok = !e;
        if (e) g_error_free(e);
        (*done)(ok);
        delete done;
    }, new Done(std::move(done)), "what", "api-key", nullptr);
}
