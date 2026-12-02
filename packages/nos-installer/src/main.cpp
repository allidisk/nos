#include "helper.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-installer"));
    app.setApplicationDisplayName(QStringLiteral("Install nOS"));
    app.setDesktopFileName(QStringLiteral("org.nos.Installer"));
    Helper helper;
    QQmlEngine::setObjectOwnership(&helper, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Install", 1, 0, "Helper", &helper);
    QQmlApplicationEngine qml;
    qml.load(QUrl(QStringLiteral("qrc:/installer/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
