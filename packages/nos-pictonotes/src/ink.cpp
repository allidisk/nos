#include "ink.h"
#include <QDir>
#include <QFileInfo>
#include <QMouseEvent>
#include <QPainter>
#include <QSaveFile>

static const QSize Page(1200, 900);
static const int HistorySteps = 60;

Ink::Ink(QQuickItem *parent) : QQuickPaintedItem(parent) {
    setAcceptedMouseButtons(Qt::LeftButton);
    setAntialiasing(true);
    m_img = QImage(Page, QImage::Format_ARGB32_Premultiplied);
    m_img.fill(Qt::transparent);
    m_save.setSingleShot(true);
    m_save.setInterval(800);
    connect(&m_save, &QTimer::timeout, this, &Ink::flush);
}
Ink::~Ink() { flush(); }

void Ink::setFile(const QString &f) {
    if (f == m_file) return;
    flush();
    m_file = f;
    QImage img(f);
    m_img = img.isNull() ? QImage(Page, QImage::Format_ARGB32_Premultiplied) : img.convertToFormat(QImage::Format_ARGB32_Premultiplied).scaled(Page);
    if (img.isNull()) m_img.fill(Qt::transparent);
    m_undo.clear(); m_redo.clear();
    Q_EMIT fileChanged();
    Q_EMIT historyChanged();
    update();
}

QPointF Ink::toPage(QPointF at) const { return QPointF(at.x() * Page.width() / width(), at.y() * Page.height() / height()); }

void Ink::paint(QPainter *p) {
    p->setRenderHint(QPainter::SmoothPixmapTransform);
    p->drawImage(QRectF(0, 0, width(), height()), m_img);
}

void Ink::mousePressEvent(QMouseEvent *e) {
    if (!m_enabled || e->button() != Qt::LeftButton) { e->ignore(); return; }
    m_down = true;
    m_before = m_img.copy();
    m_start = m_last = toPage(e->position());
    m_stroke = QPainterPath(m_start);
    m_touched = QRect();
    drawLive();
}
void Ink::mouseMoveEvent(QMouseEvent *e) {
    if (!m_down) return;
    const QPointF at = toPage(e->position());
    if (QLineF(at, m_last).length() < 0.6) return;
    const QPointF mid = (m_last + at) / 2;
    if (m_stroke.elementCount() == 1) m_stroke.lineTo(mid); else m_stroke.quadTo(m_last, mid);
    m_last = at;
    drawLive();
}
void Ink::mouseReleaseEvent(QMouseEvent *) {
    if (!m_down) return;
    m_down = false;
    if (!m_touched.isEmpty()) {
        m_undo.push_back({m_touched, m_before.copy(m_touched)});
        if (m_undo.size() > HistorySteps) m_undo.pop_front();
        m_redo.clear();
    }
    m_before = QImage();
    changed();
}

void Ink::drawLive() {
    QPainter p(&m_img);
    p.setCompositionMode(QPainter::CompositionMode_Source);
    if (!m_touched.isEmpty()) p.drawImage(m_touched.topLeft(), m_before, m_touched);
    p.setCompositionMode(m_eraser ? QPainter::CompositionMode_Clear : QPainter::CompositionMode_SourceOver);
    p.setRenderHint(QPainter::Antialiasing);
    const double w = m_eraser ? m_size * 4.0 : m_size;
    p.setPen(QPen(m_color, w, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    QPainterPath path = m_stroke;
    path.lineTo(m_last);
    if (m_stroke.elementCount() == 1 && QLineF(m_start, m_last).length() < 0.6) p.drawPoint(m_start); else p.drawPath(path);
    p.end();
    const QRect now = path.boundingRect().adjusted(-w, -w, w, w).toAlignedRect().intersected(m_img.rect());
    m_touched = m_touched.isEmpty() ? now : m_touched.united(now);
    update();
}

void Ink::swap(QVector<Patch> &from, QVector<Patch> &to) {
    if (from.isEmpty() || m_down) return;
    Patch x = from.takeLast();
    to.push_back({x.rect, m_img.copy(x.rect)});
    QPainter p(&m_img);
    p.setCompositionMode(QPainter::CompositionMode_Source);
    p.drawImage(x.rect.topLeft(), x.pixels);
    p.end();
    changed();
}
void Ink::undo() { swap(m_undo, m_redo); }
void Ink::redo() { swap(m_redo, m_undo); }

void Ink::clear() {
    m_undo.push_back({m_img.rect(), m_img.copy()});
    m_redo.clear();
    m_img.fill(Qt::transparent);
    changed();
}

void Ink::changed() {
    m_dirty = true;
    m_save.start();
    Q_EMIT historyChanged();
    update();
}

void Ink::flush() {
    m_save.stop();
    if (!m_dirty || m_file.isEmpty()) return;
    QDir().mkpath(QFileInfo(m_file).absolutePath());
    QSaveFile f(m_file);
    if (f.open(QIODevice::WriteOnly) && m_img.save(&f, "png") && f.commit()) { m_dirty = false; Q_EMIT saved(); }
}

bool Ink::isBlank() const {
    for (int y = 0; y < m_img.height(); y++) {
        const QRgb *line = reinterpret_cast<const QRgb *>(m_img.constScanLine(y));
        for (int x = 0; x < m_img.width(); x++) if (qAlpha(line[x])) return false;
    }
    return true;
}
