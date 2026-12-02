#pragma once
#include <QString>
#include <mpfr.h>

// Arithmetic with 256 bits to spare, so that 0.1 + 0.2 is 0.3 and 1 / 3 * 3 is 1.
class Num {
public:
    static constexpr int Bits = 256;
    Num() { mpfr_init2(v, Bits); mpfr_set_zero(v, 1); }
    Num(const Num &o) { mpfr_init2(v, Bits); mpfr_set(v, o.v, MPFR_RNDN); }
    Num &operator=(const Num &o) { mpfr_set(v, o.v, MPFR_RNDN); return *this; }
    ~Num() { mpfr_clear(v); }
    mpfr_t v;
};
struct Answer {
    Num value;
    QString error;             // what went wrong, or nothing
    bool unfinished = false;   // it is only not complete yet, so nothing to complain about while typing
    bool ok() const { return error.isEmpty(); }
};
namespace sums {
struct Known { QString text; Num value; };                 // a result shown rounded, and what it really was
Answer work(const QString &sum, bool degrees, const Known *known = nullptr, QChar point = u'.');
QString show(const Num &n, QChar point = u'.', QChar group = u',', int digits = 16);   // to read
QString plain(const Num &n, QChar point = u'.');           // to type in again
bool parseBase(const QString &digits, int base, Num *out);  // whole numbers
QString inBase(const Num &n, int base);                    // empty if it is not a whole number, or too long
}
