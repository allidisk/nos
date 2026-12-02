#include "paper.h"
#include "shelf.h"
#include <KSyntaxHighlighting/Definition>
#include <KSyntaxHighlighting/Repository>
#include <KSyntaxHighlighting/Theme>
#include <QAbstractTextDocumentLayout>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextLayout>
#include <QUuid>

using namespace Qt::StringLiterals;

// More than this takes too much memory and typing gets slow. Longer texts show their beginning, to read only.
static constexpr qint64 Largest = 2 * 1024 * 1024;
static constexpr int MostLines = 30000;
static constexpr int PaintLargest = 400000;

static KSyntaxHighlighting::Repository &books() {
    static KSyntaxHighlighting::Repository r;
    static const bool once = [] { r.addCustomSearchPath(u"/usr/share/nos/writer"_s); return true; }();
    (void)once;
    return r;
}
static QString stampOf(const QString &path) {
    const QFileInfo i(path);
    return i.exists() ? QString::number(i.lastModified().toMSecsSinceEpoch()) + u'/' + QString::number(i.size()) : QString();
}

Paper::Paper(QObject *parent) : QObject(parent), m_untitled(Shelf::nextName()) {
    m_draftSoon.setSingleShot(true);
    m_draftSoon.setInterval(1500);
    connect(&m_draftSoon, &QTimer::timeout, this, &Paper::draft);
    m_lookSoon.setSingleShot(true);
    m_lookSoon.setInterval(300);
    connect(&m_lookSoon, &QTimer::timeout, this, [this] {
        if (m_path.isEmpty()) return;
        watch();
        const QString now = stampOf(m_path);
        if (now == m_stamp || now.isEmpty()) return;      // gone is fine: saving brings it back
        if (!modified()) { reload(); return; }
        m_outside = true;
        Q_EMIT changed();
    });
    m_watch = new QFileSystemWatcher(this);
    connect(m_watch, &QFileSystemWatcher::fileChanged, this, [this] { m_lookSoon.start(); });
    connect(m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_lookSoon.start(); });
}
Paper::~Paper() { m_paint.reset(); }

void Paper::setDocument(QQuickTextDocument *d) {
    if (d == m_quick) return;
    m_quick = d;
    m_doc = d ? d->textDocument() : nullptr;
    if (m_doc) {
        connect(m_doc, &QTextDocument::modificationChanged, this, [this] { if (!m_filling) Q_EMIT changed(); });
        connect(m_doc, &QTextDocument::contentsChanged, this, [this] { if (!m_filling && modified()) m_draftSoon.start(); Q_EMIT linesChanged(); });
        m_paint = std::make_unique<KSyntaxHighlighting::SyntaxHighlighter>(m_doc.data());
        dress();
    }
    Q_EMIT documentChanged();
    Q_EMIT changed();
}
QString Paper::name() const { return m_path.isEmpty() ? m_untitled : QFileInfo(m_path).fileName(); }
QString Paper::folder() const { return m_path.isEmpty() ? QString() : QFileInfo(m_path).path(); }
QString Paper::details() const {
    return sheet::nameOf(m_code) + (m_mixed ? u", mixed line ends"_s : m_ends == sheet::Ends::Unix ? QString() : u", "_s + sheet::nameOf(m_ends));
}
QString Paper::language() const { return m_paint && m_paint->definition().isValid() && m_paint->definition().name() != u"None"_s ? m_paint->definition().translatedName() : u"Plain"_s; }
bool Paper::isCode() const {
    const QString s = m_paint && m_paint->definition().isValid() ? m_paint->definition().section() : QString();
    return !s.isEmpty() && m_paint->definition().name() != u"Markdown"_s;
}
void Paper::setDark(bool d) { if (d == m_dark) return; m_dark = d; if (m_paint) dress(); }
void Paper::dress() {
    if (!m_paint) return;
    const auto theme = books().theme(m_dark ? u"nOS Dark"_s : u"nOS Light"_s);
    m_paint->setTheme(theme.isValid() ? theme : books().defaultTheme(m_dark ? KSyntaxHighlighting::Repository::DarkTheme : KSyntaxHighlighting::Repository::LightTheme));
    KSyntaxHighlighting::Definition def;
    if (!m_chosen.isEmpty()) def = books().definitionForName(m_chosen);
    else if (!m_path.isEmpty()) def = books().definitionForFileName(m_path);
    // Very long texts go without: coloring them again line by line takes far too long.
    const bool big = m_doc && m_doc->characterCount() > PaintLargest;
    if (!big && !m_paint->document()) m_paint->setDocument(m_doc);
    if (big) { if (m_paint->document()) m_paint->setDocument(nullptr); }
    else if (def.name() != m_paint->definition().name()) m_paint->setDefinition(def);
    else if (def.isValid()) m_paint->rehighlight();
    Q_EMIT changed();
}
void Paper::setLanguage(const QString &name) { m_chosen = name == u"Plain"_s ? u"None"_s : name; dress(); }
QStringList Paper::languages() const {
    QStringList l;
    for (const auto &d : books().definitions()) if (!d.isHidden() && d.name() != u"None"_s) l << d.name();
    std::sort(l.begin(), l.end(), [](const QString &a, const QString &b) { return a.compare(b, Qt::CaseInsensitive) < 0; });
    l.prepend(u"Plain"_s);
    return l;
}

// The text exactly. toPlainText() would turn hard spaces into ordinary ones.
QString Paper::raw() const {
    QString s = m_doc->toRawText();
    s.replace(QChar(QChar::ParagraphSeparator), u'\n');
    return s;
}
void Paper::fill(const QString &text) {
    m_filling = true;
    // Colors are decided while it is empty, so the text is colored in one go as it arrives.
    m_doc->clear();
    if (m_paint) m_paint->setDocument(nullptr);
    if (m_paint && text.size() <= PaintLargest) { m_paint->setDocument(m_doc); dress(); }
    m_doc->setPlainText(text);
    m_indent = sheet::indentOf(text);
    m_doc->setModified(false);
    m_filling = false;
    Q_EMIT linesChanged();
}
QString Paper::open(const QString &path) {
    if (!m_doc) return u"That did not work."_s;
    const QFileInfo i(path);
    if (!i.exists()) return u"That file is not there any more."_s;
    if (!i.isFile()) return u"That is not a file."_s;
    QFile f(path);
    const QString stamp = stampOf(path);
    if (!f.open(QIODevice::ReadOnly)) return u"You are not allowed to read that file."_s;
    QByteArray bytes = f.read(Largest + 1);
    if (f.error() != QFileDevice::NoError) return u"That file could not be read."_s;
    bool cut = bytes.size() > Largest;
    if (cut) bytes.truncate(std::max<qsizetype>(bytes.lastIndexOf('\n') & ~qsizetype(1), Largest / 2) & ~qsizetype(1));
    sheet::Text t = sheet::read(bytes);
    if (cut && t.code == sheet::Code::Western) {       // perhaps only a letter cut in half at the end
        for (int k = 1; k <= 3; ++k) if (const sheet::Text x = sheet::read(bytes.chopped(k)); x.code == sheet::Code::Utf8) { t = x; break; }
    }
    if (!t.binary) {
        qsizetype at = -1;
        for (int n = 0; n < MostLines && (at = t.text.indexOf(u'\n', at + 1)) >= 0; ++n) {}
        if (at >= 0) { t.text.truncate(at); cut = true; }
    }
    if (t.binary) return u"That is not a text file."_s;
    const bool moved = i.absoluteFilePath() != m_path;
    m_path = i.absoluteFilePath();
    m_stamp = stamp;
    m_code = t.code;
    m_ends = t.ends;
    m_mixed = t.mixed;
    m_fixed = !i.isWritable();
    m_outside = false;
    if (moved) m_chosen.clear();
    fill(t.text);
    m_odd = cut || raw() != t.text;
    if (cut) Q_EMIT shortened();
    watch();
    Shelf::note(m_path);
    Q_EMIT changed();
    return {};
}
QString Paper::reload() { const QString p = m_path, e = open(p); if (e.isEmpty()) forget(); return e; }
void Paper::keepMine() { m_stamp = stampOf(m_path); m_outside = false; Q_EMIT changed(); }
void Paper::watch() {
    if (m_path.isEmpty()) return;
    const QStringList want{m_path, QFileInfo(m_path).path()}, had = m_watch->files() + m_watch->directories();
    for (const QString &p : had) if (!want.contains(p)) m_watch->removePath(p);
    for (const QString &p : want) if (!had.contains(p) && QFileInfo::exists(p)) m_watch->addPath(p);
}
QString Paper::put(const QString &path) {
    sheet::Code code = m_code;
    const QByteArray bytes = sheet::write(raw(), &code, m_ends);
    // Written next to it and moved into place, so a crash or a full disk leaves the old one whole.
    QSaveFile f(path);
    f.setDirectWriteFallback(true);
    if (!f.open(QIODevice::WriteOnly)) {
        const QFileInfo i(path);
        return !(i.exists() ? i.isWritable() : QFileInfo(i.path()).isWritable()) ? u"You are not allowed to write there."_s : u"It could not be saved."_s;
    }
    if (f.write(bytes) != bytes.size() || !f.commit()) return u"It could not be saved. Is the disk full?"_s;
    const bool turned = code != m_code;
    m_code = code;
    m_mixed = false;
    m_path = QFileInfo(path).absoluteFilePath();
    m_stamp = stampOf(m_path);
    m_fixed = m_outside = false;
    m_doc->setModified(false);
    forget();
    watch();
    Shelf::note(m_path);
    Q_EMIT changed();
    if (turned) Q_EMIT converted();
    return {};
}
QString Paper::save() {
    if (m_path.isEmpty()) return u"It needs a name first."_s;
    if (m_odd) return u"This file can only be read here."_s;
    const QString now = stampOf(m_path);
    if (!now.isEmpty() && now != m_stamp) { m_outside = true; Q_EMIT changed(); return u"The file has changed since you opened it."_s; }
    return put(m_path);
}
QString Paper::saveAs(const QString &path) {
    if (m_odd) return u"This file can only be read here."_s;
    const QString e = put(path);
    if (e.isEmpty()) dress();
    return e;
}

// --- Drafts: unsaved changes, kept in case of a crash

void Paper::draft() {
    if (!modified()) { forget(); return; }
    if (m_draft.isEmpty()) m_draft = Shelf::draftFolder() + u'/' + QUuid::createUuid().toString(QUuid::WithoutBraces) + u".json"_s;
    QSaveFile f(m_draft);
    if (!f.open(QIODevice::WriteOnly)) return;
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    f.write(QJsonDocument(QJsonObject{{u"path"_s, m_path}, {u"name"_s, m_untitled}, {u"code"_s, int(m_code)}, {u"ends"_s, int(m_ends)}, {u"stamp"_s, m_stamp}, {u"text"_s, raw()}}).toJson(QJsonDocument::Compact));
    f.commit();
}
void Paper::forget() {
    m_draftSoon.stop();
    if (!m_draft.isEmpty()) QFile::remove(m_draft);
    m_draft.clear();
}
void Paper::recover(const QString &file) {
    QFile f(file);
    if (!m_doc || !f.open(QIODevice::ReadOnly)) return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    if (!o.contains(u"text"_s)) return;
    m_path = o[u"path"_s].toString();
    m_untitled = o[u"name"_s].toString(m_untitled);
    m_code = sheet::Code(std::clamp(o[u"code"_s].toInt(), 0, 4));
    m_ends = sheet::Ends(std::clamp(o[u"ends"_s].toInt(), 0, 2));
    m_stamp = o[u"stamp"_s].toString();
    m_draft = file;
    fill(o[u"text"_s].toString());
    m_doc->setModified(true);
    const QFileInfo i(m_path);
    m_fixed = !m_path.isEmpty() && i.exists() && !i.isWritable();
    m_outside = !m_path.isEmpty() && i.exists() && stampOf(m_path) != m_stamp;
    watch();
    Q_EMIT changed();
}

// --- Looking things up

QVariantList Paper::numbers(qreal top, qreal height) const {
    QVariantList out;
    if (!m_doc) return out;
    auto *l = m_doc->documentLayout();
    // Halve the way to the first line in view.
    int lo = 0, hi = m_doc->blockCount() - 1;
    while (lo < hi) {
        const int mid = (lo + hi) / 2;
        if (l->blockBoundingRect(m_doc->findBlockByNumber(mid)).bottom() < top) lo = mid + 1; else hi = mid;
    }
    for (QTextBlock b = m_doc->findBlockByNumber(lo); b.isValid() && out.size() < 400; b = b.next()) {
        const QRectF r = l->blockBoundingRect(b);
        if (r.top() > top + height) break;
        out << QVariantMap{{u"n"_s, b.blockNumber() + 1}, {u"y"_s, r.top()}, {u"height"_s, b.layout() && b.layout()->lineCount() ? b.layout()->lineAt(0).height() : r.height()}};
    }
    return out;
}
int Paper::lineOf(int at) const { return m_doc ? m_doc->findBlock(at).blockNumber() + 1 : 1; }
int Paper::columnOf(int at) const { return m_doc ? at - m_doc->findBlock(at).position() + 1 : 1; }
int Paper::lineStart(int line) const { return m_doc ? m_doc->findBlockByNumber(std::clamp(line - 1, 0, m_doc->blockCount() - 1)).position() : 0; }
QString Paper::leading(int at) const {
    if (!m_doc) return {};
    const QTextBlock b = m_doc->findBlock(at);
    const QString t = b.text().left(at - b.position());
    qsizetype n = 0;
    while (n < t.size() && (t[n] == u' ' || t[n] == u'\t')) ++n;
    return t.left(n);
}
int Paper::wordCount() const {
    if (!m_doc) return 0;
    int n = 0;
    bool in = false;
    const QString s = raw();
    for (QChar c : s) {
        const bool w = c.isLetterOrNumber() || (in && (c == u'\'' || c == QChar(0x2019) || c == u'-' || c == u'_' || c.isMark() || c.isSurrogate()));
        if (w && !in) ++n;
        in = w;
    }
    return n;
}
QList<QPair<int, int>> Paper::all(const QString &text, const QString &what, bool exact, bool words) const {
    QList<QPair<int, int>> out;
    if (what.isEmpty()) return out;
    const auto letter = [](QChar c) { return c.isLetterOrNumber() || c == u'_'; };
    for (qsizetype i = 0; (i = text.indexOf(what, i, exact ? Qt::CaseSensitive : Qt::CaseInsensitive)) >= 0;) {
        const qsizetype e = i + what.size();
        if (!words || ((i == 0 || !letter(text[i - 1])) && (e >= text.size() || !letter(text[e])))) { out << qMakePair(int(i), int(e)); i = e; } else ++i;
        if (out.size() >= 200000) break;
    }
    return out;
}
QVariantMap Paper::find(const QString &what, int from, bool back, bool exact, bool words) const {
    if (!m_doc) return {};
    const auto found = all(raw(), what, exact, words);
    if (found.isEmpty()) return {{u"count"_s, 0}};
    int at = -1;
    if (back) { for (int i = int(found.size()) - 1; i >= 0; --i) if (found[i].second <= from) { at = i; break; } if (at < 0) at = int(found.size()) - 1; }
    else { for (int i = 0; i < found.size(); ++i) if (found[i].first >= from) { at = i; break; } if (at < 0) at = 0; }
    return {{u"count"_s, found.size()}, {u"at"_s, at + 1}, {u"from"_s, found[at].first}, {u"to"_s, found[at].second}};
}
void Paper::replace(int from, int to, const QString &with) {
    if (!m_doc) return;
    QTextCursor c(m_doc);
    c.setPosition(from);
    c.setPosition(to, QTextCursor::KeepAnchor);
    c.insertText(with);
}
int Paper::replaceAll(const QString &what, const QString &with, bool exact, bool words) {
    if (!m_doc) return 0;
    const auto found = all(raw(), what, exact, words);
    QTextCursor c(m_doc);
    c.beginEditBlock();
    for (auto it = found.crbegin(); it != found.crend(); ++it) { c.setPosition(it->first); c.setPosition(it->second, QTextCursor::KeepAnchor); c.insertText(with); }
    c.endEditBlock();
    return int(found.size());
}
QVariantMap Paper::shift(int from, int to, bool out) {
    if (!m_doc) return {};
    QTextBlock b = m_doc->findBlock(from), last = m_doc->findBlock(to);
    if (last != b && last.position() == to) last = last.previous();      // nothing of that line is chosen
    QTextCursor c(m_doc);
    c.beginEditBlock();
    const int first = b.blockNumber(), end = last.blockNumber();
    for (int n = first; n <= end; ++n) {
        b = m_doc->findBlockByNumber(n);
        c.setPosition(b.position());
        if (!out) { if (b.length() > 1) c.insertText(m_indent); continue; }
        const QString t = b.text();
        qsizetype k = 0;
        if (t.startsWith(u'\t')) k = 1;
        else while (k < t.size() && k < (m_indent == u"\t"_s ? 4 : m_indent.size()) && t[k] == u' ') ++k;
        c.setPosition(b.position() + int(k), QTextCursor::KeepAnchor);
        c.removeSelectedText();
    }
    c.endEditBlock();
    const QTextBlock f = m_doc->findBlockByNumber(first), l = m_doc->findBlockByNumber(end);
    return {{u"from"_s, f.position()}, {u"to"_s, l.position() + l.length() - 1}};
}
