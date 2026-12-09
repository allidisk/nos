// Who can sign in, and how they chose to look.
// Looks are published to /var/lib/nos/profiles/<uid>.conf so the login screen can show them before anyone signs in.
// That folder is writable by every user, so nothing read from it is trusted: wrong owner, links and odd values are ignored.
#pragma once
#include <QFile>
#include <QObject>
#include <QSaveFile>
#include <QVariant>
#include <fcntl.h>
#include <pwd.h>
#include <sys/stat.h>
#include <unistd.h>

namespace profiles {
inline QString path(uint uid) { return QStringLiteral("/var/lib/nos/profiles/%1.conf").arg(uid); }
inline QString cleanName(const QString &raw) {
    QString out;
    for (const QChar c : raw.trimmed()) if (c.isPrint() && out.size() < 24) out += c;
    return out;
}
inline void publish(const QVariantMap &values) {
    QSaveFile f(path(getuid()));
    if (!f.open(QIODevice::WriteOnly)) return; // no profile folder: not an nOS system, nothing to do
    for (auto it = values.begin(); it != values.end(); ++it) f.write((it.key() + '=' + it.value().toString().remove('\n') + '\n').toUtf8());
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther);
    f.commit();
}
inline QVariantMap read(uint uid) {
    QVariantMap out;
    const int fd = open(QFile::encodeName(path(uid)).constData(), O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return out;
    struct stat st;
    if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_uid == uid && st.st_size < 4096) {
        QByteArray buf(4096, 0);
        const ssize_t n = ::read(fd, buf.data(), buf.size());
        const auto lines = QString::fromUtf8(buf.left(int(qMax<ssize_t>(0, n)))).split('\n');
        for (const QString &line : lines) {
            const int eq = line.indexOf('=');
            if (eq > 0) out.insert(line.left(eq), line.mid(eq + 1));
        }
    }
    close(fd);
    return out;
}
// A person's Uling picture (from Uling Studio), as a data: URL an Image can show, or empty. Same care as read():
// owned by that person, not a link, a real PNG and not too big.
inline QString picture(uint uid) {
    const QString file = QStringLiteral("/var/lib/nos/profiles/%1.png").arg(uid);
    const int fd = open(QFile::encodeName(file).constData(), O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return {};
    QByteArray png;
    struct stat st;
    if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_uid == uid && st.st_size > 8 && st.st_size < 512 * 1024) {
        png.resize(st.st_size);
        const ssize_t n = ::read(fd, png.data(), png.size());
        png.resize(int(qMax<ssize_t>(0, n)));
    }
    close(fd);
    if (!png.startsWith("\x89PNG\r\n\x1a\n")) return {};
    return QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.toBase64());
}
inline int pick(const QVariantMap &m, const char *key, int count) {
    bool ok = false;
    const int v = m.value(QLatin1String(key)).toInt(&ok);
    return ok && v >= 0 && v < count ? v : 0;
}
}

class Users : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list CONSTANT)
public:
    using QObject::QObject;
    static QVariantList list() {
        QVariantList out;
        setpwent();
        while (const passwd *p = getpwent()) {
            const QString shell = QString::fromLocal8Bit(p->pw_shell);
            if (p->pw_uid < 1000 || p->pw_uid >= 60000 || shell.endsWith(QLatin1String("nologin")) || shell.endsWith(QLatin1String("false"))) continue;
            const QVariantMap m = profiles::read(p->pw_uid);
            const QString user = QString::fromLocal8Bit(p->pw_name);
            QString name = profiles::cleanName(m.value(QStringLiteral("name")).toString());
            if (name.isEmpty()) name = profiles::cleanName(QString::fromLocal8Bit(p->pw_gecos).section(',', 0, 0));
            if (name.isEmpty()) name = user;
            out << QVariantMap{{"user", user}, {"name", name}, {"shape", profiles::pick(m, "shape", 4)}, {"color", profiles::pick(m, "color", 6)},
                               {"face", profiles::pick(m, "face", 4)}, {"duo", profiles::pick(m, "duo", 6)}, {"dark", m.value(QStringLiteral("dark")).toString() == QLatin1String("true")},
                               {"picture", m.value(QStringLiteral("uling")).toString() == QLatin1String("true") ? profiles::picture(p->pw_uid) : QString()}};
        }
        endpwent();
        return out;
    }
};
