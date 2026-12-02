#include "ink.h"
#include "notes.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "Pictonotes";

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-pictonotes"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Pictonotes"));
    Notes notes;
    QQmlEngine::setObjectOwnership(&notes, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Picto", 1, 0, "Notes", &notes);
    qmlRegisterType<Ink>("Picto", 1, 0, "Ink");
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/pictonotes/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
