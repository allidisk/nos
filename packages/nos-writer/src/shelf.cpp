#include "shelf.h"
#include <QDir>
#include <QFileInfo>
#include <QSettings>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

Shelf *Shelf::s_me = nullptr;
static QSettings &store() { static QSettings s(u"nos"_s, u"writer"_s); return s; }

Shelf::Shelf(QObject *parent) : QObject(parent) { s_me = this; }
QVariantList Shelf::recent() const {
    QVariantList out;
    for (const QString &p : store().value(u"recent"_s).toStringList())
        if (QFileInfo(p).isFile()) out << QVariantMap{{u"path"_s, p}, {u"name"_s, QFileInfo(p).fileName()}, {u"folder"_s, pretty(QFileInfo(p).path())}};
    return out;
}
void Shelf::note(const QString &path) {
    QStringList l = store().value(u"recent"_s).toStringList();
    l.removeAll(path);
    l.prepend(path);
    store().setValue(u"recent"_s, QStringList(l.mid(0, 12)));
    if (s_me) Q_EMIT s_me->recentChanged();
}
void Shelf::clearRecent() { store().remove(u"recent"_s); Q_EMIT recentChanged(); }
QString Shelf::draftFolder() {
    const QString d = QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + u"/nos/writer"_s;
    QDir().mkpath(d);
    QFile::setPermissions(d, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    return d;
}
QString Shelf::nextName() { static int n = 0; return ++n == 1 ? u"Untitled"_s : u"Untitled %1"_s.arg(n); }
QStringList Shelf::drafts() const {
    QStringList l;
    for (const QFileInfo &i : QDir(draftFolder()).entryInfoList({u"*.json"_s}, QDir::Files, QDir::Time | QDir::Reversed)) l << i.absoluteFilePath();
    return l;
}
QVariant Shelf::setting(const QString &name, const QVariant &otherwise) const {
    const QVariant v = store().value(name, otherwise);
    return otherwise.typeId() == QMetaType::Bool ? QVariant(v.toBool()) : otherwise.typeId() == QMetaType::Int || otherwise.typeId() == QMetaType::Double ? QVariant(v.toDouble()) : v;
}
void Shelf::setSetting(const QString &name, const QVariant &value) { store().setValue(name, value); }
QString Shelf::local(const QUrl &url) const { return url.toLocalFile(); }
QString Shelf::pretty(const QString &path) const {
    const QString home = QDir::homePath();
    return path == home ? u"Home"_s : path.startsWith(home + u'/') ? path.mid(home.size() + 1).replace(u"/"_s, u", "_s) : path;
}
