#include "pages.h"
#include <algorithm>

using namespace Qt::StringLiterals;

static QMutex lock;                               // around the three below
static QString theFile;
static QByteArray thePassword;
static std::atomic_int theRound = -1;
static std::unique_ptr<Poppler::Document> doc;    // the drawing thread's own
static int docRound = -2;

void Pages::use(const QString &file, const QByteArray &password, int round) { QMutexLocker l(&lock); theFile = file; thePassword = password; theRound = round; }

QImage Pages::draw(Poppler::Page *page, QSize want, int turns, bool night, std::atomic_bool *stop) {
    QSizeF size = page->pageSizeF();
    if (turns % 2) size.transpose();
    if (size.width() < 1 || size.height() < 1) return {};
    if (want.isEmpty()) want = QSize(800, 800);
    double k = std::min(want.width() / size.width(), want.height() / size.height());
    k = std::min(k, 5000 / std::max(size.width(), size.height()));     // enough for any screen, and no more memory than that
    const QImage raw = page->renderToImage(72 * k, 72 * k, -1, -1, -1, -1, Poppler::Page::Rotation(turns & 3), nullptr, nullptr,
                                           [](const QVariant &v) { return static_cast<std::atomic_bool *>(v.value<void *>())->load(); }, QVariant::fromValue<void *>(stop));
    if (raw.isNull() || *stop) return {};
    QImage img = raw.convertToFormat(QImage::Format_RGB32);
    if (night) {
        // Light becomes dark, colors keep their hue.
        for (int y = 0; y < img.height(); ++y) {
            auto *p = reinterpret_cast<QRgb *>(img.scanLine(y));
            for (int x = 0; x < img.width(); ++x) {
                const int r = qRed(p[x]), g = qGreen(p[x]), b = qBlue(p[x]);
                const int d = 255 - std::max({r, g, b}) - std::min({r, g, b});
                const auto soft = [d](int c) { return 30 + std::clamp(c + d, 0, 255) * 210 / 255; };
                p[x] = qRgb(soft(r), soft(g), soft(b));
            }
        }
    }
    return img;
}

namespace {
class Answer : public QQuickImageResponse, public QRunnable {
public:
    Answer(const QString &id, const QSize &want) : m_id(id), m_want(want) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_img); }
    QString errorString() const override { return m_img.isNull() ? u"not drawn"_s : QString(); }
    void cancel() override { m_stop = true; }
    void run() override {
        const QStringList p = m_id.split(u'/');
        if (!m_stop && p.size() >= 4 && p[0].toInt() == theRound) {
            if (docRound != theRound) {
                QString file;
                QByteArray pw;
                int round;
                { QMutexLocker l(&lock); file = theFile; pw = thePassword; round = theRound; }
                doc = Poppler::Document::load(file, pw, pw);
                docRound = round;
                if (doc) for (auto h : {Poppler::Document::Antialiasing, Poppler::Document::TextAntialiasing, Poppler::Document::TextSlightHinting}) doc->setRenderHint(h);
            }
            if (doc && !doc->isLocked()) if (const auto page = doc->page(p[1].toInt())) m_img = Pages::draw(page.get(), m_want, p[2].toInt(), p[3] == u"1"_s, &m_stop);
        }
        Q_EMIT finished();
    }
private:
    QString m_id;
    QSize m_want;
    QImage m_img;
    std::atomic_bool m_stop = false;
};
}
Pages::Pages() { m_pool.setMaxThreadCount(1); m_pool.setExpiryTimeout(-1); }
Pages::~Pages() { m_pool.clear(); }
QQuickImageResponse *Pages::requestImageResponse(const QString &id, const QSize &want) {
    auto *a = new Answer(id, want);
    // Small pictures in the side list wait for the pages being read.
    m_pool.start(a, (want.width() <= 300 ? 0 : 1000000) + (++m_order % 1000000));
    return a;
}
