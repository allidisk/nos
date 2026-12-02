#pragma once
#include <QImage>
#include <QObject>
#include <QSize>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

struct pw_thread_loop;
struct pw_stream;

// Turns a PipeWire picture, and optionally what is heard, into a video file.
// Written as .mkv while it runs, which survives a crash; made into .mp4 at the end.
class Film : public QObject {
    Q_OBJECT
public:
    struct Want { quint32 node = 0; int fps = 30; bool sound = false, mic = false; QString file; QSize size; };   // file: where the .mp4 goes
    explicit Film(QObject *parent = nullptr);
    ~Film() override;
    bool start(const Want &want);
    void stop();
    bool running() const { return m_thread.joinable(); }
    static bool finish(const QString &mkv, const QString &mp4);   // also for ones left behind by a crash
    static QString partFor(const QString &mp4);

    // For the PipeWire callbacks
    struct Heard {
        std::mutex lock;
        std::vector<float> ring;          // stereo
        size_t read = 0, held = 0;        // floats
        qint64 taken = 0;                 // stereo samples handed on
        bool dry = true;
        pw_stream *stream = nullptr;
        Film *film = nullptr;
    };
    void picture();
    void format(const void *param);
    void hear(Heard *h);
Q_SIGNALS:
    void began();
    void ended(const QString &file, const QString &error, const QImage &first);   // file is empty if there is nothing to keep
private:
    using Clock = std::chrono::steady_clock;
    void work();
    QString encode(QImage *first, qint64 *frames);
    qint64 heardBy(Clock::time_point t) const { return std::chrono::duration_cast<std::chrono::microseconds>(t - m_start).count() * 48 / 1000; }
    bool listen(Heard *h, bool sink);
    Want m_want;
    std::thread m_thread;
    std::atomic_bool m_stop = false, m_rolling = false, m_lost = false;
    pw_thread_loop *m_loop = nullptr;
    pw_stream *m_video = nullptr;
    std::mutex m_lock;
    std::condition_variable m_wake;
    std::vector<uint8_t> m_frame;
    QSize m_size;                         // of m_frame
    int m_stride = 0, m_format = 0;
    QSize m_nextSize;                     // PipeWire's thread only
    int m_nextFormat = 0;
    quint64 m_serial = 0;
    Clock::time_point m_start;
    Heard m_sound, m_mic;
};
