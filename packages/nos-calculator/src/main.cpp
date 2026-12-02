#include "desk.h"
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Calculator";

// Lets a second copy of the program ask this one to come forward.
class Door : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.nos.Calculator")
public Q_SLOTS:
    Q_SCRIPTABLE void Show() { Q_EMIT asked(); }
Q_SIGNALS:
    void asked();
};

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-calculator"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Calculator"));
    const QString service = QStringLiteral("org.nos.Calculator"), at = QStringLiteral("/org/nos/Calculator");
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.interface() && bus.interface()->isServiceRegistered(service))
        if (bus.call(QDBusMessage::createMethodCall(service, at, service, QStringLiteral("Show")), QDBus::Block, 3000).type() != QDBusMessage::ErrorMessage) return 0;
    Door door;
    bus.registerObject(at, &door, QDBusConnection::ExportScriptableSlots);
    bus.registerService(service);
    Desk desk;
    QQmlEngine::setObjectOwnership(&desk, QQmlEngine::CppOwnership);
    QQmlEngine::setObjectOwnership(&door, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Sums", 1, 0, "Desk", &desk);
    qmlRegisterSingletonInstance("Sums", 1, 0, "Door", &door);
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/calculator/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
#include "main.moc"
