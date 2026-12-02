#include "studio.h"
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Capture";

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-capture"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Capture"));
    app.setQuitOnLastWindowClosed(false);

    // nos-capture [--pick|--video|--screen|--window|--toggle|--stop]. One copy runs at a time, and leaves when it has nothing to do.
    QString what = app.arguments().value(1);
    what = what.startsWith(QLatin1String("--")) ? what.mid(2) : QStringLiteral("open");
    const QString service = QStringLiteral("org.nos.Capture"), at = QStringLiteral("/org/nos/Capture");
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.interface() && bus.interface()->isServiceRegistered(service)) {
        QDBusMessage m = QDBusMessage::createMethodCall(service, at, service, QStringLiteral("Do"));
        m << what;
        if (bus.call(m, QDBus::Block, 3000).type() != QDBusMessage::ErrorMessage) return 0;
    }
    if (what == QLatin1String("stop")) return 0;
    Studio studio;
    if (!bus.registerObject(at, &studio, QDBusConnection::ExportScriptableContents) || !bus.registerService(service)) return 0;   // another copy was quicker
    QQmlEngine::setObjectOwnership(&studio, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Shots", 1, 0, "Studio", &studio);
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("frozen"), new Frozen);
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/capture/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    QMetaObject::invokeMethod(&studio, [&studio, what] { studio.begin(what); }, Qt::QueuedConnection);
    return app.exec();
}
