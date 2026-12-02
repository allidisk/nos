#include "grab.h"
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>
#include <QFutureWatcher>
#include <QtConcurrentRun>
#include <cerrno>
#include <fcntl.h>
#include <poll.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

static QImage receive(int fd, const QVariantMap &info) {
    const int w = info[u"width"_s].toInt(), h = info[u"height"_s].toInt(), stride = info[u"stride"_s].toInt(), format = info[u"format"_s].toInt();
    QImage img;
    if (w > 0 && h > 0 && w <= 32768 && h <= 32768 && stride >= w && stride <= w * 16 && format > 0 && format < QImage::NImageFormats) {
        QImage in(w, h, QImage::Format(format));
        qsizetype got = 0;
        const qsizetype row = std::min<qsizetype>(stride, in.bytesPerLine()), all = qsizetype(stride) * h;
        QByteArray spare(stride, Qt::Uninitialized);
        bool ok = !in.isNull();
        while (ok && got < all) {
            pollfd p{fd, POLLIN, 0};
            if (poll(&p, 1, 5000) <= 0) { ok = false; break; }
            const qsizetype y = got / stride, x = got % stride;
            const ssize_t n = ::read(fd, spare.data(), size_t(stride - x));
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) { ok = false; break; }
            if (x < row) memcpy(in.scanLine(int(y)) + x, spare.constData(), size_t(std::min<qsizetype>(n, row - x)));
            got += n;
        }
        if (ok) img = in;
    }
    close(fd);
    return img;
}
static void ask(const QString &method, QVariantList first, bool pointer, bool frame, grab::Done done) {
    int ends[2];
    if (pipe2(ends, O_CLOEXEC) < 0) { done({}); return; }
    QDBusMessage m = QDBusMessage::createMethodCall(u"org.kde.KWin"_s, u"/org/kde/KWin/ScreenShot2"_s, u"org.kde.KWin.ScreenShot2"_s, method);
    QVariantMap options{{u"include-cursor"_s, pointer}, {u"native-resolution"_s, true}};
    if (frame) { options[u"include-decoration"_s] = true; options[u"include-shadow"_s] = false; }
    first << options << QVariant::fromValue(QDBusUnixFileDescriptor(ends[1]));
    m.setArguments(first);
    close(ends[1]);
    const int fd = ends[0];
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 8000), qApp);
    QObject::connect(w, &QDBusPendingCallWatcher::finished, qApp, [w, fd, done] {
        w->deleteLater();
        const QDBusPendingReply<QVariantMap> r = *w;
        if (r.isError()) { qWarning("capture: %s", qPrintable(r.error().message())); close(fd); done({}); return; }
        auto *f = new QFutureWatcher<QImage>(qApp);
        QObject::connect(f, &QFutureWatcher<QImage>::finished, qApp, [f, done] { f->deleteLater(); done(f->result()); });
        f->setFuture(QtConcurrent::run([fd, info = r.value()] { return receive(fd, info); }));
    });
}
namespace grab {
void screen(const QString &name, bool pointer, Done done) { ask(u"CaptureScreen"_s, {name}, pointer, false, std::move(done)); }
void activeScreen(bool pointer, Done done) { ask(u"CaptureActiveScreen"_s, {}, pointer, false, std::move(done)); }
void window(const QString &uuid, bool pointer, Done done) { ask(u"CaptureWindow"_s, {uuid}, pointer, true, std::move(done)); }
void activeWindow(bool pointer, Done done) { ask(u"CaptureActiveWindow"_s, {}, pointer, true, std::move(done)); }
}
