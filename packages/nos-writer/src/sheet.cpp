#include "sheet.h"
#include <QStringDecoder>
#include <QStringEncoder>
#include <QStringList>
#include <algorithm>

using namespace Qt::StringLiterals;

namespace sheet {

// Windows-1252, the usual suspect for old Western files. The five holes keep their own numbers so nothing is lost.
static const char16_t High[32] = {0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F,
                                  0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178};
static QString western(const QByteArray &b) {
    QString s(b.size(), Qt::Uninitialized);
    for (qsizetype i = 0; i < b.size(); ++i) { const uchar c = uchar(b[i]); s[i] = QChar(c >= 0x80 && c < 0xA0 ? High[c - 0x80] : char16_t(c)); }
    return s;
}
static bool western(const QString &s, QByteArray *out) {
    out->resize(s.size());
    for (qsizetype i = 0; i < s.size(); ++i) {
        const char16_t u = s[i].unicode();
        if (u < 0x80 || (u >= 0xA0 && u < 0x100)) { (*out)[i] = char(u); continue; }
        const auto *at = std::find(std::begin(High), std::end(High), u);
        if (at == std::end(High)) return false;
        (*out)[i] = char(0x80 + (at - std::begin(High)));
    }
    return true;
}

Text read(const QByteArray &b) {
    Text t;
    bool ok = false;
    const auto decode = [&](QStringConverter::Encoding e, qsizetype skip) {
        QStringDecoder d(e, QStringConverter::Flag::Stateless | QStringConverter::Flag::ConvertInitialBom);
        t.text = d(QByteArrayView(b).sliced(skip));
        ok = !d.hasError();
        // Half a letter at the very end goes unnoticed by the decoder.
        if (ok && !t.text.isValidUtf16()) ok = false;
    };
    if (b.startsWith("\xEF\xBB\xBF")) { t.code = Code::Utf8Bom; decode(QStringConverter::Utf8, 3); }
    else if (b.size() % 2 == 0 && b.startsWith("\xFF\xFE")) { t.code = Code::Utf16Le; decode(QStringConverter::Utf16LE, 2); }
    else if (b.size() % 2 == 0 && b.startsWith("\xFE\xFF")) { t.code = Code::Utf16Be; decode(QStringConverter::Utf16BE, 2); }
    if (!ok) {
        t.code = Code::Utf8;
        if (b.contains('\0')) { t.binary = true; t.text.clear(); return t; }
        decode(QStringConverter::Utf8, 0);
        if (!ok) { t.code = Code::Western; t.text = western(b); }
    }
    if (t.text.contains(QChar(0))) { t.binary = true; t.text.clear(); return t; }
    qsizetype crlf = 0, cr = 0, lf = 0;
    for (qsizetype i = 0; i < t.text.size(); ++i) {
        if (t.text[i] == u'\r') { if (i + 1 < t.text.size() && t.text[i + 1] == u'\n') { ++crlf; ++i; } else ++cr; }
        else if (t.text[i] == u'\n') ++lf;
    }
    if (crlf > 0 && crlf >= lf && crlf >= cr) t.ends = Ends::Windows;
    else if (cr > lf && cr > crlf) t.ends = Ends::OldMac;
    t.mixed = (crlf > 0) + (cr > 0) + (lf > 0) > 1;
    if (crlf) t.text.replace(u"\r\n"_s, u"\n"_s);
    if (cr) t.text.replace(u'\r', u'\n');
    return t;
}
QByteArray write(const QString &text, Code *code, Ends ends) {
    QString s = text;
    if (ends == Ends::Windows) s.replace(u"\n"_s, u"\r\n"_s);
    else if (ends == Ends::OldMac) s.replace(u'\n', u'\r');
    QByteArray out;
    switch (*code) {
    case Code::Utf8Bom: return "\xEF\xBB\xBF" + s.toUtf8();
    case Code::Utf16Le: { QStringEncoder e(QStringConverter::Utf16LE); out = e(s); return "\xFF\xFE" + out; }
    case Code::Utf16Be: { QStringEncoder e(QStringConverter::Utf16BE); out = e(s); return "\xFE\xFF" + out; }
    case Code::Western: if (western(s, &out)) return out; *code = Code::Utf8; break;
    case Code::Utf8: break;
    }
    return s.toUtf8();
}
QString nameOf(Code c) {
    switch (c) {
    case Code::Utf8: return u"UTF-8"_s;
    case Code::Utf8Bom: return u"UTF-8 with a mark"_s;
    case Code::Utf16Le: case Code::Utf16Be: return u"UTF-16"_s;
    case Code::Western: return u"Western"_s;
    }
    return {};
}
QString nameOf(Ends e) { return e == Ends::Windows ? u"Windows lines"_s : e == Ends::OldMac ? u"Old Mac lines"_s : u"Linux lines"_s; }
QString indentOf(const QString &text) {
    int tabs = 0, counts[9] = {};
    qsizetype before = 0;
    const QString start = text.left(60000);
    const QList<QStringView> lines = QStringView(start).split(u'\n');
    for (QStringView l : lines) {
        if (l.trimmed().isEmpty()) continue;
        if (l.startsWith(u'\t')) { ++tabs; continue; }
        qsizetype n = 0;
        while (n < l.size() && l[n] == u' ') ++n;
        const qsizetype step = std::abs(n - before);
        if (step >= 2 && step <= 8) ++counts[step];
        before = n;
    }
    const auto most = std::max_element(counts, counts + 9);
    if (tabs > *most) return u"\t"_s;
    return QString(*most ? most - counts : 4, u' ');
}
}
