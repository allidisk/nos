// Lists and controls KWin's windows, and registers the shell's global shortcuts.
// KWin only offers this protocol to programs whose .desktop file asks for it: see session/nos-shell.desktop.
#include "qwayland-plasma-window-management.h"
#include <KGlobalAccel>
#include <QAction>
#include <QKeySequence>
#include <QQmlEngine>
#include <QQmlExtensionPlugin>
#include <QtWaylandClient/QWaylandClientExtension>

using Mgmt = QtWayland::org_kde_plasma_window_management;

class Window : public QObject, public QtWayland::org_kde_plasma_window {
    Q_OBJECT
    Q_PROPERTY(QString uuid READ uuid CONSTANT)
    Q_PROPERTY(QString title READ title NOTIFY changed)
    Q_PROPERTY(QString appId READ appId NOTIFY changed)
    Q_PROPERTY(bool active READ active NOTIFY changed)
    Q_PROPERTY(bool minimized READ minimized NOTIFY changed)
    Q_PROPERTY(bool maximized READ maximized NOTIFY changed)
    Q_PROPERTY(bool fullscreen READ fullscreen NOTIFY changed)
    Q_PROPERTY(bool skipTaskbar READ skipTaskbar NOTIFY changed)
    Q_PROPERTY(bool urgent READ urgent NOTIFY changed)
public:
    Window(::org_kde_plasma_window *handle, const QString &uuid) : QtWayland::org_kde_plasma_window(handle), m_uuid(uuid) {}
    ~Window() override { if (isInitialized()) destroy(); }
    QString uuid() const { return m_uuid; }
    QString title() const { return m_title; }
    QString appId() const { return m_appId; }
    bool active() const { return m_state & Mgmt::state_active; }
    bool minimized() const { return m_state & Mgmt::state_minimized; }
    bool maximized() const { return m_state & Mgmt::state_maximized; }
    bool fullscreen() const { return m_state & Mgmt::state_fullscreen; }
    bool skipTaskbar() const { return m_state & Mgmt::state_skiptaskbar; }
    bool urgent() const { return m_state & Mgmt::state_demands_attention; }
    Q_INVOKABLE void activate() { set_state(Mgmt::state_active | Mgmt::state_minimized, Mgmt::state_active); }
    Q_INVOKABLE void minimize() { set_state(Mgmt::state_minimized, Mgmt::state_minimized); }
    Q_INVOKABLE void toggleMaximized() { set_state(Mgmt::state_maximized, maximized() ? 0 : Mgmt::state_maximized); }
    Q_INVOKABLE void closeWindow() { close(); }
Q_SIGNALS:
    void changed();
    void ready();
    void gone();
protected:
    void org_kde_plasma_window_title_changed(const QString &v) override { m_title = v; Q_EMIT changed(); }
    void org_kde_plasma_window_app_id_changed(const QString &v) override { m_appId = v; Q_EMIT changed(); }
    void org_kde_plasma_window_state_changed(uint32_t v) override { m_state = v; Q_EMIT changed(); }
    void org_kde_plasma_window_initial_state() override { Q_EMIT ready(); }
    void org_kde_plasma_window_unmapped() override { Q_EMIT gone(); }
private:
    QString m_uuid, m_title, m_appId;
    uint32_t m_state = 0;
};

class Windows : public QWaylandClientExtensionTemplate<Windows>, public Mgmt {
    Q_OBJECT
    Q_PROPERTY(QList<QObject *> list READ list NOTIFY listChanged)
    Q_PROPERTY(bool available READ isActive NOTIFY activeChanged)
public:
    Windows() : QWaylandClientExtensionTemplate<Windows>(16) { initialize(); }
    QList<QObject *> list() const { return m_list; }
    Q_INVOKABLE void showDesktop(bool on) { if (isActive()) show_desktop(on ? 1 : 0); }
Q_SIGNALS:
    void listChanged();
protected:
    void org_kde_plasma_window_management_window_with_uuid(uint32_t, const QString &uuid) override {
        auto *w = new Window(get_window_by_uuid(uuid), uuid);
        w->setParent(this);
        QQmlEngine::setObjectOwnership(w, QQmlEngine::CppOwnership);
        connect(w, &Window::ready, this, [this, w] { if (!m_list.contains(w)) { m_list << w; Q_EMIT listChanged(); } });
        connect(w, &Window::gone, this, [this, w] { if (m_list.removeAll(w)) Q_EMIT listChanged(); w->deleteLater(); });
    }
private:
    QList<QObject *> m_list;
};

class Hotkeys : public QObject {
    Q_OBJECT
public:
    Hotkeys() {
        add("toggle-home", "Home", {QKeySequence(Qt::Key_Meta), QKeySequence(Qt::ALT | Qt::Key_F1)}, &Hotkeys::home);
        add("toggle-quick", "Quick settings", {QKeySequence(Qt::META | Qt::Key_A)}, &Hotkeys::quick);
        add("help", "Help for the app in front", {QKeySequence(Qt::META | Qt::Key_H)}, &Hotkeys::help);
        add("screen-reader", "Turn the screen reader on or off", {QKeySequence(Qt::META | Qt::ALT | Qt::Key_S)}, &Hotkeys::screenReader);
        add("media-toggle", "Play or pause", {QKeySequence(Qt::Key_MediaPlay), QKeySequence(Qt::Key_MediaTogglePlayPause), QKeySequence(Qt::Key_MediaPause)}, &Hotkeys::mediaToggle);
        add("media-next", "Next song", {QKeySequence(Qt::Key_MediaNext)}, &Hotkeys::mediaNext);
        add("media-previous", "Previous song", {QKeySequence(Qt::Key_MediaPrevious)}, &Hotkeys::mediaPrevious);
        add("volume-up", "Louder", {QKeySequence(Qt::Key_VolumeUp)}, &Hotkeys::volumeUp);
        add("volume-down", "Quieter", {QKeySequence(Qt::Key_VolumeDown)}, &Hotkeys::volumeDown);
        add("volume-mute", "Mute", {QKeySequence(Qt::Key_VolumeMute)}, &Hotkeys::volumeMute);
        add("calculator", "Calculator", {QKeySequence(Qt::Key_Calculator)}, &Hotkeys::calculator);
        add("capture", "Capture the screen", {QKeySequence(Qt::Key_Print), QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_S)}, &Hotkeys::capture);
        add("capture-screen", "Picture of the whole screen", {QKeySequence(Qt::SHIFT | Qt::Key_Print)}, &Hotkeys::captureScreen);
        add("capture-window", "Picture of the window in front", {QKeySequence(Qt::META | Qt::Key_Print)}, &Hotkeys::captureWindow);
        add("capture-video", "Start or stop recording", {QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_R)}, &Hotkeys::captureVideo);
    }
Q_SIGNALS:
    void calculator();
    void capture();
    void captureScreen();
    void captureWindow();
    void captureVideo();
    void home();
    void quick();
    void help();
    void screenReader();
    void mediaToggle();
    void mediaNext();
    void mediaPrevious();
    void volumeUp();
    void volumeDown();
    void volumeMute();
private:
    void add(const char *id, const char *text, const QList<QKeySequence> &keys, void (Hotkeys::*sig)()) {
        auto *a = new QAction(QString::fromLatin1(text), this);
        a->setObjectName(QString::fromLatin1(id));
        a->setProperty("componentName", QStringLiteral("nos-shell"));
        a->setProperty("componentDisplayName", QStringLiteral("nOS"));
        KGlobalAccel::self()->setDefaultShortcut(a, keys);
        KGlobalAccel::self()->setShortcut(a, keys);
        connect(a, &QAction::triggered, this, sig);
    }
};

class NosWindowsPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterSingletonType<Windows>(uri, 1, 0, "Windows", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Windows; });
        qmlRegisterSingletonType<Hotkeys>(uri, 1, 0, "Hotkeys", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Hotkeys; });
    }
};
#include "windows.moc"
