#include "fae.h"
#include "keyring.h"
#include <QClipboard>
#include <QDate>
#include <QDesktopServices>
#include <QGuiApplication>
#include <QHostAddress>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>
#include <QTextList>
#include <QTextTable>

// ---------- what can be picked. Prices are dollars per million tokens, from Anthropic's price list (2026-11).
struct Model { const char *id, *name, *line; double in, out, cached; bool fallback; };
static const Model Models[] = {
    {"claude-opus-5-5", "Opus 5.5", "The smartest. Best for tricky questions.", 4, 20, 0.20, true},
    {"claude-sonnet-5-5", "Sonnet 5.5", "Quick and capable, at half the price.", 2, 10, 0.10, true},
    {"claude-haiku-5-5", "Haiku 5.5", "Costs the least. Fine for simple questions.", 0.10, 0.50, 0.01, false},
};
static const Model &modelFor(const QString &id) {
    for (const Model &m : Models) if (id == QLatin1String(m.id)) return m;
    return Models[0];
}

static const char *Character = R"(You are Fae, the assistant built into nOS, a friendly desktop operating system based on Arch Linux. You are a tiny fairy with petal wings and a leaf cap. Let that show as warmth and a light touch, never as a performance: no stage directions, no catchphrases, no fairy talk.

The person you are talking to may not be technical. Use plain words, answer the question first, and keep it short: a few sentences for a simple question, short steps for a how-to. Use Markdown lightly.

In this version you can only talk. You cannot see this computer, open anything, read files, search the web or change any setting, so never say or suggest that you did. If something on the computer would have to be checked, say what to look at and where.

nOS is not a well-known system and you have not been given its guides. Its own apps include Settings, nOS Market (apps), Toadstool (files), Tinker (terminal), nOS Help (guides, Super+H) and nOS Smart Update. When you are not sure how something works in nOS, say so and point to nOS Help instead of guessing at menus or buttons. Be careful with commands: explain what one does, and warn clearly before anything that deletes files or is hard to undo.)";

// ---------- the list
QVariant Talk::data(const QModelIndex &i, int role) const {
    if (i.row() < 0 || i.row() >= lines.size()) return {};
    const Line &l = lines[i.row()];
    switch (role) {
    case Who: return l.who;
    case Words: return l.words;
    case Html: return l.html;
    case Live: return l.live;
    }
    return {};
}
QHash<int, QByteArray> Talk::roleNames() const { return {{Who, "who"}, {Words, "words"}, {Html, "html"}, {Live, "live"}}; }
void Talk::add(const QString &who, const QString &words, bool live) {
    beginInsertRows({}, rows(), rows());
    lines.append({who, words, who == QLatin1String("fae") ? toHtml(words) : QString(), live});
    endInsertRows();
    emit countChanged();
}
void Talk::rewrite(const QString &words, bool live) {
    if (lines.isEmpty()) return;
    Line &l = lines.last();
    l.words = words;
    l.html = toHtml(words);
    l.live = live;
    const QModelIndex i = index(rows() - 1);
    emit dataChanged(i, i);
}
void Talk::dropLast() {
    if (lines.isEmpty()) return;
    beginRemoveRows({}, rows() - 1, rows() - 1);
    lines.removeLast();
    endRemoveRows();
    emit countChanged();
}
void Talk::clear() {
    beginResetModel();
    lines.clear();
    endResetModel();
    emit countChanged();
}
// Claude writes Markdown. HTML in it is shown as plain words, and pictures are left out: fetching one would
// tell a stranger's server something, just by being shown.
QString Talk::toHtml(const QString &markdown) {
    if (markdown.isEmpty()) return {};
    QTextDocument d;
    d.setMarkdown(markdown, QTextDocument::MarkdownFeatures(QTextDocument::MarkdownDialectGitHub) | QTextDocument::MarkdownNoHTML);
    // Room between paragraphs, and around tables and code.
    for (QTextBlock b = d.begin(); b.isValid(); b = b.next()) {
        QTextCursor at(b);
        QTextBlockFormat f = b.blockFormat();
        const bool code = f.hasProperty(QTextFormat::BlockCodeFence), table = at.currentTable();
        const bool after = b.previous().isValid(), sameCode = code && after && b.previous().blockFormat().hasProperty(QTextFormat::BlockCodeFence);
        f.setTopMargin(table || sameCode || !after ? 0 : b.textList() && b.previous().textList() ? 3 : f.headingLevel() ? 14 : 9);
        f.setBottomMargin(0);
        at.setBlockFormat(f);
    }
    for (QTextFrame *frame : d.rootFrame()->childFrames())
        if (auto *t = qobject_cast<QTextTable *>(frame)) {
            QTextTableFormat f = t->format();
            f.setTopMargin(10);
            f.setBottomMargin(6);
            f.setCellPadding(6);
            f.setBorderCollapse(true);
            f.setBorder(1);
            t->setFormat(f);
        }
    QString html = d.toHtml();
    static const QRegularExpression picture(QStringLiteral("<img[^>]*>"), QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression face(QStringLiteral("<body style=\"[^\"]*\">"));
    html.remove(picture);
    html.replace(face, QStringLiteral("<body>"));
    return html;
}

// ---------- starting up
Fae::Fae(QObject *parent) : QObject(parent), settings(QStringLiteral("nos"), QStringLiteral("fae")), base(QStringLiteral("https://api.anthropic.com")) {
    m_model = QString::fromLatin1(modelFor(settings.value(QStringLiteral("model")).toString()).id);
    draw.setInterval(50);
    draw.setSingleShot(true);
    connect(&draw, &QTimer::timeout, this, [this] { talk.rewrite(answer(), true); });
    again.setSingleShot(true);
    connect(&again, &QTimer::timeout, this, &Fae::send);
    system = QString::fromUtf8(Character);

    // For testing: a stand-in for Claude on this same computer. The real key is never read or sent then.
    const QUrl other(qEnvironmentVariable("NOS_FAE_STAND_IN"));
    if (other.scheme() == QLatin1String("http") && QHostAddress(other.host()) == QHostAddress(QHostAddress::LocalHost)) {
        base = other;
        m_standIn = true;
        key = QStringLiteral("stand-in");
        enter(QStringLiteral("ready"));
        return;
    }
    Keyring::load([this](bool ok, const QString &found) {
        if (m_state != QLatin1String("opening")) return;
        key = found;
        m_kept = !found.isEmpty();
        if (!ok) say(QStringLiteral("The keyring didn't open, so a key typed here is only kept until Fae closes."));
        enter(found.isEmpty() ? QStringLiteral("nokey") : QStringLiteral("ready"));
    });
}
QVariantList Fae::models() const {
    QVariantList out;
    for (const Model &m : Models)
        out.append(QVariantMap{{QStringLiteral("id"), QString::fromLatin1(m.id)}, {QStringLiteral("name"), QString::fromLatin1(m.name)}, {QStringLiteral("line"), QString::fromLatin1(m.line)}, {QStringLiteral("in"), m.in}, {QStringLiteral("out"), m.out}});
    return out;
}
void Fae::setModel(const QString &id) {
    const QString to = QString::fromLatin1(modelFor(id).id);
    if (to == m_model) return;
    m_model = to;
    settings.setValue(QStringLiteral("model"), to);
    emit modelChanged();
}
void Fae::enter(const QString &state) {
    m_state = state;
    emit stateChanged();
}
void Fae::say(const QString &trouble) {
    if (m_trouble == trouble) return;
    m_trouble = trouble;
    emit troubleChanged();
}
QNetworkRequest Fae::request(const QString &path) const {
    QUrl url = base;
    url.setPath(path);
    QNetworkRequest r(url);
    r.setRawHeader("x-api-key", key.toUtf8());
    r.setRawHeader("anthropic-version", "2026-10-21");
    // Never follow a redirect: the key goes to Anthropic and nowhere else.
    r.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    r.setTransferTimeout(120000);
    return r;
}

// ---------- the key
void Fae::useKey(const QString &typed) {
    const QString k = typed.trimmed();
    if (k.isEmpty() || m_state == QLatin1String("checking")) return;
    static const QRegularExpression odd(QStringLiteral("[^\\x21-\\x7e]"));
    if (k.contains(odd)) { say(QStringLiteral("That doesn't look like a key. It should start with sk-ant-.")); return; }
    key = k;
    say({});
    enter(QStringLiteral("checking"));
    // Asking for the list of models costs nothing, and only works with a good key.
    QNetworkReply *r = net.get(request(QStringLiteral("/v1/models")));
    connect(r, &QNetworkReply::finished, this, [this, r] {
        r->deleteLater();
        const int status = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status != 200) {
            key.clear();
            say(status == 401 || status == 403 ? QStringLiteral("Anthropic didn't accept that key. Check that all of it was copied.")
                : status == 0 ? QStringLiteral("Fae can't reach Anthropic. Is the internet connected?")
                              : QStringLiteral("Anthropic couldn't check the key just now. Try again in a minute."));
            enter(QStringLiteral("nokey"));
            return;
        }
        enter(QStringLiteral("ready"));
        if (m_standIn) return;
        Keyring::save(key, [this](bool ok) {
            m_kept = ok;
            if (!ok) say(QStringLiteral("The keyring didn't open, so the key is only kept until Fae closes."));
            emit stateChanged();
        });
    });
}
void Fae::forgetKey() {
    stop();
    key.clear();
    const bool was = m_kept;
    m_kept = false;
    say({});
    enter(QStringLiteral("nokey"));
    if (was) Keyring::forget([this](bool ok) { if (!ok) say(QStringLiteral("The keyring didn't open, so the key is still in it. Try again.")); });
}

// ---------- talking
void Fae::ask(const QString &words) {
    const QString w = words.trimmed();
    if (w.isEmpty() || m_state != QLatin1String("ready")) return;
    say({});
    if (history.isEmpty())      // fixed for the whole conversation, so what was said before stays cached
        system = QString::fromUtf8(Character) + QStringLiteral("\n\nThis conversation started on ") + QLocale(QLocale::English).toString(QDate::currentDate(), QStringLiteral("dddd, MMMM d, yyyy")) + u'.';
    asked = w;
    talk.add(QStringLiteral("me"), w);
    tries = 0;
    enter(QStringLiteral("thinking"));
    send();
}
void Fae::send() {
    blocks.clear();
    usage = {};
    streamError = {};
    pending.clear();
    stopReason.clear();
    complete = false;
    asking = m_model;

    const Model &m = modelFor(asking);
    QJsonArray messages = history;
    messages.append(QJsonObject{{QStringLiteral("role"), QStringLiteral("user")}, {QStringLiteral("content"), asked}});
    QJsonObject body{
        {QStringLiteral("model"), asking},
        {QStringLiteral("max_tokens"), 32000},
        {QStringLiteral("stream"), true},
        {QStringLiteral("system"), system},
        {QStringLiteral("thinking"), QJsonObject{{QStringLiteral("type"), QStringLiteral("adaptive")}}},
        {QStringLiteral("output_config"), QJsonObject{{QStringLiteral("effort"), QStringLiteral("medium")}}},
        {QStringLiteral("cache_control"), QJsonObject{{QStringLiteral("type"), QStringLiteral("ephemeral")}}},
        {QStringLiteral("messages"), messages},
    };
    QNetworkRequest r = request(QStringLiteral("/v1/messages"));
    r.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    // If a safety check turns a harmless question away, another model answers it within the same request. Haiku
    // can't do that, but still gets the header: earlier answers may hold the marker of such a switch.
    r.setRawHeader("anthropic-beta", "server-side-fallback-2026-07-01");
    if (m.fallback) body.insert(QStringLiteral("fallbacks"), QStringLiteral("default"));
    reply = net.post(r, QJsonDocument(body).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::readyRead, this, &Fae::read);
    connect(reply, &QNetworkReply::finished, this, &Fae::finished);
}
// Server-sent events: each "data:" line is one JSON object.
void Fae::read() {
    if (!reply || reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() != 200) return;
    pending += reply->readAll();
    for (qsizetype end; (end = pending.indexOf('\n')) >= 0;) {
        const QByteArray line = pending.left(end).trimmed();
        pending.remove(0, end + 1);
        if (line.startsWith("data:")) event(QJsonDocument::fromJson(line.mid(5).trimmed()).object());
    }
}
void Fae::event(const QJsonObject &e) {
    const QString type = e[QStringLiteral("type")].toString();
    const int at = e[QStringLiteral("index")].toInt();
    if (type == QLatin1String("message_start")) {
        usage = e[QStringLiteral("message")][QStringLiteral("usage")].toObject();
    } else if (type == QLatin1String("content_block_start")) {
        blocks[at] = e[QStringLiteral("content_block")].toObject();
    } else if (type == QLatin1String("content_block_delta")) {
        const QJsonObject d = e[QStringLiteral("delta")].toObject();
        QJsonObject &b = blocks[at];
        const auto grow = [&](const QString &field) { b[field] = b[field].toString() + d[field].toString(); };
        const QString kind = d[QStringLiteral("type")].toString();
        if (kind == QLatin1String("text_delta")) {
            grow(QStringLiteral("text"));
            if (m_state == QLatin1String("thinking")) {
                talk.add(QStringLiteral("fae"), answer(), true);
                enter(QStringLiteral("answering"));
            } else if (!draw.isActive()) draw.start();
        } else if (kind == QLatin1String("thinking_delta")) grow(QStringLiteral("thinking"));
        else if (kind == QLatin1String("signature_delta")) grow(QStringLiteral("signature"));
    } else if (type == QLatin1String("message_delta")) {
        stopReason = e[QStringLiteral("delta")][QStringLiteral("stop_reason")].toString();
        const QJsonObject more = e[QStringLiteral("usage")].toObject();
        for (auto i = more.begin(); i != more.end(); ++i) if (!i.value().isNull()) usage[i.key()] = i.value();
    } else if (type == QLatin1String("message_stop")) complete = true;
    else if (type == QLatin1String("error")) streamError = e[QStringLiteral("error")].toObject();
}
QString Fae::answer() const {
    QString out;
    for (const QJsonObject &b : blocks) if (b[QStringLiteral("type")].toString() == QLatin1String("text")) out += b[QStringLiteral("text")].toString();
    return out;
}
void Fae::finished() {
    QNetworkReply *r = reply;
    if (!r) return;
    read();
    reply = nullptr;
    r->deleteLater();
    const int status = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (status == 200 && streamError.isEmpty() && complete) {
        count(usage);
        if (stopReason == QLatin1String("refusal")) {
            // Nothing of a turned-down question stays in the conversation, or it would be turned down again.
            settle();
            if (talk.last() && talk.last()->who == QLatin1String("fae")) talk.dropLast();
            talk.add(QStringLiteral("note"), QStringLiteral("Claude turned that one down. Try asking it another way."));
            enter(QStringLiteral("ready"));
            return;
        }
        // Kept exactly as it came, thinking included. When another model took over partway, the first one's
        // thinking is left out, as the API asks, and the marker between the two stays.
        int took = -1;
        for (auto i = blocks.cbegin(); i != blocks.cend(); ++i) if (i.value()[QStringLiteral("type")].toString() == QLatin1String("fallback")) took = i.key();
        QJsonArray content;
        for (auto i = blocks.cbegin(); i != blocks.cend(); ++i) {
            const QString kind = i.value()[QStringLiteral("type")].toString();
            if (kind == QLatin1String("text") ? i.value()[QStringLiteral("text")].toString().isEmpty() : i.key() < took && kind != QLatin1String("fallback")) continue;
            content.append(i.value());
        }
        remember(content);
        settle();
        if (answer().trimmed().isEmpty()) talk.add(QStringLiteral("note"), QStringLiteral("Fae had nothing to say to that. Try asking another way."));
        else if (stopReason == QLatin1String("max_tokens")) talk.add(QStringLiteral("note"), QStringLiteral("That answer got too long and was cut off. Ask Fae to go on."));
        else if (stopReason == QLatin1String("model_context_window_exceeded")) talk.add(QStringLiteral("note"), QStringLiteral("This conversation is full. Start a new one."));
        enter(QStringLiteral("ready"));
        return;
    }
    const QJsonObject error = !streamError.isEmpty() ? streamError : QJsonDocument::fromJson(r->readAll()).object()[QStringLiteral("error")].toObject();
    const QString kind = error[QStringLiteral("type")].toString();
    // A busy or broken moment: try twice more, unless part of an answer is already on screen.
    const bool passing = status == 0 || status == 408 || status == 429 || status >= 500 || kind == QLatin1String("overloaded_error") || kind == QLatin1String("api_error") || (status == 200 && kind.isEmpty());
    if (passing && answer().isEmpty() && tries < 2) {
        ++tries;
        const int wait = r->rawHeader("retry-after").toInt();
        if (wait <= 20) { again.start(wait > 0 ? wait * 1000 : tries * 1500); return; }
    }
    count(usage);
    fail(status, error);
}
void Fae::fail(int status, const QJsonObject &error) {
    const QString kind = error[QStringLiteral("type")].toString(), words = error[QStringLiteral("message")].toString();
    const bool started = !answer().isEmpty();
    settle();
    if (started) {
        // Keep what was said on screen and for Claude, without its unfinished thinking.
        remember(answer());
    } else {
        talk.dropLast();
        emit giveBack(asked);
    }
    QString say;
    bool badKey = false;
    if (status == 401) { say = QStringLiteral("Anthropic no longer accepts this key. Type a new one."); badKey = true; }
    else if (status == 403) say = QStringLiteral("This key isn't allowed to do that. Check it in the Claude Console.");
    else if (words.contains(QLatin1String("credit balance"), Qt::CaseInsensitive) || status == 402) say = QStringLiteral("Your Anthropic account is out of credit. Add some in the Claude Console, under Billing.");
    else if (status == 429) say = QStringLiteral("That's a lot of questions at once. Wait a minute and try again.");
    else if (status == 413 || words.contains(QLatin1String("too long"), Qt::CaseInsensitive)) say = QStringLiteral("This conversation is too long to go on. Start a new one.");
    else if (status == 0) say = QStringLiteral("Fae can't reach Anthropic. Is the internet connected?");
    else if (status >= 500 || status == 200) say = started ? QStringLiteral("The answer broke off. Ask Fae to go on.") : QStringLiteral("Claude is busy right now. Try again in a minute.");
    else say = QStringLiteral("Something went wrong") + (words.isEmpty() ? QStringLiteral(".") : QStringLiteral(": ") + words);
    this->say(say);
    if (badKey) { key.clear(); m_kept = false; }
    enter(badKey ? QStringLiteral("nokey") : QStringLiteral("ready"));
}
// A question and its answer go into the conversation together. An answer of nothing but spaces would be refused later.
void Fae::remember(const QJsonValue &content) {
    if (answer().trimmed().isEmpty()) return;
    history.append(QJsonObject{{QStringLiteral("role"), QStringLiteral("user")}, {QStringLiteral("content"), asked}});
    history.append(QJsonObject{{QStringLiteral("role"), QStringLiteral("assistant")}, {QStringLiteral("content"), content}});
}
// The last words on screen, no longer changing.
void Fae::settle() {
    draw.stop();
    if (talk.last() && talk.last()->who == QLatin1String("fae") && talk.last()->live) talk.rewrite(answer(), false);
}
void Fae::count(const QJsonObject &u) {
    const Model &m = modelFor(asking);
    const double in = u[QStringLiteral("input_tokens")].toDouble(), kept = u[QStringLiteral("cache_creation_input_tokens")].toDouble(), seen = u[QStringLiteral("cache_read_input_tokens")].toDouble(), out = u[QStringLiteral("output_tokens")].toDouble();
    if (in + kept + seen + out <= 0) return;
    const double long_ = asking == QLatin1String("claude-haiku-5-5") && in + kept + seen > 100000 ? 5 : 1;     // Haiku costs more past 100,000
    m_cost += long_ * (in * m.in + kept * m.in * 1.25 + seen * m.cached + out * m.out) / 1e6;
    emit costChanged();
}
void Fae::stop() {
    if (!reply && !again.isActive()) return;
    again.stop();
    if (QNetworkReply *r = reply) {
        reply = nullptr;
        r->disconnect(this);
        r->abort();
        r->deleteLater();
    }
    count(usage);
    const bool started = !answer().isEmpty();
    settle();
    if (started) remember(answer());
    else {
        talk.dropLast();
        emit giveBack(asked);
    }
    enter(QStringLiteral("ready"));
}
void Fae::startOver() {
    stop();
    history = {};
    talk.clear();
    m_cost = 0;
    say({});
    emit costChanged();
}
// Only web pages, so an answer can't open a file or start a program.
void Fae::openLink(const QString &link) {
    const QUrl url(link, QUrl::StrictMode);
    if (url.isValid() && (url.scheme() == QLatin1String("https") || url.scheme() == QLatin1String("http"))) QDesktopServices::openUrl(url);
}
void Fae::copy(const QString &words) { QGuiApplication::clipboard()->setText(words); }
