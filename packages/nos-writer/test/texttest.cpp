// Text files must come back out the way they went in.
#include "sheet.h"
#include <cstdio>

static int bad = 0;
#define CHECK(x) do { if (!(x)) { ++bad; std::printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)
using namespace sheet;

static void same(const QByteArray &b, Code c, Ends e, int line) {
    const Text t = read(b);
    Code code = t.code;
    const QByteArray out = write(t.text, &code, t.ends);
    if (t.binary || t.code != c || t.ends != e || out != b || code != c) { ++bad; std::printf("FAILED line %d: code %d ends %d binary %d same %d\n", line, int(t.code), int(t.ends), t.binary, out == b); }
}
#define SAME(b, c, e) same(QByteArray(b, sizeof(b) - 1), c, e, __LINE__)

int main() {
    SAME("", Code::Utf8, Ends::Unix);
    SAME("hello", Code::Utf8, Ends::Unix);
    SAME("a\nb\n", Code::Utf8, Ends::Unix);
    SAME("\n\n\n", Code::Utf8, Ends::Unix);
    SAME("a\r\nb\r\n", Code::Utf8, Ends::Windows);
    SAME("a\rb\r", Code::Utf8, Ends::OldMac);
    SAME("caf\xc3\xa9 \xe6\x97\xa5\xe6\x9c\xac \xf0\x9f\x8d\x84\n", Code::Utf8, Ends::Unix);
    SAME("hard\xc2\xa0space \xe2\x80\xa8 line\t\x0c\x1b[0m\n", Code::Utf8, Ends::Unix);
    SAME("\xef\xbb\xbfmarked\r\n", Code::Utf8Bom, Ends::Windows);
    SAME("\xef\xbb\xbf", Code::Utf8Bom, Ends::Unix);
    SAME("\xef\xbb\xbf\xef\xbb\xbftwice", Code::Utf8Bom, Ends::Unix);
    SAME("\xff\xfeh\0i\0\n\0", Code::Utf16Le, Ends::Unix);
    SAME("\xfe\xff\0h\0i\0\r\0\n", Code::Utf16Be, Ends::Windows);
    SAME("caf\xe9 \x93quoted\x94 \x80 5\n", Code::Western, Ends::Unix);
    QByteArray every;
    for (int i = 1; i < 256; ++i) if (i != '\r') every += char(i);
    const Text t = read(every);
    Code c = t.code;
    CHECK(t.code == Code::Western && write(t.text, &c, t.ends) == every && c == Code::Western);
    // A Western file that gains a letter it has no room for
    c = Code::Western;
    CHECK(write(QStringLiteral(u"café 日"), &c, Ends::Unix) == "caf\xc3\xa9 \xe6\x97\xa5" && c == Code::Utf8);
    c = Code::Western;
    CHECK(write(QStringLiteral(u"€’"), &c, Ends::Unix) == "\x80\x92" && c == Code::Western);
    CHECK(read(QByteArray("ELF\0\x01", 5)).binary && read(QByteArray(4096, '\0')).binary);
    CHECK(read("a\r\nb\nc\r\n").mixed && read("a\r\nb\nc\r\n").ends == Ends::Windows && !read("a\r\nb\r\n").mixed);
    // Broken UTF-16, and an odd length
    { const Text x = read(QByteArray("\xff\xfe\x00\xd8", 4)); CHECK(x.binary); }
    { const Text x = read(QByteArray("\xff\xfe" "abc", 5)); CHECK(x.code == Code::Western); }
    CHECK(indentOf(QStringLiteral("a\n  b\n    c\n  d\n")) == QStringLiteral("  "));
    CHECK(indentOf(QStringLiteral("a\n\tb\n\t\tc\n")) == QStringLiteral("\t"));
    CHECK(indentOf(QStringLiteral("a\n    b\n        c\n")) == QStringLiteral("    ") && indentOf(QString()) == QStringLiteral("    "));
    std::printf("%d failed\n", bad);
    return bad ? 1 : 0;
}
