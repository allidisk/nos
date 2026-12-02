#include "desk.h"
#include <QClipboard>
#include <QGuiApplication>
#include <QLocale>
#include <QSettings>

using namespace Qt::StringLiterals;

namespace {
struct Unit { const char *name, *mark, *size; };     // size: how many of the first kind's base, as a sum
struct Kind { const char *name, *glyph; std::vector<Unit> units; };
const std::vector<Kind> &all() {
    static const std::vector<Kind> k{
        {"Length", "ruler", {{"Meters", "m", "1"}, {"Centimeters", "cm", "0.01"}, {"Millimeters", "mm", "0.001"}, {"Micrometers", "µm", "0.000001"}, {"Nanometers", "nm", "0.000000001"}, {"Kilometers", "km", "1000"},
                    {"Inches", "in", "0.0254"}, {"Feet", "ft", "0.3048"}, {"Yards", "yd", "0.9144"}, {"Miles", "mi", "1609.344"}, {"Nautical miles", "nmi", "1852"}, {"Light years", "ly", "9460730472580800"}}},
        {"Weight", "weight", {{"Kilograms", "kg", "1"}, {"Grams", "g", "0.001"}, {"Milligrams", "mg", "0.000001"}, {"Tonnes", "t", "1000"}, {"Pounds", "lb", "0.45359237"}, {"Ounces", "oz", "0.45359237/16"},
                    {"Stone", "st", "0.45359237*14"}, {"US tons", "ton", "0.45359237*2000"}, {"UK tons", "ton", "0.45359237*2240"}}},
        {"Temperature", "thermo", {{"Celsius", "°C", ""}, {"Fahrenheit", "°F", ""}, {"Kelvin", "K", ""}}},
        {"Volume", "drop", {{"Liters", "L", "1"}, {"Milliliters", "mL", "0.001"}, {"Cubic meters", "m³", "1000"}, {"US teaspoons", "tsp", "3.785411784/768"}, {"US tablespoons", "tbsp", "3.785411784/256"},
                    {"US fluid ounces", "fl oz", "3.785411784/128"}, {"US cups", "cup", "3.785411784/16"}, {"US pints", "pt", "3.785411784/8"}, {"US quarts", "qt", "3.785411784/4"}, {"US gallons", "gal", "3.785411784"},
                    {"UK fluid ounces", "fl oz", "4.54609/160"}, {"UK pints", "pt", "4.54609/8"}, {"UK gallons", "gal", "4.54609"}}},
        {"Area", "crop", {{"Square meters", "m²", "1"}, {"Square centimeters", "cm²", "0.0001"}, {"Square kilometers", "km²", "1000000"}, {"Hectares", "ha", "10000"}, {"Square inches", "in²", "0.0254^2"},
                    {"Square feet", "ft²", "0.3048^2"}, {"Square yards", "yd²", "0.9144^2"}, {"Acres", "ac", "4840*0.9144^2"}, {"Square miles", "mi²", "1609.344^2"}}},
        {"Speed", "speed", {{"Kilometers an hour", "km/h", "1/3.6"}, {"Meters a second", "m/s", "1"}, {"Miles an hour", "mph", "0.44704"}, {"Knots", "kn", "1852/3600"}, {"Feet a second", "ft/s", "0.3048"}, {"Speed of light", "c", "299792458"}}},
        {"Time", "clock", {{"Seconds", "s", "1"}, {"Milliseconds", "ms", "0.001"}, {"Minutes", "min", "60"}, {"Hours", "h", "3600"}, {"Days", "d", "86400"}, {"Weeks", "wk", "604800"}, {"Months, on average", "mo", "86400*365.2425/12"},
                    {"Years, on average", "yr", "86400*365.2425"}}},
        {"Data", "drive", {{"Bytes", "B", "1"}, {"Bits", "bit", "1/8"}, {"Kilobytes", "kB", "1000"}, {"Megabytes", "MB", "10^6"}, {"Gigabytes", "GB", "10^9"}, {"Terabytes", "TB", "10^12"}, {"Kibibytes", "KiB", "2^10"},
                    {"Mebibytes", "MiB", "2^20"}, {"Gibibytes", "GiB", "2^30"}, {"Tebibytes", "TiB", "2^40"}, {"Megabits", "Mbit", "10^6/8"}, {"Gigabits", "Gbit", "10^9/8"}}},
        {"Energy", "light", {{"Joules", "J", "1"}, {"Kilojoules", "kJ", "1000"}, {"Calories", "cal", "4.184"}, {"Food calories", "kcal", "4184"}, {"Watt hours", "Wh", "3600"}, {"Kilowatt hours", "kWh", "3600000"},
                    {"British thermal units", "BTU", "1055.05585262"}, {"Electronvolts", "eV", "1.602176634e-19"}}},
        {"Power", "power", {{"Watts", "W", "1"}, {"Kilowatts", "kW", "1000"}, {"Horsepower", "hp", "550*0.3048*0.45359237*9.80665"}, {"Metric horsepower", "PS", "75*9.80665"}}},
        {"Pressure", "target", {{"Pascals", "Pa", "1"}, {"Hectopascals", "hPa", "100"}, {"Kilopascals", "kPa", "1000"}, {"Bar", "bar", "100000"}, {"Atmospheres", "atm", "101325"}, {"Pounds a square inch", "psi", "0.45359237*9.80665/0.0254^2"},
                    {"Millimeters of mercury", "mmHg", "133.322387415"}}},
        {"Angle", "turn", {{"Degrees", "°", "1/360"}, {"Radians", "rad", "1/(2*pi)"}, {"Turns", "turn", "1"}, {"Gradians", "gon", "1/400"}}}};
    return k;
}
QSettings &store() { static QSettings s(u"nos"_s, u"calculator"_s); return s; }
}

Desk::Desk(QObject *parent) : QObject(parent) {
    const QLocale l;
    if (l.decimalPoint().size() == 1) m_point = l.decimalPoint()[0];
    if (l.groupSeparator().size() == 1) m_group = l.groupSeparator()[0];
    if (m_group == m_point) m_group = u' ';
    m_degrees = store().value(u"degrees"_s, true).toBool();
    m_history = store().value(u"history"_s).toList().mid(0, 100);
}
void Desk::setDegrees(bool d) { if (d == m_degrees) return; m_degrees = d; store().setValue(u"degrees"_s, d); Q_EMIT changed(); }
QVariantMap Desk::look(const QString &sum) const {
    const Answer a = sums::work(sum, m_degrees, &m_last, m_point);
    return {{u"answer"_s, a.ok() ? sums::show(a.value, m_point, m_group) : QString()}, {u"error"_s, a.error}, {u"unfinished"_s, a.unfinished}};
}
QVariantMap Desk::finish(const QString &sum) {
    const Answer a = sums::work(sum, m_degrees, &m_last, m_point);
    if (!a.ok()) return {{u"error"_s, a.error}};
    const QString shown = sums::show(a.value, m_point, m_group), plain = sums::plain(a.value, m_point);
    if (plain != sum.trimmed()) {
        // Brackets left open are closed, for whoever reads it later.
        QString full = sum.trimmed();
        full += QString(std::max<qsizetype>(0, full.count(u'(') - full.count(u')')), u')');
        m_history.prepend(QVariantMap{{u"sum"_s, full}, {u"answer"_s, shown}, {u"plain"_s, plain}});
        m_history = m_history.mid(0, 100);
        store().setValue(u"history"_s, m_history);
        Q_EMIT historyChanged();
    }
    m_last = {plain, a.value};
    return {{u"answer"_s, shown}, {u"plain"_s, plain}};
}
void Desk::use(int index) {
    if (index < 0 || index >= m_history.size()) return;
    // Its own sum may have begun with a rounded result, so this is as exact as what was shown.
    const QVariantMap h = m_history[index].toMap();
    const Answer a = sums::work(h[u"sum"_s].toString(), m_degrees, nullptr, m_point);
    const QString plain = h[u"plain"_s].toString();
    if (a.ok() && sums::plain(a.value, m_point) == plain) m_last = {plain, a.value}; else m_last = {};
}
void Desk::clearHistory() { m_history.clear(); store().remove(u"history"_s); Q_EMIT historyChanged(); }
QString Desk::tidy(const QString &typed) const {
    QString t = typed;
    for (QChar &c : t) {
        if (c == u'*') c = u'×';
        else if (c == u'/' || c == u':') c = u'÷';
        else if (c == u'−') c = u'-';
        else if (c == u'[' || c == u'{') c = u'(';
        else if (c == u']' || c == u'}') c = u')';
        else if (c == u'.' && m_point != u'.' && m_group != u'.') c = m_point;
    }
    return t;
}
QVariantList Desk::kinds() const {
    QVariantList out;
    for (const Kind &k : all()) {
        QVariantList u;
        for (const Unit &x : k.units) u << QVariantMap{{u"name"_s, QString::fromUtf8(x.name)}, {u"mark"_s, QString::fromUtf8(x.mark)}};
        out << QVariantMap{{u"name"_s, QString::fromUtf8(k.name)}, {u"glyph"_s, QString::fromLatin1(k.glyph)}, {u"units"_s, u}};
    }
    return out;
}
QString Desk::convert(const QString &amount, int kind, int from, int to) const {
    const auto &k = all();
    if (kind < 0 || kind >= int(k.size()) || from < 0 || to < 0 || from >= int(k[kind].units.size()) || to >= int(k[kind].units.size())) return {};
    Answer a = sums::work(amount, m_degrees, nullptr, m_point);
    if (!a.ok()) return {};
    const auto c = MPFR_RNDN;
    Num &v = a.value;
    if (QByteArray(k[kind].units[from].size).isEmpty()) {
        // Temperatures do not begin at the same place. By way of Celsius.
        if (from == 1) { mpfr_sub_ui(v.v, v.v, 32, c); mpfr_mul_ui(v.v, v.v, 5, c); mpfr_div_ui(v.v, v.v, 9, c); }
        const Num off = sums::work(u"273.15"_s, true).value;
        if (from == 2) mpfr_sub(v.v, v.v, off.v, c);
        if (to == 1) { mpfr_mul_ui(v.v, v.v, 9, c); mpfr_div_ui(v.v, v.v, 5, c); mpfr_add_ui(v.v, v.v, 32, c); }
        if (to == 2) mpfr_add(v.v, v.v, off.v, c);
        if (!mpfr_zero_p(v.v) && mpfr_get_exp(v.v) < -200) mpfr_set_zero(v.v, 1);
    } else if (from != to) {
        const Num f = sums::work(QString::fromLatin1(k[kind].units[from].size), true).value, t = sums::work(QString::fromLatin1(k[kind].units[to].size), true).value;
        mpfr_mul(v.v, v.v, f.v, c);
        mpfr_div(v.v, v.v, t.v, c);
    }
    return sums::show(v, m_point, m_group, 10);
}
QString Desk::inBase(const QString &digits, int from, int to) const {
    Num n;
    return sums::parseBase(digits, from, &n) ? sums::inBase(n, to) : QString();
}
void Desk::copy(const QString &text) const {
    // In letters every program knows
    QString t = text;
    t.replace(u'−', u'-');
    if (const qsizetype x = t.indexOf(u" × 10"_s); x > 0) {
        QString e;
        for (QChar c : t.mid(x + 5)) e += c == u'⁻' ? u'-' : QChar(char16_t(u'0' + u"⁰¹²³⁴⁵⁶⁷⁸⁹"_s.indexOf(c)));
        t = t.left(x) + u"e"_s + e;
    }
    QGuiApplication::clipboard()->setText(t);
}
QVariant Desk::setting(const QString &name, const QVariant &otherwise) const {
    const QVariant v = store().value(name, otherwise);
    return otherwise.typeId() == QMetaType::Bool ? QVariant(v.toBool()) : otherwise.typeId() == QMetaType::Int || otherwise.typeId() == QMetaType::Double ? QVariant(v.toDouble()) : v;
}
void Desk::setSetting(const QString &name, const QVariant &value) { store().setValue(name, value); }
