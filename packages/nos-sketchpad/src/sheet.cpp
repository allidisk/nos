#include "sheet.h"
#include <QBitArray>
#include <QCursor>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QImageWriter>
#include <QMouseEvent>
#include <QPainter>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QStack>
#include <cmath>

static const QSize Page(1600, 1000);
static const int Biggest = 4096;                    // larger pictures are shrunk to this on opening
static const qint64 HistoryBytes = 256ll << 20;     // undo keeps at most this much
static const int HistorySteps = 80;

static QString draftDir() { return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation); }
static QSettings &prefs() { static QSettings s(QStringLiteral("nos"), QStringLiteral("sketchpad")); return s; }

Sheet::Sheet(QQuickItem *parent) : QQuickPaintedItem(parent) {
    setAcceptedMouseButtons(Qt::LeftButton);
    setAcceptHoverEvents(true);
    setCursor(QCursor(Qt::CrossCursor));
    setAntialiasing(true);
    m_img = QImage(Page, QImage::Format_RGB32);
    m_img.fill(Qt::white);
    m_tool = prefs().value("tool", m_tool).toString();
    m_color = prefs().value("color", m_color).value<QColor>();
    m_size = qBound(2, prefs().value("size", m_size).toInt(), 80);
    m_draft.setSingleShot(true);
    m_draft.setInterval(1500);
    connect(&m_draft, &QTimer::timeout, this, &Sheet::keepDraft);
}

void Sheet::setTool(const QString &t) { if (t == m_tool) return; m_tool = t; prefs().setValue("tool", t); Q_EMIT toolChanged(); update(); }
void Sheet::setColor(const QColor &c) { if (c == m_color) return; m_color = c; prefs().setValue("color", c); Q_EMIT colorChanged(); }
void Sheet::setSize(int s) { s = qBound(2, s, 80); if (s == m_size) return; m_size = s; prefs().setValue("size", s); Q_EMIT sizeChanged(); update(); }

QString Sheet::name() const { return m_path.isEmpty() ? QStringLiteral("New drawing") : QFileInfo(m_path).completeBaseName(); }

QRectF Sheet::pageRect() const {
    const QSizeF s = QSizeF(m_img.size()).scaled(QSizeF(width(), height()), Qt::KeepAspectRatio);
    return QRectF(QPointF((width() - s.width()) / 2, (height() - s.height()) / 2), s);
}
QPointF Sheet::toPage(QPointF at) const {
    const QRectF r = pageRect();
    if (r.isEmpty()) return {};
    return QPointF((at.x() - r.x()) * m_img.width() / r.width(), (at.y() - r.y()) * m_img.height() / r.height());
}

void Sheet::paint(QPainter *p) {
    const QRectF r = pageRect();
    p->setRenderHint(QPainter::SmoothPixmapTransform, r.width() < m_img.width());
    p->drawImage(r, m_img);
    // Where the brush would land, and how big it is.
    const bool round = m_tool == QLatin1String("pen") || m_tool == QLatin1String("brush") || m_tool == QLatin1String("eraser");
    if (round && m_hover.x() >= 0 && !m_down) {
        const double w = (m_tool == QLatin1String("pen") ? m_size : m_size * 2.5) * r.width() / m_img.width();
        p->setRenderHint(QPainter::Antialiasing);
        p->setBrush(Qt::NoBrush);
        p->setPen(QPen(QColor(255, 255, 255, 200), 3));
        p->drawEllipse(m_hover, w / 2, w / 2);
        p->setPen(QPen(QColor(0x26, 0x28, 0x2e, 200), 1.2));
        p->drawEllipse(m_hover, w / 2, w / 2);
    }
}

void Sheet::geometryChange(const QRectF &now, const QRectF &before) { QQuickPaintedItem::geometryChange(now, before); update(); }

void Sheet::mousePressEvent(QMouseEvent *e) {
    if (e->button() != Qt::LeftButton) { e->ignore(); return; }
    m_hover = {-1, -1};
    const QPointF at = toPage(e->position());
    if (m_tool == QLatin1String("fill")) { fill(at.toPoint()); return; }
    begin(at);
}
void Sheet::mouseMoveEvent(QMouseEvent *e) { if (m_down) follow(toPage(e->position())); }
void Sheet::mouseReleaseEvent(QMouseEvent *e) { if (m_down) { follow(toPage(e->position())); finish(); } m_hover = e->position(); update(); }
void Sheet::hoverMoveEvent(QHoverEvent *e) { m_hover = e->position(); update(); }
void Sheet::hoverLeaveEvent(QHoverEvent *) { m_hover = {-1, -1}; update(); }

void Sheet::begin(QPointF at) {
    m_down = true;
    m_before = m_img.copy();
    m_start = m_last = at;
    m_stroke = QPainterPath(at);
    m_touched = QRect();
    drawLive();
}

void Sheet::follow(QPointF at) {
    if (QLineF(at, m_last).length() < 0.6) return;
    // Curves through the midpoints keep fast strokes smooth instead of jagged.
    const QPointF mid = (m_last + at) / 2;
    if (m_stroke.elementCount() == 1) m_stroke.lineTo(mid); else m_stroke.quadTo(m_last, mid);
    m_last = at;
    drawLive();
}

// Puts the picture back where this stroke has been, then draws the whole stroke again.
// Drawing it whole keeps see-through brushes even, with no darker spots where a stroke overlaps itself.
void Sheet::drawLive() {
    QPainter p(&m_img);
    if (!m_touched.isEmpty()) {
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.drawImage(m_touched.topLeft(), m_before, m_touched);
        p.setCompositionMode(QPainter::CompositionMode_SourceOver);
    }
    p.setRenderHint(QPainter::Antialiasing);
    QColor c = m_color;
    double w = m_size;
    if (m_tool == QLatin1String("brush")) { c.setAlphaF(0.45); w = m_size * 2.5; }
    if (m_tool == QLatin1String("eraser")) { c = Qt::white; w = m_size * 2.5; }
    p.setPen(QPen(c, w, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    p.setBrush(Qt::NoBrush);
    QRectF area;
    const QRectF shape = QRectF(m_start, m_last).normalized();
    if (m_tool == QLatin1String("stroke")) { p.drawLine(m_start, m_last); area = shape; }
    else if (m_tool == QLatin1String("box")) { p.drawRect(shape); area = shape; }
    else if (m_tool == QLatin1String("ring")) { p.drawEllipse(shape); area = shape; }
    else {
        QPainterPath path = m_stroke;
        path.lineTo(m_last);
        if (QLineF(m_start, m_last).length() < 0.6 && m_stroke.elementCount() == 1) p.drawPoint(m_start);
        else p.drawPath(path);
        area = path.boundingRect();
    }
    p.end();
    const QRect now = area.adjusted(-w, -w, w, w).toAlignedRect().intersected(m_img.rect());
    m_touched = m_touched.isEmpty() ? now : m_touched.united(now);
    update();
}

void Sheet::finish() {
    m_down = false;
    if (!m_touched.isEmpty()) remember(m_touched);
    m_before = QImage();
    changed();
}

void Sheet::remember(const QRect &rect) {
    m_undo.push_back({rect, m_before.copy(rect)});
    m_kept += m_undo.back().pixels.sizeInBytes();
    m_redo.clear();
    while (m_undo.size() > HistorySteps || (m_kept > HistoryBytes && m_undo.size() > 1)) {
        m_kept -= m_undo.front().pixels.sizeInBytes();
        m_undo.pop_front();
    }
}

void Sheet::changed() {
    m_modified = true;
    m_blank = false;
    Q_EMIT historyChanged();
    m_draft.start();
    update();
}

// Paint bucket: everything connected that looks like the spot that was clicked.
// A little tolerance also takes the soft edges of lines, so no pale rim is left behind.
void Sheet::fill(QPoint at) {
    if (!m_img.rect().contains(at)) return;
    const QRgb target = m_img.pixel(at), paint = m_color.rgb() | 0xff000000;
    if ((target | 0xff000000) == paint) return;
    const int tol = 90;
    auto alike = [&](QRgb c) { return std::abs(qRed(c) - qRed(target)) + std::abs(qGreen(c) - qGreen(target)) + std::abs(qBlue(c) - qBlue(target)) <= tol; };
    const int W = m_img.width(), H = m_img.height();
    QBitArray seen(W * H);
    QStack<QPoint> todo;
    todo.push(at);
    int x0 = at.x(), x1 = at.x(), y0 = at.y(), y1 = at.y();
    QVector<QPoint> runs;   // filled spans, as (left, right) per row in pairs
    QVector<int> rows;
    m_before = m_img.copy();
    while (!todo.isEmpty()) {
        const QPoint q = todo.pop();
        int y = q.y(), l = q.x(), r = q.x();
        const QRgb *line = reinterpret_cast<const QRgb *>(m_img.constScanLine(y));
        if (seen.testBit(y * W + l) || !alike(line[l])) continue;
        while (l > 0 && !seen.testBit(y * W + l - 1) && alike(line[l - 1])) l--;
        while (r < W - 1 && !seen.testBit(y * W + r + 1) && alike(line[r + 1])) r++;
        for (int x = l; x <= r; x++) seen.setBit(y * W + x);
        runs.push_back({l, r});
        rows.push_back(y);
        x0 = qMin(x0, l); x1 = qMax(x1, r); y0 = qMin(y0, y); y1 = qMax(y1, y);
        for (int ny : {y - 1, y + 1}) {
            if (ny < 0 || ny >= H) continue;
            const QRgb *next = reinterpret_cast<const QRgb *>(m_img.constScanLine(ny));
            bool open = false;
            for (int x = l; x <= r; x++) {
                const bool ok = !seen.testBit(ny * W + x) && alike(next[x]);
                if (ok && !open) todo.push({x, ny});
                open = ok;
            }
        }
    }
    for (int i = 0; i < runs.size(); i++) {
        QRgb *line = reinterpret_cast<QRgb *>(m_img.scanLine(rows[i]));
        for (int x = runs[i].x(); x <= runs[i].y(); x++) line[x] = paint;
    }
    remember(QRect(QPoint(x0, y0), QPoint(x1, y1)));
    m_before = QImage();
    changed();
}

void Sheet::undo() {
    if (m_undo.isEmpty() || m_down) return;
    Patch u = m_undo.takeLast();
    m_kept -= u.pixels.sizeInBytes();
    m_redo.push_back({u.rect, m_img.copy(u.rect)});
    QPainter p(&m_img);
    p.setCompositionMode(QPainter::CompositionMode_Source);
    p.drawImage(u.rect.topLeft(), u.pixels);
    p.end();
    changed();
}

void Sheet::redo() {
    if (m_redo.isEmpty() || m_down) return;
    Patch r = m_redo.takeLast();
    m_undo.push_back({r.rect, m_img.copy(r.rect)});
    m_kept += m_undo.back().pixels.sizeInBytes();
    QPainter p(&m_img);
    p.setCompositionMode(QPainter::CompositionMode_Source);
    p.drawImage(r.rect.topLeft(), r.pixels);
    p.end();
    changed();
}

void Sheet::fresh() {
    m_img = QImage(Page, QImage::Format_RGB32);
    m_img.fill(Qt::white);
    m_undo.clear(); m_redo.clear(); m_kept = 0;
    m_modified = false;
    m_blank = true;
    setPath({});
    m_draft.stop();
    QFile::remove(draftDir() + QStringLiteral("/draft.png"));
    QFile::remove(draftDir() + QStringLiteral("/draft.txt"));
    Q_EMIT historyChanged();
    update();
}

QString Sheet::open(const QString &path) {
    QImageReader r(path);
    r.setAutoTransform(true);
    QImage img = r.read();
    if (img.isNull()) return QStringLiteral("That isn't a picture Sketchpad can open.");
    if (img.width() > Biggest || img.height() > Biggest) img = img.scaled(Biggest, Biggest, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    // See-through parts become white paper.
    QImage flat(img.size(), QImage::Format_RGB32);
    flat.fill(Qt::white);
    QPainter(&flat).drawImage(0, 0, img);
    m_img = flat;
    m_undo.clear(); m_redo.clear(); m_kept = 0;
    m_modified = false;
    m_blank = false;
    setPath(QFileInfo(path).absoluteFilePath());
    Q_EMIT historyChanged();
    keepDraft();
    update();
    return {};
}

QString Sheet::save(const QString &path) {
    QDir().mkpath(QFileInfo(path).absolutePath());
    const QString suffix = QFileInfo(path).suffix().toLower();
    QImageWriter w(path, suffix == QLatin1String("jpg") || suffix == QLatin1String("jpeg") ? "jpg" : "png");
    if (suffix == QLatin1String("jpg") || suffix == QLatin1String("jpeg")) w.setQuality(92);
    if (!w.write(m_img)) return QStringLiteral("It couldn't be saved there.");
    setPath(QFileInfo(path).absoluteFilePath());
    m_modified = false;
    Q_EMIT historyChanged();
    keepDraft();
    return {};
}

QString Sheet::suggestedName() const {
    return m_path.isEmpty() ? QStringLiteral("Sketch %1.png").arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd hhmm"))) : QFileInfo(m_path).fileName();
}
QString Sheet::pictures() const {
    if (!m_path.isEmpty()) return QFileInfo(m_path).absolutePath();
    const QString d = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + QStringLiteral("/Sketchpad");
    QDir().mkpath(d);
    return d;
}

void Sheet::setPath(const QString &p) { if (p == m_path) return; m_path = p; Q_EMIT pathChanged(); }

// The drawing is kept as it goes, so closing or a crash never loses it.
void Sheet::keepDraft() {
    QDir().mkpath(draftDir());
    QSaveFile png(draftDir() + QStringLiteral("/draft.png"));
    if (png.open(QIODevice::WriteOnly) && m_img.save(&png, "png")) png.commit();
    QSaveFile txt(draftDir() + QStringLiteral("/draft.txt"));
    if (txt.open(QIODevice::WriteOnly)) { txt.write((m_path + '\n' + (m_modified ? "1" : "0") + '\n').toUtf8()); txt.commit(); }
}

bool Sheet::recover() {
    QImage img(draftDir() + QStringLiteral("/draft.png"));
    if (img.isNull()) return false;
    m_img = img.convertToFormat(QImage::Format_RGB32);
    QFile f(draftDir() + QStringLiteral("/draft.txt"));
    QStringList lines;
    if (f.open(QIODevice::ReadOnly)) lines = QString::fromUtf8(f.readAll()).split('\n');
    const QString was = lines.value(0);
    setPath(QFileInfo::exists(was) ? was : QString());
    m_modified = lines.value(1) == QLatin1String("1") || (!was.isEmpty() && m_path.isEmpty());
    m_blank = false;
    Q_EMIT historyChanged();
    update();
    return m_modified;
}
