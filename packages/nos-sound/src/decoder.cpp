#include "decoder.h"
#include <QDir>
#include <QFileInfo>
#include <QImageReader>
#include <QBuffer>
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/opt.h>
#include <libswresample/swresample.h>
}

// Only files on this computer: a list of web addresses dressed up as a song fetches nothing.
static AVFormatContext *openFile(const QString &path, bool quick) {
    av_log_set_level(AV_LOG_QUIET);
    AVFormatContext *f = nullptr;
    AVDictionary *o = nullptr;
    av_dict_set(&o, "protocol_whitelist", "file,crypto,data", 0);
    if (quick) { av_dict_set(&o, "probesize", "400000", 0); av_dict_set(&o, "analyzeduration", "300000", 0); }
    const QByteArray url = "file:" + QFileInfo(path).absoluteFilePath().toUtf8();
    const int r = avformat_open_input(&f, url.constData(), nullptr, &o);
    av_dict_free(&o);
    if (r < 0) return nullptr;
    if (avformat_find_stream_info(f, nullptr) < 0) { avformat_close_input(&f); return nullptr; }
    return f;
}

bool Decoder::open(const QString &path) {
    close();
    m_fmt = openFile(path, false);
    if (!m_fmt) return false;
    const AVCodec *c = nullptr;
    m_stream = av_find_best_stream(m_fmt, AVMEDIA_TYPE_AUDIO, -1, -1, &c, 0);
    if (m_stream < 0 || !c) { close(); return false; }
    for (unsigned i = 0; i < m_fmt->nb_streams; ++i) if (int(i) != m_stream) m_fmt->streams[i]->discard = AVDISCARD_ALL;
    m_codec = avcodec_alloc_context3(c);
    if (!m_codec || avcodec_parameters_to_context(m_codec, m_fmt->streams[m_stream]->codecpar) < 0) { close(); return false; }
    m_codec->pkt_timebase = m_fmt->streams[m_stream]->time_base;
    if (avcodec_open2(m_codec, c, nullptr) < 0) { close(); return false; }
    m_frame = av_frame_alloc();
    m_packet = av_packet_alloc();
    m_duration = m_fmt->duration > 0 ? double(m_fmt->duration) / AV_TIME_BASE : 0;
    return m_frame && m_packet;
}
void Decoder::close() {
    swr_free(&m_swr);
    av_frame_free(&m_frame);
    av_packet_free(&m_packet);
    avcodec_free_context(&m_codec);
    avformat_close_input(&m_fmt);
    m_drained = false;
    m_skipTo = -1;
    m_layout = 0;
    m_format = -1;
}
// The resampler for what the frames really are, which can differ from what the file promised.
bool Decoder::setup() {
    if (m_swr && m_layout == m_frame->ch_layout.nb_channels && m_format == m_frame->format && m_rate == m_frame->sample_rate) return true;
    swr_free(&m_swr);
    AVChannelLayout out = AV_CHANNEL_LAYOUT_STEREO, in{};
    if (m_frame->ch_layout.nb_channels <= 0 || m_frame->sample_rate <= 0) return false;
    if (m_frame->ch_layout.order == AV_CHANNEL_ORDER_UNSPEC) av_channel_layout_default(&in, m_frame->ch_layout.nb_channels);
    else av_channel_layout_copy(&in, &m_frame->ch_layout);
    const int r = swr_alloc_set_opts2(&m_swr, &out, AV_SAMPLE_FMT_FLT, Rate, &in, AVSampleFormat(m_frame->format), m_frame->sample_rate, 0, nullptr);
    av_channel_layout_uninit(&in);
    if (r < 0 || swr_init(m_swr) < 0) { swr_free(&m_swr); return false; }
    m_layout = m_frame->ch_layout.nb_channels;
    m_format = m_frame->format;
    m_rate = m_frame->sample_rate;
    return true;
}
void Decoder::convert(std::vector<float> &out) {
    if (!setup()) return;
    const int room = swr_get_out_samples(m_swr, m_frame->nb_samples);
    if (room <= 0) return;
    const size_t had = out.size();
    out.resize(had + size_t(room) * 2);
    uint8_t *dst = reinterpret_cast<uint8_t *>(out.data() + had);
    const int got = swr_convert(m_swr, &dst, room, const_cast<const uint8_t **>(m_frame->extended_data), m_frame->nb_samples);
    out.resize(had + size_t(qMax(0, got)) * 2);
}
// One frame. at: where it starts, in seconds, or below zero when the file does not say.
bool Decoder::rawRead(std::vector<float> &out, double *at) {
    if (!m_codec) return false;
    for (int tries = 0; tries < 4000; ++tries) {
        const int r = avcodec_receive_frame(m_codec, m_frame);
        if (r == 0) {
            const AVStream *s = m_fmt->streams[m_stream];
            const int64_t t = m_frame->best_effort_timestamp;
            const int64_t zero = s->start_time == AV_NOPTS_VALUE ? 0 : s->start_time;
            *at = t == AV_NOPTS_VALUE ? -1 : (t - zero) * av_q2d(s->time_base);
            convert(out);
            av_frame_unref(m_frame);
            return true;
        }
        if (r == AVERROR_EOF || m_drained) return false;
        const int p = av_read_frame(m_fmt, m_packet);
        if (p < 0) { m_drained = true; avcodec_send_packet(m_codec, nullptr); continue; }
        if (m_packet->stream_index == m_stream) avcodec_send_packet(m_codec, m_packet);
        av_packet_unref(m_packet);
    }
    return false;
}
bool Decoder::read(std::vector<float> &out) {
    const size_t had = out.size();
    for (;;) {
        double at = -1;
        if (!rawRead(out, &at)) return out.size() > had;
        if (m_skipTo >= 0) {
            // A seek lands a little early: drop what comes before the place asked for.
            if (at >= 0) {
                const size_t frames = (out.size() - had) / 2;
                const double skip = (m_skipTo - at) * Rate;
                if (skip >= double(frames)) { out.resize(had); continue; }
                if (skip > 0) out.erase(out.begin() + had, out.begin() + had + size_t(skip) * 2);
            }
            m_skipTo = -1;
        }
        if (out.size() > had) return true;
    }
}
void Decoder::seek(double seconds) {
    if (!m_fmt) return;
    seconds = qMax(0.0, seconds);
    const AVStream *s = m_fmt->streams[m_stream];
    const int64_t zero = s->start_time == AV_NOPTS_VALUE ? 0 : s->start_time;
    const int64_t t = zero + int64_t(qMax(0.0, seconds - 0.06) / av_q2d(s->time_base));
    avformat_seek_file(m_fmt, m_stream, INT64_MIN, t, t, 0);
    avcodec_flush_buffers(m_codec);
    swr_free(&m_swr);
    m_drained = false;
    m_skipTo = seconds;
}
std::vector<float> Decoder::slice(double from, double to) {
    std::vector<float> out;
    const size_t want = size_t(qMax(0.0, to - from) * Rate) * 2;
    seek(from);
    while (out.size() < want && read(out)) {}
    out.resize(qMin(out.size(), want));
    return out;
}

static QString tag(const AVDictionary *a, const AVDictionary *b, const char *key) {
    for (const AVDictionary *d : {a, b})
        if (const AVDictionaryEntry *e = av_dict_get(d, key, nullptr, 0)) { const QString v = QString::fromUtf8(e->value).trimmed(); if (!v.isEmpty()) return v.left(300); }
    return {};
}
Tags readTags(const QString &path) {
    Tags t;
    AVFormatContext *f = openFile(path, true);
    if (!f) return t;
    const int s = av_find_best_stream(f, AVMEDIA_TYPE_AUDIO, -1, -1, nullptr, 0);
    if (s >= 0) {
        // Ogg keeps its tags on the stream.
        const AVDictionary *a = f->metadata, *b = f->streams[s]->metadata;
        t.sound = true;
        t.title = tag(a, b, "title");
        t.artist = tag(a, b, "artist");
        t.album = tag(a, b, "album");
        t.albumArtist = tag(a, b, "album_artist");
        t.track = tag(a, b, "track").section(QLatin1Char('/'), 0, 0).toInt();
        t.disc = tag(a, b, "disc").section(QLatin1Char('/'), 0, 0).toInt();
        t.duration = f->duration > 0 ? double(f->duration) / AV_TIME_BASE : 0;
    }
    avformat_close_input(&f);
    return t;
}
static QImage shrink(QIODevice *d) {
    QImageReader r(d);
    const QSize s = r.size();
    if (s.isValid() && qMax(s.width(), s.height()) > 700) r.setScaledSize(s.scaled(700, 700, Qt::KeepAspectRatio));
    return r.read();
}
QImage readCover(const QString &path) {
    QImage out;
    if (AVFormatContext *f = openFile(path, true)) {
        for (unsigned i = 0; i < f->nb_streams && out.isNull(); ++i) {
            if (!(f->streams[i]->disposition & AV_DISPOSITION_ATTACHED_PIC)) continue;
            const AVPacket &p = f->streams[i]->attached_pic;
            QByteArray bytes = QByteArray::fromRawData(reinterpret_cast<const char *>(p.data), int(p.size));
            QBuffer buf(&bytes);
            buf.open(QIODevice::ReadOnly);
            out = shrink(&buf);
        }
        avformat_close_input(&f);
    }
    if (!out.isNull()) return out;
    const QDir dir = QFileInfo(path).dir();
    for (const QString &n : dir.entryList({QStringLiteral("cover.*"), QStringLiteral("folder.*"), QStringLiteral("front.*")}, QDir::Files)) {
        QFile file(dir.filePath(n));
        if (file.open(QIODevice::ReadOnly)) out = shrink(&file);
        if (!out.isNull()) return out;
    }
    return out;
}
