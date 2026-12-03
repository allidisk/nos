#include "wine.h"
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "Windows programs";

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-windows"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Windows"));
    // nos-windows [program.exe]: runs it. With nothing, lists the programs there are.
    QString file;
    for (const QString &a : app.arguments().mid(1)) {
        const QString p = QUrl::fromUserInput(a, QDir::currentPath(), QUrl::AssumeLocalFile).toLocalFile();
        if (!p.isEmpty()) { file = QFileInfo(p).absoluteFilePath(); break; }
    }
    // While a program runs, this stays in the background with no window, and ends with it.
    if (!file.isEmpty()) app.setQuitOnLastWindowClosed(false);
    Wine wine;
    QObject::connect(&wine, &Wine::finished, &app, [&] { if (!file.isEmpty()) app.quit(); });
    qmlRegisterSingletonInstance("Wineish", 1, 0, "Wine", &wine);
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}, {QStringLiteral("startWith"), file}});
    qml.load(QUrl(QStringLiteral("qrc:/windows/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
