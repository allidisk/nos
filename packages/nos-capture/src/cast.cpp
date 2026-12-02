#include "cast.h"
#include <QGuiApplication>

using namespace Qt::StringLiterals;

Cast::Cast() : QWaylandClientExtensionTemplate<Cast>(5) { initialize(); }
static uint32_t mode(bool pointer) { return pointer ? QtWayland::zkde_screencast_unstable_v1::pointer_embedded : QtWayland::zkde_screencast_unstable_v1::pointer_hidden; }
Feed *Cast::screen(QScreen *s, bool pointer) {
    auto *native = s ? s->nativeInterface<QNativeInterface::QWaylandScreen>() : nullptr;
    return isActive() && native ? new Feed(stream_output(native->output(), mode(pointer))) : nullptr;
}
Feed *Cast::area(const QRect &r, bool pointer) {
    if (!isActive() || QtWayland::zkde_screencast_unstable_v1::version() < 3) return nullptr;
    const double scale = QtWayland::zkde_screencast_unstable_v1::version() >= 5 ? 0.0 : qGuiApp->devicePixelRatio();
    return new Feed(stream_region(r.x(), r.y(), uint32_t(r.width()), uint32_t(r.height()), wl_fixed_from_double(scale), mode(pointer)));
}
Feed *Cast::window(const QString &uuid, bool pointer) { return isActive() ? new Feed(stream_window(uuid, mode(pointer))) : nullptr; }

void Panes::org_kde_plasma_window_management_window_with_uuid(uint32_t, const QString &uuid) {
    auto *p = new Pane(get_window_by_uuid(uuid), uuid);
    p->setParent(this);
    delete m_all.value(uuid);
    m_all.insert(uuid, p);
    connect(p, &Pane::gone, this, [this, p] { if (m_all.value(p->uuid) == p) m_all.remove(p->uuid); p->deleteLater(); });
}
QVariantList Panes::shown() const {
    QStringList order = m_order;
    for (auto it = m_all.cbegin(); it != m_all.cend(); ++it) if (!order.contains(it.key())) order << it.key();
    QVariantList out;
    for (qsizetype i = order.size() - 1; i >= 0; --i) {
        const Pane *p = m_all.value(order[i]);
        if (!p || p->where.isEmpty() || (p->state & (state_minimized | state_skiptaskbar))) continue;
        out << QVariantMap{{u"uuid"_s, p->uuid}, {u"title"_s, p->title}, {u"x"_s, p->where.x()}, {u"y"_s, p->where.y()}, {u"width"_s, p->where.width()}, {u"height"_s, p->where.height()}};
    }
    return out;
}
