#include "engine.h"
#include "foldermodel.h"
#include <QApplication>
#include <QCommandLineParser>
#include <QDir>
#include <QQmlApplicationEngine>
#include <QQmlContext>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "Toadstool";

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("toadstool"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Toadstool"));

    QCommandLineParser args;
    args.addPositionalArgument(QStringLiteral("folder"), QStringLiteral("Folder to open."));
    args.process(app);
    QUrl start = QUrl::fromLocalFile(QDir::homePath());
    if (!args.positionalArguments().isEmpty())
        start = QUrl::fromUserInput(args.positionalArguments().first(), QDir::currentPath(), QUrl::AssumeLocalFile);

    qmlRegisterSingletonType<Engine>("Toadstool", 1, 0, "Engine", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Engine; });
    qmlRegisterType<FolderModel>("Toadstool", 1, 0, "FolderModel");
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("startUrl"), start}, {QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/toadstool/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
