#pragma once
#include <AppStreamQt/pool.h>
#include <QHash>
#include <QNetworkAccessManager>
#include <QObject>
#include <QVariant>
#include <memory>

// Flathub's catalog, kept on this computer. Searching it sends nothing anywhere.
// Only the "popular" lists are asked from flathub.org, and those requests say nothing about you.
class Catalog : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(int count READ count NOTIFY readyChanged)
    Q_PROPERTY(QVariantList popular READ popular NOTIFY listsChanged)
    Q_PROPERTY(QVariantList trending READ trending NOTIFY listsChanged)
    Q_PROPERTY(QVariantList fresh READ fresh NOTIFY listsChanged)
public:
    explicit Catalog(QObject *parent = nullptr);
    bool ready() const { return !m_apps.isEmpty(); }
    int count() const { return int(m_apps.size()); }
    QVariantList popular() const { return pick(m_lists.value(QStringLiteral("popular"))); }
    QVariantList trending() const { return pick(m_lists.value(QStringLiteral("trending"))); }
    QVariantList fresh() const { return pick(m_lists.value(QStringLiteral("recently-updated"))); }

    Q_INVOKABLE void load(const QString &dir);
    Q_INVOKABLE QVariantList search(const QString &text) const;
    Q_INVOKABLE QVariantList inCategory(const QStringList &categories) const;
    Q_INVOKABLE QVariantMap brief(const QString &id) const;   // enough for a card
    Q_INVOKABLE QVariantMap full(const QString &id) const;    // everything for the app's own page

Q_SIGNALS:
    void readyChanged();
    void listsChanged();

private:
    struct App { QString id, ref, name, summary, developer, icon, license; QStringList categories, keywords; bool verified = false, free = false; int rank = 1 << 20; };
    QVariantMap card(const App &a) const;
    QVariantList pick(const QStringList &ids) const;
    void fetchList(const QString &name);
    QString cacheFile(const QString &name) const;
    void useList(const QString &name, const QByteArray &json);
    std::unique_ptr<AppStream::Pool> m_pool;
    QString m_dir;
    QHash<QString, App> m_apps;
    QHash<QString, QStringList> m_lists;
    QNetworkAccessManager m_net;
};
