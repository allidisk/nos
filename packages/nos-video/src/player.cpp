#include "player.h"
#include <MpvController>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QLibrary>
#include <QQuickWindow>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

Player::Player(QQuickItem *parent) : MpvAbstractItem(parent) {
    // Nothing from mpv's own settings, scripts or helpers: this is our player, for files on this computer.
    for (const auto &[k, v] : std::initializer_list<std::pair<const char *, const char *>>{
             {"load-scripts", "no"}, {"ytdl", "no"}, {"osc", "no"}, {"input-default-bindings", "no"}, {"input-vo-keyboard", "no"},
             {"hwdec", "auto-safe"}, {"keep-open", "yes"}, {"audio-display", "no"}, {"volume-max", "100"}, {"audio-client-name", "nOS Video"},
             {"sub-auto", "fuzzy"}, {"sub-font", "Nunito"}, {"sub-bold", "yes"}, {"sub-font-size", "46"}, {"sub-border-size", "2.5"}, {"sub-shadow-offset", "0"},
             {"demuxer-lavf-o", "protocol_whitelist=[file,crypto,data]"}, {"autocreate-playlist", "no"}, {"load-unsafe-playlists", "no"}, {"access-references", "no"},
             {"screenshot-format", "png"}})
        setPropertyBlocking(QString::fromLatin1(k), QString::fromLatin1(v));
    // There is nowhere to draw until the window has drawn once. A video loaded before that loses its picture.
    connect(this, &MpvAbstractItem::ready, this, [this] { if (m_ready) return; m_ready = true; if (!m_file.isEmpty()) load(); }, Qt::QueuedConnection);
    observeProperty(u"time-pos"_s, MPV_FORMAT_DOUBLE);
    observeProperty(u"duration"_s, MPV_FORMAT_DOUBLE);
    observeProperty(u"pause"_s, MPV_FORMAT_FLAG);
    observeProperty(u"eof-reached"_s, MPV_FORMAT_FLAG);
    observeProperty(u"track-list"_s, MPV_FORMAT_NODE);
    observeProperty(u"dwidth"_s, MPV_FORMAT_INT64);
    connect(mpvController(), &MpvController::propertyChanged, this, &Player::onProperty, Qt::QueuedConnection);
    connect(mpvController(), &MpvController::fileLoaded, this, [this] {
        m_loaded = true;
        Q_EMIT fileChanged();
        updateAwake();
    }, Qt::QueuedConnection);
    connect(mpvController(), &MpvController::endFile, this, [this](const QString &why) {
        if (why == "error"_L1) { m_loaded = false; Q_EMIT fileChanged(); updateAwake(); Q_EMIT failed(); }
    }, Qt::QueuedConnection);
}
Player::~Player() { keepAwake(false); }

void Player::onProperty(const QString &name, const QVariant &value) {
    if (name == "time-pos"_L1) {
        if (value.isNull()) return;
        m_position = value.toDouble();
        Q_EMIT positionChanged();
    } else if (name == "duration"_L1) { m_duration = value.toDouble(); Q_EMIT durationChanged(); }
    else if (name == "pause"_L1) { m_paused = value.toBool(); Q_EMIT pausedChanged(); updateAwake(); }
    else if (name == "eof-reached"_L1) { const bool e = value.toBool(); if (e != m_ended) { m_ended = e; Q_EMIT endedChanged(); updateAwake(); } }
    else if (name == "track-list"_L1) {
        m_tracks = value.toList();
        m_hasPicture = false;
        for (const QVariant &t : std::as_const(m_tracks)) if (t.toMap().value(u"type"_s) == "video"_L1 && !t.toMap().value(u"albumart"_s).toBool()) m_hasPicture = true;
        Q_EMIT tracksChanged();
    }
}
QVariantList Player::tracks(const QString &kind) const {
    QVariantList out;
    int n = 0;
    for (const QVariant &v : m_tracks) {
        const QVariantMap t = v.toMap();
        if (t.value(u"type"_s).toString() != kind) continue;
        ++n;
        QString name = t.value(u"title"_s).toString();
        const QString lang = t.value(u"lang"_s).toString();
        if (!lang.isEmpty() && lang != "und"_L1) {
            const QLocale::Language l = QLocale::codeToLanguage(lang.section(u'-', 0, 0));
            const QString spoken = l == QLocale::AnyLanguage ? lang : QLocale::languageToString(l);
            name = name.isEmpty() ? spoken : name.contains(spoken, Qt::CaseInsensitive) ? name : spoken + u", "_s + name;
        }
        out << QVariantMap{{u"id"_s, t.value(u"id"_s)}, {u"name"_s, name.isEmpty() ? u"Track %1"_s.arg(n) : name}, {u"on"_s, t.value(u"selected"_s).toBool()}};
    }
    return out;
}

void Player::setFile(const QString &f) {
    m_file = f;
    m_loaded = m_ended = false;
    m_position = m_duration = 0;
    Q_EMIT fileChanged();
    Q_EMIT positionChanged();
    Q_EMIT durationChanged();
    Q_EMIT endedChanged();
    if (f.isEmpty()) { command({u"stop"_s}); updateAwake(); return; }
    setProperty(u"pause"_s, false);
    setProperty(u"start"_s, m_startAt > 0 ? QString::number(m_startAt, 'f', 2) : u"none"_s);
    setSpeed(1);
    m_startAt = 0;
    // The path is given as a path, so a file named like an address or an option is still only a file.
    if (m_ready) load();
}
void Player::load() { command({u"loadfile"_s, QFileInfo(m_file).absoluteFilePath(), u"replace"_s}); }
void Player::stop() { setFile({}); }
void Player::setPaused(bool v) {
    if (!v && m_ended) seekTo(0);
    setProperty(u"pause"_s, v);
}
void Player::setVolume(double v) { m_volume = qBound(0.0, v, 100.0); setProperty(u"volume"_s, m_volume); if (m_muted && v > 0) setMuted(false); Q_EMIT volumeChanged(); }
void Player::setMuted(bool v) { m_muted = v; setProperty(u"mute"_s, v); Q_EMIT volumeChanged(); }
void Player::setSpeed(double v) { m_speed = qBound(0.25, v, 3.0); setProperty(u"speed"_s, m_speed); Q_EMIT speedChanged(); }
void Player::setRepeat(bool v) { m_repeat = v; setProperty(u"loop-file"_s, v ? u"inf"_s : u"no"_s); Q_EMIT speedChanged(); }
void Player::seekTo(double s, bool exact) { if (m_loaded) command({u"seek"_s, QString::number(qMax(0.0, s), 'f', 3), exact ? u"absolute+exact"_s : u"absolute+keyframes"_s}); }
void Player::skip(double s) { if (m_loaded) command({u"seek"_s, QString::number(s, 'f', 3), u"relative+exact"_s}); }
void Player::frame(int by) { if (m_loaded) command({by > 0 ? u"frame-step"_s : u"frame-back-step"_s}); }
void Player::pickSound(int id) { setProperty(u"aid"_s, id > 0 ? QVariant(id) : QVariant(u"no"_s)); }
void Player::pickCaption(int id) { setProperty(u"sid"_s, id > 0 ? QVariant(id) : QVariant(u"no"_s)); }
bool Player::addCaption(const QString &path) {
    static const QStringList kinds{u"srt"_s, u"ass"_s, u"ssa"_s, u"vtt"_s, u"sub"_s};
    if (!m_loaded || !kinds.contains(QFileInfo(path).suffix().toLower())) return false;
    command({u"sub-add"_s, path, u"select"_s});
    return true;
}
QString Player::snapshot() {
    if (!m_loaded || !m_hasPicture) return {};
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    QDir().mkpath(dir);
    const QString base = dir + u'/' + QFileInfo(m_file).completeBaseName().left(80) + u' ' + QDateTime::currentDateTime().toString(u"yyyy-MM-dd HH.mm.ss"_s);
    QString to = base + u".png"_s;
    for (int n = 2; QFile::exists(to); ++n) to = base + u" (%1).png"_s.arg(n);
    commandBlocking({u"screenshot-to-file"_s, to, u"subtitles"_s});
    return QFile::exists(to) ? to : QString();
}

// The screen stays on while something plays.
void Player::keepAwake(bool on) {
    if (on == m_awake) return;
    using Ask = bool (*)(QWindow *, bool);
    static const Ask ask = reinterpret_cast<Ask>(QLibrary::resolve(QStringLiteral(NOS_LIB "/libnosawake.so"), "nos_awake"));
    if (ask && ask(window(), on)) m_awake = on;
}
