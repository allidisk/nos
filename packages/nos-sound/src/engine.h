#pragma once
#include "effects.h"
#include <QFile>
#include <QObject>
#include <QTimer>
#include <QVariant>
#include <atomic>
#include <condition_variable>
#include <mutex>
#include <thread>

struct pw_thread_loop;
struct pw_stream;

// Plays one file after another: decode, effects, PipeWire.
class Engine : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString file READ file NOTIFY fileChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY positionChanged)
    Q_PROPERTY(double speed READ speed WRITE setSpeed NOTIFY moodChanged)
    Q_PROPERTY(double pitch READ pitch WRITE setPitch NOTIFY moodChanged)
    Q_PROPERTY(int flavor READ flavor WRITE setFlavor NOTIFY moodChanged)
    Q_PROPERTY(bool backwards READ backwards WRITE setBackwards NOTIFY moodChanged)
    Q_PROPERTY(bool plain READ plain NOTIFY moodChanged)
    Q_PROPERTY(QStringList flavors READ flavors CONSTANT)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY watchingChanged)   // somebody is looking at the visuals
    Q_PROPERTY(QList<qreal> bands MEMBER m_bands NOTIFY heard)
    Q_PROPERTY(QList<qreal> wave MEMBER m_wave NOTIFY heard)
    Q_PROPERTY(double beat MEMBER m_beat NOTIFY heard)
public:
    explicit Engine(QObject *parent = nullptr);
    ~Engine() override;

    QString file() const { return m_file; }
    bool playing() const { return m_playing; }
    double position() const;
    double duration() const { return m_duration; }
    double speed() const { return m_speed; }
    double pitch() const { return m_pitch; }
    int flavor() const { return m_flavor; }
    bool backwards() const { return m_backwards; }
    bool plain() const { return m_speed == 1 && m_pitch == 0 && m_flavor == 0 && !m_backwards; }
    QStringList flavors() const;
    double volume() const { return m_volume; }
    bool watching() const { return m_watching; }
    void setSpeed(double v);
    void setPitch(double v);
    void setFlavor(int v);
    void setBackwards(bool v);
    void setVolume(double v);
    void setWatching(bool v);

    void open(const QString &path);       // and start
    void setFollowing(const QString &path);   // what comes after, so there is no gap
    Q_INVOKABLE void setPlaying(bool on);
    Q_INVOKABLE void seek(double seconds);
    Q_INVOKABLE void stop();
    void rewind();                        // paused, back where it began
    Q_INVOKABLE void calm();              // back to plain
    // A copy of a file with the effects in it. Runs elsewhere; rendered() says how it went.
    void render(const QString &from, const QString &to);

    void fill(float *out, int frames);    // PipeWire's thread

Q_SIGNALS:
    void fileChanged();
    void playingChanged();
    void positionChanged();
    void moodChanged();
    void volumeChanged();
    void watchingChanged();
    void heard();
    void sought();
    void advanced(const QString &path);   // moved on to the following one by itself
    void finished();
    void failed(const QString &path);
    void noSound();
    void rendered(const QString &path, const QString &error);

private:
    void work();
    void look();
    Mood mood() const { return {m_speed, m_pitch, m_flavor}; }
    // Shared with the worker
    std::thread m_thread;
    std::mutex m_lock;
    std::condition_variable m_wake;
    QString m_openNext, m_following;      // under m_lock
    bool m_doOpen = false, m_doStop = false;
    double m_doSeek = -1;
    std::atomic_bool m_quit = false, m_playing = false, m_backwards = false;
    std::atomic<double> m_speed = 1, m_pitch = 0, m_volume = 0.8, m_duration = 0, m_made = 0;   // m_made: how far the worker is, in the file
    std::atomic_int m_flavor = 0;
    // Finished sound waiting to be played
    mutable std::mutex m_ringLock;
    std::vector<float> m_ring;
    size_t m_read = 0, m_held = 0;        // floats
    float m_gain = 0;
    // For the visuals
    std::vector<std::atomic<float>> m_past;
    std::atomic_uint m_pastAt = 0;
    // This side
    QString m_file;
    bool m_watching = false;
    QList<qreal> m_bands, m_wave;
    double m_beat = 0;
    QTimer m_tick, m_rest;
    pw_thread_loop *m_loop = nullptr;
    pw_stream *m_stream = nullptr;
};

// The microphone, into a file.
class Recorder : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool recording READ recording NOTIFY changed)
    Q_PROPERTY(double seconds READ seconds NOTIFY tick)
    Q_PROPERTY(double level MEMBER m_level NOTIFY tick)
public:
    explicit Recorder(QObject *parent = nullptr);
    ~Recorder() override;
    bool recording() const { return m_file.isOpen(); }
    QString path() const { return m_file.isOpen() ? m_file.fileName() : QString(); }
    double seconds() const { return double(m_frames) / Rate48; }
    Q_INVOKABLE bool start();
    Q_INVOKABLE QString stop();           // the file, or nothing if nothing was heard
    void take(const float *in, int frames);
Q_SIGNALS:
    void changed();
    void tick();
    void ended(const QString &path);      // stopped by itself
private:
    static constexpr int Rate48 = 48000;
    void drain();
    void header();
    QFile m_file;
    qint64 m_frames = 0;
    double m_level = 0;
    std::mutex m_lock;
    std::vector<float> m_in;
    QTimer m_timer;
    pw_thread_loop *m_loop = nullptr;
    pw_stream *m_stream = nullptr;
};

QString freeName(const QString &dir, const QString &base, const QString &ext);
