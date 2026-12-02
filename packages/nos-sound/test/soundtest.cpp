// Checks decoding, seeking, playing backwards and every effect on a 10 second 440 Hz tone (first argument).
#include "decoder.h"
#include "effects.h"
#include <QGuiApplication>
#include <cmath>
#include <cstdio>

static int bad = 0;
static void check(bool ok, const char *what, double v = 0) { std::printf("%s %s (%.4f)\n", ok ? "ok  " : "FAIL", what, v); bad += !ok; }
// The pitch, from how often the sound crosses zero.
static double hertz(const std::vector<float> &x) {
    const size_t n = x.size() / 2, a = n / 4, b = n * 3 / 4;
    int c = 0;
    for (size_t i = a + 1; i < b; ++i) if (x[(i - 1) * 2] < 0 && x[i * 2] >= 0) ++c;
    return double(c) * Rate / double(b - a);
}
int main(int argc, char **argv) {
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    for (int f = 1; f < argc; ++f) {
        std::printf("--- %s\n", argv[f]);
        Decoder d;
        check(d.open(QString::fromLocal8Bit(argv[f])), "opens");
        std::vector<float> all;
        while (d.read(all)) {}
        check(std::abs(double(all.size()) / 2 / Rate - 10) < 0.08, "length", double(all.size()) / 2 / Rate);
        check(std::abs(hertz(all) - 440) < 2, "pitch", hertz(all));
        d.seek(4);
        std::vector<float> rest;
        while (d.read(rest)) {}
        check(std::abs(double(rest.size()) / 2 / Rate - 6) < 0.08, "seek to 4 s leaves 6 s", double(rest.size()) / 2 / Rate);
        // A stretch cut out of the middle is the same sound as the whole, there.
        const std::vector<float> s = d.slice(3, 3.5);
        check(s.size() == size_t(Rate / 2 * 2), "slice size", double(s.size()));
        double best = 1e9;
        for (int shift = -2400; shift <= 2400 && !s.empty(); ++shift) {
            double err = 0;
            for (size_t i = 0; i < s.size() / 2; i += 37) err += std::abs(s[i * 2] - all[(3 * Rate + shift + i) * 2]);
            best = std::min(best, err / (s.size() / 2 / 37.0));
        }
        check(best < 0.03, "slice matches the whole", best);
        for (Mood m : {Mood{1.5, 0, 0}, Mood{0.6, 0, 0}, Mood{1, 12, 0}, Mood{1, -7, 0}, Mood{2, 5, 0}}) {
            Effects fx;
            std::vector<float> out;
            for (size_t i = 0; i < all.size(); i += 4096) {
                const std::vector<float> in(all.begin() + i, all.begin() + std::min(all.size(), i + 4096));
                const std::vector<float> o = fx.process(in, m, i + 4096 >= all.size());
                out.insert(out.end(), o.begin(), o.end());
            }
            char w[80];
            std::snprintf(w, sizeof w, "speed %.1f pitch %+.0f: length", m.speed, m.pitch);
            check(std::abs(double(out.size()) / 2 / Rate - 10 / m.speed) < 0.15, w, double(out.size()) / 2 / Rate);
            std::snprintf(w, sizeof w, "speed %.1f pitch %+.0f: pitch", m.speed, m.pitch);
            const double want = 440 * std::pow(2, m.pitch / 12);
            check(std::abs(hertz(out) / want - 1) < 0.02, w, hertz(out));
        }
        for (int k = 1; k < int(std::size(Flavors)); ++k) {
            Effects fx;
            const std::vector<float> out = fx.process(all, {1, 0, k}, true);
            float peak = 0, diff = 0;
            bool sane = out.size() == all.size();
            for (size_t i = 0; i < out.size(); ++i) { sane = sane && std::isfinite(out[i]); peak = std::max(peak, std::abs(out[i])); diff += std::abs(out[i] - all[i]); }
            check(sane && peak > 0.02f && peak < 3 && diff / out.size() > 0.005f, Flavors[k], peak);
        }
    }
    std::printf("%d failed\n", bad);
    return bad;
}
