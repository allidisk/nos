#include "book.h"
#include "pages.h"
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlEngine>
#include <unistd.h>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Reader";

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-reader"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Reader"));

    // nos-reader [file]. Each document has a window and a process of its own, so a broken one takes nothing else with it.
    QString start;
    if (app.arguments().size() > 1) start = QFileInfo(QUrl::fromUserInput(app.arguments().at(1), QDir::currentPath(), QUrl::AssumeLocalFile).toLocalFile()).absoluteFilePath();
    Book book;
    QQmlEngine::setObjectOwnership(&book, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Reading", 1, 0, "Book", &book);
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("page"), new Pages);
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}, {QStringLiteral("start"), start}});
    qml.load(QUrl(QStringLiteral("qrc:/reader/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    const int code = app.exec();
    _exit(code);   // not waiting for a page that takes forever to draw
}
