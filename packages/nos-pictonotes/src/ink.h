#pragma once
#include <QColor>
#include <QImage>
#include <QPainterPath>
#include <QQuickPaintedItem>
#include <QTimer>
#include <QVector>

// The drawing on one note. See-through, so the note's own color shows under it.
// It saves itself a moment after each change, to the file it was given.
class Ink : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QString file READ file WRITE setFile NOTIFY fileChanged)
    Q_PROPERTY(QColor color MEMBER m_color NOTIFY styleChanged)
    Q_PROPERTY(int size MEMBER m_size NOTIFY styleChanged)
    Q_PROPERTY(bool eraser MEMBER m_eraser NOTIFY styleChanged)
    Q_PROPERTY(bool drawing MEMBER m_enabled NOTIFY styleChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY historyChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY historyChanged)
public:
    explicit Ink(QQuickItem *parent = nullptr);
    ~Ink() override;
    void paint(QPainter *p) override;
    QString file() const { return m_file; }
    void setFile(const QString &f);
    bool canUndo() const { return !m_undo.isEmpty(); }
    bool canRedo() const { return !m_redo.isEmpty(); }
    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();
    Q_INVOKABLE void clear();
    Q_INVOKABLE void flush();      // saves now, if anything is waiting
    Q_INVOKABLE bool isBlank() const;
Q_SIGNALS:
    void fileChanged();
    void styleChanged();
    void historyChanged();
    void saved();
protected:
    void mousePressEvent(QMouseEvent *e) override;
    void mouseMoveEvent(QMouseEvent *e) override;
    void mouseReleaseEvent(QMouseEvent *e) override;
private:
    struct Patch { QRect rect; QImage pixels; };
    QPointF toPage(QPointF at) const;
    void drawLive();
    void swap(QVector<Patch> &from, QVector<Patch> &to);
    void changed();
    QImage m_img, m_before;
    QPainterPath m_stroke;
    QPointF m_start, m_last;
    QRect m_touched;
    bool m_down = false;
    QVector<Patch> m_undo, m_redo;
    QString m_file;
    QColor m_color{0x26, 0x28, 0x2e};
    int m_size = 4;
    bool m_eraser = false;
    bool m_enabled = true;
    bool m_dirty = false;
    QTimer m_save;
};
