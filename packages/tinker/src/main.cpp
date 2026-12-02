#include <QApplication>
#include <QClipboard>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlEngine>
#include <QSettings>

// The one place the product name lives in code. The .desktop file holds the visible copy.
static const char *AppName = "Tinker";

class Helper : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString folder MEMBER folder CONSTANT)
    Q_PROPERTY(QString program MEMBER program CONSTANT)
    Q_PROPERTY(QStringList arguments MEMBER arguments CONSTANT)
    Q_PROPERTY(QString shell MEMBER shell CONSTANT)
public:
    QString folder, program, shell;
    QStringList arguments;
    Q_INVOKABLE QString clipboard() const { return QGuiApplication::clipboard()->text(); }
    Q_INVOKABLE void newWindow(const QString &in) { QProcess::startDetached(QCoreApplication::applicationFilePath(), {}, in); }
    Q_INVOKABLE QVariant setting(const QString &k, const QVariant &d) const { return m_s.value(k, d); }
    Q_INVOKABLE void setSetting(const QString &k, const QVariant &v) { m_s.setValue(k, v); }
private:
    QSettings m_s{QStringLiteral("nos"), QStringLiteral("tinker")};
};

int main(int argc, char **argv) {
    qputenv("COLORTERM", "truecolor");
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("tinker"));
    app.setOrganizationName(QStringLiteral("nos"));
    app.setApplicationDisplayName(QString::fromLatin1(AppName));
    app.setDesktopFileName(QStringLiteral("org.nos.Tinker"));

    // tinker [folder]            opens there
    // tinker -e program [args]   runs one program
    Helper h;
    h.folder = QDir::currentPath();
    h.shell = qEnvironmentVariable("SHELL", QStringLiteral("/bin/bash"));
    QStringList args = app.arguments().mid(1);
    if (!args.isEmpty() && args.first() == QLatin1String("-e")) {
        args.removeFirst();
        if (!args.isEmpty()) { h.program = args.takeFirst(); h.arguments = args; }
    } else if (!args.isEmpty() && QFileInfo(args.first()).isDir()) {
        h.folder = QFileInfo(args.first()).absoluteFilePath();
    }
    if (h.folder == QLatin1String("/")) h.folder = QDir::homePath();

    QQmlEngine::setObjectOwnership(&h, QQmlEngine::CppOwnership);
    qmlRegisterSingletonInstance("Tinker", 1, 0, "Helper", &h);
    QQmlApplicationEngine qml;
    qml.setInitialProperties({{QStringLiteral("appName"), QString::fromLatin1(AppName)}});
    qml.load(QUrl(QStringLiteral("qrc:/tinker/Main.qml")));
    return qml.rootObjects().isEmpty() ? 1 : app.exec();
}
#include "main.moc"
