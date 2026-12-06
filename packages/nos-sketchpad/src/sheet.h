#pragma once
#include <QColor>
#include <QImage>
#include <QPainterPath>
#include <QQuickPaintedItem>
#include <QTimer>
#include <QVector>

// The drawing itself: one picture, the tools that change it, and a way back for each change.
// Undo keeps only the part of the picture a change touched, so a long session stays small.
class Sheet : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QString tool READ tool WRITE setTool NOTIFY toolChanged)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged)
    Q_PROPERTY(int size READ size WRITE setSize NOTIFY sizeChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY historyChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY historyChanged)
    Q_PROPERTY(bool modified READ modified NOTIFY historyChanged)
    Q_PROPERTY(bool blank READ blank NOTIFY historyChanged)
    Q_PROPERTY(QString path READ path NOTIFY pathChanged)
    Q_PROPERTY(QString name READ name NOTIFY pathChanged)
public:
    explicit Sheet(QQuickItem *parent = nullptr);
    void paint(QPainter *p) override;

    QString tool() const { return m_tool; }
    void setTool(const QString &t);
    QColor color() const { return m_color; }
    void setColor(const QColor &c);
    int size() const { return m_size; }
    void setSize(int s);
    bool canUndo() const { return !m_undo.isEmpty(); }
    bool canRedo() const { return !m_redo.isEmpty(); }
    bool modified() const { return m_modified; }
    bool blank() const { return m_blank; }
    QString path() const { return m_path; }
    QString name() const;

    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();
    Q_INVOKABLE void fresh();                          // a clean page
    Q_INVOKABLE QString open(const QString &path);     // empty, or what went wrong
    Q_INVOKABLE QString save(const QString &path);     // the same
    Q_INVOKABLE bool copyTo(const QString &path) const { return m_img.save(path, "png"); }   // for printing; the drawing stays as it is
    Q_INVOKABLE QString suggestedName() const;
    Q_INVOKABLE QString pictures() const;              // where drawings go by default
    Q_INVOKABLE bool recover();                        // the drawing from last time, if any

Q_SIGNALS:
    void toolChanged();
    void colorChanged();
    void sizeChanged();
    void historyChanged();
    void pathChanged();

protected:
    void mousePressEvent(QMouseEvent *e) override;
    void mouseMoveEvent(QMouseEvent *e) override;
    void mouseReleaseEvent(QMouseEvent *e) override;
    void hoverMoveEvent(QHoverEvent *e) override;
    void hoverLeaveEvent(QHoverEvent *e) override;
    void geometryChange(const QRectF &now, const QRectF &before) override;

private:
    struct Patch { QRect rect; QImage pixels; };
    QPointF toPage(QPointF at) const;
    QRectF pageRect() const;
    void begin(QPointF at);
    void follow(QPointF at);
    void finish();
    void drawLive();
    void fill(QPoint at);
    void remember(const QRect &rect);                  // keeps what was there before a change
    void changed();
    void setPath(const QString &p);
    void keepDraft();

    QImage m_img;
    QImage m_before;            // the picture when the current stroke began
    QPainterPath m_stroke;
    QPointF m_start, m_last, m_hover{-1, -1};
    QRect m_touched;            // where the current stroke has drawn so far
    bool m_down = false;
    QVector<Patch> m_undo, m_redo;
    qint64 m_kept = 0;          // bytes held by m_undo
    QString m_tool = QStringLiteral("pen");
    QColor m_color{0x26, 0x28, 0x2e};
    int m_size = 8;
    bool m_modified = false;
    bool m_blank = true;
    QString m_path;
    QTimer m_draft;
};
