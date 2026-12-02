// Sums, conversions and bases, against answers worked out elsewhere.
#include "desk.h"
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QLocale>
#include <cstdio>

static int bad = 0, done = 0;
static void is(const char *sum, const char *want, bool degrees = true, int line = 0) {
    ++done;
    const Answer a = sums::work(QString::fromUtf8(sum), degrees);
    const QString got = a.ok() ? sums::show(a.value) : QStringLiteral("!") + a.error;
    if (got != QString::fromUtf8(want)) { ++bad; std::printf("FAILED %d: %s = %s, not %s\n", line, sum, qPrintable(got), want); }
}
#define IS(s, w) is(s, w, true, __LINE__)
#define RAD(s, w) is(s, w, false, __LINE__)
static void no(const char *sum, bool unfinished, int line) {
    ++done;
    const Answer a = sums::work(QString::fromUtf8(sum), true);
    if (a.ok() || a.unfinished != unfinished) { ++bad; std::printf("FAILED %d: %s gave %s (%d)\n", line, sum, a.ok() ? qPrintable(sums::show(a.value)) : qPrintable(a.error), a.unfinished); }
}
#define NO(s) no(s, false, __LINE__)
#define NOTYET(s) no(s, true, __LINE__)
#define CHECK(x) do { ++done; if (!(x)) { ++bad; std::printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)

int main(int argc, char **argv) {
    qputenv("XDG_CONFIG_HOME", "/tmp/sumstest");
    QCoreApplication app(argc, argv);
    QLocale::setDefault(QLocale(QLocale::English, QLocale::UnitedStates));
    IS("1+1", "2"); IS("0.1+0.2", "0.3"); IS("0.1+0.2-0.3", "0"); IS("1/3*3", "1"); IS("1-0.9", "0.1"); IS("1/3", "0.3333333333333333"); IS("2/3", "0.6666666666666667");
    IS("2+3*4", "14"); IS("(2+3)*4", "20"); IS("2*3+4", "10"); IS("8/4/2", "1"); IS("8-4-2", "2"); IS("-2^2", "−4"); IS("(-2)^2", "4"); IS("2^3^2", "512"); IS("2^-1", "0.5"); IS("--3", "3"); IS("2--3", "5"); IS("2×−3", "−6");
    IS("2π", "6.283185307179586"); IS("2(3+4)", "14"); IS("(1+2)(3+4)", "21"); IS("3√16", "12"); IS("2 sin 30", "1"); IS("√(9+16)", "5"); IS("√2^2", "2"); IS("sqrt(2)*sqrt(2)", "2");
    IS("5!", "120"); IS("0!", "1"); IS("20!", "2,432,902,008,176,640,000"); IS("3!!", "720"); IS("-3!", "−6"); IS("170!", "7.257415615307999 × 10³⁰⁶"); IS("25!/24!", "25");
    IS("10%", "0.1"); IS("200+10%", "220"); IS("200-10%", "180"); IS("200*10%", "20"); IS("50%*50%", "0.25"); IS("100+10%+10%", "121"); IS("10%+5", "5.1"); IS("3²+4²", "25"); IS("2³", "8");
    IS("1e3", "1,000"); IS("3e8", "300,000,000"); IS("1.5e-3", "0.0015"); IS("2e", "5.43656365691809"); IS("e", "2.718281828459045"); IS("pi", "3.141592653589793");
    IS("1234567.891", "1,234,567.891"); IS("2^64", "18,446,744,073,709,551,616"); IS("2^100", "1.267650600228229 × 10³⁰"); IS("10^-7", "0.0000001"); IS("10^-8", "1 × 10⁻⁸"); IS("1/7", "0.1428571428571429"); IS("99999999999999999999", "99,999,999,999,999,999,999");
    IS("sin(30)", "0.5"); IS("sin 180", "0"); IS("cos 60", "0.5"); IS("cos 90", "0"); IS("cos(-60)", "0.5"); IS("sin(-30)", "−0.5"); IS("sin 330", "−0.5"); IS("cos 180", "−1"); IS("tan 45", "1"); IS("tan 135", "−1"); IS("tan(-45)", "−1"); IS("sin 450", "1"); IS("sin 45", "0.7071067811865475"); IS("tan 60", "1.732050807568877"); IS("asin 0.5", "30"); IS("acos 0", "90"); IS("atan 1", "45");
    IS("sin 0", "0"); IS("sin 210", "−0.5"); IS("cos 240", "−0.5"); IS("cos 300", "0.5"); IS("sin 270", "−1");
    RAD("sin π", "0"); RAD("cos π", "−1"); RAD("sin(π/6)", "0.5"); RAD("atan 1", "0.7853981633974483"); RAD("sin 0", "0"); RAD("sin 0.0000001", "9.999999999999983 × 10⁻⁸"); RAD("tan π", "0");
    IS("ln e", "1"); IS("log 1000", "3"); IS("log(0.001)", "−3"); IS("exp 1", "2.718281828459045"); IS("e^2", "7.38905609893065"); IS("cbrt 27", "3"); IS("27^(1/3)", "3"); IS("(-27)^(1/3)", "−3"); IS("(-8)^(1/3)", "−2"); IS("abs(-3)", "3");
    IS("round 2.5", "3"); IS("floor(0.1*30)", "3"); IS("floor(-1.5)", "−2"); IS("ceil 1.2", "2"); IS("10 mod 3", "1"); IS("-1 mod 12", "11"); IS("5.5 mod 2", "1.5"); IS("1 mod 0.1", "0"); IS("0.3 mod 0.1", "0");
    IS("(2+3", "5"); IS("sin(30", "0.5"); IS("  7  ", "7"); IS(".5", "0.5"); IS("5.", "5"); IS("1000000*1000000", "1,000,000,000,000"); IS("0", "0"); IS("-0", "0"); IS("SIN(30)", "0.5"); IS("0^0", "1"); IS("1.10", "1.1");
    IS("1,234+1", "1,235"); IS("1,234,567", "1,234,567"); NO("1,23"); NO("12,3456");
    NO("1/0"); NO("5 mod 0"); NO("0^-1"); NO("√-1"); NO("ln 0"); NO("log(-1)"); NO("asin 2"); NO("tan 90"); NO("(-2)^0.5"); NO("2.5!"); NO("(-1)!"); NO("99999!"); NO("2)"); NO("1 2"); NO("foo(2)"); NO("2+*3"); NO("()"); NO("1..2"); NO("9^9^9^9^9");
    NOTYET(""); NOTYET("2+"); NOTYET("2*("); NOTYET("sin"); NOTYET("si"); NOTYET("√"); NOTYET("2^"); NOTYET("5 m"); NOTYET("."); NOTYET("-");
    no(std::string(400, '(').c_str(), false, __LINE__);
    no(std::string(400, '-').c_str(), false, __LINE__);
    { QElapsedTimer t; t.start(); no("9^9^9^9", false, __LINE__); IS("20000!/19999!", "20,000"); CHECK(t.elapsed() < 500); }
    // A comma for a point
    { const Answer a = sums::work(QStringLiteral("1,5+1"), true, nullptr, u','); CHECK(a.ok() && sums::show(a.value, u',', u'.') == "2,5"); }
    // Going on from a rounded answer
    Desk d;
    QVariantMap r = d.finish("1/3");
    CHECK(r["plain"] == "0.3333333333333333" && d.look(r["plain"].toString() + QString::fromUtf8("×3"))["answer"] == "1");
    CHECK(d.look("0.33333333333333339")["answer"] == "0.3333333333333334" && d.look(QString::fromUtf8("2×0.3333333333333333"))["answer"] == "0.6666666666666666");
    r = d.finish("10^30/3");
    CHECK(d.look(r["plain"].toString() + QString::fromUtf8("×3"))["answer"] == QString::fromUtf8("1 × 10³⁰"));
    r = d.finish("0-5");
    CHECK(r["plain"] == "-5" && d.look(r["plain"].toString() + "+1")["answer"] == QString::fromUtf8("−4") && d.look("-5^2")["answer"] == "25");
    CHECK(d.history().size() == 3 && d.finish("1/0").contains("error") && d.history().size() == 3 && d.finish("7")["answer"] == "7" && d.history().size() == 3);
    CHECK(d.tidy("2*3/4[1]") == QString::fromUtf8("2×3÷4(1)"));
    d.clearHistory();
    // Conversions
    const auto conv = [&](const char *n, const char *k, const char *a, const char *b) {
        const QVariantList ks = d.kinds();
        for (int i = 0; i < ks.size(); ++i) if (ks[i].toMap()["name"] == k) {
            const QVariantList us = ks[i].toMap()["units"].toList();
            int f = -1, t = -1;
            for (int j = 0; j < us.size(); ++j) { if (us[j].toMap()["name"] == a) f = j; if (us[j].toMap()["name"] == b) t = j; }
            return d.convert(QString::fromUtf8(n), i, f, t);
        }
        return QString();
    };
    CHECK(conv("1", "Length", "Miles", "Kilometers") == "1.609344" && conv("12", "Length", "Inches", "Feet") == "1" && conv("5*2", "Length", "Feet", "Inches") == "120" && conv("1", "Length", "Yards", "Feet") == "3");
    CHECK(conv("1", "Weight", "Pounds", "Ounces") == "16" && conv("1", "Weight", "Stone", "Pounds") == "14" && conv("1", "Weight", "Kilograms", "Pounds") == "2.204622622");
    CHECK(conv("100", "Temperature", "Celsius", "Fahrenheit") == "212" && conv("-40", "Temperature", "Fahrenheit", "Celsius") == QString::fromUtf8("−40") && conv("0", "Temperature", "Kelvin", "Celsius") == QString::fromUtf8("−273.15")
          && conv("98.6", "Temperature", "Fahrenheit", "Celsius") == "37" && conv("25", "Temperature", "Celsius", "Kelvin") == "298.15" && conv("32", "Temperature", "Fahrenheit", "Celsius") == "0");
    CHECK(conv("1", "Volume", "US gallons", "US cups") == "16" && conv("1", "Volume", "US cups", "US tablespoons") == "16" && conv("1", "Volume", "US tablespoons", "US teaspoons") == "3" && conv("1", "Volume", "UK gallons", "Liters") == "4.54609" && conv("1", "Volume", "US cups", "Milliliters") == "236.5882365");
    CHECK(conv("1", "Area", "Acres", "Square feet") == "43,560" && conv("1", "Area", "Square miles", "Acres") == "640" && conv("1", "Area", "Hectares", "Square meters") == "10,000");
    CHECK(conv("100", "Speed", "Kilometers an hour", "Miles an hour") == "62.13711922" && conv("36", "Speed", "Kilometers an hour", "Meters a second") == "10");
    CHECK(conv("1", "Time", "Weeks", "Hours") == "168" && conv("1", "Data", "Gibibytes", "Megabytes") == "1,073.741824" && conv("1", "Data", "Bytes", "Bits") == "8" && conv("1", "Data", "Gigabits", "Megabytes") == "125");
    CHECK(conv("1", "Energy", "Kilowatt hours", "Kilojoules") == "3,600" && conv("1", "Pressure", "Atmospheres", "Pounds a square inch") == "14.69594878" && conv("1", "Power", "Horsepower", "Watts") == "745.6998716");
    CHECK(conv("180", "Angle", "Degrees", "Radians") == "3.141592654" && conv("1", "Angle", "Turns", "Degrees") == "360" && conv("2+", "Length", "Miles", "Feet").isEmpty() && d.convert("1", 99, 0, 0).isEmpty() && d.convert("1", 0, -1, 99).isEmpty());
    // Every unit there and back again
    const QVariantList ks = d.kinds();
    for (int k = 0; k < ks.size(); ++k) {
        const int n = int(ks[k].toMap()["units"].toList().size());
        for (int a = 0; a < n; ++a) for (int b = 0; b < n; ++b) CHECK(d.convert("1", k, a, b) != QString() && (a != b || d.convert("7", k, a, b) == "7"));
    }
    // Bases
    CHECK(d.inBase("255", 10, 16) == "FF" && d.inBase("ff", 16, 2) == "1111 1111" && d.inBase("0xDEADBEEF", 16, 10) == "3 735 928 559" && d.inBase("777", 8, 10) == "511" && d.inBase("-10", 10, 2) == "-1010" && d.inBase("0", 10, 2) == "0");
    CHECK(d.inBase("18446744073709551615", 10, 16) == "FFFF FFFF FFFF FFFF" && d.inBase("1000", 10, 8) == "1 750" && d.inBase("65536", 10, 16) == "1 0000" && d.inBase("1000000", 2, 10) == "64");
    CHECK(d.inBase("12", 2, 10).isEmpty() && d.inBase("G", 16, 10).isEmpty() && d.inBase("", 10, 2).isEmpty() && d.inBase("1.5", 10, 2).isEmpty() && d.inBase("-", 10, 2).isEmpty() && d.inBase(QString(240, u'9'), 10, 2).isEmpty());
    std::printf("%d checks, %d failed\n", done, bad);
    return bad ? 1 : 0;
}
