#pragma once
#include <QImage>
#include <QQuickPaintedItem>

struct Recipe {
    int turns = 0;         // quarter turns, clockwise
    bool mirrored = false;
    double tilt = 0;       // degrees
    double light = 0, contrast = 0, warmth = 0, color = 0;   // -1 to 1
    int look = 0;
};

// Shows one picture with the changes made to it so far.
class EditView : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(EditView *from READ from WRITE setFrom NOTIFY pathChanged)   // borrow another view's picture
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(bool failed MEMBER m_failed NOTIFY readyChanged)
    Q_PROPERTY(bool saving MEMBER m_saving NOTIFY savingChanged)
    Q_PROPERTY(bool compare MEMBER m_compare WRITE setCompare NOTIFY recipeChanged)   // the picture before
    Q_PROPERTY(int turns READ turns WRITE setTurns NOTIFY recipeChanged)
    Q_PROPERTY(bool mirrored READ mirrored WRITE setMirrored NOTIFY recipeChanged)
    Q_PROPERTY(double tilt READ tilt WRITE setTilt NOTIFY recipeChanged)
    Q_PROPERTY(double light READ light WRITE setLight NOTIFY recipeChanged)
    Q_PROPERTY(double contrast READ contrast WRITE setContrast NOTIFY recipeChanged)
    Q_PROPERTY(double warmth READ warmth WRITE setWarmth NOTIFY recipeChanged)
    Q_PROPERTY(double color READ color WRITE setColor NOTIFY recipeChanged)
    Q_PROPERTY(int look READ look WRITE setLook NOTIFY recipeChanged)
    Q_PROPERTY(QRectF area READ area NOTIFY areaChanged)     // where the picture is drawn
    Q_PROPERTY(bool touched READ touched NOTIFY recipeChanged)
    Q_PROPERTY(QStringList looks READ looks CONSTANT)
public:
    explicit EditView(QQuickItem *parent = nullptr);
    void paint(QPainter *p) override;

    QString path() const { return m_path; }
    void setPath(const QString &p);
    EditView *from() const { return m_from; }
    void setFrom(EditView *f);
    bool ready() const { return !m_base.isNull(); }
    int turns() const { return m_r.turns; }
    bool mirrored() const { return m_r.mirrored; }
    double tilt() const { return m_r.tilt; }
    double light() const { return m_r.light; }
    double contrast() const { return m_r.contrast; }
    double warmth() const { return m_r.warmth; }
    double color() const { return m_r.color; }
    int look() const { return m_r.look; }
    void setCompare(bool v) { if (m_compare == v) return; m_compare = v; shape(); }
    void setTurns(int v) { v = ((v % 4) + 4) % 4; if (m_r.turns == v) return; m_r.turns = v; shape(); }
    void setMirrored(bool v) { if (m_r.mirrored == v) return; m_r.mirrored = v; shape(); }
    void setTilt(double v) { if (m_r.tilt == v) return; m_r.tilt = v; shape(); }
    void setLight(double v) { if (m_r.light == v) return; m_r.light = v; tone(); }
    void setContrast(double v) { if (m_r.contrast == v) return; m_r.contrast = v; tone(); }
    void setWarmth(double v) { if (m_r.warmth == v) return; m_r.warmth = v; tone(); }
    void setColor(double v) { if (m_r.color == v) return; m_r.color = v; tone(); }
    void setLook(int v) { if (m_r.look == v) return; m_r.look = v; tone(); }
    QRectF area() const;
    bool touched() const;
    QStringList looks() const;

    Q_INVOKABLE void reset();
    // crop: 0 to 1 of the picture as shown.
    Q_INVOKABLE void save(const QRectF &crop, bool replace);

Q_SIGNALS:
    void pathChanged();
    void readyChanged();
    void recipeChanged();
    void areaChanged();
    void savingChanged();
    void saved(const QString &path, const QString &error);

protected:
    void geometryChange(const QRectF &now, const QRectF &before) override { QQuickPaintedItem::geometryChange(now, before); Q_EMIT areaChanged(); update(); }

private:
    void shape();   // turn, mirror, tilt
    void tone();    // colors
    void take(const QImage &i);
    QString m_path;
    EditView *m_from = nullptr;
    QImage m_base, m_shaped, m_shown;
    Recipe m_r;
    bool m_failed = false, m_saving = false, m_compare = false;
};
