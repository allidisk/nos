#include "film.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStorageInfo>
#include <algorithm>
#include <pipewire/pipewire.h>
#include <spa/param/audio/format-utils.h>
#include <spa/param/video/format-utils.h>
#include <spa/pod/dynamic.h>
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/channel_layout.h>
#include <libavutil/opt.h>
#include <libswscale/swscale.h>
}

using namespace Qt::StringLiterals;

static constexpr int Rate = 48000;
static constexpr qint64 Cushion = Rate * 15 / 100;       // how far behind the picture sound is written, so late pieces still fit
static constexpr size_t RingSize = Rate * 2 * 2;         // two seconds

// --- PipeWire

static void onPicture(void *f) { static_cast<Film *>(f)->picture(); }
static void onParam(void *f, uint32_t id, const spa_pod *p) { if (id == SPA_PARAM_Format && p) static_cast<Film *>(f)->format(p); }
static void onHeard(void *h) { auto *x = static_cast<Film::Heard *>(h); x->film->hear(x); }
static const pw_stream_events videoEvents = [] { pw_stream_events e{}; e.version = PW_VERSION_STREAM_EVENTS; e.process = onPicture; e.param_changed = onParam; return e; }();
static const pw_stream_events soundEvents = [] { pw_stream_events e{}; e.version = PW_VERSION_STREAM_EVENTS; e.process = onHeard; return e; }();

Film::Film(QObject *parent) : QObject(parent) {
    for (Heard *h : {&m_sound, &m_mic}) { h->ring.resize(RingSize); h->film = this; }
}
Film::~Film() { stop(); if (m_thread.joinable()) m_thread.join(); }
void Film::stop() { m_stop = true; m_wake.notify_all(); }

void Film::format(const void *param) {
    spa_video_info_raw info{};
    if (spa_format_video_raw_parse(static_cast<const spa_pod *>(param), &info) < 0) return;
    m_nextSize = QSize(int(info.size.width), int(info.size.height));
    m_nextFormat = int(info.format);
    uint8_t buf[512];
    spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof buf);
    const spa_pod *p[1] = {static_cast<const spa_pod *>(spa_pod_builder_add_object(&b, SPA_TYPE_OBJECT_ParamBuffers, SPA_PARAM_Buffers,
        SPA_PARAM_BUFFERS_buffers, SPA_POD_CHOICE_RANGE_Int(4, 2, 8), SPA_PARAM_BUFFERS_dataType, SPA_POD_CHOICE_FLAGS_Int((1 << SPA_DATA_MemFd) | (1 << SPA_DATA_MemPtr))))};
    pw_stream_update_params(m_video, p, 1);
}
void Film::picture() {
    // Only the newest matters.
    pw_buffer *b = nullptr;
    while (pw_buffer *n = pw_stream_dequeue_buffer(m_video)) { if (b) pw_stream_queue_buffer(m_video, b); b = n; }
    if (!b) return;
    const spa_data &d = b->buffer->datas[0];
    const int w = m_nextSize.width(), h = m_nextSize.height(), stride = d.chunk->stride ? d.chunk->stride : w * 4;
    const size_t all = size_t(stride) * size_t(std::max(0, h));
    if (d.data && w > 0 && h > 0 && stride >= w * 4 && d.chunk->size > 0 && !(d.chunk->flags & SPA_CHUNK_FLAG_CORRUPTED) && all <= d.maxsize && d.chunk->offset <= d.maxsize - all) {
        std::lock_guard g(m_lock);
        m_frame.resize(all);
        memcpy(m_frame.data(), static_cast<const uint8_t *>(d.data) + d.chunk->offset, all);
        m_size = m_nextSize;
        m_stride = stride;
        m_format = m_nextFormat;
        ++m_serial;
        m_wake.notify_all();
    }
    pw_stream_queue_buffer(m_video, b);
}
void Film::hear(Heard *h) {
    pw_buffer *b = pw_stream_dequeue_buffer(h->stream);
    if (!b) return;
    const spa_data &d = b->buffer->datas[0];
    if (d.data && m_rolling && d.chunk->offset <= d.maxsize) {
        const size_t n = std::min<size_t>(d.chunk->size, d.maxsize - d.chunk->offset) / sizeof(float) / 2 * 2;
        const auto *in = reinterpret_cast<const float *>(static_cast<const uint8_t *>(d.data) + d.chunk->offset);
        std::lock_guard g(h->lock);
        const auto put = [&](const float *from, size_t count) {
            for (size_t i = 0; i < count && h->held < RingSize; ++i) { h->ring[(h->read + h->held) % RingSize] = from ? from[i] : 0.f; ++h->held; }
        };
        if (h->dry) {
            // It was quiet until now. Fill up to this moment, so it lands at the right time.
            const qint64 gap = heardBy(Clock::now()) - qint64(n / 2) - h->taken;
            if (gap > 0) put(nullptr, size_t(gap) * 2);
            h->dry = false;
        }
        put(in, n);
    }
    pw_stream_queue_buffer(h->stream, b);
}
bool Film::listen(Heard *h, bool sink) {
    pw_properties *p = pw_properties_new(PW_KEY_MEDIA_TYPE, "Audio", PW_KEY_MEDIA_CATEGORY, "Capture", PW_KEY_MEDIA_ROLE, "Production", PW_KEY_APP_NAME, "nOS Capture",
                                         PW_KEY_APP_ICON_NAME, "org.nos.Capture", nullptr);
    if (sink) pw_properties_set(p, PW_KEY_STREAM_CAPTURE_SINK, "true");
    h->stream = pw_stream_new_simple(pw_thread_loop_get_loop(m_loop), sink ? "Computer sound" : "Microphone", p, &soundEvents, h);
    if (!h->stream) return false;
    uint8_t buf[1024];
    spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof buf);
    spa_audio_info_raw info{};
    info.format = SPA_AUDIO_FORMAT_F32;
    info.channels = 2;
    info.rate = Rate;
    info.position[0] = SPA_AUDIO_CHANNEL_FL;
    info.position[1] = SPA_AUDIO_CHANNEL_FR;
    const spa_pod *params[1] = {spa_format_audio_raw_build(&b, SPA_PARAM_EnumFormat, &info)};
    return pw_stream_connect(h->stream, PW_DIRECTION_INPUT, PW_ID_ANY, pw_stream_flags(PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS), params, 1) >= 0;
}
bool Film::start(const Want &want) {
    if (running()) return false;
    m_want = want;
    m_stop = m_rolling = m_lost = false;
    m_serial = 0;
    m_frame.clear();
    av_log_set_level(AV_LOG_ERROR);
    pw_init(nullptr, nullptr);
    m_loop = pw_thread_loop_new("nos-capture", nullptr);
    if (!m_loop) return false;
    pw_thread_loop_lock(m_loop);
    bool ok = pw_thread_loop_start(m_loop) >= 0;
    if (ok) {
        m_video = pw_stream_new_simple(pw_thread_loop_get_loop(m_loop), "nOS Capture", pw_properties_new(PW_KEY_MEDIA_TYPE, "Video", PW_KEY_MEDIA_CATEGORY, "Capture", PW_KEY_MEDIA_ROLE, "Screen", nullptr), &videoEvents, this);
        uint8_t buf[1024];
        spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof buf);
        // A screen that can be any size takes the one asked for, so ask for the one it has.
        const spa_rectangle size{uint32_t(std::clamp(want.size.width(), 1, 16384)), uint32_t(std::clamp(want.size.height(), 1, 16384))}, small{1, 1}, large{16384, 16384};
        const spa_fraction any{0, 1}, one{1, 1}, most{uint32_t(want.fps), 1};
        const spa_pod *params[1] = {static_cast<const spa_pod *>(spa_pod_builder_add_object(&b, SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat,
            SPA_FORMAT_mediaType, SPA_POD_Id(SPA_MEDIA_TYPE_video), SPA_FORMAT_mediaSubtype, SPA_POD_Id(SPA_MEDIA_SUBTYPE_raw),
            SPA_FORMAT_VIDEO_format, SPA_POD_CHOICE_ENUM_Id(5, SPA_VIDEO_FORMAT_BGRx, SPA_VIDEO_FORMAT_BGRx, SPA_VIDEO_FORMAT_BGRA, SPA_VIDEO_FORMAT_RGBx, SPA_VIDEO_FORMAT_RGBA),
            SPA_FORMAT_VIDEO_size, SPA_POD_CHOICE_RANGE_Rectangle(&size, &small, &large),
            SPA_FORMAT_VIDEO_framerate, SPA_POD_Fraction(&any),
            SPA_FORMAT_VIDEO_maxFramerate, SPA_POD_CHOICE_RANGE_Fraction(&most, &one, &most)))};
        ok = m_video && pw_stream_connect(m_video, PW_DIRECTION_INPUT, want.node, pw_stream_flags(PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS), params, 1) >= 0;
        if (ok && want.sound) listen(&m_sound, true);    // without it the video is still worth having
        if (ok && want.mic) listen(&m_mic, false);
    }
    pw_thread_loop_unlock(m_loop);
    m_thread = std::thread([this, ok] {
        if (ok) { work(); return; }
        QMetaObject::invokeMethod(this, [this] { m_thread.join(); Q_EMIT ended({}, u"The screen could not be recorded."_s, {}); }, Qt::QueuedConnection);
    });
    return true;
}

// --- Writing

namespace {
struct Out {
    AVFormatContext *file = nullptr;
    AVCodecContext *video = nullptr, *audio = nullptr;
    AVStream *vs = nullptr, *as = nullptr;
    AVFrame *vf = nullptr, *af = nullptr;
    AVPacket *pkt = av_packet_alloc();
    SwsContext *sws = nullptr;
    ~Out() {
        sws_freeContext(sws);
        av_packet_free(&pkt);
        av_frame_free(&vf);
        av_frame_free(&af);
        avcodec_free_context(&video);
        avcodec_free_context(&audio);
        if (file) { avio_closep(&file->pb); avformat_free_context(file); }
    }
    bool openVideo(int w, int h, int fps) {
        // The graphics card if it is the kind that can, the processor otherwise.
        QList<QByteArray> names{"libx264"};
        if (QFile::exists(u"/dev/nvidia0"_s) && w >= 160 && h >= 160) names.prepend("h264_nvenc");
        for (const QByteArray &n : names) {
            const AVCodec *c = avcodec_find_encoder_by_name(n.constData());
            if (!c) continue;
            video = avcodec_alloc_context3(c);
            video->width = w;
            video->height = h;
            video->time_base = {1, fps};
            video->framerate = {fps, 1};
            video->pix_fmt = AV_PIX_FMT_YUV420P;
            video->gop_size = fps * 2;
            video->max_b_frames = 0;
            video->color_range = AVCOL_RANGE_MPEG;
            video->colorspace = AVCOL_SPC_BT709;
            video->color_primaries = AVCOL_PRI_BT709;
            video->color_trc = AVCOL_TRC_BT709;
            video->thread_count = 4;
            if (file->oformat->flags & AVFMT_GLOBALHEADER) video->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
            if (n == "libx264") { av_opt_set(video->priv_data, "preset", "superfast", 0); av_opt_set(video->priv_data, "crf", "21", 0); }
            else { av_opt_set(video->priv_data, "preset", "p4", 0); av_opt_set(video->priv_data, "rc", "vbr", 0); av_opt_set(video->priv_data, "cq", "23", 0); }
            if (avcodec_open2(video, c, nullptr) >= 0) return true;
            avcodec_free_context(&video);
        }
        return false;
    }
    bool openAudio() {
        const AVCodec *c = avcodec_find_encoder(AV_CODEC_ID_AAC);
        if (!c) return false;
        audio = avcodec_alloc_context3(c);
        audio->sample_fmt = AV_SAMPLE_FMT_FLTP;
        audio->sample_rate = Rate;
        audio->bit_rate = 160000;
        audio->time_base = {1, Rate};
        av_channel_layout_default(&audio->ch_layout, 2);
        if (file->oformat->flags & AVFMT_GLOBALHEADER) audio->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
        return avcodec_open2(audio, c, nullptr) >= 0;
    }
    bool send(AVCodecContext *c, AVStream *s, AVFrame *f) {
        if (avcodec_send_frame(c, f) < 0) return false;
        while (true) {
            const int r = avcodec_receive_packet(c, pkt);
            if (r == AVERROR(EAGAIN) || r == AVERROR_EOF) return true;
            if (r < 0) return false;
            av_packet_rescale_ts(pkt, c->time_base, s->time_base);
            pkt->stream_index = s->index;
            if (av_interleaved_write_frame(file, pkt) < 0) return false;
        }
    }
};
AVPixelFormat pixels(int spa) {
    switch (spa) {
    case SPA_VIDEO_FORMAT_BGRx: case SPA_VIDEO_FORMAT_BGRA: return AV_PIX_FMT_BGR0;
    case SPA_VIDEO_FORMAT_RGBx: case SPA_VIDEO_FORMAT_RGBA: return AV_PIX_FMT_RGB0;
    default: return AV_PIX_FMT_NONE;
    }
}
}

QString Film::partFor(const QString &mp4) { const QFileInfo f(mp4); return f.path() + u"/.recording-"_s + f.completeBaseName() + u".mkv"_s; }

QString Film::encode(QImage *first, qint64 *frames) {
    const auto fail = [] { return u"The video could not be written."_s; };
    std::vector<uint8_t> frame;
    QSize size;
    int stride = 0, format = 0;
    quint64 serial = 0;
    {
        std::unique_lock l(m_lock);
        m_wake.wait_for(l, std::chrono::seconds(5), [this] { return m_serial > 0 || m_stop; });
        if (!m_serial) return m_stop ? QString() : u"The screen could not be recorded."_s;
        frame = m_frame; size = m_size; stride = m_stride; format = m_format; serial = m_serial;
    }
    if (pixels(format) == AV_PIX_FMT_NONE) return u"The screen could not be recorded."_s;
    *first = QImage(frame.data(), size.width(), size.height(), stride, pixels(format) == AV_PIX_FMT_BGR0 ? QImage::Format_RGB32 : QImage::Format_RGBX8888).scaled(640, 640, Qt::KeepAspectRatio, Qt::SmoothTransformation);

    const int w = std::max(16, size.width() & ~1), h = std::max(16, size.height() & ~1);
    const bool heard = m_sound.stream || m_mic.stream;
    const QString part = partFor(m_want.file);
    Out o;
    if (avformat_alloc_output_context2(&o.file, nullptr, "matroska", nullptr) < 0) return fail();
    if (!o.openVideo(w, h, m_want.fps)) return fail();
    o.vs = avformat_new_stream(o.file, nullptr);
    o.vs->time_base = o.video->time_base;
    o.vs->avg_frame_rate = {m_want.fps, 1};
    avcodec_parameters_from_context(o.vs->codecpar, o.video);
    if (heard && o.openAudio()) {
        o.as = avformat_new_stream(o.file, nullptr);
        o.as->time_base = {1, Rate};
        avcodec_parameters_from_context(o.as->codecpar, o.audio);
    }
    if (avio_open(&o.file->pb, QFile::encodeName(part).constData(), AVIO_FLAG_WRITE) < 0) return fail();
    if (avformat_write_header(o.file, nullptr) < 0) return fail();
    o.vf = av_frame_alloc();
    o.vf->format = AV_PIX_FMT_YUV420P;
    o.vf->width = w;
    o.vf->height = h;
    o.vf->color_range = AVCOL_RANGE_MPEG;
    o.vf->colorspace = AVCOL_SPC_BT709;
    if (av_frame_get_buffer(o.vf, 0) < 0) return fail();
    if (o.as) {
        o.af = av_frame_alloc();
        o.af->format = AV_SAMPLE_FMT_FLTP;
        o.af->sample_rate = Rate;
        o.af->nb_samples = o.audio->frame_size;
        av_channel_layout_copy(&o.af->ch_layout, &o.audio->ch_layout);
        if (av_frame_get_buffer(o.af, 0) < 0) return fail();
    }

    const auto draw = [&]() -> bool {
        // A window may change size on the way. It is fitted into the size the video began with.
        const AVPixelFormat in = pixels(format);
        if (in == AV_PIX_FMT_NONE || size.isEmpty()) return true;
        if (av_frame_make_writable(o.vf) < 0) return false;
        int dw = w, dh = h;
        if ((size.width() & ~1) != w || (size.height() & ~1) != h) {
            const double k = std::min(double(w) / size.width(), double(h) / size.height());
            dw = std::clamp(int(size.width() * k) & ~1, 2, w);
            dh = std::clamp(int(size.height() * k) & ~1, 2, h);
        }
        const int x = (w - dw) / 2 & ~1, y = (h - dh) / 2 & ~1;
        if (dw != w || dh != h) {
            for (int r = 0; r < h; ++r) memset(o.vf->data[0] + r * o.vf->linesize[0], 16, size_t(w));
            for (int p : {1, 2}) for (int r = 0; r < h / 2; ++r) memset(o.vf->data[p] + r * o.vf->linesize[p], 128, size_t(w / 2));
        }
        o.sws = sws_getCachedContext(o.sws, size.width() & ~1, size.height() & ~1, in, dw, dh, AV_PIX_FMT_YUV420P, SWS_BILINEAR, nullptr, nullptr, nullptr);
        if (!o.sws) return false;
        sws_setColorspaceDetails(o.sws, sws_getCoefficients(SWS_CS_DEFAULT), 1, sws_getCoefficients(SWS_CS_ITU709), 0, 0, 1 << 16, 1 << 16);
        const uint8_t *src[4] = {frame.data()};
        const int srcStride[4] = {stride};
        uint8_t *dst[4] = {o.vf->data[0] + y * o.vf->linesize[0] + x, o.vf->data[1] + y / 2 * o.vf->linesize[1] + x / 2, o.vf->data[2] + y / 2 * o.vf->linesize[2] + x / 2};
        return sws_scale(o.sws, src, srcStride, 0, size.height() & ~1, dst, o.vf->linesize) > 0;
    };
    qint64 samples = 0;
    const auto sound = [&](qint64 upTo) -> bool {
        const int n = o.as ? o.audio->frame_size : 0;
        while (o.as && samples + n <= upTo) {
            if (av_frame_make_writable(o.af) < 0) return false;
            auto *l = reinterpret_cast<float *>(o.af->data[0]), *r = reinterpret_cast<float *>(o.af->data[1]);
            std::fill(l, l + n, 0.f);
            std::fill(r, r + n, 0.f);
            for (Heard *s : {&m_sound, &m_mic}) {
                if (!s->stream) continue;
                std::lock_guard g(s->lock);
                // Its clock runs a little fast: let some go rather than fall further and further behind.
                if (s->held > size_t(Cushion) * 2 * 3) { const size_t extra = s->held - size_t(Cushion) * 2; s->read = (s->read + extra) % RingSize; s->held -= extra; }
                const size_t got = std::min<size_t>(size_t(n) * 2, s->held);
                for (size_t i = 0; i + 1 < got; i += 2) { l[i / 2] += s->ring[(s->read + i) % RingSize]; r[i / 2] += s->ring[(s->read + i + 1) % RingSize]; }
                s->read = (s->read + got) % RingSize;
                s->held -= got;
                s->taken += n;
                if (got < size_t(n) * 2) s->dry = true;
            }
            for (int i = 0; i < n; ++i) { l[i] = std::clamp(l[i], -1.f, 1.f); r[i] = std::clamp(r[i], -1.f, 1.f); }
            o.af->pts = samples;
            samples += n;
            if (!o.send(o.audio, o.as, o.af)) return false;
        }
        return true;
    };

    for (Heard *s : {&m_sound, &m_mic}) { std::lock_guard g(s->lock); s->read = s->held = 0; s->taken = 0; s->dry = true; }
    m_start = Clock::now();
    m_rolling = true;
    QMetaObject::invokeMethod(this, [this] { Q_EMIT began(); }, Qt::QueuedConnection);
    const auto beat = std::chrono::nanoseconds(1000000000LL / m_want.fps);
    QString error;
    bool fresh = true;
    qint64 at = 0;
    while (!m_stop && !m_lost) {
        if (fresh && !draw()) { error = fail(); break; }
        o.vf->pts = at;
        if (!o.send(o.video, o.vs, o.vf) || !sound(heardBy(Clock::now()) - Cushion)) { error = u"The video stopped, because it could not be written. Is the disk full?"_s; break; }
        ++*frames;
        if (at % (m_want.fps * 5) == 0 && QStorageInfo(part).bytesAvailable() < 100LL * 1024 * 1024) { error = u"The video stopped, because the disk is almost full."_s; break; }
        // The next beat. If this one took too long, the ones it ran over are left out.
        const qint64 due = (Clock::now() - m_start) / beat;
        at = std::max(at + 1, due);
        std::unique_lock l(m_lock);
        m_wake.wait_until(l, m_start + beat * at, [this] { return m_stop.load(); });
        fresh = m_serial != serial;
        if (fresh) { frame = m_frame; size = m_size; stride = m_stride; format = m_format; serial = m_serial; }
    }
    m_rolling = false;
    if (error.isEmpty() || *frames > 0) {
        sound(heardBy(Clock::now()));
        o.send(o.video, o.vs, nullptr);
        if (o.as) o.send(o.audio, o.as, nullptr);
        if (av_write_trailer(o.file) < 0 && error.isEmpty()) error = u"The video stopped, because it could not be written. Is the disk full?"_s;
    }
    return error;
}
void Film::work() {
    QImage first;
    qint64 frames = 0;
    QString error = encode(&first, &frames);
    pw_thread_loop_stop(m_loop);
    for (pw_stream **s : {&m_video, &m_sound.stream, &m_mic.stream}) if (*s) { pw_stream_destroy(*s); *s = nullptr; }
    pw_thread_loop_destroy(m_loop);
    m_loop = nullptr;
    const QString part = partFor(m_want.file);
    QString kept;
    if (frames > 0 && finish(part, m_want.file)) kept = m_want.file;
    else if (frames > 0 && QFile::exists(part)) {        // at least keep it the way it is
        kept = m_want.file.chopped(4) + u".mkv"_s;
        if (!QFile::rename(part, kept)) kept.clear();
    } else QFile::remove(part);
    QMetaObject::invokeMethod(this, [this, kept, error, first] { m_thread.join(); Q_EMIT ended(kept, error, first); }, Qt::QueuedConnection);
}

// The same video in an .mp4, which more programs take.
bool Film::finish(const QString &mkv, const QString &mp4) {
    AVFormatContext *in = nullptr, *out = nullptr;
    AVDictionary *safe = nullptr, *opts = nullptr;
    av_dict_set(&safe, "protocol_whitelist", "file", 0);
    const bool opened = avformat_open_input(&in, QFile::encodeName(mkv).constData(), nullptr, &safe) >= 0;
    av_dict_free(&safe);
    const QString tmp = mp4 + u".part"_s;
    bool ok = opened && avformat_find_stream_info(in, nullptr) >= 0 && avformat_alloc_output_context2(&out, nullptr, "mp4", QFile::encodeName(tmp).constData()) >= 0;
    for (unsigned i = 0; ok && i < in->nb_streams; ++i) {
        AVStream *s = avformat_new_stream(out, nullptr);
        ok = s && avcodec_parameters_copy(s->codecpar, in->streams[i]->codecpar) >= 0;
        if (ok) { s->codecpar->codec_tag = 0; s->time_base = in->streams[i]->time_base; s->avg_frame_rate = in->streams[i]->avg_frame_rate; }
    }
    ok = ok && avio_open(&out->pb, QFile::encodeName(tmp).constData(), AVIO_FLAG_WRITE) >= 0;
    av_dict_set(&opts, "movflags", "+faststart", 0);
    if (ok) { const int r = avformat_write_header(out, &opts); if (r < 0) qWarning("capture: header %s", std::to_string(r).c_str()); ok = r >= 0; }
    av_dict_free(&opts);
    if (!ok) qWarning("capture: opened %d, out %d", opened, out != nullptr);
    qint64 packets = 0;
    if (ok) {
        AVPacket *p = av_packet_alloc();
        while (av_read_frame(in, p) >= 0) {
            AVStream *a = in->streams[p->stream_index], *b = out->streams[p->stream_index];
            av_packet_rescale_ts(p, a->time_base, b->time_base);
            p->pos = -1;
            if (const int r = av_interleaved_write_frame(out, p); r < 0) { qWarning("capture: packet %d", r); ok = false; break; }
            ++packets;
        }
        av_packet_free(&p);
        ok = av_write_trailer(out) >= 0 && ok && packets > 0;
    }
    if (out) { avio_closep(&out->pb); avformat_free_context(out); }
    if (in) avformat_close_input(&in);
    ok = ok && QFile::rename(tmp, mp4);
    if (ok) QFile::remove(mkv); else QFile::remove(tmp);
    return ok;
}
