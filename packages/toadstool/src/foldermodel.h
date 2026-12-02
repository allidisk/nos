#pragma once
#include <KFileItem>
#include <QCollator>
#include <QSet>
#include <QSortFilterProxyModel>
#include <QUrl>

class KDirModel;

// One folder: sorted, filtered, live-updating, with the selection built in.
class FolderModel : public QSortFilterProxyModel {
    Q_OBJECT
    Q_PROPERTY(QUrl url READ url WRITE setUrl NOTIFY urlChanged)
    Q_PROPERTY(QString title READ title NOTIFY urlChanged)
    Q_PROPERTY(bool isTrash READ isTrash NOTIFY urlChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY optionsChanged)
    Q_PROPERTY(QString sortBy READ sortBy WRITE setSortBy NOTIFY optionsChanged)
    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY optionsChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(QString error READ error NOTIFY loadingChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int selectedCount READ selectedCount NOTIFY selectionChanged)
    Q_PROPERTY(QList<QUrl> selectedUrls READ selectedUrls NOTIFY selectionChanged)
public:
    enum Roles { NameRole = Qt::UserRole + 1, UrlRole, KindRole, IsDirRole, SizeRole, DateRole, ThumbRole, SelectedRole, HiddenRole, TypeRole };
    explicit FolderModel(QObject *parent = nullptr);

    QUrl url() const { return m_url; }
    void setUrl(const QUrl &url);
    QString title() const;
    bool isTrash() const { return m_url.scheme() == QLatin1String("trash"); }
    bool showHidden() const;
    void setShowHidden(bool on);
    QString sortBy() const { return m_sortBy; }
    void setSortBy(const QString &by);
    QString query() const { return m_query; }
    void setQuery(const QString &q);
    bool loading() const { return m_loading; }
    QString error() const { return m_error; }
    int count() const { return rowCount(); }
    int selectedCount() const { return selectedUrls().size(); }
    QList<QUrl> selectedUrls() const;

    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    Q_INVOKABLE void select(int row, bool keepOthers = false, bool toggle = false);
    Q_INVOKABLE void selectRange(int from, int to);
    Q_INVOKABLE void selectRows(const QList<int> &rows);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE bool isSelected(int row) const;
    Q_INVOKABLE int rowOf(const QUrl &url) const;
    Q_INVOKABLE QUrl urlAt(int row) const;
    Q_INVOKABLE bool isDirAt(int row) const;
    Q_INVOKABLE QVariantList crumbs() const;
    Q_INVOKABLE QUrl parentUrl() const;
    Q_INVOKABLE void reload();

    static QString sizeText(qint64 bytes);
    static QString kindOf(const KFileItem &item);

Q_SIGNALS:
    void urlChanged();
    void optionsChanged();
    void loadingChanged();
    void countChanged();
    void selectionChanged();

protected:
    bool lessThan(const QModelIndex &l, const QModelIndex &r) const override;
    bool filterAcceptsRow(int row, const QModelIndex &parent) const override;

private:
    KFileItem item(int row) const;
    void touch();
    KDirModel *m_dir;
    QCollator m_collator;
    QUrl m_url;
    QString m_sortBy = QStringLiteral("name"), m_query, m_error;
    bool m_loading = false;
    QSet<QUrl> m_selected;
};
