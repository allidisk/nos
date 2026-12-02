#include "world.h"
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Clock";

// Lets a second copy of the program ask this one to come forward.
class Door : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.nos.ClockApp")
public Q_SLOTS:
    Q_SCRIPTABLE void Show(const QString &page) { Q_EMIT asked(page); }
Q_SIGNALS:
    void asked(const QString &page);
};

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-clock"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Clock"));

    // nos-clock [--page alarms|timer|stopwatch|world]. There is one window at a time.
    QString page;
    const QStringList args = app.arguments();
    if (const qsizetype i = args.indexOf(QStringLiteral("--page")); i > 0 && i + 1 < args.size()) page = args[i + 1];
    const QString service = QStringLiteral("org.nos.ClockApp"), at = QStringLiteral("/org/nos/ClockApp");
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.interface() && bus.interface()->isServiceRegistered(service)) {
        QDBusMessage m = QDBusMessage::createMethodCall(service, at, service, QStringLiteral("Show"));
        m << page;
        if (bus.call(m, QDBus::Block, 3000).type() != QDBusMessage::ErrorMessage) return 0;
    }
    Door door;
    bus.registerObject(at, &door, QDBusConnection::ExportScriptableSlots);
    bus.registerService(service);

    World world;
    QQmlEngine::setObjectOwnership(&world, QQmlEngine::CppOwnership);
    QQmlEngine::setObjectOwnership(&door, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Clocks", 1, 0, "World", &world);
    qmlRegisterSingletonInstance("Clocks", 1, 0, "Door", &door);
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}, {QStringLiteral("startPage"), page}});
    qml.load(QUrl(QStringLiteral("qrc:/clock/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
#include "main.moc"
