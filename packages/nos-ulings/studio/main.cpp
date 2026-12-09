#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQuickWindow>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "Uling Studio";

// Lets a second copy of the program ask this one to come forward.
class Door : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.nos.UlingStudioApp")
public:
    QQuickWindow *window = nullptr;
public Q_SLOTS:
    Q_SCRIPTABLE void Show() {
        if (!window) return;
        if (window->visibility() == QWindow::Minimized) window->showNormal();
        window->raise();
        window->requestActivate();
    }
};

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-uling-studio"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.UlingStudio"));

    const QString service = QStringLiteral("org.nos.UlingStudioApp"), at = QStringLiteral("/org/nos/UlingStudioApp");
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.interface() && bus.interface()->isServiceRegistered(service)) {
        QDBusMessage m = QDBusMessage::createMethodCall(service, at, service, QStringLiteral("Show"));
        if (bus.call(m, QDBus::Block, 3000).type() != QDBusMessage::ErrorMessage) return 0;
    }
    Door door;
    bus.registerObject(at, &door, QDBusConnection::ExportScriptableSlots);
    bus.registerService(service);

    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/studio/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    door.window = qobject_cast<QQuickWindow *>(qml.rootObjects().first());
    return app.exec();
}
#include "main.moc"
