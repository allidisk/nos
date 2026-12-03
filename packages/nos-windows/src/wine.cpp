#include "wine.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>

Wine::Wine(QObject *parent) : QObject(parent) {
    m_settle.setSingleShot(true);
    m_settle.setInterval(5000);
    connect(&m_settle, &QTimer::timeout, this, [this] { if (m_proc.state() == QProcess::Running) Q_EMIT running(); });
    connect(&m_proc, &QProcess::readyReadStandardError, this, [this] {
        m_said += m_proc.readAllStandardError();
        if (m_said.size() > 64 * 1024) m_said = m_said.right(32 * 1024);
    });
    m_proc.setProcessChannelMode(QProcess::SeparateChannels);
}

QString Wine::root() const {
    const QString r = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/nos/windows");
    QDir().mkpath(r);
    return r;
}

QString Wine::downloads() const { return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation); }

QProcessEnvironment Wine::env(const QString &id) const {
    QProcessEnvironment e = QProcessEnvironment::systemEnvironment();
    e.insert(QStringLiteral("WINEPREFIX"), root() + u'/' + id);
    e.insert(QStringLiteral("WINEDEBUG"), QStringLiteral("-all"));
    e.insert(QStringLiteral("EGL_LOG_LEVEL"), QStringLiteral("fatal"));   // keeps graphics warnings out of what we show
    return e;
}

static QString slug(const QString &s) {
    QString out = s.toLower();
    out.replace(QRegularExpression(QStringLiteral("[^a-z0-9]+")), QStringLiteral("-"));
    out = out.mid(0, 40);
    while (out.startsWith(u'-')) out.remove(0, 1);
    while (out.endsWith(u'-')) out.chop(1);
    return out.isEmpty() ? QStringLiteral("program") : out;
}

static QString titled(QString s) {
    s = s.simplified();
    if (!s.isEmpty() && s == s.toLower()) s[0] = s[0].toUpper();
    return s;
}

// Which space a program goes in. Installers each get their own, named after what they install,
// so installing a newer version lands on top of the old one. Programs that just run from a folder
// share a space with the rest of that folder.
Wine::Choice Wine::choose(const QString &path) const {
    const QFileInfo f(path);
    const QString r = root() + u'/';
    if (f.absoluteFilePath().startsWith(r)) {
        const QString id = f.absoluteFilePath().mid(r.size()).section(u'/', 0, 0);
        return {id, id, QStringLiteral("inside")};
    }
    const QString base = f.completeBaseName();
    static const QRegularExpression installer(QStringLiteral("(setup|install)"), QRegularExpression::CaseInsensitiveOption);
    if (f.suffix().compare(QLatin1String("msi"), Qt::CaseInsensitive) == 0 || installer.match(base).hasMatch()) {
        QString name = base;
        name.replace(QRegularExpression(QStringLiteral("(?i)(setup|installer|install)")), QStringLiteral(" "));
        name.replace(QRegularExpression(QStringLiteral("(?i)\\b(v?\\d+([._-]\\d+)*|x64|x86|win(32|64)?|amd64|64bit|32bit)\\b")), QStringLiteral(" "));
        name.replace(QRegularExpression(QStringLiteral("[_.\\-]+")), QStringLiteral(" "));
        name = titled(name);
        if (name.isEmpty()) name = titled(base);
        return {slug(name), name, QStringLiteral("installer")};
    }
    const QDir folder = f.absoluteDir();
    static const QStringList plain{QStringLiteral("downloads"), QStringLiteral("desktop"), QStringLiteral("documents")};
    const bool loose = folder == QDir::home() || plain.contains(folder.dirName().toLower());
    const QString name = titled(loose ? base : folder.dirName());
    const QString key = loose ? f.absoluteFilePath() : folder.absolutePath();
    const QString hash = QString::fromLatin1(QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Sha1).toHex().left(6));
    return {slug(name) + u'-' + hash, name, QStringLiteral("folder")};
}

void Wine::setState(const QString &s) { m_state = s; Q_EMIT stateChanged(); }

void Wine::fail(const QString &why) {
    QStringList lines = QString::fromUtf8(m_said).split(u'\n', Qt::SkipEmptyParts);
    m_details = lines.mid(std::max<qsizetype>(0, lines.size() - 30)).join(u'\n');
    m_name = why;
    setState(QStringLiteral("failed"));
}

void Wine::open(const QString &path) {
    const QFileInfo f(path);
    if (!f.isFile()) { m_said.clear(); fail(QStringLiteral("That file isn't there any more.")); return; }
    const Choice c = choose(f.absoluteFilePath());
    m_path = f.absoluteFilePath();
    m_id = c.id;
    m_name = f.fileName();
    m_said.clear();
    const QString prefix = root() + u'/' + c.id;
    QDir().mkpath(prefix);
    // What this space is, for the list.
    QFile meta(prefix + QStringLiteral("/nos.json"));
    QJsonObject o;
    if (meta.open(QIODevice::ReadOnly)) { o = QJsonDocument::fromJson(meta.readAll()).object(); meta.close(); }
    if (!o.contains(QStringLiteral("name"))) o[QStringLiteral("name")] = c.name;
    if (!o.contains(QStringLiteral("made"))) o[QStringLiteral("made")] = QDateTime::currentDateTime().toString(Qt::ISODate);
    if (c.kind != QLatin1String("inside")) o[QStringLiteral("from")] = m_path;
    if (meta.open(QIODevice::WriteOnly)) meta.write(QJsonDocument(o).toJson());
    meta.close();
    Q_EMIT programsChanged();

    // Wine writes system.reg only when its server stops, a few seconds after setup ends, so
    // a finished setup leaves a mark of its own.
    const QString ready = prefix + QStringLiteral("/.nos-ready");
    if (QFile::exists(ready)) { launch(); return; }
    // The first time: Wine builds its pretend C: drive. It takes a while, once.
    setState(QStringLiteral("preparing"));
    auto *boot = new QProcess(this);
    boot->setProcessEnvironment(env(c.id));
    connect(boot, &QProcess::finished, this, [this, boot, prefix, ready](int code) {
        boot->deleteLater();
        if (code != 0 || !QFileInfo(prefix + QStringLiteral("/drive_c/windows/system32")).isDir()) { m_said = boot->readAllStandardError(); fail(QStringLiteral("Windows support couldn't get ready.")); return; }
        QFile mark(ready);
        mark.open(QIODevice::WriteOnly);
        launch();
    });
    connect(boot, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) fail(QStringLiteral("Wine isn't installed.")); });
    boot->start(QStringLiteral("wineboot"), {QStringLiteral("--init")});
}

void Wine::launch() {
    setState(QStringLiteral("starting"));
    m_proc.setProcessEnvironment(env(m_id));
    m_proc.setWorkingDirectory(QFileInfo(m_path).absolutePath());   // many programs look for their files next to them
    QStringList args;
    const QString ext = QFileInfo(m_path).suffix().toLower();
    if (ext == QLatin1String("msi")) args << QStringLiteral("msiexec") << QStringLiteral("/i") << m_path;
    else if (ext == QLatin1String("bat") || ext == QLatin1String("cmd")) args << QStringLiteral("cmd") << QStringLiteral("/c") << m_path;
    else args << m_path;
    disconnect(&m_proc, &QProcess::finished, nullptr, nullptr);
    connect(&m_proc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus how) {
        m_settle.stop();
        // A quick stop with an error code means it never really ran.
        if (m_state == QLatin1String("starting") && (code != 0 || how != QProcess::NormalExit)) { fail(QStringLiteral("%1 stopped right away.").arg(QFileInfo(m_path).fileName())); return; }
        Q_EMIT finished();
    });
    m_proc.start(QStringLiteral("wine"), args);
    if (!m_proc.waitForStarted(5000)) { fail(QStringLiteral("Wine isn't installed.")); return; }
    m_settle.start();
}

QVariantList Wine::programs() const {
    QVariantList out;
    const QDir r(root());
    for (const QFileInfo &d : r.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Time)) {
        QFile meta(d.absoluteFilePath() + QStringLiteral("/nos.json"));
        if (!meta.open(QIODevice::ReadOnly)) continue;
        const QJsonObject o = QJsonDocument::fromJson(meta.readAll()).object();
        out << QVariantMap{{QStringLiteral("id"), d.fileName()}, {QStringLiteral("name"), o.value(QStringLiteral("name")).toString()},
                           {QStringLiteral("from"), o.value(QStringLiteral("from")).toString()},
                           {QStringLiteral("made"), QDateTime::fromString(o.value(QStringLiteral("made")).toString(), Qt::ISODate)}};
    }
    return out;
}

void Wine::remove(const QString &id) {
    if (id.isEmpty() || id.contains(u'/') || id.startsWith(u'.')) return;
    const QString prefix = root() + u'/' + id;
    // Stop anything still running in it first.
    QProcess stop;
    stop.setProcessEnvironment(env(id));
    stop.start(QStringLiteral("wineserver"), {QStringLiteral("-k")});
    stop.waitForFinished(5000);
    // The shortcuts Wine made for it in the app list.
    const QString apps = QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation) + QStringLiteral("/wine");
    QDirIterator it(apps, {QStringLiteral("*.desktop")}, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString file = it.next();
        QFile d(file);
        if (d.open(QIODevice::ReadOnly) && d.readAll().contains((prefix + u'"').toUtf8())) { d.close(); QFile::remove(file); }
    }
    QDir(prefix).removeRecursively();
    Q_EMIT programsChanged();
}

void Wine::settings(const QString &id) {
    QProcess p;
    p.setProcessEnvironment(env(id));
    p.setProgram(QStringLiteral("winecfg"));
    p.startDetached();
}

void Wine::showFiles(const QString &id) {
    QDesktopServices::openUrl(QUrl::fromLocalFile(root() + u'/' + id + QStringLiteral("/drive_c")));
}
