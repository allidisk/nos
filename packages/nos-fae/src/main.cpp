#include "fae.h"
#include <QGuiApplication>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQuickWindow>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "Fae";

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-fae"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Fae"));

    // One Fae: a second start brings the first one forward and leaves.
    const QString pipe = QStringLiteral("nos-fae-") + qEnvironmentVariable("USER");
    {
        QLocalSocket other;
        other.connectToServer(pipe);
        if (other.waitForConnected(300)) return 0;
    }
    QLocalServer::removeServer(pipe);
    QLocalServer server;
    server.setSocketOptions(QLocalServer::UserAccessOption);
    server.listen(pipe);

    Fae fae;
    qmlRegisterSingletonInstance("FaeApp", 1, 0, "Fae", &fae);
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/fae/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    auto *win = qobject_cast<QQuickWindow *>(qml.rootObjects().first());
    QObject::connect(&server, &QLocalServer::newConnection, &app, [&] {
        while (QLocalSocket *s = server.nextPendingConnection()) {
            if (win->visibility() == QWindow::Minimized) win->showNormal();
            win->raise();
            win->requestActivate();
            s->deleteLater();
        }
    });
    return app.exec();
}
