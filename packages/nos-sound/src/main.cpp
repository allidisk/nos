#include "music.h"
#include <QApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDir>
#include <QFileInfo>
#include <QQmlApplicationEngine>
#include <QQmlEngine>
#include <QUrl>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Sound";

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("nos-sound"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Sound"));

    // nos-sound [file]. There is one nOS Sound at a time: a second one hands its file over and leaves.
    QString start;
    const QStringList args = app.arguments().mid(1);
    if (!args.isEmpty()) {
        const QFileInfo f(QUrl::fromUserInput(args.first(), QDir::currentPath(), QUrl::AssumeLocalFile).toLocalFile());
        if (f.isFile()) start = f.absoluteFilePath();
    }
    const QString service = QStringLiteral("org.mpris.MediaPlayer2.nossound"), at = QStringLiteral("/org/mpris/MediaPlayer2");
    if (QDBusConnection::sessionBus().interface() && QDBusConnection::sessionBus().interface()->isServiceRegistered(service)) {
        QDBusMessage m = start.isEmpty() ? QDBusMessage::createMethodCall(service, at, QStringLiteral("org.mpris.MediaPlayer2"), QStringLiteral("Raise"))
                                         : QDBusMessage::createMethodCall(service, at, QStringLiteral("org.mpris.MediaPlayer2.Player"), QStringLiteral("OpenUri"));
        if (!start.isEmpty()) m << QUrl::fromLocalFile(start).toString();
        if (QDBusConnection::sessionBus().call(m, QDBus::Block, 3000).type() != QDBusMessage::ErrorMessage) return 0;
    }

    Music music;
    QQmlEngine::setObjectOwnership(&music, QQmlEngine::CppOwnership);
    QQmlEngine::setObjectOwnership(music.engine(), QQmlEngine::CppOwnership);
    QQmlEngine::setObjectOwnership(music.recorder(), QQmlEngine::CppOwnership);
    qmlRegisterUncreatableType<Engine>("Sounds", 1, 0, "Engine", QString());
    qmlRegisterUncreatableType<Recorder>("Sounds", 1, 0, "Recorder", QString());
    qmlRegisterSingletonInstance("Sounds", 1, 0, "Music", &music);
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("covers"), new Covers);
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/sound/Main.qml")));
    if (qml.rootObjects().isEmpty()) return 1;
    if (!start.isEmpty()) QMetaObject::invokeMethod(&music, [&music, start] { music.playOne(start); }, Qt::QueuedConnection);
    return app.exec();
}
