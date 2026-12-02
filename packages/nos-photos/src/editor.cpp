#include "editor.h"
#include "library.h"
#include <QBuffer>
#include <QColorSpace>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QImageReader>
#include <QImageWriter>
#include <QPainter>
#include <QPainterPath>
#include <QQuickWindow>
#include <QSaveFile>
#include <QtConcurrentRun>
#include <QtMath>
#include <cstdlib>
#include <libexif/exif-data.h>

using namespace Qt::StringLiterals;

// Our own looks. color: 0 is gray. lift: raises the darkest tones. r, g, b: a wash over everything.
struct Look { const char *name; double light, contrast, warmth, color, lift, r, g, b; };
static const Look Looks[] = {
    {"Plain", 0, 0, 0, 1, 0, 1, 1, 1},
    {"Sunny", 0.06, 0.08, 0.35, 1.15, 0.02, 1, 1, 0.97},
    {"Breeze", 0.04, 0.02, -0.35, 0.95, 0.04, 0.97, 1, 1},
    {"Pop", 0.02, 0.28, 0, 1.45, 0, 1, 1, 1},
    {"Faded", 0.04, -0.22, 0.08, 0.72, 0.1, 1, 0.98, 0.95},
    {"Dusk", -0.04, 0.1, 0.05, 0.9, 0.06, 1, 0.9, 1.06},
    {"Meadow", 0.02, 0.06, 0.05, 1.1, 0.03, 0.95, 1.04, 0.92},
    {"Toast", 0.02, 0.04, 0.2, 0.18, 0.05, 1.08, 0.98, 0.82},
    {"Ink", 0, 0.22, 0, 0, 0.01, 1, 1, 1},
};

static QImage shaped(const QImage &in, const Recipe &r) {
    QImage i = in;
    if (r.turns || r.mirrored) {
        QTransform t;
        if (r.mirrored) t.scale(-1, 1);
        t = QTransform().rotate(r.turns * 90) * t;
        i = i.transformed(t);
    }
    if (qAbs(r.tilt) > 0.01) {
        // Grown just enough that no empty corner shows.
        const double a = qDegreesToRadians(qAbs(r.tilt)), w = i.width(), h = i.height();
        const double s = qCos(a) + qSin(a) * qMax(w / h, h / w);
        QImage out(i.size(), i.hasAlphaChannel() ? QImage::Format_ARGB32_Premultiplied : QImage::Format_RGB32);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.setRenderHints(QPainter::SmoothPixmapTransform | QPainter::Antialiasing);
        p.translate(w / 2, h / 2);
        p.rotate(r.tilt);
        p.scale(s, s);
        p.drawImage(QPointF(-w / 2, -h / 2), i);
        p.end();
        out.setColorSpace(i.colorSpace());
        i = out;
    }
    return i;
}

static QImage toned(const QImage &in, const Recipe &r) {
    const Look &k = Looks[qBound(0, r.look, int(std::size(Looks)) - 1)];
    const double light = r.light * 0.35 + k.light, contrast = 1 + r.contrast * 0.6 + k.contrast, warm = r.warmth * 0.5 + k.warmth;
    const double color = qMax(0.0, (r.color < 0 ? 1 + r.color : 1 + r.color * 1.2) * k.color);
    if (r.look == 0 && r.light == 0 && r.contrast == 0 && r.warmth == 0 && r.color == 0) return in;
    uchar table[3][256];
    const double gain[3] = {(1 + warm * 0.22) * k.r, (1 + warm * 0.03) * k.g, (1 - warm * 0.24) * k.b};
    for (int c = 0; c < 3; ++c)
        for (int v = 0; v < 256; ++v) {
            double x = v / 255.0;
            // Brightening bends the middle, so white stays white and black stays black.
            x = qPow(x, qPow(2.0, -light * 2));
            x = (x - 0.5) * contrast + 0.5;
            x = k.lift + x * (1 - k.lift);
            table[c][v] = uchar(qBound(0, qRound(x * gain[c] * 255), 255));
        }
    QImage out = in.convertToFormat(in.hasAlphaChannel() ? QImage::Format_ARGB32 : QImage::Format_RGB32);
    const int sat = qRound(color * 256);
    for (int y = 0; y < out.height(); ++y) {
        QRgb *line = reinterpret_cast<QRgb *>(out.scanLine(y));
        for (int x = 0; x < out.width(); ++x) {
            const QRgb px = line[x];
            int rr = qRed(px), gg = qGreen(px), bb = qBlue(px);
            const int l = (rr * 54 + gg * 183 + bb * 19) >> 8;
            rr = qBound(0, l + (((rr - l) * sat) >> 8), 255);
            gg = qBound(0, l + (((gg - l) * sat) >> 8), 255);
            bb = qBound(0, l + (((bb - l) * sat) >> 8), 255);
            line[x] = qRgba(table[0][rr], table[1][gg], table[2][bb], qAlpha(px));
        }
    }
    return out;
}

EditView::EditView(QQuickItem *parent) : QQuickPaintedItem(parent) { setAntialiasing(true); }

void EditView::setPath(const QString &p) {
    if (p == m_path) return;
    m_path = p;
    take({});
    m_failed = false;
    Q_EMIT pathChanged();
    if (p.isEmpty()) return;
    auto *w = new QFutureWatcher<QImage>(this);
    connect(w, &QFutureWatcher<QImage>::finished, this, [this, w, p] {
        w->deleteLater();
        if (p != m_path) return;
        m_failed = w->result().isNull();
        take(w->result());
    });
    w->setFuture(QtConcurrent::run([p] { return readPicture(p, 1500); }));
}
void EditView::setFrom(EditView *f) {
    if (f == m_from) return;
    m_from = f;
    auto borrow = [this] { take(m_from && m_from->ready() ? m_from->m_base.scaled(220, 220, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation) : QImage()); };
    if (f) connect(f, &EditView::readyChanged, this, borrow);
    borrow();
    Q_EMIT pathChanged();
}
void EditView::take(const QImage &i) { m_base = i; shape(); Q_EMIT readyChanged(); }
void EditView::shape() {
    Recipe r = m_r;
    if (m_compare) { r.tilt = 0; }
    m_shaped = m_base.isNull() ? QImage() : shaped(m_base, r);
    tone();
    Q_EMIT areaChanged();
}
void EditView::tone() {
    m_shown = m_shaped.isNull() || m_compare ? m_shaped : toned(m_shaped, m_r);
    Q_EMIT recipeChanged();
    update();
}
bool EditView::touched() const { return m_r.turns || m_r.mirrored || m_r.tilt != 0 || m_r.light != 0 || m_r.contrast != 0 || m_r.warmth != 0 || m_r.color != 0 || m_r.look != 0; }
void EditView::reset() { m_r = Recipe(); shape(); }
QStringList EditView::looks() const { QStringList l; for (const Look &k : Looks) l << QString::fromLatin1(k.name); return l; }

QRectF EditView::area() const {
    if (m_shaped.isNull()) return {0, 0, width(), height()};
    const QSizeF s = QSizeF(m_shaped.size()).scaled(width(), height(), m_from ? Qt::KeepAspectRatioByExpanding : Qt::KeepAspectRatio);
    return {(width() - s.width()) / 2, (height() - s.height()) / 2, s.width(), s.height()};
}
void EditView::paint(QPainter *p) {
    if (m_shown.isNull()) return;
    p->setRenderHint(QPainter::SmoothPixmapTransform);
    if (m_from) {
        QPainterPath round;
        round.addRoundedRect(QRectF(0, 0, width(), height()), 12, 12);
        p->setClipPath(round);
    }
    const QRectF a = area();
    // Shrunk properly first: drawing it small directly would sparkle.
    const QSize px = (a.size() * (window() ? window()->effectiveDevicePixelRatio() : 1)).toSize();
    if (px.width() < m_shown.width()) p->drawImage(a, m_shown.scaled(px, Qt::IgnoreAspectRatio, Qt::SmoothTransformation));
    else p->drawImage(a, m_shown);
}

// Carries the camera's notes over to an edited JPEG, which the image writer would drop.
static QByteArray exifFor(const QString &path) {
    ExifData *d = exif_data_new_from_file(QFile::encodeName(path).constData());
    if (!d) return {};
    if (ExifEntry *e = exif_content_get_entry(d->ifd[EXIF_IFD_0], EXIF_TAG_ORIENTATION))
        if (e->data && e->size >= 2) exif_set_short(e->data, exif_data_get_byte_order(d), 1);
    for (ExifTag t : {EXIF_TAG_PIXEL_X_DIMENSION, EXIF_TAG_PIXEL_Y_DIMENSION})
        if (ExifEntry *e = exif_content_get_entry(d->ifd[EXIF_IFD_EXIF], t)) exif_content_remove_entry(d->ifd[EXIF_IFD_EXIF], e);
    // The small preview inside would show the old picture.
    std::free(d->data);
    d->data = nullptr;
    d->size = 0;
    unsigned char *raw = nullptr;
    unsigned int len = 0;
    exif_data_save_data(d, &raw, &len);
    QByteArray out;
    if (raw && len > 8 && len < 65533) out = QByteArray(reinterpret_cast<char *>(raw), len);
    std::free(raw);
    exif_data_unref(d);
    return out;
}

// Returns what went wrong, or nothing.
static QString write(const QString &source, const QString &target, const Recipe &r, const QRectF &crop, const QByteArray &format) {
    QImageReader reader(source);
    reader.setAutoTransform(true);
    QImage i = reader.read();
    if (i.isNull()) return u"That picture could not be read again."_s;
    i = shaped(i, r);
    const QRect c(qRound(crop.x() * i.width()), qRound(crop.y() * i.height()), qMax(1, qRound(crop.width() * i.width())), qMax(1, qRound(crop.height() * i.height())));
    if (c != i.rect()) { const QColorSpace cs = i.colorSpace(); i = i.copy(c.intersected(i.rect())); i.setColorSpace(cs); }
    i = toned(i, r);
    QSaveFile f(target);
    if (!f.open(QIODevice::WriteOnly)) return u"There was no way to save it there."_s;
    QByteArray bytes;
    {
        QBuffer buf(&bytes);
        buf.open(QIODevice::WriteOnly);
        QImageWriter w(&buf, format);
        if (format != "png") w.setQuality(94);
        if (!w.write(i)) return u"Saving did not work."_s;
    }
    if (format == "jpg") {
        const QByteArray exif = exifFor(source);
        if (!exif.isEmpty() && bytes.startsWith("\xff\xd8")) {
            const quint16 len = quint16(exif.size() + 2);
            bytes.insert(2, QByteArray("\xff\xe1", 2) + char(len >> 8) + char(len & 0xff) + exif);
        }
    }
    if (f.write(bytes) != bytes.size() || !f.commit()) return u"There may not be enough room on the disk."_s;
    return {};
}

void EditView::save(const QRectF &crop, bool replace) {
    if (m_saving || m_path.isEmpty()) return;
    m_saving = true;
    Q_EMIT savingChanged();
    const QFileInfo f(m_path);
    const QString suffix = f.suffix().toLower();
    QByteArray format = suffix == "jpg"_L1 || suffix == "jpeg"_L1 ? "jpg" : suffix == "png"_L1 ? "png" : suffix == "webp"_L1 ? "webp" : "";
    const bool same = !format.isEmpty();
    if (!same) format = m_base.hasAlphaChannel() ? "png" : "jpg";
    // A kind of file we cannot write becomes a copy, and the original stays.
    replace = replace && same;
    const QString ext = same ? f.suffix() : QString::fromLatin1(format);
    QString target;
    for (int n = 1; target.isEmpty() || QFile::exists(target); ++n)
        target = f.path() + u'/' + f.completeBaseName() + (n == 1 ? u" (edited)."_s : u" (edited %1)."_s.arg(n)) + ext;
    const QString source = m_path;
    const Recipe r = m_r;
    const qint64 when = f.lastModified().toSecsSinceEpoch();
    auto *w = new QFutureWatcher<QPair<QString, QString>>(this);
    connect(w, &QFutureWatcher<QPair<QString, QString>>::finished, this, [this, w] {
        w->deleteLater();
        m_saving = false;
        Q_EMIT savingChanged();
        Q_EMIT saved(w->result().first, w->result().second);
    });
    w->setFuture(QtConcurrent::run([=]() -> QPair<QString, QString> {
        const QString bad = write(source, target, r, crop, format);
        if (!bad.isEmpty()) return {QString(), bad};
        if (!replace) {
            // Beside the original in time, too.
            QFile t(target);
            if (t.open(QIODevice::ReadWrite)) t.setFileTime(QDateTime::fromSecsSinceEpoch(when), QFileDevice::FileModificationTime);
            return {target, QString()};
        }
        // The old one goes to the trash, so replacing can be taken back.
        QFile old(source);
        if (!old.moveToTrash()) return {target, u"The original could not be moved, so this is saved next to it."_s};
        if (!QFile::rename(target, source)) return {target, u"The original is in the trash. The new one has a different name."_s};
        return {source, QString()};
    }));
}
