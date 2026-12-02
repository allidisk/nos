#include "book.h"
#include "pages.h"
#include <QClipboard>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QGuiApplication>
#include <QPointer>
#include <QProcess>
#include <QSettings>
#include <QtConcurrentRun>

using namespace Qt::StringLiterals;

static QSettings &store() { static QSettings s(u"nos"_s, u"reader"_s); return s; }

Book::Book(QObject *parent) : QObject(parent) {
    m_soon.setSingleShot(true);
    m_soon.setInterval(700);      // whoever writes it may still be at it
    connect(&m_soon, &QTimer::timeout, this, [this] {
        watch();
        const QFileInfo i(m_path);
        if (m_path.isEmpty() || m_locked || !i.isFile() || i.lastModified().toMSecsSinceEpoch() == m_stamp) return;
        auto d = Poppler::Document::load(m_path, m_password, m_password);
        if (!d || d->isLocked() || d->numPages() < 1) return;      // half written: wait for the rest
        m_doc = std::move(d);
        fill();
        Q_EMIT reloaded();
    });
    connect(&m_watch, &QFileSystemWatcher::fileChanged, this, [this] { m_soon.start(); });
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_soon.start(); });
}
Book::~Book() { if (m_stop) *m_stop = true; }
QString Book::name() const { return m_path.isEmpty() ? QString() : QFileInfo(m_path).fileName(); }
QString Book::folder() const { return m_path.isEmpty() ? QString() : QFileInfo(m_path).path(); }

QString Book::load(const QString &path) {
    const QFileInfo i(path);
    if (!i.exists()) return u"That file is not there any more."_s;
    if (!i.isFile()) return u"That is not a file."_s;
    if (!i.isReadable()) return u"You are not allowed to read that file."_s;
    auto d = Poppler::Document::load(i.absoluteFilePath());
    if (!d) return u"That is not a PDF, or it is damaged."_s;
    if (!d->isLocked() && d->numPages() < 1) return u"There are no pages in that file."_s;
    if (m_stop) *m_stop = true;
    m_path = i.absoluteFilePath();
    m_password.clear();
    m_doc = std::move(d);
    m_locked = m_doc->isLocked();
    if (m_locked) { m_sizes.clear(); m_outline.clear(); m_hits.clear(); m_words.clear(); ++m_round; Q_EMIT changed(); }
    else fill();
    watch();
    return {};
}
bool Book::unlock(const QString &password) {
    if (!m_locked || m_path.isEmpty()) return false;
    const QByteArray p = password.toUtf8();
    auto d = Poppler::Document::load(m_path, p, p);
    if (!d || d->isLocked()) d = Poppler::Document::load(m_path, password.toLatin1(), password.toLatin1());   // older files
    if (!d || d->isLocked() || d->numPages() < 1) return false;
    m_password = p;
    m_doc = std::move(d);
    m_locked = false;
    fill();
    return true;
}
void Book::fill() {
    m_stamp = QFileInfo(m_path).lastModified().toMSecsSinceEpoch();
    ++m_round;
    Pages::use(m_path, m_password, m_round);
    m_words.clear();
    m_hits.clear();
    m_sizes.clear();
    m_outline.clear();
    if (m_stop) *m_stop = true;
    m_searching = false;
    const int n = std::min(m_doc->numPages(), 20000);
    for (int p = 0; p < n; ++p) {
        const auto page = m_doc->page(p);
        QSizeF s = page ? page->pageSizeF() : QSizeF();
        // Nonsense sizes still get a place to say so.
        if (!(s.width() >= 1 && s.height() >= 1 && s.width() < 20000 && s.height() < 20000)) s = QSizeF(612, 792);
        m_sizes << s;
    }
    const auto walk = [&](auto &&self, const QList<Poppler::OutlineItem> &items, int depth) -> void {
        for (const Poppler::OutlineItem &it : items) {
            if (m_outline.size() >= 3000 || depth > 12) return;
            const auto d = it.destination();
            const int page = d ? d->pageNumber() - 1 : -1;
            const QString t = it.name().simplified();
            if (!t.isEmpty()) m_outline << QVariantMap{{u"title"_s, t}, {u"page"_s, page >= 0 && page < n ? page : -1}, {u"depth"_s, depth}};
            self(self, it.children(), depth + 1);
        }
    };
    walk(walk, m_doc->outline(), 0);
    note();
    Q_EMIT hitsChanged();
    Q_EMIT changed();
}
void Book::watch() {
    if (m_path.isEmpty()) return;
    const QStringList want{m_path, QFileInfo(m_path).path()}, had = m_watch.files() + m_watch.directories();
    for (const QString &p : had) if (!want.contains(p)) m_watch.removePath(p);
    for (const QString &p : want) if (!had.contains(p) && QFileInfo::exists(p)) m_watch.addPath(p);
}

QVariantList Book::links(int n) {
    QVariantList out;
    const auto page = isOpen() ? m_doc->page(n) : nullptr;
    if (!page) return out;
    const QSizeF s = page->pageSizeF();
    for (const auto &l : page->links()) {
        QVariantMap m;
        if (l->linkType() == Poppler::Link::Goto) {
            const auto *g = static_cast<const Poppler::LinkGoto *>(l.get());
            if (g->isExternal()) continue;
            const int to = g->destination().pageNumber() - 1;
            if (to < 0 || to >= count()) continue;
            m[u"page"_s] = to;
            m[u"top"_s] = g->destination().isChangeTop() ? std::clamp(g->destination().top(), 0.0, 1.0) : 0.0;
        } else if (l->linkType() == Poppler::Link::Browse) {
            // Only the web. A document does not get to open files or start programs.
            const QUrl u(static_cast<const Poppler::LinkBrowse *>(l.get())->url());
            if (u.scheme() != u"http"_s && u.scheme() != u"https"_s) continue;
            m[u"url"_s] = u.toString();
        } else continue;
        const QRectF r = l->linkArea().normalized();     // in parts of the page
        m[u"x"_s] = r.x() * s.width();
        m[u"y"_s] = r.y() * s.height();
        m[u"width"_s] = r.width() * s.width();
        m[u"height"_s] = r.height() * s.height();
        out << m;
        if (out.size() >= 2000) break;
    }
    return out;
}
void Book::go(const QString &url) const {
    const QUrl u(url);
    if (u.scheme() == u"http"_s || u.scheme() == u"https"_s) QProcess::startDetached(u"xdg-open"_s, {u.toString(QUrl::FullyEncoded)});
}

// --- Words

const Book::Words &Book::words(int n) {
    if (const auto it = m_words.constFind(n); it != m_words.cend()) return *it;
    if (m_words.size() > 40) m_words.clear();
    Words w;
    if (const auto page = isOpen() ? m_doc->page(n) : nullptr) {
        QRectF before;
        int line = 0;
        for (const auto &b : page->textList()) {
            const QRectF r = b->boundingBox();
            const QString t = b->text();
            if (t.isEmpty()) continue;
            // A new line when it starts again further left, or stands clearly lower.
            if (!before.isNull() && (r.left() < before.left() || r.center().y() > before.bottom() || r.center().y() < before.top())) ++line;
            before = r;
            const int at = int(w.text.size());
            w.first << int(w.letters.size());
            for (int i = 0; i < t.size(); ++i) w.letters << Letter{b->charBoundingBox(i), at};
            w.text << t;
            w.space << b->hasSpaceAfter();
            w.line << line;
        }
    }
    return *m_words.insert(n, w);
}
int Book::nearest(const Words &w, QPointF p) const {
    int best = -1;
    double least = 1e18;
    for (int i = 0; i < w.letters.size(); ++i) {
        const QRectF &r = w.letters[i].box;
        const double dx = std::max({r.left() - p.x(), 0.0, p.x() - r.right()}), dy = std::max({r.top() - p.y(), 0.0, p.y() - r.bottom()});
        const double d = dx + dy * 6;       // the same line counts for more
        if (d < least) { least = d; best = i; }
    }
    return best;
}
QVariantMap Book::choose(int n, qreal x0, qreal y0, qreal x1, qreal y1) {
    const Words &w = words(n);
    if (w.letters.isEmpty()) return {{u"rects"_s, QVariantList()}, {u"text"_s, QString()}};
    const double h = n >= 0 && n < count() ? m_sizes[n].toSizeF().height() : 0;
    const auto at = [&](qreal x, qreal y) { return y < 0 ? 0 : y > h ? int(w.letters.size()) - 1 : nearest(w, {x, y}); };
    int a = at(x0, y0), b = at(x1, y1);
    bool swapped = a > b;
    if (swapped) std::swap(a, b);
    QVariantList rects;
    QString text;
    QRectF run;
    int lastWord = -1, lastLine = -1;
    for (int i = a; i <= b; ++i) {
        const Letter &l = w.letters[i];
        const int line = w.line[l.word];
        if (l.word != lastWord) {
            if (lastWord >= 0) text += line != lastLine ? u"\n"_s : w.space[lastWord] ? u" "_s : QString();
            if (line != lastLine) { if (!run.isNull()) rects << run; run = QRectF(); }
            lastWord = l.word;
            lastLine = line;
        }
        text += w.text[l.word].mid(i - w.first[l.word], 1);
        run = run.isNull() ? l.box : run.united(l.box);
    }
    if (!run.isNull()) rects << run;
    return {{u"rects"_s, rects}, {u"text"_s, text}};
}
QVariantMap Book::word(int n, qreal x, qreal y) {
    const Words &w = words(n);
    const int i = nearest(w, {x, y});
    if (i < 0) return {};
    const int word = w.letters[i].word, last = word + 1 < w.first.size() ? w.first[word + 1] - 1 : int(w.letters.size()) - 1;
    const QPointF a = w.letters[w.first[word]].box.center(), b = w.letters[last].box.center();
    return {{u"x0"_s, a.x()}, {u"y0"_s, a.y()}, {u"x1"_s, b.x()}, {u"y1"_s, b.y()}};
}
bool Book::overText(int n, qreal x, qreal y) {
    const Words &w = words(n);
    const int i = nearest(w, {x, y});
    return i >= 0 && w.letters[i].box.adjusted(-6, -3, 6, 3).contains(x, y);
}
void Book::copy(const QString &text) const { QGuiApplication::clipboard()->setText(text); }

// Looks through the pages on a thread of its own, and tells of what it finds as it goes.
void Book::search(const QString &text, bool exact) {
    if (m_stop) *m_stop = true;
    m_hits.clear();
    const QString t = text.simplified();
    m_searching = isOpen() && !t.isEmpty();
    Q_EMIT hitsChanged();
    if (!m_searching) return;
    m_stop = std::make_shared<std::atomic_bool>(false);
    QPointer<Book> me(this);
    (void)QtConcurrent::run([me, stop = m_stop, t, exact, file = m_path, pw = m_password, n = count()] {
        const auto doc = Poppler::Document::load(file, pw, pw);
        QVariantList some;
        int told = 0;
        const auto tell = [&](bool last) {
            QMetaObject::invokeMethod(qApp, [me, stop, some, last] {
                if (!me || *stop) return;
                me->m_hits += some;
                if (last || me->m_hits.size() >= 5000) me->m_searching = false;
                if (me->m_hits.size() >= 5000) *stop = true;
                Q_EMIT me->hitsChanged();
            }, Qt::QueuedConnection);
            told += int(some.size());
            some.clear();
        };
        QElapsedTimer since;
        since.start();
        for (int p = 0; doc && !doc->isLocked() && p < n && !*stop; ++p) {
            const auto page = doc->page(p);
            if (!page) continue;
            for (const QRectF &r : page->search(t, Poppler::Page::SearchFlags(exact ? Poppler::Page::NoSearchFlags : Poppler::Page::IgnoreCase | Poppler::Page::IgnoreDiacritics)))
                some << QVariantMap{{u"page"_s, p}, {u"x"_s, r.x()}, {u"y"_s, r.y()}, {u"width"_s, r.width()}, {u"height"_s, r.height()}};
            if (!some.isEmpty() && since.elapsed() > 150) { tell(false); since.restart(); }
        }
        tell(true);
    });
}

// --- What to remember

QString Book::key() const { return u"places/"_s + QString::fromLatin1(QCryptographicHash::hash(m_path.toUtf8(), QCryptographicHash::Md5).toHex()); }
QVariantMap Book::place() const { return m_path.isEmpty() ? QVariantMap() : store().value(key()).toMap(); }
void Book::setPlace(const QVariantMap &p) { if (isOpen()) store().setValue(key(), p); }
void Book::note() {
    QStringList l = store().value(u"recent"_s).toStringList();
    l.removeAll(m_path);
    l.prepend(m_path);
    store().setValue(u"recent"_s, QStringList(l.mid(0, 12)));
    Q_EMIT recentChanged();
}
QVariantList Book::recent() const {
    QVariantList out;
    const QString home = QDir::homePath();
    for (const QString &p : store().value(u"recent"_s).toStringList()) {
        const QFileInfo i(p);
        if (!i.isFile()) continue;
        QString f = i.path();
        f = f == home ? u"Home"_s : f.startsWith(home + u'/') ? f.mid(home.size() + 1).replace(u"/"_s, u", "_s) : f;
        out << QVariantMap{{u"path"_s, p}, {u"name"_s, i.completeBaseName()}, {u"folder"_s, f}};
    }
    return out;
}
void Book::forgetRecent() { store().remove(u"recent"_s); store().remove(u"places"_s); Q_EMIT recentChanged(); }
QVariant Book::setting(const QString &name, const QVariant &otherwise) const {
    const QVariant v = store().value(name, otherwise);
    return otherwise.typeId() == QMetaType::Bool ? QVariant(v.toBool()) : v;
}
void Book::setSetting(const QString &name, const QVariant &value) { store().setValue(name, value); }
