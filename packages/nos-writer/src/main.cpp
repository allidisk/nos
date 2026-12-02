#include "paper.h"
#include "shelf.h"
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Writer";

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-writer"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Writer"));

    // nos-writer [files]. One window holds them all: a second copy hands its files over and leaves.
    QStringList files;
    for (const QString &a : app.arguments().mid(1)) {
        const QString p = QUrl::fromUserInput(a, QDir::currentPath(), QUrl::AssumeLocalFile).toLocalFile();
        if (!p.isEmpty()) files << QFileInfo(p).absoluteFilePath();
    }
    const QString service = QStringLiteral("org.nos.Writer"), at = QStringLiteral("/org/nos/Writer");
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.interface() && bus.interface()->isServiceRegistered(service)) {
        QDBusMessage m = QDBusMessage::createMethodCall(service, at, service, QStringLiteral("Open"));
        m << files;
        if (bus.call(m, QDBus::Block, 4000).type() != QDBusMessage::ErrorMessage) return 0;
    }
    Shelf shelf;
    bus.registerObject(at, &shelf, QDBusConnection::ExportScriptableSlots);
    bus.registerService(service);
    QQmlEngine::setObjectOwnership(&shelf, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Writing", 1, 0, "Shelf", &shelf);
    qmlRegisterType<Paper>("Writing", 1, 0, "Paper");
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/writer/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    QMetaObject::invokeMethod(&shelf, [&shelf, files] { Q_EMIT shelf.asked(files); }, Qt::QueuedConnection);
    return app.exec();
}
