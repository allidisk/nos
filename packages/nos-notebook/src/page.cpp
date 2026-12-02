#include "page.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTextBlock>
#include <QTextDocument>
#include <QTextList>

static const auto Dialect = QTextDocument::MarkdownDialectGitHub;

Page::Page(QObject *parent) : QObject(parent) {
    m_later.setSingleShot(true);
    m_later.setInterval(800);
    connect(&m_later, &QTimer::timeout, this, &Page::save);
    connect(this, &Page::cursorMoved, this, [this] {
        if (m_cursor != m_pendingAt) m_pendingAt = -1;   // moved away: the look waiting to be typed is dropped
        Q_EMIT formatChanged();
    });
    scan();
}

QString Page::folder() const {
    const QString d = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) + QStringLiteral("/Notebook");
    QDir().mkpath(d);
    return d;
}

void Page::setDocument(QQuickTextDocument *d) {
    if (d == m_doc) return;
    m_doc = d;
    // Letters typed right where B, I or S was pressed with nothing selected take that look.
    if (m_doc) connect(m_doc->textDocument(), &QTextDocument::contentsChange, this, [this](int at, int removed, int added) {
        if (m_loading || m_styling || m_pendingAt != at || added <= removed) return;
        QTextCursor c(m_doc->textDocument());
        c.setPosition(at);
        c.setPosition(at + added, QTextCursor::KeepAnchor);
        m_styling = true;
        c.mergeCharFormat(m_pending);
        m_styling = false;
        m_pendingAt = at + added;
    });
    if (m_doc) connect(m_doc->textDocument(), &QTextDocument::contentsChanged, this, [this] {
        if (m_loading) return;
        m_dirty = true;
        m_later.start();
        Q_EMIT formatChanged();
    });
    Q_EMIT documentChanged();
}

void Page::setPath(const QString &p) { if (p == m_path) return; m_path = p; Q_EMIT pathChanged(); Q_EMIT notesChanged(); }

// The first line names the note, without any Markdown marks in front of it.
QString Page::titleOf(const QString &text) const {
    for (QString line : text.split('\n')) {
        line.remove(QRegularExpression(QStringLiteral("^\\s*(#+|[-*+]|\\d+[.)])?\\s*(\\[[ xX]\\])?\\s*")));
        line.remove(QRegularExpression(QStringLiteral("[*_~`]")));
        line = line.trimmed();
        if (!line.isEmpty()) return line.left(80);
    }
    return {};
}

void Page::scan() {
    m_all.clear();
    const QDir dir(folder());
    for (const QFileInfo &f : dir.entryInfoList({QStringLiteral("*.md"), QStringLiteral("*.txt")}, QDir::Files)) {
        QFile file(f.absoluteFilePath());
        if (f.size() > 4 << 20 || !file.open(QIODevice::ReadOnly)) continue;
        const QString text = QString::fromUtf8(file.readAll());
        const QString title = titleOf(text);
        m_all << Note{f.absoluteFilePath(), title.isEmpty() ? f.completeBaseName() : title, text, f.lastModified().toMSecsSinceEpoch()};
    }
    std::sort(m_all.begin(), m_all.end(), [](const Note &a, const Note &b) { return a.when > b.when; });
    Q_EMIT notesChanged();
}

QVariantList Page::notes() const {
    QVariantList out;
    for (const Note &n : m_all) {
        if (!m_search.trimmed().isEmpty() && !n.text.contains(m_search.trimmed(), Qt::CaseInsensitive)) continue;
        // A taste of what follows the title.
        QString rest;
        bool first = true;
        for (const QString &line : n.text.split('\n')) {
            if (titleOf(line).isEmpty()) continue;
            if (first) { first = false; continue; }
            rest += titleOf(line) + ' ';
            if (rest.size() > 90) break;
        }
        out << QVariantMap{{"path", n.path}, {"title", n.title}, {"rest", rest.trimmed()}, {"when", QDateTime::fromMSecsSinceEpoch(n.when)}, {"here", n.path == m_path}};
    }
    return out;
}

void Page::open(const QString &path) {
    if (!m_doc) return;
    save();
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return;
    m_loading = true;
    m_doc->textDocument()->setMarkdown(QString::fromUtf8(f.readAll()), Dialect);
    m_loading = false;
    m_dirty = false;
    setPath(path);
    Q_EMIT loaded();
    Q_EMIT formatChanged();
}

void Page::fresh() {
    if (!m_doc) return;
    save();
    m_loading = true;
    m_doc->textDocument()->clear();
    m_loading = false;
    m_dirty = false;
    setPath({});
    Q_EMIT loaded();
    Q_EMIT formatChanged();
}

void Page::save() {
    m_later.stop();
    if (!m_dirty || !m_doc) return;
    m_dirty = false;
    const QString text = m_doc->textDocument()->toMarkdown(Dialect);
    const QString title = titleOf(text);
    if (title.isEmpty()) {
        // Nothing left in it: an empty note is not kept.
        if (!m_path.isEmpty()) { QFile::moveToTrash(m_path); setPath({}); scan(); }
        return;
    }
    // Files are named after the note's first line, so they make sense in Toadstool too.
    QString safe = title;
    safe.replace(QRegularExpression(QStringLiteral("[/\\\\:*?\"<>|\\x00-\\x1f]")), QStringLiteral(" "));
    safe = safe.simplified().left(60);
    if (safe.startsWith('.')) safe.prepend('_');
    QString want = folder() + '/' + safe + QStringLiteral(".md");
    if (want != m_path) {
        for (int n = 2; QFile::exists(want) && want != m_path; n++) want = folder() + '/' + safe + QStringLiteral(" %1.md").arg(n);
        if (!m_path.isEmpty() && QFile::exists(m_path) && !QFile::rename(m_path, want)) want = m_path;
    }
    QSaveFile f(want);
    if (f.open(QIODevice::WriteOnly)) { f.write(text.toUtf8()); f.commit(); }
    setPath(want);
    scan();
}

void Page::remove() {
    if (m_path.isEmpty()) { fresh(); return; }
    const QString was = m_path;
    m_dirty = false;
    QFile::moveToTrash(was);
    fresh();
    scan();
}

QTextCursor Page::here(bool word) const {
    QTextCursor c(m_doc->textDocument());
    const int end = m_doc->textDocument()->characterCount() - 1;
    if (m_selStart != m_selEnd) {
        c.setPosition(qBound(0, m_selStart, end));
        c.setPosition(qBound(0, m_selEnd, end), QTextCursor::KeepAnchor);
    } else {
        c.setPosition(qBound(0, m_cursor, end));
        if (word) {
            c.select(QTextCursor::WordUnderCursor);
            // Only from inside a word: at either end, B starts or stops how the next letters look.
            if (c.selectionStart() == m_cursor || c.selectionEnd() == m_cursor) c.clearSelection();
        }
    }
    return c;
}

// How the text at the cursor looks, or how the next letters will, after B, I or S with nothing selected.
QTextCharFormat Page::look() const {
    QTextCharFormat f = here(false).charFormat();
    if (m_pendingAt == m_cursor && m_selStart == m_selEnd) f.merge(m_pending);
    return f;
}
bool Page::bold() const { return m_doc && look().fontWeight() >= QFont::Bold && heading() == 0; }
bool Page::italic() const { return m_doc && look().fontItalic(); }
bool Page::strike() const { return m_doc && look().fontStrikeOut(); }
int Page::heading() const { return m_doc ? here(false).blockFormat().headingLevel() : 0; }
int Page::list() const {
    if (!m_doc) return 0;
    const QTextCursor c = here(false);
    const QTextList *l = c.currentList();
    if (!l) return 0;
    if (c.blockFormat().marker() != QTextBlockFormat::MarkerType::NoMarker) return 3;
    return l->format().style() == QTextListFormat::ListDecimal ? 2 : 1;
}

// Each changes the selection, or the word under the cursor. With neither, the next letters typed.
bool Page::toggleBold() { return apply([this](QTextCharFormat &f) { f.setFontWeight(bold() ? QFont::Normal : QFont::Bold); }); }
bool Page::toggleItalic() { return apply([this](QTextCharFormat &f) { f.setFontItalic(!italic()); }); }
bool Page::toggleStrike() { return apply([this](QTextCharFormat &f) { f.setFontStrikeOut(!strike()); }); }
bool Page::apply(const std::function<void(QTextCharFormat &)> &change) {
    if (!m_doc) return false;
    QTextCursor c = here(true);
    QTextCharFormat f;
    change(f);
    if (!c.hasSelection()) {
        if (m_pendingAt != m_cursor) m_pending = QTextCharFormat();
        m_pending.merge(f);
        m_pendingAt = m_cursor;
        Q_EMIT formatChanged();
        return true;
    }
    c.mergeCharFormat(f);
    Q_EMIT formatChanged();
    return true;
}

// Each line the selection touches.
template <typename F> static void eachBlock(QTextCursor c, F fn) {
    QTextDocument *d = c.document();
    QTextBlock b = d->findBlock(c.selectionStart());
    const QTextBlock last = d->findBlock(c.selectionEnd());
    while (b.isValid()) { fn(b); if (b == last) break; b = b.next(); }
}

void Page::setHeading(int level) {
    if (!m_doc) return;
    if (level == heading()) level = 0;
    QTextCursor all = here(false);
    all.beginEditBlock();
    eachBlock(all, [&](const QTextBlock &b) {
        QTextCursor c(b);
        QTextBlockFormat bf;
        bf.setHeadingLevel(level);
        c.mergeBlockFormat(bf);
        // The same sizes Qt gives headings it reads from Markdown.
        QTextCharFormat cf;
        cf.setProperty(QTextFormat::FontSizeAdjustment, level ? 4 - qMin(level, 3) : 0);
        cf.setFontWeight(level ? QFont::Bold : QFont::Normal);
        c.movePosition(QTextCursor::EndOfBlock, QTextCursor::KeepAnchor);
        c.mergeCharFormat(cf);
        c.mergeBlockCharFormat(cf);
    });
    all.endEditBlock();
    Q_EMIT formatChanged();
}

void Page::setList(int kind) {
    if (!m_doc) return;
    QTextCursor c = here(false);
    const bool off = list() == kind;
    c.beginEditBlock();
    if (off) {
        eachBlock(c, [](const QTextBlock &b) {
            if (QTextList *l = b.textList()) l->remove(b);
            QTextCursor x(b);
            QTextBlockFormat bf = b.blockFormat();
            bf.setIndent(0);
            bf.setMarker(QTextBlockFormat::MarkerType::NoMarker);
            x.setBlockFormat(bf);
        });
    } else {
        QTextListFormat lf;
        lf.setStyle(kind == 2 ? QTextListFormat::ListDecimal : QTextListFormat::ListDisc);
        if (QTextList *l = c.currentList()) l->setFormat(lf); else c.createList(lf);
        eachBlock(c, [&](const QTextBlock &b) {
            QTextCursor x(b);
            QTextBlockFormat bf = b.blockFormat();
            bf.setMarker(kind == 3 ? (bf.marker() == QTextBlockFormat::MarkerType::Checked ? bf.marker() : QTextBlockFormat::MarkerType::Unchecked) : QTextBlockFormat::MarkerType::NoMarker);
            x.setBlockFormat(bf);
            if (QTextList *l = c.currentList(); l && b.textList() != l) l->add(b);
        });
    }
    c.endEditBlock();
    Q_EMIT formatChanged();
}

bool Page::tapped(int pos, bool beforeText) {
    if (!m_doc || !beforeText) return false;
    const QTextBlock b = m_doc->textDocument()->findBlock(pos);
    if (!b.isValid() || b.position() != pos) return false;
    QTextBlockFormat bf = b.blockFormat();
    if (bf.marker() == QTextBlockFormat::MarkerType::NoMarker) return false;
    bf.setMarker(bf.marker() == QTextBlockFormat::MarkerType::Checked ? QTextBlockFormat::MarkerType::Unchecked : QTextBlockFormat::MarkerType::Checked);
    QTextCursor(b).setBlockFormat(bf);
    return true;
}
