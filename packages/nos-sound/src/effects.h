#pragma once
#include <memory>
#include <vector>

namespace RubberBand { class RubberBandStretcher; }

struct Mood {
    double speed = 1;       // 0.5 to 2
    double pitch = 0;       // half steps, -12 to 12
    int flavor = 0;
};
const char *const Flavors[] = {"Plain", "Boom", "Radio", "Underwater", "Cave", "Robot", "Wobble", "Crunch", "Swirl"};

// Speed, pitch and flavor for interleaved 48 kHz stereo. One per stream: it remembers what came before.
class Effects {
public:
    Effects();
    ~Effects();
    void reset();
    std::vector<float> process(const std::vector<float> &in, const Mood &m, bool last = false);
private:
    void flavor(std::vector<float> &x, int which);
    struct Biquad {
        float b0 = 1, b1 = 0, b2 = 0, a1 = 0, a2 = 0, z1[2] = {}, z2[2] = {};
        void low(float hz, float q = 0.707f);
        void high(float hz, float q = 0.707f);
        void shelf(float hz, float db);
        float run(float x, int c) { const float y = b0 * x + z1[c]; z1[c] = b1 * x - a1 * y + z2[c]; z2[c] = b2 * x - a2 * y; return y; }
        void clear() { z1[0] = z1[1] = z2[0] = z2[1] = 0; }
    };
    std::unique_ptr<RubberBand::RubberBandStretcher> m_stretch;
    bool m_stretching = false;
    int m_drop = 0;          // what the stretcher adds at the start
    int m_last = 0;          // flavor
    Biquad m_f[4];
    std::vector<float> m_delay[8];
    size_t m_at = 0;
    double m_t = 0;
    float m_hold[2] = {};
    int m_count = 0;
};
