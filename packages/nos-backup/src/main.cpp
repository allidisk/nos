#include "backup.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-backup"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QStringLiteral("nOS Backup"));
    app.setDesktopFileName(QStringLiteral("org.nos.Backup"));
    Backup backup;
    QQmlEngine::setObjectOwnership(&backup, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("NosBackup", 1, 0, "Backup", &backup);
    QQmlApplicationEngine qml;
    qml.load(QUrl(QStringLiteral("qrc:/backup/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
