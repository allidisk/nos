#include "sums.h"
#include <QStringList>
#include <algorithm>
#include <string>

using namespace Qt::StringLiterals;

namespace {
constexpr auto R = MPFR_RNDN;

// Reads a sum the way it is written on paper.
class Reader {
public:
    Reader(const QString &s, bool degrees, const sums::Known *known, QChar point) : s(s), deg(degrees), known(known), point(point) {}
    Answer run() {
        Answer a;
        if (s.size() > 1000) { a.error = u"That is too long."_s; return a; }
        skip();
        if (i >= s.size()) { a.error = u"Nothing to work out."_s; a.unfinished = true; return a; }
        a.value = sum();
        skip();
        if (!bad && i < s.size()) fail(s[i] == u')' ? u"There is a ) too many."_s : u"That is not a sum."_s);
        if (!bad && mpfr_nan_p(a.value.v)) fail(u"That has no answer."_s);
        if (!bad && mpfr_inf_p(a.value.v)) fail(u"That is too big."_s);
        if (bad) { a.error = why; a.unfinished = ended; }
        return a;
    }
private:
    const QString s;
    const bool deg;
    const sums::Known *known;
    const QChar point;
    qsizetype i = 0;
    int depth = 0;
    bool bad = false, ended = false, given = false, used = false;
    QString why;

    void skip() { while (i < s.size() && s[i].isSpace()) ++i; }
    void fail(const QString &w) { if (bad) return; bad = true; why = w; }
    void need(const QString &w) { if (bad) return; skip(); ended = i >= s.size(); fail(w); }
    bool eat(QChar a, QChar b = {}) { skip(); if (i < s.size() && (s[i] == a || (!b.isNull() && s[i] == b))) { ++i; return true; } return false; }
    // What is left after two nearly equal numbers cancel is noise from rounding.
    static void clean(Num &r, const Num &a, const Num &b) {
        if (mpfr_zero_p(r.v) || !mpfr_number_p(r.v)) return;
        const mpfr_exp_t big = std::max(mpfr_zero_p(a.v) ? mpfr_get_emin() : mpfr_get_exp(a.v), mpfr_zero_p(b.v) ? mpfr_get_emin() : mpfr_get_exp(b.v));
        if (mpfr_get_exp(r.v) < big - 220) mpfr_set_zero(r.v, 1);
    }
    struct Part { Num n; bool percent = false; };

    Num sum() {
        if (++depth > 120) { fail(u"That is too deep."_s); return {}; }
        Num a = product().n;
        while (!bad) {
            const bool plus = eat(u'+');
            if (!plus && !eat(u'-', u'−')) break;
            Part b = product();
            if (bad) break;
            // 200 + 10% is 220
            if (b.percent) mpfr_mul(b.n.v, b.n.v, a.v, R);
            Num r;
            if (plus) mpfr_add(r.v, a.v, b.n.v, R); else mpfr_sub(r.v, a.v, b.n.v, R);
            clean(r, a, b.n);
            a = r;
        }
        --depth;
        return a;
    }
    Part product() {
        Part a = sign();
        while (!bad) {
            skip();
            if (eat(u'*', u'×') || eat(u'⋅', u'·')) { const Part b = sign(); mpfr_mul(a.n.v, a.n.v, b.n.v, R); }
            else if (eat(u'/', u'÷')) {
                const Part b = sign();
                if (!bad && mpfr_zero_p(b.n.v)) fail(u"Nothing can be divided by zero."_s);
                mpfr_div(a.n.v, a.n.v, b.n.v, R);
            } else if (s.mid(i, 3).toLower() == u"mod"_s) {
                i += 3;
                const Part b = sign();
                if (!bad && mpfr_zero_p(b.n.v)) fail(u"Nothing can be divided by zero."_s);
                // Takes the sign of what it is divided by, so -1 mod 12 is 11.
                Num q;
                mpfr_div(q.v, a.n.v, b.n.v, R);
                mpfr_floor(q.v, q.v);
                mpfr_mul(q.v, q.v, b.n.v, R);
                Num r;
                mpfr_sub(r.v, a.n.v, q.v, R);
                clean(r, a.n, q);
                a.n = r;
            } else if (i < s.size() && (s[i] == u'(' || s[i] == u'√' || s[i].isLetter())) { const Part b = power(); mpfr_mul(a.n.v, a.n.v, b.n.v, R); }   // 2π, 3(4)
            else break;
            a.percent = false;
        }
        return a;
    }
    Part sign() {
        if (++depth > 120) { fail(u"That is too deep."_s); return {}; }
        Part p;
        // A result that was shown rounded counts as what it really was, sign and all.
        if (known && i == 0 && !known->text.isEmpty() && s.startsWith(known->text)) {
            const qsizetype e = known->text.size();
            if (e >= s.size() || !(s[e].isDigit() || s[e] == point || s[e] == u'e' || s[e] == u'E')) { i = e; given = true; }
        }
        if (given && i == known->text.size() && !used) p = power();
        else if (eat(u'-', u'−')) { p = sign(); mpfr_neg(p.n.v, p.n.v, R); }
        else if (eat(u'+')) p = sign();
        else p = power();
        --depth;
        return p;
    }
    Part power() {
        Part a = after();
        if (bad || !eat(u'^')) return a;
        const Num b = sign().n;       // to the right first: 2^3^2 is 2^9
        if (bad) return a;
        a.percent = false;
        if (mpfr_zero_p(a.n.v) && mpfr_sgn(b.v) < 0) { fail(u"Nothing can be divided by zero."_s); return a; }
        // Odd roots of negative numbers do have an answer
        Num inv, near;
        if (mpfr_sgn(a.n.v) < 0 && !mpfr_integer_p(b.v)) {
            mpfr_ui_div(inv.v, 1, b.v, R);
            mpfr_rint(near.v, inv.v, R);
            Num diff;
            mpfr_sub(diff.v, inv.v, near.v, R);
            clean(diff, inv, near);
            if (mpfr_zero_p(diff.v) && mpfr_fits_slong_p(near.v, R) && mpfr_get_si(near.v, R) % 2) {
                mpfr_neg(a.n.v, a.n.v, R);
                mpfr_pow(a.n.v, a.n.v, b.v, R);
                mpfr_neg(a.n.v, a.n.v, R);
                return a;
            }
        }
        mpfr_pow(a.n.v, a.n.v, b.v, R);
        return a;
    }
    Part after() {
        Part a{one(), false};
        while (!bad) {
            if (eat(u'!')) {
                if (!mpfr_integer_p(a.n.v) || mpfr_sgn(a.n.v) < 0) { fail(u"Only whole numbers have a factorial."_s); break; }
                if (mpfr_cmp_ui(a.n.v, 20000) > 0) { fail(u"That is too big."_s); break; }
                mpfr_fac_ui(a.n.v, mpfr_get_ui(a.n.v, R), R);
                a.percent = false;
            } else if (eat(u'%')) { mpfr_div_ui(a.n.v, a.n.v, 100, R); a.percent = true; }
            else if (eat(u'²')) { mpfr_sqr(a.n.v, a.n.v, R); a.percent = false; }
            else if (eat(u'³')) { mpfr_pow_ui(a.n.v, a.n.v, 3, R); a.percent = false; }
            else break;
        }
        return a;
    }
    Num one() {
        skip();
        Num n;
        if (bad) return n;
        if (i >= s.size() && (!given || used)) { need(u"Something is missing at the end."_s); return n; }
        if (given && !used) { used = true; return known->value; }
        const QChar c = s[i];
        if (c == u'(') {
            ++i;
            n = sum();
            // A bracket left open at the very end closes by itself.
            if (!bad && !eat(u')')) { skip(); if (i < s.size()) fail(u"A ) is missing."_s); }
            return n;
        }
        if (c == u'√') { ++i; n = sign().n; return root(n); }
        if (c.isDigit() || c == point) return number();
        if (c.isLetter()) return word();
        fail(c == u')' ? u"Something is missing before the )."_s : u"That is not a sum."_s);
        return n;
    }
    Num root(Num n) {
        if (!bad && mpfr_sgn(n.v) < 0) fail(u"A negative number has no square root."_s);
        mpfr_sqrt(n.v, n.v, R);
        return n;
    }
    Num number() {
        std::string t;
        bool digits = false, dot = false;
        for (; i < s.size(); ++i) {
            const QChar c = s[i];
            if (c.isDigit()) { t += char('0' + c.digitValue()); digits = true; }
            else if (c == point && !dot) { t += '.'; dot = true; }
            // Pasted with its thousands marked
            else if (digits && !dot && c == (point == u',' ? u'.' : u',') && i + 3 < s.size() && s[i + 1].isDigit() && s[i + 2].isDigit() && s[i + 3].isDigit() && (i + 4 >= s.size() || !s[i + 4].isDigit())) continue;
            else break;
        }
        Num n;
        if (!digits) { need(u"That is not a number."_s); if (i < s.size()) ended = false; return n; }
        // 3e8, but not 3e, which is three times e
        qsizetype k = i;
        if (k < s.size() && (s[k] == u'e' || s[k] == u'E')) {
            ++k;
            std::string e = "e";
            if (k < s.size() && (s[k] == u'+' || s[k] == u'-' || s[k] == u'−')) { e += s[k] == u'+' ? '+' : '-'; ++k; }
            const qsizetype from = k;
            while (k < s.size() && s[k].isDigit()) e += char('0' + s[k++].digitValue());
            if (k > from && k - from < 8) { t += e; i = k; }
        }
        mpfr_set_str(n.v, t.c_str(), 10, R);
        return n;
    }
    Num word() {
        Num n;
        if (s[i] == u'π') { ++i; mpfr_const_pi(n.v, R); return n; }
        const qsizetype from = i;
        while (i < s.size() && s[i].isLetter() && s[i] != u'π') ++i;
        QString w = s.mid(from, i - from).toLower();
        if (w == u"pi"_s) { mpfr_const_pi(n.v, R); return n; }
        if (w == u"e"_s) { mpfr_set_ui(n.v, 1, R); mpfr_exp(n.v, n.v, R); return n; }
        static const QStringList names{u"sin"_s, u"cos"_s, u"tan"_s, u"asin"_s, u"acos"_s, u"atan"_s, u"ln"_s, u"log"_s, u"sqrt"_s, u"cbrt"_s, u"abs"_s, u"round"_s, u"floor"_s, u"ceil"_s, u"exp"_s,
                                       u"sinh"_s, u"cosh"_s, u"tanh"_s};
        if (!names.contains(w)) {
            // Half a name at the end is only not finished yet.
            bool begun = false;
            for (const QString &k : names) begun |= k.startsWith(w);
            fail(u"What is %1?"_s.arg(w));
            ended = i >= s.size() && (begun || w == u"m"_s || w == u"mo"_s || w == u"p"_s);
            return n;
        }
        // sin(30) or sin 30
        Num x;
        if (eat(u'(')) { x = sum(); if (!bad && !eat(u')')) { skip(); if (i < s.size()) fail(u"A ) is missing."_s); } }
        else x = power().n;
        if (bad) return n;
        if (w == u"sin"_s || w == u"cos"_s || w == u"tan"_s) return circle(w, x);
        if (w == u"asin"_s || w == u"acos"_s || w == u"atan"_s) {
            if (w != u"atan"_s && mpfr_cmpabs_ui(x.v, 1) > 0) { fail(u"That has no answer."_s); return n; }
            if (w == u"asin"_s) mpfr_asin(n.v, x.v, R); else if (w == u"acos"_s) mpfr_acos(n.v, x.v, R); else mpfr_atan(n.v, x.v, R);
            if (deg) { Num pi; mpfr_const_pi(pi.v, R); mpfr_mul_ui(n.v, n.v, 180, R); mpfr_div(n.v, n.v, pi.v, R); }
            return n;
        }
        if (w == u"ln"_s || w == u"log"_s) {
            if (mpfr_sgn(x.v) <= 0) { fail(u"Only numbers above zero have a logarithm."_s); return n; }
            if (w == u"ln"_s) mpfr_log(n.v, x.v, R); else mpfr_log10(n.v, x.v, R);
            return n;
        }
        if (w == u"sqrt"_s) return root(x);
        if (w == u"cbrt"_s) mpfr_cbrt(n.v, x.v, R);
        else if (w == u"abs"_s) mpfr_abs(n.v, x.v, R);
        else if (w == u"round"_s) mpfr_round(n.v, settled(x).v);
        else if (w == u"floor"_s) mpfr_floor(n.v, settled(x).v);
        else if (w == u"ceil"_s) mpfr_ceil(n.v, settled(x).v);
        else if (w == u"exp"_s) mpfr_exp(n.v, x.v, R);
        else if (w == u"sinh"_s) mpfr_sinh(n.v, x.v, R);
        else if (w == u"cosh"_s) mpfr_cosh(n.v, x.v, R);
        else if (w == u"tanh"_s) mpfr_tanh(n.v, x.v, R);
        return n;
    }
    // Within rounding of a whole number is that number: floor(0.1 × 30) is 3.
    static Num settled(const Num &x) {
        Num w, d;
        mpfr_rint(w.v, x.v, R);
        mpfr_sub(d.v, x.v, w.v, R);
        clean(d, x, w);
        return mpfr_zero_p(d.v) ? w : x;
    }
    Num circle(const QString &w, Num x) {
        Num n;
        if (deg) {
            // Round turns come out exactly: sin 180 is 0, cos 60 is a half.
            Num turn;
            mpfr_set_ui(turn.v, 360, R);
            mpfr_fmod(x.v, x.v, turn.v, R);
            if (mpfr_sgn(x.v) < 0) mpfr_add_ui(x.v, x.v, 360, R);
            if (mpfr_integer_p(x.v)) {
                const long d = mpfr_get_si(x.v, R) % 360;
                static const int half[12] = {0, 1, 99, 2, 99, 1, 0, -1, 99, -2, 99, -1};   // sin, in halves, each 30 degrees
                const auto sine = [&](long a) { return a % 30 ? 99 : half[a % 360 / 30]; };
                const int sn = sine(d), cs = sine((d + 90) % 360);
                if (w == u"sin"_s && sn != 99) { mpfr_set_si(n.v, sn, R); mpfr_div_ui(n.v, n.v, 2, R); return n; }
                if (w == u"cos"_s && cs != 99) { mpfr_set_si(n.v, cs, R); mpfr_div_ui(n.v, n.v, 2, R); return n; }
                if (w == u"tan"_s) {
                    if (d == 90 || d == 270) { fail(u"That has no answer."_s); return n; }
                    if (d % 180 == 0) return n;
                    if (d % 90 == 45) { mpfr_set_si(n.v, d % 180 == 45 ? 1 : -1, R); return n; }
                }
            }
            Num pi;
            mpfr_const_pi(pi.v, R);
            mpfr_mul(x.v, x.v, pi.v, R);
            mpfr_div_ui(x.v, x.v, 180, R);
        }
        if (w == u"sin"_s) mpfr_sin(n.v, x.v, R); else if (w == u"cos"_s) mpfr_cos(n.v, x.v, R); else mpfr_tan(n.v, x.v, R);
        // sin π is nothing, not 10 to the minus 78.
        if (mpfr_number_p(n.v) && !mpfr_zero_p(n.v) && mpfr_get_exp(n.v) < -200 && !mpfr_zero_p(x.v) && mpfr_get_exp(x.v) > -100) mpfr_set_zero(n.v, 1);
        if (w == u"tan"_s && mpfr_number_p(n.v) && !mpfr_zero_p(n.v) && mpfr_get_exp(n.v) > 200) fail(u"That has no answer."_s);
        return n;
    }
};

// Digits without a point, and where the point goes.
QString digitsOf(const Num &n, int count, mpfr_exp_t *at, bool *minus) {
    char *t = mpfr_get_str(nullptr, at, 10, size_t(count), n.v, R);
    QString d = QString::fromLatin1(t);
    mpfr_free_str(t);
    *minus = d.startsWith(u'-');
    if (*minus) d.remove(0, 1);
    while (d.size() > 1 && d.endsWith(u'0')) d.chop(1);
    return d;
}
QString write(const Num &n, int count, QChar point, QChar group, bool typed) {
    if (mpfr_zero_p(n.v)) return u"0"_s;
    mpfr_exp_t at;
    bool minus;
    // Whole numbers are shown to the last digit as long as they fit.
    const bool whole = mpfr_integer_p(n.v) && mpfr_get_exp(n.v) < 70;
    QString d = digitsOf(n, whole ? 24 : count, &at, &minus);
    QString out;
    if (at > (whole ? 21 : std::max(count, 12) + 1) || at < -6) {
        out = d.left(1);
        if (d.size() > 1) out += point + d.mid(1, count - 1);
        const QString e = QString::number(qlonglong(at) - 1);
        if (typed) out += u"e"_s + e;
        else {
            out += u" × 10"_s;
            for (QChar c : e) out += QChar(c == u'-' ? u'⁻' : u"⁰¹²³⁴⁵⁶⁷⁸⁹"[c.digitValue()]);
        }
    } else {
        QString before = at <= 0 ? u"0"_s : d.left(at), rest = at <= 0 ? QString(-at, u'0') + d : d.mid(at);
        if (at > d.size()) before += QString(at - d.size(), u'0');
        if (!group.isNull()) for (qsizetype k = before.size() - 3; k > 0; k -= 3) before.insert(k, group);
        out = before + (rest.isEmpty() ? QString() : point + rest);
    }
    return (minus ? QString(typed ? u'-' : u'−') : QString()) + out;
}
}

namespace sums {
Answer work(const QString &sum, bool degrees, const Known *known, QChar point) { return Reader(sum, degrees, known, point).run(); }
QString show(const Num &n, QChar point, QChar group, int digits) { return write(n, digits, point, group, false); }
QString plain(const Num &n, QChar point) { return write(n, 16, point, {}, true); }
bool parseBase(const QString &digits, int base, Num *out) {
    QString d = digits;
    d.remove(u' ').remove(u'_').replace(u'−', u'-');
    if (base == 16 && d.startsWith(u"0x"_s, Qt::CaseInsensitive)) d.remove(0, 2);
    if (base == 2 && d.startsWith(u"0b"_s, Qt::CaseInsensitive)) d.remove(0, 2);
    if (d.isEmpty() || d.size() > 250) return false;
    for (qsizetype i = 0; i < d.size(); ++i) {
        const char16_t c = d[i].toLower().unicode();
        const int v = c >= u'0' && c <= u'9' ? c - u'0' : c >= u'a' && c <= u'f' ? c - u'a' + 10 : 99;
        if (v >= base && !(i == 0 && c == u'-' && d.size() > 1)) return false;
    }
    if (mpfr_set_str(out->v, d.toLatin1().constData(), base, R) != 0) return false;
    return mpfr_zero_p(out->v) || mpfr_get_exp(out->v) <= 200;
}
QString inBase(const Num &n, int base) {
    if (mpfr_zero_p(n.v)) return u"0"_s;
    if (!mpfr_integer_p(n.v) || mpfr_get_exp(n.v) > 200) return {};
    mpfr_exp_t at;
    char *t = mpfr_get_str(nullptr, &at, base, 0, n.v, R);
    QString d = QString::fromLatin1(t).toUpper();
    mpfr_free_str(t);
    const bool minus = d.startsWith(u'-');
    if (minus) d.remove(0, 1);
    d = d.left(at).leftJustified(at, u'0');
    const int step = base == 10 || base == 8 ? 3 : 4;
    for (qsizetype k = d.size() - step; k > 0; k -= step) d.insert(k, u' ');
    return (minus ? u"-"_s : QString()) + d;
}
}
