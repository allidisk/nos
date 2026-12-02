#pragma once
#include <QFileSystemWatcher>
#include <QObject>
#include <QRectF>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <atomic>
#include <memory>
#include <poppler-qt6.h>

// The open document: its pages, words, links and where they lead.
class Book : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString path READ path NOTIFY changed)
    Q_PROPERTY(QString name READ name NOTIFY changed)
    Q_PROPERTY(QString folder READ folder NOTIFY changed)
    Q_PROPERTY(bool open READ isOpen NOTIFY changed)
    Q_PROPERTY(bool locked READ locked NOTIFY changed)           // asks for a password
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(int round READ round NOTIFY changed)              // a new number for each opening
    Q_PROPERTY(QVariantList sizes READ sizes NOTIFY changed)     // in points
    Q_PROPERTY(QVariantList outline READ outline NOTIFY changed) // title, page, depth
    Q_PROPERTY(QVariantList hits READ hits NOTIFY hitsChanged)   // page, x, y, width, height
    Q_PROPERTY(bool searching READ searching NOTIFY hitsChanged)
    Q_PROPERTY(QVariantList recent READ recent NOTIFY recentChanged)
public:
    explicit Book(QObject *parent = nullptr);
    ~Book() override;
    QString path() const { return m_path; }
    QString name() const;
    QString folder() const;
    bool isOpen() const { return m_doc && !m_locked; }
    bool locked() const { return m_locked; }
    int count() const { return int(m_sizes.size()); }
    int round() const { return m_round; }
    QVariantList sizes() const { return m_sizes; }
    QVariantList outline() const { return m_outline; }
    QVariantList hits() const { return m_hits; }
    bool searching() const { return m_searching; }
    QVariantList recent() const;

    Q_INVOKABLE QString load(const QString &path);               // what went wrong, or nothing
    Q_INVOKABLE bool unlock(const QString &password);
    Q_INVOKABLE QVariantList links(int page);                    // x, y, width, height, page or url
    Q_INVOKABLE QVariantMap choose(int page, qreal x0, qreal y0, qreal x1, qreal y1);   // rects, text. Outside the page counts as its start or end.
    Q_INVOKABLE QVariantMap word(int page, qreal x, qreal y);    // the one under the pointer: x0, y0, x1, y1
    Q_INVOKABLE bool overText(int page, qreal x, qreal y);
    Q_INVOKABLE void search(const QString &text, bool exact);
    Q_INVOKABLE void copy(const QString &text) const;
    Q_INVOKABLE QVariant setting(const QString &name, const QVariant &otherwise) const;
    Q_INVOKABLE void setSetting(const QString &name, const QVariant &value);
    Q_INVOKABLE QVariantMap place() const;                       // where reading stopped last time
    Q_INVOKABLE void setPlace(const QVariantMap &p);
    Q_INVOKABLE QString local(const QUrl &u) const { return u.toLocalFile(); }
    Q_INVOKABLE void go(const QString &url) const;               // in the browser
    Q_INVOKABLE void forgetRecent();
Q_SIGNALS:
    void changed();
    void reloaded();
    void hitsChanged();
    void recentChanged();
private:
    struct Letter { QRectF box; int word; };
    struct Words { QStringList text; QList<bool> space; QList<int> line; QList<Letter> letters; QList<int> first; };
    const Words &words(int page);
    int nearest(const Words &w, QPointF p) const;                // a letter, or -1
    void fill();
    void note();
    void watch();
    QString key() const;
    std::unique_ptr<Poppler::Document> m_doc;
    QString m_path;
    QByteArray m_password;
    bool m_locked = false, m_searching = false;
    int m_round = 0;
    QVariantList m_sizes, m_outline, m_hits;
    QHash<int, Words> m_words;
    std::shared_ptr<std::atomic_bool> m_stop;
    QFileSystemWatcher m_watch;
    QTimer m_soon;
    qint64 m_stamp = 0;
};
