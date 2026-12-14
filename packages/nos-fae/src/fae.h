#pragma once
#include <QAbstractListModel>
#include <QJsonArray>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QPointer>
#include <QSettings>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

// What has been said, for the window to show. What Claude is sent is kept apart, in Fae::history.
class Talk : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ rows NOTIFY countChanged)
public:
    enum Role { Who = Qt::UserRole + 1, Words, Html, Live };
    struct Line { QString who, words, html; bool live = false; };      // who: me, fae or note
    using QAbstractListModel::QAbstractListModel;
    int rows() const { return int(lines.size()); }
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : rows(); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    void add(const QString &who, const QString &words, bool live = false);
    void rewrite(const QString &words, bool live);      // the last line
    void dropLast();
    void clear();
    const Line *last() const { return lines.isEmpty() ? nullptr : &lines.last(); }
    static QString toHtml(const QString &markdown);
signals:
    void countChanged();
private:
    QList<Line> lines;
};

// The conversation with Claude, over the Messages API (there is no official C++ library).
class Fae : public QObject {
    Q_OBJECT
    Q_PROPERTY(QAbstractListModel *talk READ talkModel CONSTANT)
    Q_PROPERTY(QVariantList models READ models CONSTANT)
    Q_PROPERTY(QString model READ model WRITE setModel NOTIFY modelChanged)
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)    // opening, nokey, checking, ready, thinking, answering
    Q_PROPERTY(QString trouble READ trouble NOTIFY troubleChanged)
    Q_PROPERTY(bool keyKept READ keyKept NOTIFY stateChanged)   // in the keyring, not only for now
    Q_PROPERTY(double cost READ cost NOTIFY costChanged)        // about, in dollars, this conversation
    Q_PROPERTY(bool standIn READ standIn CONSTANT)
public:
    explicit Fae(QObject *parent = nullptr);
    QAbstractListModel *talkModel() { return &talk; }
    QVariantList models() const;
    QString model() const { return m_model; }
    void setModel(const QString &id);
    QString state() const { return m_state; }
    QString trouble() const { return m_trouble; }
    bool keyKept() const { return m_kept; }
    double cost() const { return m_cost; }
    bool standIn() const { return m_standIn; }

    Q_INVOKABLE void useKey(const QString &typed);
    Q_INVOKABLE void forgetKey();
    Q_INVOKABLE void ask(const QString &words);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void startOver();
    Q_INVOKABLE void openLink(const QString &link);
    Q_INVOKABLE void copy(const QString &words);
signals:
    void modelChanged();
    void stateChanged();
    void troubleChanged();
    void costChanged();
    void giveBack(const QString &words);    // it never reached Claude, so back into the box it goes

private:
    void enter(const QString &state);
    void say(const QString &trouble);
    QNetworkRequest request(const QString &path) const;
    void send();
    void read();
    void event(const QJsonObject &e);
    void finished();
    void fail(int status, const QJsonObject &error);
    void count(const QJsonObject &usage);
    void settle();
    void remember(const QJsonValue &content);
    QString answer() const;

    Talk talk;
    QNetworkAccessManager net;
    QPointer<QNetworkReply> reply;
    QSettings settings;
    QTimer draw, again;
    QUrl base;
    QString key, m_model, m_state = QStringLiteral("opening"), m_trouble, asked, asking, stopReason, system;
    bool m_kept = false, m_standIn = false, complete = false;
    double m_cost = 0;
    QJsonArray history;     // only ever added to at the end: Claude checks that earlier turns are unchanged
    QMap<int, QJsonObject> blocks;
    QJsonObject usage, streamError;
    QByteArray pending;
    int tries = 0;
};
