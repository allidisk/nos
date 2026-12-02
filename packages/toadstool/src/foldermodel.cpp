#include "foldermodel.h"
#include <KDirLister>
#include <KDirModel>
#include <KIO/Global>
#include <KIO/Job>
#include <QDateTime>
#include <QDir>
#include <QLocale>
#include <QMimeType>

FolderModel::FolderModel(QObject *parent) : QSortFilterProxyModel(parent), m_dir(new KDirModel(this)) {
    auto *lister = new KDirLister(m_dir);
    lister->setAutoErrorHandlingEnabled(false); // we show errors ourselves
    m_dir->setDirLister(lister);
    m_collator.setNumericMode(true);
    m_collator.setCaseSensitivity(Qt::CaseInsensitive);
    setDynamicSortFilter(true);
    setSourceModel(m_dir);
    sort(0);
    connect(lister, &KCoreDirLister::started, this, [this] { m_loading = true; m_error.clear(); Q_EMIT loadingChanged(); });
    connect(lister, &KCoreDirLister::completed, this, [this] { m_loading = false; Q_EMIT loadingChanged(); Q_EMIT countChanged(); });
    connect(lister, &KCoreDirLister::jobError, this, [this](KIO::Job *job) { m_loading = false; m_error = job->errorString(); Q_EMIT loadingChanged(); });
    connect(this, &QAbstractItemModel::rowsInserted, this, &FolderModel::countChanged);
    connect(this, &QAbstractItemModel::rowsRemoved, this, [this] { Q_EMIT countChanged(); Q_EMIT selectionChanged(); });
    connect(this, &QAbstractItemModel::modelReset, this, [this] { Q_EMIT countChanged(); Q_EMIT selectionChanged(); });
}

void FolderModel::setUrl(const QUrl &raw) {
    QUrl url = raw.adjusted(QUrl::NormalizePathSegments);
    if (url.path().isEmpty()) url.setPath(QStringLiteral("/"));
    if (url == m_url) return;
    m_url = url;
    m_selected.clear();
    m_query.clear();
    m_error.clear();
    m_dir->openUrl(url);
    invalidateFilter();
    Q_EMIT urlChanged();
    Q_EMIT optionsChanged();
    Q_EMIT selectionChanged();
}
void FolderModel::reload() { m_dir->openUrl(m_url, KDirModel::Reload); }

QString FolderModel::title() const {
    if (isTrash()) return m_url.path().size() > 1 ? m_url.fileName() : QStringLiteral("Trash");
    if (m_url.isLocalFile()) {
        const QString p = QDir::cleanPath(m_url.toLocalFile());
        if (p == QDir::homePath()) return QStringLiteral("Home");
        if (p == QLatin1String("/")) return QStringLiteral("This computer");
    }
    return m_url.fileName();
}
QVariantList FolderModel::crumbs() const {
    QVariantList out;
    auto add = [&](const QString &name, const QUrl &u) { out.prepend(QVariantMap{{"name", name}, {"url", u}}); };
    if (isTrash()) { add(title(), m_url); return out; }
    if (!m_url.isLocalFile()) { add(m_url.toDisplayString(), m_url); return out; }
    QString p = QDir::cleanPath(m_url.toLocalFile());
    const QString home = QDir::homePath();
    for (;;) {
        if (p == home) { add(QStringLiteral("Home"), QUrl::fromLocalFile(p)); break; }
        if (p == QLatin1String("/")) { add(QStringLiteral("This computer"), QUrl::fromLocalFile(p)); break; }
        add(p.section('/', -1), QUrl::fromLocalFile(p));
        p = p.section('/', 0, -2);
        if (p.isEmpty()) p = QStringLiteral("/");
    }
    return out;
}
QUrl FolderModel::parentUrl() const { return KIO::upUrl(m_url); }

bool FolderModel::showHidden() const { return m_dir->dirLister()->showHiddenFiles(); }
void FolderModel::setShowHidden(bool on) {
    if (on == showHidden()) return;
    m_dir->dirLister()->setShowHiddenFiles(on);
    m_dir->dirLister()->emitChanges();
    Q_EMIT optionsChanged();
    Q_EMIT countChanged();
}
void FolderModel::setSortBy(const QString &by) {
    if (by == m_sortBy) return;
    m_sortBy = by;
    invalidate();
    Q_EMIT optionsChanged();
}
void FolderModel::setQuery(const QString &q) {
    if (q == m_query) return;
    m_query = q;
    invalidateFilter();
    Q_EMIT optionsChanged();
    Q_EMIT countChanged();
}

KFileItem FolderModel::item(int row) const { return m_dir->itemForIndex(mapToSource(index(row, 0))); }

QString FolderModel::sizeText(qint64 bytes) { return QLocale().formattedDataSize(bytes, bytes < 1000 ? 0 : 1, QLocale::DataSizeSIFormat); }
QString FolderModel::kindOf(const KFileItem &i) {
    if (i.isDir()) return QStringLiteral("folder");
    const QMimeType m = i.currentMimeType();
    const QString n = m.name();
    if (n.startsWith(QLatin1String("image/"))) return QStringLiteral("picture");
    if (n.startsWith(QLatin1String("audio/"))) return QStringLiteral("audio");
    if (n.startsWith(QLatin1String("video/"))) return QStringLiteral("video");
    for (const char *a : {"application/zip", "application/x-tar", "application/gzip", "application/x-7z-compressed", "application/vnd.rar", "application/zstd", "application/x-xz", "application/x-cd-image", "application/x-compressed-tar", "application/x-zstd-compressed-tar", "application/x-xz-compressed-tar"})
        if (n == QLatin1String(a)) return QStringLiteral("archive");
    if (n == QLatin1String("application/x-desktop") || n.contains(QLatin1String("executable")) || n.contains(QLatin1String("appimage"))) return QStringLiteral("app");
    for (const char *c : {"text/x-csrc", "text/x-python", "application/x-shellscript", "application/json", "text/html", "application/javascript", "text/css", "text/x-qml", "application/xml"})
        if (m.inherits(QLatin1String(c))) return QStringLiteral("code");
    return QStringLiteral("doc");
}

QVariant FolderModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || role < NameRole || role > TypeRole) return QSortFilterProxyModel::data(index, role);
    const KFileItem i = item(index.row());
    if (i.isNull()) return {};
    switch (role) {
    case NameRole: return i.text();
    case UrlRole: return i.url();
    case KindRole: return kindOf(i);
    case IsDirRole: return i.isDir();
    case SizeRole: return i.isDir() ? QString() : sizeText(i.size());
    case DateRole: return QLocale().toString(i.time(KFileItem::ModificationTime), QLocale::ShortFormat);
    case ThumbRole: {
        // Only local pictures of a sane size; QML loads them off the main thread.
        const QUrl u = i.mostLocalUrl();
        return u.isLocalFile() && kindOf(i) == QLatin1String("picture") && i.size() < 40 * 1024 * 1024 ? QVariant(u) : QVariant(QUrl());
    }
    case SelectedRole: return m_selected.contains(i.url());
    case HiddenRole: return i.isHidden();
    case TypeRole: return i.isDir() ? QStringLiteral("Folder") : i.mimeComment();
    }
    return {};
}
QHash<int, QByteArray> FolderModel::roleNames() const {
    return {{NameRole, "name"}, {UrlRole, "url"}, {KindRole, "kind"}, {IsDirRole, "isDir"}, {SizeRole, "sizeText"}, {DateRole, "dateText"},
            {ThumbRole, "thumb"}, {SelectedRole, "selected"}, {HiddenRole, "isHidden"}, {TypeRole, "typeText"}};
}

bool FolderModel::lessThan(const QModelIndex &l, const QModelIndex &r) const {
    const KFileItem a = m_dir->itemForIndex(l), b = m_dir->itemForIndex(r);
    if (a.isDir() != b.isDir()) return a.isDir();
    if (m_sortBy == QLatin1String("size") && !a.isDir() && a.size() != b.size()) return a.size() > b.size();
    if (m_sortBy == QLatin1String("date")) {
        const auto x = a.time(KFileItem::ModificationTime), y = b.time(KFileItem::ModificationTime);
        if (x != y) return x > y;
    }
    if (m_sortBy == QLatin1String("kind")) {
        const int c = kindOf(a).compare(kindOf(b));
        if (c) return c < 0;
    }
    const int c = m_collator.compare(a.text(), b.text());
    return c ? c < 0 : a.url().toString() < b.url().toString();
}
bool FolderModel::filterAcceptsRow(int row, const QModelIndex &parent) const {
    if (parent.isValid()) return false; // one level only
    return m_query.isEmpty() || m_dir->itemForIndex(m_dir->index(row, 0)).text().contains(m_query, Qt::CaseInsensitive);
}

// ---------- selection
void FolderModel::touch() {
    if (rowCount()) Q_EMIT dataChanged(index(0, 0), index(rowCount() - 1, 0), {SelectedRole});
    Q_EMIT selectionChanged();
}
QList<QUrl> FolderModel::selectedUrls() const {
    // Only what is really still here, in display order.
    QList<QUrl> out;
    if (m_selected.isEmpty()) return out;
    for (int r = 0; r < rowCount(); ++r) {
        const QUrl u = item(r).url();
        if (m_selected.contains(u)) out << u;
    }
    return out;
}
void FolderModel::select(int row, bool keep, bool toggle) {
    const QUrl u = urlAt(row);
    if (toggle && m_selected.contains(u)) m_selected.remove(u);
    else {
        if (!keep && !toggle) m_selected.clear();
        if (!u.isEmpty()) m_selected.insert(u);
    }
    touch();
}
void FolderModel::selectRange(int from, int to) {
    m_selected.clear();
    for (int r = qMax(0, qMin(from, to)); r <= qMin(rowCount() - 1, qMax(from, to)); ++r) m_selected.insert(urlAt(r));
    touch();
}
void FolderModel::selectRows(const QList<int> &rows) {
    m_selected.clear();
    for (int r : rows) if (r >= 0 && r < rowCount()) m_selected.insert(urlAt(r));
    touch();
}
void FolderModel::selectAll() { selectRange(0, rowCount() - 1); }
void FolderModel::clearSelection() { if (m_selected.isEmpty()) return; m_selected.clear(); touch(); }
bool FolderModel::isSelected(int row) const { return m_selected.contains(urlAt(row)); }
QUrl FolderModel::urlAt(int row) const { return row >= 0 && row < rowCount() ? item(row).url() : QUrl(); }
bool FolderModel::isDirAt(int row) const { return row >= 0 && row < rowCount() && item(row).isDir(); }
int FolderModel::rowOf(const QUrl &u) const {
    for (int r = 0; r < rowCount(); ++r) if (item(r).url() == u) return r;
    return -1;
}
