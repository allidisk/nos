#include "editor.h"
#include "library.h"
#include <QApplication>
#include <QDir>
#include <QFileInfo>
#include <QImageReader>
#include <QQmlApplicationEngine>
#include <QQmlEngine>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Photos";

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-photos"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Photos"));
    QImageReader::setAllocationLimit(1024);   // big camera pictures

    // nos-photos [picture or folder]
    Library lib;
    const QStringList args = app.arguments().mid(1);
    if (!args.isEmpty()) {
        const QFileInfo f(QUrl::fromUserInput(args.first(), QDir::currentPath(), QUrl::AssumeLocalFile).toLocalFile());
        if (f.isDir()) lib.setView(f.absoluteFilePath());
        else if (f.exists()) { lib.startFile = f.absoluteFilePath(); lib.setView(f.absolutePath()); }
    }
    QQmlEngine::setObjectOwnership(&lib, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Photos", 1, 0, "Library", &lib);
    qmlRegisterType<EditView>("Photos", 1, 0, "EditView");
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("photos"), new Pictures);
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/photos/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
