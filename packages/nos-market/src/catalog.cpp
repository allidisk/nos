#include "catalog.h"
#include <AppStreamQt/bundle.h>
#include <AppStreamQt/component.h>
#include <AppStreamQt/developer.h>
#include <AppStreamQt/icon.h>
#include <AppStreamQt/image.h>
#include <AppStreamQt/release.h>
#include <AppStreamQt/screenshot.h>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>

Catalog::Catalog(QObject *parent) : QObject(parent) {
    m_net.setTransferTimeout(20000);
    for (const char *n : {"popular", "trending", "recently-updated"}) fetchList(QString::fromLatin1(n));
}

void Catalog::load(const QString &dir) {
    m_dir = dir;
    auto pool = std::make_unique<AppStream::Pool>();
    pool->setLoadStdDataLocations(false);
    pool->setFlags(AppStream::Pool::FlagNone);
    pool->resetExtraDataLocations();
    pool->addExtraDataLocation(dir, AppStream::Metadata::FormatStyleCatalog);
    auto *raw = pool.get();
    connect(raw, &AppStream::Pool::loadFinished, this, [this, raw](bool ok) {
        if (raw != m_pool.get()) return; // replaced by a newer load
        if (!ok) qWarning("catalog: %s", qPrintable(raw->lastError()));
        m_apps.clear();
        const auto all = raw->components();
        for (const AppStream::Component &c : all.toList()) {
            const QString ref = c.bundle(AppStream::Bundle::KindFlatpak).id();
            if (!ref.startsWith(QLatin1String("app/")) || c.name().isEmpty()) continue;
            App a;
            a.id = ref.section('/', 1, 1);
            a.ref = ref;
            a.name = c.name();
            a.summary = c.summary();
            a.developer = c.developer().name();
            a.categories = c.categories();
            a.keywords = c.keywords();
            a.license = c.projectLicense();
            a.free = !a.license.isEmpty() && !a.license.contains(QLatin1String("proprietary"), Qt::CaseInsensitive) && !a.license.startsWith(QLatin1String("LicenseRef"));
            a.verified = c.customValue(QStringLiteral("flathub::verification::verified")) == QLatin1String("true");
            // Icons come with the catalog.
            for (const char *s : {"128x128", "64x64"}) {
                for (const QString &n : {a.id, c.id(), a.id + QStringLiteral(".desktop")}) {
                    const QString p = m_dir + QStringLiteral("/icons/") + QLatin1String(s) + '/' + n + QStringLiteral(".png");
                    if (a.icon.isEmpty() && QFile::exists(p)) a.icon = QUrl::fromLocalFile(p).toString();
                }
            }
            m_apps.insert(a.id, a);
        }
        for (const QString &list : {QStringLiteral("popular")}) { int i = 0; for (const QString &id : m_lists.value(list)) { auto it = m_apps.find(id); if (it != m_apps.end()) it->rank = i; ++i; } }
        Q_EMIT readyChanged();
        Q_EMIT listsChanged();
    });
    m_pool = std::move(pool);
    m_pool->loadAsync();
}

QVariantMap Catalog::card(const App &a) const {
    return {{"id", a.id}, {"ref", a.ref}, {"name", a.name}, {"summary", a.summary}, {"developer", a.developer}, {"icon", a.icon}, {"verified", a.verified}};
}
QVariantList Catalog::pick(const QStringList &ids) const {
    QVariantList out;
    for (const QString &id : ids) { auto it = m_apps.constFind(id); if (it != m_apps.constEnd() && !it->icon.isEmpty()) out << card(*it); if (out.size() >= 24) break; }
    return out;
}
QVariantMap Catalog::brief(const QString &id) const { auto it = m_apps.constFind(id); return it == m_apps.constEnd() ? QVariantMap() : card(*it); }

QVariantList Catalog::search(const QString &text) const {
    const QStringList words = text.toLower().split(QRegularExpression(QStringLiteral("\\s+")), Qt::SkipEmptyParts);
    if (words.isEmpty()) return {};
    QList<std::pair<int, const App *>> hits;
    for (const App &a : m_apps) {
        const QString name = a.name.toLower(), summary = a.summary.toLower();
        int score = 0;
        for (const QString &w : words) {
            int s = 0;
            if (name == w) s = 120;
            else if (name.startsWith(w)) s = 80;
            else if (name.contains(QLatin1Char(' ') + w)) s = 60;
            else if (name.contains(w)) s = 40;
            else if (a.keywords.contains(w, Qt::CaseInsensitive)) s = 30;
            else if (summary.contains(w)) s = 18;
            else if (a.developer.toLower().contains(w) || a.id.toLower().contains(w)) s = 10;
            if (!s) { score = 0; break; } // every word must match something
            score += s;
        }
        if (!score) continue;
        if (a.verified) score += 6;
        if (a.rank < 1 << 20) score += 12;
        hits << std::pair{score, &a};
    }
    std::sort(hits.begin(), hits.end(), [](const auto &x, const auto &y) { return x.first != y.first ? x.first > y.first : x.second->name.localeAwareCompare(y.second->name) < 0; });
    QVariantList out;
    for (const auto &h : std::as_const(hits)) { out << card(*h.second); if (out.size() >= 120) break; }
    return out;
}
QVariantList Catalog::inCategory(const QStringList &cats) const {
    QList<const App *> hits;
    for (const App &a : m_apps) for (const QString &c : cats) if (a.categories.contains(c)) { hits << &a; break; }
    std::sort(hits.begin(), hits.end(), [](const App *x, const App *y) {
        if (x->rank != y->rank) return x->rank < y->rank;
        if (x->verified != y->verified) return x->verified;
        return x->name.localeAwareCompare(y->name) < 0;
    });
    QVariantList out;
    for (const App *a : std::as_const(hits)) out << card(*a);
    return out;
}

QVariantMap Catalog::full(const QString &id) const {
    auto it = m_apps.constFind(id);
    if (it == m_apps.constEnd() || !m_pool) return {};
    QVariantMap out = card(*it);
    const auto found = m_pool->componentsByBundleId(AppStream::Bundle::KindFlatpak, it->ref, false).toList();
    if (found.isEmpty()) return out;
    const AppStream::Component c = found.first();
    // Formatting only: no links, pictures or styles from the outside.
    static const QRegularExpression tags(QStringLiteral("</?(?!p\\b|ul\\b|ol\\b|li\\b|em\\b|b\\b)[^>]*>"), QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression attrs(QStringLiteral("<(p|ul|ol|li|em|b)\\s[^>]*>"), QRegularExpression::CaseInsensitiveOption);
    out["description"] = c.description().remove(tags).replace(attrs, QStringLiteral("<\\1>"));
    out["license"] = it->free ? QStringLiteral("Open source (%1)").arg(it->license) : it->license.isEmpty() || it->license.contains(QLatin1String("proprietary"), Qt::CaseInsensitive) ? QStringLiteral("Proprietary") : QStringLiteral("Its own terms");
    out["home"] = c.url(AppStream::Component::UrlKindHomepage);
    QVariantList shots;
    for (const AppStream::Screenshot &s : c.screenshotsAll()) {
        QUrl best;
        uint w = 0;
        for (const AppStream::Image &i : s.images()) if (i.url().scheme() == QLatin1String("https") && i.width() <= 1300 && i.width() >= w) { best = i.url(); w = i.width(); }
        if (best.isEmpty() && !s.images().isEmpty() && s.images().first().url().scheme() == QLatin1String("https")) best = s.images().first().url();
        if (!best.isEmpty()) shots << best;
        if (shots.size() >= 6) break;
    }
    out["shots"] = shots;
    if (const auto r = c.releasesPlain().indexSafe(0)) {
        out["version"] = r->version();
        out["released"] = QLocale().toString(r->timestamp().date(), QLocale::ShortFormat);
    }
    return out;
}

// ---------- lists from flathub.org, remembered for offline use
QString Catalog::cacheFile(const QString &name) const { return QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + '/' + name + QStringLiteral(".json"); }
void Catalog::useList(const QString &name, const QByteArray &json) {
    QStringList ids;
    const auto hits = QJsonDocument::fromJson(json).object().value(QStringLiteral("hits")).toArray();
    for (const auto &h : hits) { const QString id = h.toObject().value(QStringLiteral("app_id")).toString(); if (!id.isEmpty()) ids << id; }
    if (ids.isEmpty()) return;
    m_lists[name] = ids;
    if (name == QLatin1String("popular")) { int i = 0; for (const QString &id : std::as_const(ids)) { auto it = m_apps.find(id); if (it != m_apps.end()) it->rank = i; ++i; } }
    Q_EMIT listsChanged();
}
void Catalog::fetchList(const QString &name) {
    QFile f(cacheFile(name));
    if (f.open(QIODevice::ReadOnly)) useList(name, f.readAll());
    if (QFileInfo(f).lastModified().secsTo(QDateTime::currentDateTime()) < 12 * 3600 && m_lists.contains(name)) return;
    QNetworkRequest req(QUrl(QStringLiteral("https://flathub.org/api/v2/collection/%1?page=1&per_page=40").arg(name)));
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("nos-market"));
    auto *r = m_net.get(req);
    connect(r, &QNetworkReply::finished, this, [this, r, name] {
        r->deleteLater();
        if (r->error() != QNetworkReply::NoError || r->bytesAvailable() > 4 * 1024 * 1024) return;
        const QByteArray json = r->readAll();
        useList(name, json);
        if (!m_lists.contains(name)) return;
        QDir().mkpath(QFileInfo(cacheFile(name)).path());
        QSaveFile s(cacheFile(name));
        if (s.open(QIODevice::WriteOnly)) { s.write(json); s.commit(); }
    });
}
