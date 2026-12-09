#pragma once
#include <QDir>
#include <QFile>
#include <QObject>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QColor>
#include <QFont>
#include <QIcon>
#include <QTextBlock>
#include <QTextCharFormat>
#include <QTextCursor>
#include <QTextDocument>
#include <QTextList>
#include <QVariantList>
#include <QVariantMap>
#include <tuple>

// The guides: Markdown files in /usr/share/nos/help (NOS_HELP_DIR for trying them out).
// Each starts with a few "name: value" lines, then a line of three dashes, then the guide:
//   title     what it is called in the list
//   group     start, apps, games, computer or trouble
//   order     its place in the group
//   app       the app ids it explains, so Super+H in that app opens it
//   icon      an app's icon, or
//   glyph     an nOS drawing, with
//   color     the tile behind it
//   open      a command for the button at the top, and
//   button    the words on it
//   words     more words to find it by
class Guides : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list CONSTANT)
    Q_PROPERTY(QVariantList groups READ groups CONSTANT)
public:
    explicit Guides(QObject *parent = nullptr) : QObject(parent) { load(); }

    QVariantList list() const { return m_list; }
    QVariantList groups() const {
        QVariantList out;
        for (const auto &g : Groups) out << QVariantMap{{QStringLiteral("id"), g.first}, {QStringLiteral("name"), g.second}};
        return out;
    }

    Q_INVOKABLE QVariantMap guide(const QString &id) const {
        for (const auto &g : m_list) if (g.toMap().value(QStringLiteral("id")) == id) return g.toMap();
        return {};
    }
    // The guide as rich text, with room above headings and between paragraphs, which plain Markdown leaves out.
    Q_INVOKABLE QString body(const QString &id, const QColor &ink) const {
        QTextDocument d;
        QFont font(QStringLiteral("Nunito"));
        font.setPixelSize(17);
        d.setDefaultFont(font);
        d.setMarkdown(m_bodies.value(id));
        for (QTextBlock b = d.begin(); b.isValid(); b = b.next()) {
            QTextBlockFormat f = b.blockFormat();
            const bool first = b == d.begin();
            if (f.headingLevel() > 0) { f.setTopMargin(first ? 0 : 26); f.setBottomMargin(8); }
            else if (b.textList()) { f.setTopMargin(0); f.setBottomMargin(6); }
            else { f.setTopMargin(0); f.setBottomMargin(14); }
            f.setLineHeight(118, QTextBlockFormat::ProportionalHeight);
            QTextCursor(b).setBlockFormat(f);
        }
        // Links in the color of the text, underlined, rather than bright blue.
        QList<std::tuple<int, int, QTextCharFormat>> links;
        for (QTextBlock b = d.begin(); b.isValid(); b = b.next())
            for (auto it = b.begin(); !it.atEnd(); ++it)
                if (it.fragment().charFormat().isAnchor()) links.append({it.fragment().position(), it.fragment().length(), it.fragment().charFormat()});
        for (auto [at, length, cf] : links) {
            QTextCursor c(&d);
            c.setPosition(at);
            c.setPosition(at + length, QTextCursor::KeepAnchor);
            cf.setForeground(ink);
            cf.setFontUnderline(true);
            c.setCharFormat(cf);
        }
        return d.toHtml();
    }

    // The guide for an app, by the id its window has (org.nos.Photos, firefox, steam...).
    Q_INVOKABLE QString forApp(const QString &app) const {
        if (app.isEmpty()) return {};
        for (const auto &g : m_list) {
            const QVariantMap m = g.toMap();
            for (const auto &a : m.value(QStringLiteral("app")).toString().split(u' ', Qt::SkipEmptyParts))
                if (a.compare(app, Qt::CaseInsensitive) == 0 || (a.endsWith(u'*') && app.startsWith(a.chopped(1), Qt::CaseInsensitive)))
                    return m.value(QStringLiteral("id")).toString();
        }
        return {};
    }

    // Guides that mention every word typed, best first: in the title, then the extra words, then the text.
    Q_INVOKABLE QVariantList find(const QString &text) const {
        const QStringList words = text.toLower().split(QRegularExpression(QStringLiteral("\\W+")), Qt::SkipEmptyParts);
        if (words.isEmpty()) return {};
        QList<QPair<int, QVariantMap>> hits;
        for (const auto &g : m_list) {
            QVariantMap m = g.toMap();
            const QString id = m.value(QStringLiteral("id")).toString();
            const QString title = m.value(QStringLiteral("title")).toString().toLower();
            const QString extra = m.value(QStringLiteral("words")).toString().toLower();
            const QString plain = m_plain.value(id);
            const QString low = plain.toLower();
            int score = 0;
            bool all = true;
            for (const auto &w : words) {
                const int s = title.contains(w) ? 30 : extra.contains(w) ? 12 : low.contains(w) ? 3 + qMin(5, low.count(w)) : 0;
                if (!s) { all = false; break; }
                score += s;
            }
            if (!all) continue;
            // A line around the first word found, to show why it came up.
            const int at = low.indexOf(words.first());
            if (at >= 0 && !title.contains(words.first())) {
                int start = plain.lastIndexOf(u'\n', at) + 1, end = plain.indexOf(u'\n', at);
                if (end < 0) end = plain.size();
                QString line = plain.mid(start, end - start).trimmed();
                if (line.size() > 110) {
                    const int from = qMax(0, at - start - 40);
                    line = (from ? QStringLiteral("…") : QString()) + line.mid(from, 105).trimmed() + QStringLiteral("…");
                }
                m.insert(QStringLiteral("line"), line);
            }
            hits << qMakePair(score, m);
        }
        std::stable_sort(hits.begin(), hits.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
        QVariantList out;
        for (const auto &h : hits) out << h.second;
        return out;
    }

    // The button at the top of a guide.
    Q_INVOKABLE bool run(const QString &command) const {
        QStringList args = QProcess::splitCommand(command);
        if (args.isEmpty()) return false;
        const QString program = args.takeFirst();
        if (QStandardPaths::findExecutable(program).isEmpty()) return false;
        return QProcess::startDetached(program, args);
    }

private:
    static inline const QList<QPair<QString, QString>> Groups = {
        {QStringLiteral("start"), QStringLiteral("Start here")},
        {QStringLiteral("apps"), QStringLiteral("Apps")},
        {QStringLiteral("games"), QStringLiteral("Games and controllers")},
        {QStringLiteral("computer"), QStringLiteral("Your computer")},
        {QStringLiteral("trouble"), QStringLiteral("When something goes wrong")},
    };

    void load() {
        const QString where = qEnvironmentVariable("NOS_HELP_DIR", QStringLiteral("/usr/share/nos/help"));
        QList<QVariantMap> all;
        for (const QString &name : QDir(where).entryList({QStringLiteral("*.md")}, QDir::Files, QDir::Name)) {
            QFile f(where + u'/' + name);
            if (!f.open(QIODevice::ReadOnly)) continue;
            const QString text = QString::fromUtf8(f.readAll());
            const int split = text.indexOf(QStringLiteral("\n---\n"));
            if (split < 0) continue;
            QVariantMap m;
            const QString id = name.chopped(3);
            m.insert(QStringLiteral("id"), id);
            for (const QString &line : text.left(split).split(u'\n')) {
                const int c = line.indexOf(u':');
                if (c > 0) m.insert(line.left(c).trimmed(), line.mid(c + 1).trimmed());
            }
            if (!m.contains(QStringLiteral("title"))) continue;
            // An app that isn't on this computer has no icon: its drawing stands in.
            if (m.contains(QStringLiteral("icon")) && !QIcon::hasThemeIcon(m.value(QStringLiteral("icon")).toString())) m.remove(QStringLiteral("icon"));
            const QString body = text.mid(split + 5);
            m_bodies.insert(id, body);
            m_plain.insert(id, plain(body));
            all << m;
        }
        auto rank = [](const QVariantMap &m) {
            int g = 0;
            for (; g < Groups.size(); ++g) if (Groups[g].first == m.value(QStringLiteral("group")).toString()) break;
            return qMakePair(g, m.value(QStringLiteral("order")).toInt());
        };
        std::stable_sort(all.begin(), all.end(), [&](const QVariantMap &a, const QVariantMap &b) { return rank(a) < rank(b); });
        for (const auto &m : all) m_list << m;
    }

    // The words of a guide without the Markdown marks, for finding things in it.
    static QString plain(QString s) {
        s.remove(QRegularExpression(QStringLiteral("\\s*\\[Open\\]\\([^)]*\\)")));
        s.replace(QRegularExpression(QStringLiteral("\\[([^\\]]+)\\]\\([^)]*\\)")), QStringLiteral("\\1"));
        s.replace(QRegularExpression(QStringLiteral("^#+\\s*|^\\s*[-*]\\s+|^\\s*\\d+\\.\\s+|^\\|[-| ]+\\|$"), QRegularExpression::MultilineOption), QString());
        s.remove(u'*').remove(u'`');
        s.replace(u'|', u' ');
        return s;
    }

    QVariantList m_list;
    QHash<QString, QString> m_bodies, m_plain;
};
