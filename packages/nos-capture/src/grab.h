#pragma once
#include <QImage>
#include <QVariantMap>
#include <functional>

// Pictures of the screen, from KWin. The answer comes later; an empty picture means it did not work.
namespace grab {
using Done = std::function<void(const QImage &)>;
void screen(const QString &name, bool pointer, Done done);
void activeScreen(bool pointer, Done done);
void window(const QString &uuid, bool pointer, Done done);
void activeWindow(bool pointer, Done done);
}
