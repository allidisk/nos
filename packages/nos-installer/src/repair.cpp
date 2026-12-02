#include "repair.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-repair"));
    app.setApplicationDisplayName(QStringLiteral("nOS Repair"));
    app.setDesktopFileName(QStringLiteral("org.nos.Repair"));
    Repair repair;
    QQmlEngine::setObjectOwnership(&repair, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("NosRepair", 1, 0, "Repair", &repair);
    QQmlApplicationEngine qml;
    qml.load(QUrl(QStringLiteral("qrc:/repair/Repair.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
