#include "events.h"
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Calendar";

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-calendar"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Calendar"));
    // nos-calendar [file.ics]: brings what is in that file onto the calendar.
    QStringList files;
    for (const QString &a : app.arguments().mid(1)) {
        const QString p = QUrl::fromUserInput(a, QDir::currentPath(), QUrl::AssumeLocalFile).toLocalFile();
        if (!p.isEmpty()) files << QFileInfo(p).absoluteFilePath();
    }
    Events events;
    qmlRegisterSingletonInstance("Dates", 1, 0, "Events", &events);
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}, {QStringLiteral("startWith"), files}});
    qml.load(QUrl(QStringLiteral("qrc:/calendar/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
