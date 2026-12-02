#pragma once
#include <QDate>
#include <QObject>
#include <QVariant>
#include <QVector>

// Everything on the calendar, kept in one iCalendar file on this computer.
// A standard file means another calendar can read it later, and online accounts can be added on top.
class Events : public QObject {
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    struct Event {
        QString uid, title, notes, repeat;  // repeat: "", "day", "week", "month" or "year"
        QDate day;                          // the first day
        int days = 1;                       // how many days it covers
        bool allDay = true;
        int start = 0, end = 0;             // minutes after midnight, when not all day
        int color = 0;
    };
    explicit Events(QObject *parent = nullptr);
    int revision() const { return m_revision; }

    Q_INVOKABLE QVariantList on(int y, int m, int d) const;       // what happens that day, in order
    Q_INVOKABLE QVariantList marks(int y, int m) const;           // per day of that month: up to 3 colors
    Q_INVOKABLE QString save(const QVariantMap &e);               // new when it has no uid; gives back the uid
    Q_INVOKABLE QVariantMap remove(const QString &uid);           // gives back what was removed, so it can return
    Q_INVOKABLE int import(const QString &path);                  // how many came in; -1 when it isn't a calendar
    Q_INVOKABLE QString exportTo(const QString &path) const;      // empty, or what went wrong
    Q_INVOKABLE QString documents() const;

Q_SIGNALS:
    void changed();

private:
    bool happens(const Event &e, QDate d) const;
    QVariantMap toMap(const Event &e) const;
    void load();
    void write();
    void touch();
    static QVector<Event> parse(const QByteArray &data, bool *ok);
    static QByteArray serialize(const QVector<Event> &list);

    QVector<Event> m_list;
    QString m_file;
    int m_revision = 0;
};
