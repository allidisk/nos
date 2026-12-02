#include "mpris.h"
#include "player.h"
#include "shelf.h"
#include <QApplication>
#include <QDir>
#include <QFileInfo>
#include <QQmlApplicationEngine>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QUrl>
#include <clocale>

class Desk : public QObject {
    Q_OBJECT
public:
    explicit Desk(Mpris *m) : QObject(m), m(m) {
        m->play = [this] { Q_EMIT playWanted(true); };
        m->pause = [this] { Q_EMIT playWanted(false); };
        m->next = [this] { Q_EMIT stepWanted(1); };
        m->previous = [this] { Q_EMIT stepWanted(-1); };
        m->skip = [this](double s) { Q_EMIT skipWanted(s); };
        m->goTo = [this](double s) { Q_EMIT goWanted(s); };
        m->raise = [this] { Q_EMIT raiseWanted(); };
        m->stop = [this] { Q_EMIT playWanted(false); };
        m->position = [this] { return at; };
    }
    Q_INVOKABLE void tell(const QString &path, const QString &title, bool playing, double duration, bool next, bool previous) {
        MprisState s;
        if (!path.isEmpty()) {
            s.status = playing ? QStringLiteral("Playing") : QStringLiteral("Paused");
            s.metadata = Mpris::describe(title, {}, {}, {}, duration, QString::fromLatin1(path.toUtf8().toHex().right(60)));
            s.next = next;
            s.previous = previous;
        }
        m->update(s);
    }
    Q_INVOKABLE void here(double s) { at = s; }
Q_SIGNALS:
    void playWanted(bool on);
    void stepWanted(int by);
    void skipWanted(double s);
    void goWanted(double s);
    void raiseWanted();
private:
    Mpris *m;
    double at = 0;
};

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "nOS Video";

int main(int argc, char **argv) {
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);   // what libmpv draws with
    QApplication app(argc, argv);
    std::setlocale(LC_NUMERIC, "C");                              // libmpv insists
    app.setApplicationName(QStringLiteral("nos-video"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Video"));

    // nos-video [file]
    Shelf shelf;
    const QStringList args = app.arguments().mid(1);
    if (!args.isEmpty()) {
        const QFileInfo f(QUrl::fromUserInput(args.first(), QDir::currentPath(), QUrl::AssumeLocalFile).toLocalFile());
        if (f.isFile()) shelf.startFile = f.absoluteFilePath();
    }
    QQmlEngine::setObjectOwnership(&shelf, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Video", 1, 0, "Shelf", &shelf);
    qmlRegisterType<Player>("Video", 1, 0, "Player");
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("clips"), new Frames(&shelf));
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    auto *mpris = new Mpris(QStringLiteral("nosvideo.instance%1").arg(QCoreApplication::applicationPid()), QString::fromLatin1(AppName), QStringLiteral("org.nos.Video"), &shelf);
    qmlRegisterSingletonInstance("Video", 1, 0, "Desk", new Desk(mpris));
    qml.load(QUrl(QStringLiteral("qrc:/video/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
#include "main.moc"
