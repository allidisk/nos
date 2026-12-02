#include "engine.h"
#include "decoder.h"
#include <QDataStream>
#include <QDateTime>
#include <QDir>
#include <QFutureWatcher>
#include <QSaveFile>
#include <QStandardPaths>
#include <QtConcurrentRun>
#include <QtEndian>
#include <algorithm>
#include <cmath>
#include <complex>
#include <pipewire/pipewire.h>
#include <spa/param/audio/format-utils.h>

using namespace Qt::StringLiterals;

static pw_stream_events eventsFor(void (*process)(void *)) { pw_stream_events e{}; e.version = PW_VERSION_STREAM_EVENTS; e.process = process; return e; }
static bool connectStream(pw_thread_loop **loop, pw_stream **stream, bool capture, int channels, const pw_stream_events *events, bool active) {
    pw_init(nullptr, nullptr);
    *loop = pw_thread_loop_new("nos-sound", nullptr);
    if (!*loop) return false;
    pw_properties *p = pw_properties_new(PW_KEY_MEDIA_TYPE, "Audio", PW_KEY_MEDIA_CATEGORY, capture ? "Capture" : "Playback", PW_KEY_MEDIA_ROLE, "Music",
                                         PW_KEY_APP_NAME, "nOS Sound", PW_KEY_APP_ICON_NAME, "org.nos.Sound", nullptr);
    *stream = pw_stream_new_simple(pw_thread_loop_get_loop(*loop), capture ? "Recording" : "Music", p, events, nullptr);
    uint8_t buf[1024];
    spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof buf);
    spa_audio_info_raw info{};
    info.format = SPA_AUDIO_FORMAT_F32;
    info.channels = uint32_t(channels);
    info.rate = Rate;
    if (channels == 2) { info.position[0] = SPA_AUDIO_CHANNEL_FL; info.position[1] = SPA_AUDIO_CHANNEL_FR; } else info.position[0] = SPA_AUDIO_CHANNEL_MONO;
    const spa_pod *params[1] = {spa_format_audio_raw_build(&b, SPA_PARAM_EnumFormat, &info)};
    const int flags = PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS | PW_STREAM_FLAG_RT_PROCESS | (active ? 0 : PW_STREAM_FLAG_INACTIVE);
    const bool ok = *stream && pw_stream_connect(*stream, capture ? PW_DIRECTION_INPUT : PW_DIRECTION_OUTPUT, PW_ID_ANY, pw_stream_flags(flags), params, 1) >= 0;
    if (ok && pw_thread_loop_start(*loop) >= 0) return true;
    if (*stream) pw_stream_destroy(*stream);
    pw_thread_loop_destroy(*loop);
    *stream = nullptr;
    *loop = nullptr;
    return false;
}
static void closeStream(pw_thread_loop **loop, pw_stream **stream) {
    if (!*loop) return;
    pw_thread_loop_stop(*loop);
    if (*stream) pw_stream_destroy(*stream);
    pw_thread_loop_destroy(*loop);
    *loop = nullptr;
    *stream = nullptr;
}

// --- Playing

static constexpr size_t RingSize = Rate / 2 * 2;      // half a second
static constexpr size_t Full = Rate / 5 * 2;          // enough to be going on with

struct Grip { Engine *engine; pw_stream *stream; };
static Grip grip;   // one engine per program
static void playCallback(void *) {
    if (!grip.stream) return;
    pw_buffer *b = pw_stream_dequeue_buffer(grip.stream);
    if (!b) return;
    spa_data &d = b->buffer->datas[0];
    if (d.data) {
        int frames = int(d.maxsize / (2 * sizeof(float)));
        if (b->requested) frames = std::min<int>(frames, int(b->requested));
        grip.engine->fill(static_cast<float *>(d.data), frames);
        d.chunk->offset = 0;
        d.chunk->stride = 2 * sizeof(float);
        d.chunk->size = uint32_t(frames) * 2 * sizeof(float);
    }
    pw_stream_queue_buffer(grip.stream, b);
}
static const pw_stream_events playEvents = eventsFor(playCallback);

Engine::Engine(QObject *parent) : QObject(parent), m_ring(RingSize), m_past(4096), m_bands(24, 0.0), m_wave(48, 0.0) {
    m_tick.setInterval(250);
    connect(&m_tick, &QTimer::timeout, this, &Engine::look);
    m_rest.setSingleShot(true);
    m_rest.setInterval(200);
    connect(&m_rest, &QTimer::timeout, this, [this] {
        if (m_playing || !m_stream) return;
        pw_thread_loop_lock(m_loop);
        pw_stream_set_active(m_stream, false);
        pw_thread_loop_unlock(m_loop);
    });
    m_thread = std::thread([this] { work(); });
}
Engine::~Engine() {
    m_quit = true;
    m_wake.notify_all();
    m_thread.join();
    closeStream(&m_loop, &m_stream);
    grip = {};
}
QStringList Engine::flavors() const { QStringList l; for (const char *f : Flavors) l << QString::fromLatin1(f); return l; }

void Engine::setSpeed(double v) { v = std::clamp(v, 0.5, 2.0); if (v == m_speed) return; m_speed = v; Q_EMIT moodChanged(); Q_EMIT positionChanged(); }
void Engine::setPitch(double v) { v = std::clamp(v, -12.0, 12.0); if (v == m_pitch) return; m_pitch = v; Q_EMIT moodChanged(); }
void Engine::setFlavor(int v) { v = std::clamp(v, 0, int(std::size(Flavors)) - 1); if (v == m_flavor) return; m_flavor = v; Q_EMIT moodChanged(); }
void Engine::setBackwards(bool v) {
    if (v == m_backwards) return;
    double at = position();
    // Turned around at the very end there is nothing left to hear, so go from the other one.
    if (v && at < 0.05) at = m_duration;
    else if (!v && at > m_duration - 0.05) at = 0;
    m_backwards = v;
    Q_EMIT moodChanged();
    if (!m_file.isEmpty()) seek(at);
}
void Engine::setVolume(double v) { v = std::clamp(v, 0.0, 1.0); if (v == m_volume) return; m_volume = v; Q_EMIT volumeChanged(); }
void Engine::setWatching(bool v) { if (v == m_watching) return; m_watching = v; m_tick.setInterval(v ? 33 : 250); Q_EMIT watchingChanged(); }
void Engine::calm() { setSpeed(1); setPitch(0); setFlavor(0); setBackwards(false); }

double Engine::position() const {
    size_t held;
    { std::lock_guard g(m_ringLock); held = m_held; }
    // The worker is ahead of what is heard by what waits in the ring.
    const double ahead = double(held) / 2 / Rate * m_speed;
    const double d = m_duration, at = m_backwards ? m_made + ahead : m_made - ahead;
    return std::max(0.0, d > 0 ? std::min(d, at) : at);
}
void Engine::open(const QString &path) {
    m_file = path;
    m_duration = 0;
    {
        std::lock_guard g(m_lock);
        m_openNext = path;
        m_doOpen = true;
        m_doSeek = -1;
        m_doStop = false;
    }
    Q_EMIT fileChanged();
    setPlaying(true);
    m_wake.notify_all();
}
void Engine::setFollowing(const QString &path) { std::lock_guard g(m_lock); m_following = path; }
void Engine::setPlaying(bool on) {
    if (on && m_file.isEmpty()) return;
    if (on && !m_stream) {
        // Silent until asked: nothing is opened before the first song.
        if (connectStream(&m_loop, &m_stream, false, 2, &playEvents, false)) {
            pw_thread_loop_lock(m_loop);
            grip = {this, m_stream};
            pw_thread_loop_unlock(m_loop);
        } else { m_file.clear(); Q_EMIT fileChanged(); Q_EMIT noSound(); return; }
    }
    if (on == m_playing) return;
    m_playing = on;
    if (on) {
        m_rest.stop();
        pw_thread_loop_lock(m_loop);
        pw_stream_set_active(m_stream, true);
        pw_thread_loop_unlock(m_loop);
        m_tick.start();
    } else { m_rest.start(); }
    m_wake.notify_all();
    Q_EMIT playingChanged();
}
void Engine::seek(double s) {
    if (m_file.isEmpty()) return;
    { std::lock_guard g(m_lock); m_doSeek = std::max(0.0, s); }
    m_made = std::max(0.0, s);
    { std::lock_guard g(m_ringLock); m_held = 0; }
    m_wake.notify_all();
    Q_EMIT positionChanged();
    Q_EMIT sought();
}
void Engine::rewind() {
    if (m_file.isEmpty()) return;
    setPlaying(false);
    {
        std::lock_guard g(m_lock);
        m_openNext = m_file;
        m_doOpen = true;
        m_doSeek = -1;
        m_doStop = false;
    }
    m_made = m_backwards ? m_duration.load() : 0.0;
    m_wake.notify_all();
    Q_EMIT positionChanged();
    Q_EMIT sought();
}
void Engine::stop() {
    { std::lock_guard g(m_lock); m_doStop = true; m_doOpen = false; m_following.clear(); }
    m_wake.notify_all();
    m_file.clear();
    m_duration = 0;
    m_made = 0;
    setPlaying(false);
    Q_EMIT fileChanged();
    Q_EMIT positionChanged();
}

void Engine::fill(float *out, int frames) {
    const size_t want = size_t(frames) * 2;
    size_t got = 0;
    std::unique_lock g(m_ringLock, std::try_to_lock);
    const bool on = m_playing;
    if (g.owns_lock() && (on || m_gain > 0.001f)) {
        got = std::min(want, m_held);
        for (size_t i = 0; i < got; ++i) out[i] = m_ring[(m_read + i) % RingSize];
        m_read = (m_read + got) % RingSize;
        m_held -= got;
    }
    std::fill(out + got, out + want, 0.f);
    const float vol = float(m_volume * m_volume);   // closer to how loudness feels
    unsigned at = m_pastAt;
    for (int i = 0; i < frames; ++i) {
        // Starting and pausing fade, so there is no click.
        m_gain += ((on ? 1.f : 0.f) - m_gain) * 0.004f;
        for (int c = 0; c < 2; ++c) {
            float &x = out[i * 2 + c];
            x *= m_gain;
            if (c == 0) m_past[at++ & 4095].store((x + out[i * 2 + 1] * m_gain) * 0.5f, std::memory_order_relaxed);
            x *= vol;
            // Loud effects bend instead of breaking.
            if (x > 0.9f) x = 0.9f + 0.1f * std::tanh((x - 0.9f) * 10); else if (x < -0.9f) x = -0.9f + 0.1f * std::tanh((x + 0.9f) * 10);
        }
    }
    m_pastAt = at;
}

// The worker: keeps the ring filled.
void Engine::work() {
    Decoder dec;
    Effects fx;
    QString current;
    double at = 0;           // how far into the file
    bool done = true, back = false;
    std::vector<float> chunk;
    while (!m_quit) {
        bool open = false, seek = false;
        {
            std::unique_lock l(m_lock);
            if (m_doStop) { m_doStop = false; done = true; current.clear(); dec.close(); std::lock_guard g(m_ringLock); m_held = 0; }
            if (m_doOpen) { current = m_openNext; m_doOpen = false; open = true; }
            if (m_doSeek >= 0 && !open) { at = m_doSeek; m_doSeek = -1; seek = true; }
        }
        if (open) {
            { std::lock_guard g(m_ringLock); m_held = 0; }
            fx.reset();
            done = !dec.open(current);
            m_duration = dec.duration();
            back = m_backwards;
            at = back ? dec.duration() : 0;
            m_made = at;
            if (done) { const QString p = current; QMetaObject::invokeMethod(this, [this, p] { Q_EMIT failed(p); }, Qt::QueuedConnection); continue; }
            QMetaObject::invokeMethod(this, [this] { Q_EMIT positionChanged(); }, Qt::QueuedConnection);
        }
        if (seek && dec.isOpen()) {
            back = m_backwards;
            fx.reset();
            dec.seek(at);
            m_made = at;
            done = false;
            std::lock_guard g(m_ringLock);
            m_held = 0;
        }
        size_t held;
        { std::lock_guard g(m_ringLock); held = m_held; }
        if (done || !m_playing || held >= Full) {
            if (done && !current.isEmpty() && held == 0 && m_playing && dec.isOpen()) {
                // Everything has been heard.
                current.clear();
                dec.close();
                QMetaObject::invokeMethod(this, [this] { Q_EMIT finished(); }, Qt::QueuedConnection);
            }
            std::unique_lock l(m_lock);
            m_wake.wait_for(l, std::chrono::milliseconds(m_playing ? 12 : 120), [this] { return m_quit || m_doOpen || m_doStop || m_doSeek >= 0; });
            continue;
        }
        chunk.clear();
        bool last = false;
        if (back) {
            const double from = std::max(0.0, at - 0.5);
            chunk = dec.slice(from, at);
            for (size_t i = 0, n = chunk.size() / 2; i < n / 2; ++i) { std::swap(chunk[i * 2], chunk[(n - 1 - i) * 2]); std::swap(chunk[i * 2 + 1], chunk[(n - 1 - i) * 2 + 1]); }
            at = from;
            last = at <= 0.001;
        } else {
            last = !dec.read(chunk);
            at += double(chunk.size()) / 2 / Rate;
        }
        std::vector<float> made = fx.process(chunk, mood(), last);
        if (last) {
            QString next;
            { std::lock_guard l(m_lock); next = m_following; m_following.clear(); }
            done = true;
            if (!next.isEmpty() && dec.open(next)) {
                // Straight on into the next one.
                current = next;
                done = false;
                m_duration = dec.duration();
                back = m_backwards;
                at = back ? dec.duration() : 0;
                fx.reset();
                QMetaObject::invokeMethod(this, [this, next] { m_file = next; Q_EMIT fileChanged(); Q_EMIT advanced(next); }, Qt::QueuedConnection);
            }
        }
        // Hand it over as room appears.
        size_t put = 0;
        while (put < made.size() && !m_quit) {
            {
                std::lock_guard l(m_lock);
                if (m_doOpen || m_doStop || m_doSeek >= 0) break;
            }
            {
                std::lock_guard g(m_ringLock);
                const size_t n = std::min(made.size() - put, RingSize - m_held);
                for (size_t i = 0; i < n; ++i) m_ring[(m_read + m_held + i) % RingSize] = made[put + i];
                m_held += n;
                put += n;
            }
            if (put < made.size()) std::this_thread::sleep_for(std::chrono::milliseconds(m_playing ? 10 : 60));
        }
        m_made = at;
    }
}

// A picture of what is being heard.
void Engine::look() {
    Q_EMIT positionChanged();
    if (!m_watching) { if (!m_playing) m_tick.stop(); return; }
    constexpr int N = 2048;
    static std::vector<std::complex<float>> x(N);
    const unsigned at = m_pastAt;
    for (int i = 0; i < N; ++i) {
        const float s = m_past[(at - N + i) & 4095].load(std::memory_order_relaxed);
        x[i] = s * (0.5f - 0.5f * std::cos(2 * float(M_PI) * i / (N - 1)));
    }
    // The newest hundredth of a second, so the ribbon has long waves.
    for (int i = 0; i < 48; ++i) m_wave[i] = m_wave[i] * 0.4 + m_past[(at - 48 * 12 + i * 12) & 4095].load(std::memory_order_relaxed) * 0.6;
    for (int i = 1, j = 0; i < N; ++i) { int bit = N >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) std::swap(x[i], x[j]); }
    for (int len = 2; len <= N; len <<= 1) {
        const std::complex<float> w = std::polar(1.f, -2 * float(M_PI) / len);
        for (int i = 0; i < N; i += len) {
            std::complex<float> k = 1;
            for (int j = 0; j < len / 2; ++j) { const auto u = x[i + j], v = x[i + j + len / 2] * k; x[i + j] = u + v; x[i + j + len / 2] = u - v; k *= w; }
        }
    }
    bool still = true;
    const int bands = int(m_bands.size());
    for (int b = 0; b < bands; ++b) {
        // Each band is a little wider than the one before, the way ears hear.
        const double lo = 45 * std::pow(14000.0 / 45, double(b) / bands), hi = 45 * std::pow(14000.0 / 45, double(b + 1) / bands);
        const int from = std::max(1, int(lo * N / Rate)), to = std::max(from + 1, int(hi * N / Rate));
        float peak = 0;
        for (int i = from; i < to && i < N / 2; ++i) peak = std::max(peak, std::abs(x[i]));
        const double v = std::clamp((20 * std::log10(peak / (N / 4) + 1e-6) + 58 + b * 0.5) / 52, 0.0, 1.0);
        m_bands[b] = v > m_bands[b] ? m_bands[b] * 0.35 + v * 0.65 : std::max(v, m_bands[b] - 0.035);
        if (m_bands[b] > 0.01) still = false;
    }
    const double low = (m_bands[1] + m_bands[2] + m_bands[3]) / 3;
    m_beat = low > m_beat ? low : std::max(0.0, m_beat - 0.04);
    Q_EMIT heard();
    if (!m_playing && still) m_tick.stop();
}

// --- Copies with the effects in them

static QByteArray wavHeader(quint32 frames, int channels) {
    const quint32 bytes = frames * channels * 2;
    QByteArray h;
    QDataStream s(&h, QIODevice::WriteOnly);
    s.setByteOrder(QDataStream::LittleEndian);
    s.writeRawData("RIFF", 4); s << quint32(36 + bytes); s.writeRawData("WAVEfmt ", 8);
    s << quint32(16) << quint16(1) << quint16(channels) << quint32(Rate) << quint32(Rate * channels * 2) << quint16(channels * 2) << quint16(16);
    s.writeRawData("data", 4); s << bytes;
    return h;
}
static QByteArray samples(const float *in, size_t n) {
    QByteArray b(qsizetype(n * 2), Qt::Uninitialized);
    for (size_t i = 0; i < n; ++i) { const qint16 v = qToLittleEndian(qint16(std::lround(std::clamp(in[i], -1.f, 1.f) * 32767))); memcpy(b.data() + i * 2, &v, 2); }
    return b;
}
void Engine::render(const QString &from, const QString &to) {
    const Mood m = mood();
    const bool back = m_backwards;
    auto *w = new QFutureWatcher<QString>(this);
    connect(w, &QFutureWatcher<QString>::finished, this, [this, w, to] { w->deleteLater(); Q_EMIT rendered(to, w->result()); });
    w->setFuture(QtConcurrent::run([=]() -> QString {
        Decoder d;
        if (!d.open(from)) return u"That sound could not be read."_s;
        if (d.duration() > 900) return u"That one is too long for this."_s;
        Effects fx;
        std::vector<float> all, chunk;
        while (chunk.clear(), d.read(chunk)) { all.insert(all.end(), chunk.begin(), chunk.end()); if (all.size() > size_t(Rate) * 2 * 900) return u"That one is too long for this."_s; }
        if (back) for (size_t i = 0, n = all.size() / 2; i < n / 2; ++i) { std::swap(all[i * 2], all[(n - 1 - i) * 2]); std::swap(all[i * 2 + 1], all[(n - 1 - i) * 2 + 1]); }
        const std::vector<float> out = fx.process(all, m, true);
        if (out.empty()) return u"Nothing was left to save."_s;
        QSaveFile f(to);
        if (!f.open(QIODevice::WriteOnly)) return u"There was no way to save it there."_s;
        f.write(wavHeader(quint32(out.size() / 2), 2));
        f.write(samples(out.data(), out.size()));
        return f.commit() ? QString() : u"There may not be enough room on the disk."_s;
    }));
}
QString freeName(const QString &dir, const QString &base, const QString &ext) {
    QString p = dir + u'/' + base + ext;
    for (int n = 2; QFile::exists(p); ++n) p = dir + u'/' + base + u" (%1)"_s.arg(n) + ext;
    return p;
}

// --- The microphone

static Recorder *micOwner = nullptr;
static pw_stream *micStream = nullptr;
static void recordCallback(void *) {
    if (!micStream || !micOwner) return;
    pw_buffer *b = pw_stream_dequeue_buffer(micStream);
    if (!b) return;
    const spa_data &d = b->buffer->datas[0];
    if (d.data) micOwner->take(reinterpret_cast<const float *>(static_cast<const char *>(d.data) + d.chunk->offset), int(d.chunk->size / sizeof(float)));
    pw_stream_queue_buffer(micStream, b);
}
static const pw_stream_events micEvents = eventsFor(recordCallback);
Recorder::Recorder(QObject *parent) : QObject(parent) {
    m_timer.setInterval(40);
    connect(&m_timer, &QTimer::timeout, this, &Recorder::drain);
}
Recorder::~Recorder() { if (recording()) stop(); }
bool Recorder::start() {
    if (recording()) return true;
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::MusicLocation) + u"/Sounds"_s;
    QDir().mkpath(dir);
    int n = 1;
    while (QFile::exists(dir + u"/Sound %1.wav"_s.arg(n))) ++n;
    m_file.setFileName(dir + u"/Sound %1.wav"_s.arg(n));
    if (!m_file.open(QIODevice::WriteOnly)) return false;
    m_frames = 0;
    m_level = 0;
    m_in.clear();
    m_in.reserve(Rate);
    header();
    if (!connectStream(&m_loop, &m_stream, true, 1, &micEvents, true)) { m_file.remove(); return false; }
    pw_thread_loop_lock(m_loop);
    micOwner = this;
    micStream = m_stream;
    pw_thread_loop_unlock(m_loop);
    m_timer.start();
    Q_EMIT changed();
    Q_EMIT tick();
    return true;
}
void Recorder::take(const float *in, int frames) {
    std::unique_lock g(m_lock, std::try_to_lock);
    // Never grows here: this is the sound thread.
    if (g.owns_lock() && m_in.size() + frames <= m_in.capacity()) m_in.insert(m_in.end(), in, in + frames);
}
void Recorder::drain() {
    std::vector<float> got;
    got.reserve(Rate);
    { std::lock_guard g(m_lock); got.swap(m_in); }
    float peak = 0;
    for (float v : got) peak = std::max(peak, std::abs(v));
    m_level = std::max<double>(peak, m_level * 0.85);
    if (!got.empty()) {
        const QByteArray b = samples(got.data(), got.size());
        if (m_file.write(b) != b.size()) { const QString p = stop(); Q_EMIT ended(p); return; }
        const qint64 before = m_frames / Rate;
        m_frames += qint64(got.size());
        // Kept readable as it goes, in case of a power cut.
        if (m_frames / Rate != before) header();
    }
    Q_EMIT tick();
    if (m_frames > qint64(Rate) * 3600) { const QString p = stop(); Q_EMIT ended(p); }
}
void Recorder::header() {
    const qint64 end = m_file.size();
    m_file.seek(0);
    m_file.write(wavHeader(quint32(m_frames), 1));
    m_file.seek(std::max<qint64>(end, 44));
    m_file.flush();
}
QString Recorder::stop() {
    if (!recording()) return {};
    m_timer.stop();
    if (m_loop) pw_thread_loop_lock(m_loop);
    micStream = nullptr;
    micOwner = nullptr;
    if (m_loop) pw_thread_loop_unlock(m_loop);
    closeStream(&m_loop, &m_stream);
    std::vector<float> rest;
    { std::lock_guard g(m_lock); rest.swap(m_in); }
    if (!rest.empty()) { m_file.write(samples(rest.data(), rest.size())); m_frames += qint64(rest.size()); }
    header();
    const QString path = m_file.fileName();
    m_file.close();
    QString out = path;
    if (m_frames < Rate / 4) { QFile::remove(path); out.clear(); }
    m_level = 0;
    Q_EMIT changed();
    Q_EMIT tick();
    return out;
}
