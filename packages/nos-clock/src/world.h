#pragma once
#include <QObject>
#include <QProcess>
#include <QSettings>
#include <QStringList>
#include <QVariant>

// The time in other places, and the few other things the windows need.
class World : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList places READ places NOTIFY placesChanged)     // "City|Zone"
    Q_PROPERTY(QString here READ here NOTIFY hereChanged)
    Q_PROPERTY(bool silent READ silent NOTIFY silentChanged)            // the sound is off or all the way down
    Q_PROPERTY(QString trying READ trying NOTIFY tryingChanged)         // the tune being tried
public:
    explicit World(QObject *parent = nullptr);
    ~World() override;
    QStringList places() const { return m_places; }
    QString here() const;
    bool silent() const { return m_silent; }
    QString trying() const { return m_trying; }
    Q_INVOKABLE QVariantList find(const QString &text) const;
    Q_INVOKABLE bool add(const QString &place);
    Q_INVOKABLE void remove(const QString &place);
    Q_INVOKABLE void move(int from, int to);
    Q_INVOKABLE QVariantMap look(const QString &place, double when) const;
    Q_INVOKABLE void checkSound();
    Q_INVOKABLE void tryTune(const QString &tune);   // again, or empty, to stop
Q_SIGNALS:
    void placesChanged();
    void hereChanged();
    void silentChanged();
    void tryingChanged();
private Q_SLOTS:
    void zoneMoved();
private:
    struct Place { QString city, country, zone; };
    void save();
    QList<Place> m_all;
    QStringList m_places;
    QSettings m_set;
    QProcess m_try, m_ask;
    QString m_trying;
    bool m_silent = false;
};
