#include "library.h"
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQuickImageProvider>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "Game Manager";

// Emulators' own icons, from the icon theme they installed them into.
class Icons : public QQuickImageProvider {
public:
    Icons() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &wanted) override {
        const int side = wanted.isValid() ? qMax(wanted.width(), wanted.height()) : 128;
        const QPixmap p = QIcon::fromTheme(id).pixmap(side, side);
        if (size) *size = p.size();
        return p;
    }
};

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-games"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Games"));
    Library library;
    qmlRegisterSingletonInstance("Shelf", 1, 0, "Library", &library);
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("icon"), new Icons);
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/games/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
