#include "meter.h"
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQuickImageProvider>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "System Monitor";

// Programs' own icons, from the icon theme.
class Icons : public QQuickImageProvider {
public:
    Icons() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &wanted) override {
        const int side = wanted.isValid() ? qMax(wanted.width(), wanted.height()) : 64;
        const QPixmap p = id.startsWith(u'/') ? QIcon(id).pixmap(side, side) : QIcon::fromTheme(id).pixmap(side, side);
        if (size) *size = p.size();
        return p;
    }
};

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-monitor"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Monitor"));
    Meter meter;
    qmlRegisterSingletonInstance("Gauge", 1, 0, "Meter", &meter);
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("icon"), new Icons);
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/monitor/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
