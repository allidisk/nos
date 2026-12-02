#pragma once
#include <QImage>
#include <QMutex>
#include <QQuickAsyncImageProvider>
#include <QThreadPool>
#include <atomic>
#include <memory>
#include <poppler-qt6.h>

// Draws pages, one at a time, on a thread of its own. The newest request goes first; ones nobody wants any more are dropped.
// The address is round/page/turns/night, and the size asked for decides how sharp it is.
class Pages : public QQuickAsyncImageProvider {
public:
    Pages();
    ~Pages() override;
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &want) override;
    static void use(const QString &file, const QByteArray &password, int round);
    static QImage draw(Poppler::Page *page, QSize want, int turns, bool night, std::atomic_bool *stop);
private:
    QThreadPool m_pool;
    std::atomic_int m_order = 0;
};
