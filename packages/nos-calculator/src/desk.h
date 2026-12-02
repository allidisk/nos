#pragma once
#include "sums.h"
#include <QObject>
#include <QVariant>

// What the window works with.
class Desk : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool degrees READ degrees WRITE setDegrees NOTIFY changed)
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)     // sum, answer, plain
    Q_PROPERTY(QVariantList kinds READ kinds CONSTANT)                      // name, glyph, units
    Q_PROPERTY(QString point READ point CONSTANT)
public:
    explicit Desk(QObject *parent = nullptr);
    bool degrees() const { return m_degrees; }
    void setDegrees(bool d);
    QVariantList history() const { return m_history; }
    QVariantList kinds() const;
    QString point() const { return QString(m_point); }
    Q_INVOKABLE QVariantMap look(const QString &sum) const;                 // answer, error, unfinished
    Q_INVOKABLE QVariantMap finish(const QString &sum);                     // also remembers it. plain: what to go on with
    Q_INVOKABLE void use(int index);                                        // an old answer, in full
    Q_INVOKABLE void clearHistory();
    Q_INVOKABLE QString tidy(const QString &typed) const;                   // * becomes ×, and so on. Never changes the length.
    Q_INVOKABLE QString convert(const QString &amount, int kind, int from, int to) const;   // what it shows, or nothing
    Q_INVOKABLE QString inBase(const QString &digits, int from, int to) const;
    Q_INVOKABLE void copy(const QString &text) const;
    Q_INVOKABLE QVariant setting(const QString &name, const QVariant &otherwise) const;
    Q_INVOKABLE void setSetting(const QString &name, const QVariant &value);
Q_SIGNALS:
    void changed();
    void historyChanged();
private:
    bool m_degrees = true;
    QChar m_point = u'.', m_group = u',';
    sums::Known m_last;
    QVariantList m_history;
};
