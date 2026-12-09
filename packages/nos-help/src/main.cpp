#include "guides.h"
#include <QGuiApplication>
#include <QIcon>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQuickImageProvider>
#include <QQuickWindow>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Help";

// Apps' own icons, from the icon theme.
class Icons : public QQuickImageProvider {
public:
    Icons() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &wanted) override {
        const int side = wanted.isValid() ? qMax(wanted.width(), wanted.height()) : 64;
        const QPixmap p = QIcon::fromTheme(id).pixmap(side, side);
        if (size) *size = p.size();
        return p;
    }
};

// What was asked for: "nos-help printing" opens that guide, "nos-help --for org.nos.Photos" the one for that app.
static QString wanted(const QStringList &args, const Guides &guides) {
    for (int i = 1; i < args.size(); ++i) {
        if (args[i] == QLatin1String("--for") && i + 1 < args.size()) return guides.forApp(args[++i]);
        if (!args[i].startsWith(u'-')) return args[i].startsWith(QLatin1String("help:")) ? args[i].mid(5) : args[i];
    }
    return {};
}

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-help"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Help"));
    Guides guides;
    const QString topic = wanted(app.arguments(), guides);

    // One Help window: a second start hands its guide to the first and leaves.
    const QString pipe = QStringLiteral("nos-help-") + qEnvironmentVariable("USER");
    {
        QLocalSocket other;
        other.connectToServer(pipe);
        if (other.waitForConnected(300)) {
            other.write((topic.isEmpty() ? QStringLiteral("-") : topic).toUtf8() + '\n');
            other.waitForBytesWritten(300);
            other.disconnectFromServer();
            return 0;
        }
    }
    QLocalServer::removeServer(pipe);
    QLocalServer server;
    server.listen(pipe);

    qmlRegisterSingletonInstance("Guide", 1, 0, "Guides", &guides);
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("icon"), new Icons);
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}, {QStringLiteral("current"), topic}});
    qml.load(QUrl(QStringLiteral("qrc:/help/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    auto *win = qobject_cast<QQuickWindow *>(qml.rootObjects().first());

    QObject::connect(&server, &QLocalServer::newConnection, &app, [&] {
        while (QLocalSocket *s = server.nextPendingConnection()) {
            QObject::connect(s, &QLocalSocket::readyRead, s, [s, win] {
                if (!s->canReadLine()) return;
                const QString t = QString::fromUtf8(s->readLine()).trimmed();
                if (t != QLatin1String("-")) QMetaObject::invokeMethod(win, "openGuide", Q_ARG(QVariant, t));
                if (win->visibility() == QWindow::Minimized) win->showNormal();
                win->raise();
                win->requestActivate();
                s->deleteLater();
            });
        }
    });
    return app.exec();
}
