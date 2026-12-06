#pragma once
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFont>
#include <QGuiApplication>
#include <QHash>
#include <QLocale>
#include <QObject>
#include <QPageLayout>
#include <QPageSize>
#include <QPdfWriter>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextDocument>
#include <QTimer>
#include <QVariant>

// Printers, through CUPS's own commands. Printers on the network and most USB printers show up without being set up:
// CUPS finds them and makes them ready the first time something is printed. Nothing here needs the administrator;
// adding older printers that need a driver is /usr/lib/nos/printers, from Settings.
class Printers : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)        // {name, label, state, reason, isDefault, printing}
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY changed)        // {id, printer, title, when}
    Q_PROPERTY(bool looking READ looking NOTIFY changed)          // the first look is under way
    Q_PROPERTY(bool working READ working NOTIFY changed)          // CUPS answered
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY changed)   // look again every few seconds
public:
    explicit Printers(QObject *parent = nullptr) : QObject(parent) {
        m_timer.setInterval(4000);
        connect(&m_timer, &QTimer::timeout, this, &Printers::refresh);
    }
    QVariantList list() const { return m_list; }
    QVariantList jobs() const { return m_jobs; }
    bool looking() const { return m_looking; }
    bool working() const { return m_working; }
    bool watching() const { return m_timer.isActive(); }
    void setWatching(bool on) {
        if (on == watching()) return;
        if (on) { m_timer.start(); refresh(); } else m_timer.stop();
        Q_EMIT changed();
    }

    Q_INVOKABLE void refresh() {
        if (m_ask) return;
        if (m_list.isEmpty() && !m_looking) { m_looking = true; Q_EMIT changed(); }
        m_ask = new QProcess(this);
        m_ask->setProcessEnvironment(plain());
        m_ask->setProcessChannelMode(QProcess::MergedChannels);
        connect(m_ask, &QProcess::finished, this, [this] {
            const QString out = QString::fromUtf8(m_ask->readAll());
            m_ask->deleteLater();
            m_ask = nullptr;
            read(out);
        });
        // lpstat -e waits a moment while it listens for printers on the network.
        m_ask->start(QStringLiteral("sh"), {QStringLiteral("-c"), QStringLiteral(
            "lpstat -e 2>/dev/null; echo '@@'; lpstat -d 2>/dev/null; echo '@@'; lpstat -l -p 2>/dev/null; echo '@@'; lpstat -o 2>/dev/null; echo '@@'; lpstat -r 2>/dev/null")});
    }

    // Sends a PDF, picture or text file. fit: shrink or grow a picture to the page. Answers through sent().
    Q_INVOKABLE void printFile(const QString &path, const QString &title, const QString &printer, int copies, bool fit) {
        send(path, title, printer, copies, fit, false);
    }
    // Lays out formatted text (HTML, as from a TextEdit) on pages, then sends it.
    Q_INVOKABLE void printText(const QString &html, const QString &title, const QString &printer, int copies) {
        const QString file = spool(QStringLiteral(".pdf"));
        QPdfWriter pdf(file);
        pdf.setTitle(title);
        pdf.setCreator(QStringLiteral("nOS"));
        pdf.setResolution(300);
        pdf.setPageLayout(QPageLayout(QPageSize(paper()), QPageLayout::Portrait, QMarginsF(18, 18, 18, 18), QPageLayout::Millimeter));
        QTextDocument doc;
        QFont f = QGuiApplication::font();
        f.setPointSizeF(11);
        doc.setDefaultFont(f);
        doc.setHtml(html);
        doc.print(&pdf);
        send(file, title, printer, copies, false, true);
    }
    // A picture already saved somewhere, with the name it should have in the list of things printing.
    Q_INVOKABLE QString scratch(const QString &ending) const { return spool(ending.startsWith(QLatin1Char('.')) ? ending : QLatin1Char('.') + ending); }

    Q_INVOKABLE void cancel(const QString &id) {
        QProcess::execute(QStringLiteral("cancel"), {id});
        refresh();
    }
    // The printer this person's apps use first. Kept in ~/.cups/lpoptions; it needs no administrator.
    Q_INVOKABLE void setDefault(const QString &name) {
        QProcess::execute(QStringLiteral("lpoptions"), {QStringLiteral("-d"), name});
        refresh();
    }
    Q_INVOKABLE void testPage(const QString &name) {
        const QString page = QStringLiteral("/usr/share/cups/data/testprint");
        send(page, QStringLiteral("Test page"), name, 1, false, false);
    }
    // Letter or A4, as is usual where this computer is.
    static QPageSize::PageSizeId paper() {
        switch (QLocale().territory()) {
        case QLocale::UnitedStates: case QLocale::Canada: case QLocale::Mexico: case QLocale::Philippines: case QLocale::Chile:
        case QLocale::Colombia: case QLocale::Venezuela: case QLocale::PuertoRico: case QLocale::CostaRica: case QLocale::Guatemala:
            return QPageSize::Letter;
        default:
            return QPageSize::A4;
        }
    }

Q_SIGNALS:
    void changed();
    void sent(bool ok, const QString &message);

private:
    static QProcessEnvironment plain() {
        QProcessEnvironment e = QProcessEnvironment::systemEnvironment();
        e.insert(QStringLiteral("LANG"), QStringLiteral("C"));
        e.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
        return e;
    }
    static QString spool(const QString &ending) {
        const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/nos/printing");
        QDir().mkpath(dir);
        // Old leftovers from a run that ended early
        for (const QFileInfo &i : QDir(dir).entryInfoList(QDir::Files))
            if (i.lastModified().secsTo(QDateTime::currentDateTime()) > 3600) QFile::remove(i.absoluteFilePath());
        return dir + QLatin1Char('/') + QString::number(QDateTime::currentMSecsSinceEpoch()) + ending;
    }
    static QString pretty(const QString &name) { return QString(name).replace(QLatin1Char('_'), QLatin1Char(' ')); }

    void send(const QString &path, const QString &title, const QString &printer, int copies, bool fit, bool remove) {
        QStringList args;
        if (!printer.isEmpty()) args << QStringLiteral("-d") << printer;
        args << QStringLiteral("-n") << QString::number(qBound(1, copies, 99));
        if (!title.isEmpty()) args << QStringLiteral("-t") << title;
        if (fit) args << QStringLiteral("-o") << QStringLiteral("fit-to-page");
        args << QStringLiteral("--") << path;
        auto *p = new QProcess(this);
        p->setProcessEnvironment(plain());
        p->setProcessChannelMode(QProcess::MergedChannels);
        connect(p, &QProcess::finished, this, [this, p, title, path, remove](int code, QProcess::ExitStatus how) {
            const QString out = QString::fromUtf8(p->readAll()).trimmed();
            p->deleteLater();
            if (remove) QFile::remove(path);
            const auto m = QRegularExpression(QStringLiteral("request id is (\\S+)")).match(out);
            if (how == QProcess::NormalExit && code == 0 && m.hasMatch()) {
                m_titles.insert(m.captured(1), title);
                Q_EMIT sent(true, QStringLiteral("Sent to the printer"));
            } else {
                Q_EMIT sent(false, words(out));
            }
            refresh();
        });
        connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) {
            if (e != QProcess::FailedToStart) return;
            p->deleteLater();
            Q_EMIT sent(false, QStringLiteral("Printing isn't installed on this computer."));
        });
        p->start(QStringLiteral("lp"), args);
    }
    // What lp said, in plain words where we know it.
    static QString words(const QString &out) {
        if (out.contains(QLatin1String("scheduler is not running")) || out.contains(QLatin1String("Unable to connect")))
            return QStringLiteral("Printing isn't running on this computer.");
        if (out.contains(QLatin1String("No default destination")))
            return QStringLiteral("Pick a printer first.");
        if (out.contains(QLatin1String("does not exist")) || out.contains(QLatin1String("not found")))
            return QStringLiteral("That printer isn't there any more.");
        if (out.contains(QLatin1String("Unsupported document-format")) || out.contains(QLatin1String("document-format")))
            return QStringLiteral("The printer can't print this kind of file.");
        return QStringLiteral("It couldn't be sent to the printer.");
    }
    void read(const QString &out) {
        const QStringList part = out.split(QStringLiteral("@@\n"));
        auto lines = [&](int i) { return i < part.size() ? part[i].split(QLatin1Char('\n'), Qt::SkipEmptyParts) : QStringList(); };
        m_working = !lines(4).filter(QStringLiteral("scheduler is running")).isEmpty();

        QString def;
        for (const QString &l : lines(1)) if (l.startsWith(QLatin1String("system default destination: "))) def = l.mid(28).trimmed();

        // What is known about printers CUPS has already made ready
        QHash<QString, QVariantMap> about;
        QString at;
        bool reasonNext = false;
        static const QRegularExpression head(QStringLiteral("^printer (\\S+) (is idle|now printing (\\S+)|disabled since)"));
        for (const QString &l : lines(2)) {
            const auto m = head.match(l);
            if (m.hasMatch()) {
                at = m.captured(1);
                const bool off = m.captured(2).startsWith(QLatin1String("disabled"));
                about[at] = {{QStringLiteral("state"), off ? QStringLiteral("stopped") : m.captured(3).isEmpty() ? QStringLiteral("ready") : QStringLiteral("printing")}};
                reasonNext = off;
                continue;
            }
            if (at.isEmpty() || !l.startsWith(QLatin1Char('\t'))) continue;
            const QString t = l.trimmed();
            if (reasonNext && !t.contains(QLatin1Char(':'))) { about[at][QStringLiteral("reason")] = t; reasonNext = false; continue; }
            reasonNext = false;
            if (t.startsWith(QLatin1String("Description: "))) { const QString d = t.mid(13).trimmed(); if (!d.isEmpty()) about[at][QStringLiteral("label")] = d; }
        }

        m_jobs.clear();
        QHash<QString, int> waiting;
        static const QRegularExpression job(QStringLiteral("^(\\S+)-(\\d+)\\s+(\\S+)\\s+(\\d+)\\s+(.+)$"));
        for (const QString &l : lines(3)) {
            const auto m = job.match(l);
            if (!m.hasMatch()) continue;
            const QString id = m.captured(1) + QLatin1Char('-') + m.captured(2);
            waiting[m.captured(1)]++;
            m_jobs << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("printer"), m.captured(1)},
                                  {QStringLiteral("title"), m_titles.value(id, QStringLiteral("Something to print"))}, {QStringLiteral("when"), m.captured(5).trimmed()}};
        }

        QStringList names = lines(0);
        for (QString &n : names) n = n.trimmed();
        for (auto it = about.cbegin(); it != about.cend(); ++it) if (!names.contains(it.key())) names << it.key();
        names.removeAll(QString());
        names.removeDuplicates();
        m_list.clear();
        for (const QString &n : std::as_const(names)) {
            const QVariantMap a = about.value(n);
            m_list << QVariantMap{{QStringLiteral("name"), n}, {QStringLiteral("label"), a.value(QStringLiteral("label"), pretty(n))},
                                  {QStringLiteral("state"), a.value(QStringLiteral("state"), QStringLiteral("ready"))}, {QStringLiteral("reason"), a.value(QStringLiteral("reason"))},
                                  {QStringLiteral("isDefault"), n == def}, {QStringLiteral("waiting"), waiting.value(n)}};
        }
        // The one in use first, then by name
        std::sort(m_list.begin(), m_list.end(), [](const QVariant &x, const QVariant &y) {
            const QVariantMap a = x.toMap(), b = y.toMap();
            if (a[QStringLiteral("isDefault")] != b[QStringLiteral("isDefault")]) return a[QStringLiteral("isDefault")].toBool();
            return a[QStringLiteral("label")].toString().localeAwareCompare(b[QStringLiteral("label")].toString()) < 0;
        });
        m_looking = false;
        Q_EMIT changed();
    }

    QVariantList m_list, m_jobs;
    QHash<QString, QString> m_titles;   // the jobs sent from here, by id
    QProcess *m_ask = nullptr;
    QTimer m_timer;
    bool m_looking = false, m_working = false;
};
