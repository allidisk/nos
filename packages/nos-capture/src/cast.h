#pragma once
#include "qwayland-plasma-window-management.h"
#include "qwayland-zkde-screencast-unstable-v1.h"
#include <QHash>
#include <QRect>
#include <QScreen>
#include <QVariant>
#include <QtWaylandClient/QWaylandClientExtension>

// KWin only offers these to programs whose .desktop file asks for them: see data/org.nos.Capture.desktop.

// A live picture being sent to PipeWire.
class Feed : public QObject, public QtWayland::zkde_screencast_stream_unstable_v1 {
    Q_OBJECT
public:
    explicit Feed(::zkde_screencast_stream_unstable_v1 *s) : QtWayland::zkde_screencast_stream_unstable_v1(s) {}
    ~Feed() override { if (isInitialized()) close(); }
Q_SIGNALS:
    void ready(quint32 node);
    void broken();
protected:
    void zkde_screencast_stream_unstable_v1_created(uint32_t node) override { Q_EMIT ready(node); }
    void zkde_screencast_stream_unstable_v1_failed(const QString &why) override { qWarning("capture: %s", qPrintable(why)); Q_EMIT broken(); }
    void zkde_screencast_stream_unstable_v1_closed() override { Q_EMIT broken(); }
};
class Cast : public QWaylandClientExtensionTemplate<Cast>, public QtWayland::zkde_screencast_unstable_v1 {
    Q_OBJECT
public:
    Cast();
    Feed *screen(QScreen *s, bool pointer);
    Feed *area(const QRect &r, bool pointer);
    Feed *window(const QString &uuid, bool pointer);
};

// The windows, and where they are.
class Pane : public QObject, public QtWayland::org_kde_plasma_window {
    Q_OBJECT
public:
    Pane(::org_kde_plasma_window *w, const QString &id) : QtWayland::org_kde_plasma_window(w), uuid(id) {}
    ~Pane() override { if (isInitialized()) destroy(); }
    QString uuid, title;
    QRect where;
    uint32_t state = 0;
Q_SIGNALS:
    void gone();
protected:
    void org_kde_plasma_window_title_changed(const QString &v) override { title = v; }
    void org_kde_plasma_window_state_changed(uint32_t v) override { state = v; }
    void org_kde_plasma_window_geometry(int32_t x, int32_t y, uint32_t w, uint32_t h) override { where = QRect(x, y, int(w), int(h)); }
    void org_kde_plasma_window_unmapped() override { Q_EMIT gone(); }
};
class Panes : public QWaylandClientExtensionTemplate<Panes>, public QtWayland::org_kde_plasma_window_management {
    Q_OBJECT
public:
    Panes() : QWaylandClientExtensionTemplate<Panes>(16) { initialize(); }
    QVariantList shown() const;   // from the top down: uuid, title, x, y, width, height
protected:
    void org_kde_plasma_window_management_window_with_uuid(uint32_t, const QString &uuid) override;
    void org_kde_plasma_window_management_stacking_order_uuid_changed(const QString &uuids) override { m_order = uuids.split(QLatin1Char(';'), Qt::SkipEmptyParts); }
private:
    QHash<QString, Pane *> m_all;
    QStringList m_order;
};
