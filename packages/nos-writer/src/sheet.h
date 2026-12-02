#pragma once
#include <QByteArray>
#include <QString>

// Text files, in and out. What was not changed comes back out byte for byte.
namespace sheet {
enum class Code { Utf8, Utf8Bom, Utf16Le, Utf16Be, Western };
enum class Ends { Unix, Windows, OldMac };
struct Text {
    QString text;              // lines end in \n
    Code code = Code::Utf8;
    Ends ends = Ends::Unix;
    bool mixed = false;        // it had more than one kind of line end
    bool binary = false;       // not text at all
};
Text read(const QByteArray &bytes);
// The bytes to write. Text the old encoding has no way to write turns the file into UTF-8 (and code says so).
QByteArray write(const QString &text, Code *code, Ends ends);
QString nameOf(Code c);
QString nameOf(Ends e);
QString indentOf(const QString &text);     // what one step of indentation looks like in this text
}
