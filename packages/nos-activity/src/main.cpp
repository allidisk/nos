#include "diary.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "Activity";

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-activity"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Activity"));
    Diary diary;
    qmlRegisterSingletonInstance("Busy", 1, 0, "Diary", &diary);
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/activity/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
