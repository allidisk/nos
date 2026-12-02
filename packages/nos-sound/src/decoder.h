#pragma once
#include <QImage>
#include <QString>
#include <atomic>
#include <vector>

struct AVFormatContext;
struct AVCodecContext;
struct AVFrame;
struct AVPacket;
struct SwrContext;

constexpr int Rate = 48000;   // everything is 48 kHz stereo floats inside

// Reads any sound file as 48 kHz stereo.
class Decoder {
public:
    ~Decoder() { close(); }
    bool open(const QString &path);
    void close();
    bool isOpen() const { return m_fmt; }
    double duration() const { return m_duration; }
    // Adds some interleaved stereo to out. False at the end.
    bool read(std::vector<float> &out);
    void seek(double seconds);
    // The stretch from..to, exactly, for playing backwards.
    std::vector<float> slice(double from, double to);
private:
    bool rawRead(std::vector<float> &out, double *at);
    void convert(std::vector<float> &out);
    bool setup();
    AVFormatContext *m_fmt = nullptr;
    AVCodecContext *m_codec = nullptr;
    SwrContext *m_swr = nullptr;
    AVFrame *m_frame = nullptr;
    AVPacket *m_packet = nullptr;
    int m_stream = -1, m_layout = 0, m_format = -1, m_rate = 0;
    double m_duration = 0, m_skipTo = -1;
    bool m_drained = false;
};

struct Tags {
    QString title, artist, album, albumArtist;
    int track = 0, disc = 0;
    double duration = 0;
    bool sound = false;
};
Tags readTags(const QString &path);
QImage readCover(const QString &path);
