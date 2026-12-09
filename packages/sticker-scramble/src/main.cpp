#include <QGuiApplication>
#include <QQmlApplicationEngine>

// Sticker Scramble: the Uling party board game. Everything is in QML (module Scramble).
int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("sticker-scramble"));
    app.setApplicationDisplayName(QStringLiteral("Sticker Scramble"));
    app.setDesktopFileName(QStringLiteral("org.nos.StickerScramble"));
    app.setOrganizationName(QStringLiteral("nOS"));          // where settings (music and sounds on or off) are kept
    QQmlApplicationEngine qml;
    qml.loadFromModule("Scramble", "Main");
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
