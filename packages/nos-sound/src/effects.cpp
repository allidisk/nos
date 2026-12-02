#include "effects.h"
#include "decoder.h"
#include <algorithm>
#include <cmath>
#include <rubberband/RubberBandStretcher.h>

using RubberBand::RubberBandStretcher;
static constexpr float Pi = 3.14159265f;

void Effects::Biquad::low(float hz, float q) {
    const float w = 2 * Pi * hz / Rate, c = std::cos(w), al = std::sin(w) / (2 * q), a0 = 1 + al;
    b0 = (1 - c) / 2 / a0; b1 = (1 - c) / a0; b2 = b0; a1 = -2 * c / a0; a2 = (1 - al) / a0;
}
void Effects::Biquad::high(float hz, float q) {
    const float w = 2 * Pi * hz / Rate, c = std::cos(w), al = std::sin(w) / (2 * q), a0 = 1 + al;
    b0 = (1 + c) / 2 / a0; b1 = -(1 + c) / a0; b2 = b0; a1 = -2 * c / a0; a2 = (1 - al) / a0;
}
void Effects::Biquad::shelf(float hz, float db) {
    const float A = std::pow(10.f, db / 40), w = 2 * Pi * hz / Rate, c = std::cos(w), al = std::sin(w) / 2 * std::sqrt(2.f), s = 2 * std::sqrt(A) * al;
    const float a0 = (A + 1) + (A - 1) * c + s;
    b0 = A * ((A + 1) - (A - 1) * c + s) / a0;
    b1 = 2 * A * ((A - 1) - (A + 1) * c) / a0;
    b2 = A * ((A + 1) - (A - 1) * c - s) / a0;
    a1 = -2 * ((A - 1) + (A + 1) * c) / a0;
    a2 = ((A + 1) + (A - 1) * c - s) / a0;
}

Effects::Effects() { for (auto &d : m_delay) d.assign(16384, 0.f); }
Effects::~Effects() = default;
void Effects::reset() {
    m_stretch.reset();
    m_stretching = false;
    for (auto &f : m_f) f.clear();
    for (auto &d : m_delay) std::fill(d.begin(), d.end(), 0.f);
    m_hold[0] = m_hold[1] = 0;
}

std::vector<float> Effects::process(const std::vector<float> &in, const Mood &m, bool last) {
    std::vector<float> out;
    const bool want = std::abs(m.speed - 1) > 0.004 || std::abs(m.pitch) > 0.02;
    if (want) {
        if (!m_stretch) {
            m_stretch = std::make_unique<RubberBandStretcher>(Rate, 2, RubberBandStretcher::OptionProcessRealTime | RubberBandStretcher::OptionEngineFaster | RubberBandStretcher::OptionPitchHighConsistency | RubberBandStretcher::OptionChannelsTogether);
            m_stretch->setMaxProcessSize(2048);
            m_stretching = false;
        }
        m_stretch->setTimeRatio(1.0 / m.speed);
        m_stretch->setPitchScale(std::pow(2.0, m.pitch / 12));
        if (!m_stretching) {
            // The stretcher needs a run-up, which comes out again at the front.
            m_stretch->reset();
            std::vector<float> quiet(m_stretch->getPreferredStartPad(), 0.f);
            const float *q[2] = {quiet.data(), quiet.data()};
            for (size_t i = 0; i < quiet.size(); i += 1024) { const float *p[2] = {q[0] + i, q[1] + i}; m_stretch->process(p, std::min<size_t>(1024, quiet.size() - i), false); }
            m_drop = int(m_stretch->getStartDelay());
            m_stretching = true;
        }
        const size_t frames = in.size() / 2;
        std::vector<float> l(1024), r(1024), ol, orr;
        auto take = [&] {
            int got;
            while ((got = m_stretch->available()) > 0) {
                ol.resize(got); orr.resize(got);
                float *o[2] = {ol.data(), orr.data()};
                got = int(m_stretch->retrieve(o, got));
                for (int i = 0; i < got; ++i) { if (m_drop > 0) { --m_drop; continue; } out.push_back(ol[i]); out.push_back(orr[i]); }
            }
        };
        for (size_t i = 0; i < frames || (last && i == 0); i += 1024) {
            const size_t n = std::min<size_t>(1024, frames - i);
            for (size_t k = 0; k < n; ++k) { l[k] = in[(i + k) * 2]; r[k] = in[(i + k) * 2 + 1]; }
            const float *p[2] = {l.data(), r.data()};
            m_stretch->process(p, n, last && i + n >= frames);
            take();
        }
        if (last) { take(); m_stretching = false; }
    } else {
        m_stretching = false;
        out = in;
    }
    if (m.flavor != m_last) {
        m_last = m.flavor;
        for (auto &f : m_f) f.clear();
        for (auto &d : m_delay) std::fill(d.begin(), d.end(), 0.f);
    }
    if (m.flavor) flavor(out, m.flavor);
    return out;
}

// Reads a delay line part of the way between two samples.
static float tap(const std::vector<float> &d, size_t at, float back) {
    const float p = float(at) + d.size() - back;
    const size_t i = size_t(p);
    const float f = p - i;
    return d[i % d.size()] * (1 - f) + d[(i + 1) % d.size()] * f;
}

void Effects::flavor(std::vector<float> &x, int which) {
    const size_t n = x.size() / 2, mask = 16383;
    switch (which) {
    case 1: m_f[0].shelf(140, 9); break;
    case 2: m_f[0].high(420); m_f[1].low(2900); break;
    case 4: m_f[0].low(4200); break;
    case 7: m_f[0].low(6500); break;
    }
    for (size_t i = 0; i < n; ++i) {
        float &a = x[i * 2], &b = x[i * 2 + 1];
        m_t += 1.0 / Rate;
        const float t = float(m_t);
        m_at = (m_at + 1) & mask;
        switch (which) {
        case 1:   // Boom
            a = m_f[0].run(a, 0) * 0.7f; b = m_f[0].run(b, 1) * 0.7f;
            break;
        case 2: { // Radio
            float m = (a + b) * 0.5f;
            m = m_f[1].run(m_f[0].run(m, 0), 0);
            a = b = std::tanh(m * 3.2f) * 0.6f;
            break;
        }
        case 3: { // Underwater
            if ((i & 63) == 0) m_f[0].low(520 + 260 * std::sin(t * 2.1f), 1.6f);
            m_delay[0][m_at] = m_f[0].run(a, 0); m_delay[1][m_at] = m_f[0].run(b, 1);
            a = tap(m_delay[0], m_at, 400 + 160 * std::sin(t * 3.1f)) * 1.5f;
            b = tap(m_delay[1], m_at, 400 + 160 * std::sin(t * 2.7f + 1)) * 1.5f;
            break;
        }
        case 4: { // Cave
            static const int len[4] = {4799, 5501, 6997, 8009};
            const float in = m_f[0].run((a + b) * 0.5f, 0);
            float l = 0, r = 0;
            for (int k = 0; k < 4; ++k) {
                const float y = m_delay[k][(m_at - len[k]) & mask];
                m_delay[k][m_at] = in * 0.5f + y * 0.72f;
                (k & 1 ? r : l) += y;
            }
            const float al = m_delay[4][(m_at - 1103) & mask], ar = m_delay[5][(m_at - 1327) & mask];
            const float vl = l - al * 0.6f, vr = r - ar * 0.6f;
            m_delay[4][m_at] = vl; m_delay[5][m_at] = vr;
            a = a * 0.7f + (al + vl * 0.6f) * 0.5f;
            b = b * 0.7f + (ar + vr * 0.6f) * 0.5f;
            break;
        }
        case 5: { // Robot
            const float m = (a + b) * 0.5f * std::sin(2 * Pi * 58 * std::fmod(t, 1.f));
            const float y = m_delay[0][(m_at - 420) & mask];
            m_delay[0][m_at] = m + y * 0.62f;
            a = b = (m + y) * 1.1f;
            break;
        }
        case 6: { // Wobble
            m_delay[0][m_at] = a; m_delay[1][m_at] = b;
            const float back = 260 + 130 * std::sin(2 * Pi * std::fmod(t * 4.6f, 1.f)), gain = 0.8f + 0.2f * std::sin(2 * Pi * std::fmod(t * 4.6f + 0.3f, 1.f));
            a = tap(m_delay[0], m_at, back) * gain; b = tap(m_delay[1], m_at, back) * gain;
            break;
        }
        case 7:   // Crunch
            if (++m_count >= 6) { m_count = 0; m_hold[0] = std::round(a * 14) / 14; m_hold[1] = std::round(b * 14) / 14; }
            a = m_f[0].run(m_hold[0], 0) * 0.9f; b = m_f[0].run(m_hold[1], 1) * 0.9f;
            break;
        case 8: { // Swirl
            m_delay[0][m_at] = a; m_delay[1][m_at] = b;
            const float s = std::sin(t * 1.9f), l = tap(m_delay[0], m_at, 700 + 420 * s), r = tap(m_delay[1], m_at, 700 - 420 * s);
            const float pan = 0.5f + 0.4f * std::sin(t * 1.1f);
            a = (a * 0.6f + r * 0.6f) * (0.6f + 0.6f * (1 - pan)); b = (b * 0.6f + l * 0.6f) * (0.6f + 0.6f * pan);
            break;
        }
        }
    }
    if (m_t > 3600) m_t = 0;
}
