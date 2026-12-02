#include "system.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-smart-update"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QStringLiteral("nOS Smart Update"));
    app.setDesktopFileName(QStringLiteral("org.nos.SmartUpdate"));
    System system;
    QQmlEngine::setObjectOwnership(&system, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("SmartUpdate", 1, 0, "System", &system);
    QQmlApplicationEngine qml;
    qml.load(QUrl(QStringLiteral("qrc:/smart/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
