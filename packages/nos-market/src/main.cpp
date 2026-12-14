#include "catalog.h"
#include "flatpak.h"
#include "native.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-market"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QStringLiteral("nOS Market"));
    app.setDesktopFileName(QStringLiteral("org.nos.Market"));
    qmlRegisterSingletonType<Flatpak>("Market", 1, 0, "Flatpak", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Flatpak; });
    qmlRegisterSingletonType<Catalog>("Market", 1, 0, "Catalog", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Catalog; });
    qmlRegisterSingletonType<Native>("Market", 1, 0, "Native", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Native; });
    QQmlApplicationEngine qml;
    qml.load(QUrl(QStringLiteral("qrc:/market/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
