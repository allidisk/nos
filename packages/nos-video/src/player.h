#pragma once
#include <MpvAbstractItem>
#include <QVariant>

// libmpv, with only what the player needs.
class Player : public MpvAbstractItem {
    Q_OBJECT
    Q_PROPERTY(double position MEMBER m_position NOTIFY positionChanged)
    Q_PROPERTY(double duration MEMBER m_duration NOTIFY durationChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(bool ended MEMBER m_ended NOTIFY endedChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool muted READ muted WRITE setMuted NOTIFY volumeChanged)
    Q_PROPERTY(double speed READ speed WRITE setSpeed NOTIFY speedChanged)
    Q_PROPERTY(bool repeat READ repeat WRITE setRepeat NOTIFY speedChanged)
    Q_PROPERTY(QString file READ file WRITE setFile NOTIFY fileChanged)
    Q_PROPERTY(bool loaded MEMBER m_loaded NOTIFY fileChanged)
    Q_PROPERTY(bool hasPicture MEMBER m_hasPicture NOTIFY tracksChanged)
    Q_PROPERTY(QVariantList sounds READ sounds NOTIFY tracksChanged)
    Q_PROPERTY(QVariantList captions READ captions NOTIFY tracksChanged)
public:
    explicit Player(QQuickItem *parent = nullptr);
    ~Player() override;
    bool paused() const { return m_paused; }
    void setPaused(bool v);
    double volume() const { return m_volume; }
    void setVolume(double v);
    bool muted() const { return m_muted; }
    void setMuted(bool v);
    double speed() const { return m_speed; }
    void setSpeed(double v);
    bool repeat() const { return m_repeat; }
    void setRepeat(bool v);
    QString file() const { return m_file; }
    void setFile(const QString &f);
    QVariantList sounds() const { return tracks(QStringLiteral("audio")); }
    QVariantList captions() const { return tracks(QStringLiteral("sub")); }

    Q_INVOKABLE void startAt(double seconds) { m_startAt = seconds; }
    Q_INVOKABLE void seekTo(double seconds, bool exact = true);
    Q_INVOKABLE void skip(double seconds);
    Q_INVOKABLE void frame(int by);
    Q_INVOKABLE void pickSound(int id);
    Q_INVOKABLE void pickCaption(int id);       // 0 for none
    Q_INVOKABLE bool addCaption(const QString &path);
    Q_INVOKABLE QString snapshot();             // where it went, or nothing
    Q_INVOKABLE void stop();

Q_SIGNALS:
    void positionChanged();
    void durationChanged();
    void pausedChanged();
    void endedChanged();
    void volumeChanged();
    void speedChanged();
    void fileChanged();
    void tracksChanged();
    void failed();

private:
    void onProperty(const QString &name, const QVariant &value);
    QVariantList tracks(const QString &kind) const;
    void load();
    void keepAwake(bool on);
    void updateAwake() { keepAwake(m_loaded && !m_paused && !m_ended); }
    double m_position = 0, m_duration = 0, m_volume = 100, m_speed = 1, m_startAt = 0;
    bool m_paused = false, m_ended = false, m_muted = false, m_repeat = false, m_loaded = false, m_hasPicture = false, m_ready = false;
    QString m_file;
    QVariantList m_tracks;
    bool m_awake = false;
};
