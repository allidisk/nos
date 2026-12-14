#pragma once
#include <QElapsedTimer>
#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantList>

// Every game on this computer, wherever it came from. Nothing here is downloaded or shipped:
// Steam's and Heroic's games are read from their own files, emulators are the ones the person
// installed, and "yours" are games they added themselves.
class Library : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList games READ games NOTIFY changed)
    Q_PROPERTY(QVariantList emulators READ emulators NOTIFY changed)
    Q_PROPERTY(bool steam READ steam NOTIFY changed)
    Q_PROPERTY(bool heroic READ heroic NOTIFY changed)
    Q_PROPERTY(bool proton READ proton NOTIFY changed)
    Q_PROPERTY(QString getting READ getting NOTIFY gettingChanged)   // "steam" or "proton" while putting it in
    Q_PROPERTY(QString playing READ playing NOTIFY playingChanged)   // id of one of yours that is running
    Q_PROPERTY(bool preparing READ preparing NOTIFY playingChanged)  // Proton getting a Windows game ready the first time
public:
    explicit Library(QObject *parent = nullptr);
    QVariantList games() const { return m_games; }
    QVariantList emulators() const { return m_emulators; }
    bool steam() const { return m_steam; }
    bool heroic() const { return m_heroic; }
    bool proton() const { return m_proton; }
    QString getting() const { return m_getting; }
    QString playing() const { return m_playing; }
    bool preparing() const { return !m_space.isEmpty(); }

    Q_INVOKABLE void reload();
    Q_INVOKABLE QString play(const QString &id);           // empty, or what went wrong
    Q_INVOKABLE QString add(const QString &path);          // id of the new game, or "" if it can't be a game
    Q_INVOKABLE void rename(const QString &id, const QString &name);
    Q_INVOKABLE bool setArt(const QString &id, const QString &picture);
    Q_INVOKABLE void remove(const QString &id);            // one of yours, and its Windows space
    Q_INVOKABLE void showFiles(const QString &id) const;
    Q_INVOKABLE void get(const QString &what, const QString &then = {});   // "steam" or "proton", and a game to start after
    Q_INVOKABLE void openMarket() const;
    Q_INVOKABLE QString home() const;
    Q_INVOKABLE bool windowsGame(const QString &id) const;
    Q_INVOKABLE void choose(const QString &id, const QString &version);     // "nos" or "steam", for a game that is here twice
    Q_INVOKABLE QVariantList achievements(const QString &id) const;         // earned ones first

    // Emulators: launch options nOS knows from each one's documentation, and what the person chose.
    Q_INVOKABLE QVariantList options(const QString &emu) const;     // each option with its "value"
    Q_INVOKABLE QString note(const QString &emu) const;
    Q_INVOKABLE void setOption(const QString &emu, const QString &key, const QVariant &value);
    Q_INVOKABLE void resetOptions(const QString &emu);
    Q_INVOKABLE QString preview(const QString &emu, const QString &game = {}) const;
    Q_INVOKABLE QString playWith(const QString &emu, const QString &game);
    Q_INVOKABLE QString addWith(const QString &path, const QString &emu);   // a game file an emulator plays

Q_SIGNALS:
    void changed();
    void gettingChanged();
    void playingChanged();
    void done(bool ok, const QString &text);

private:
    void readSteam();
    void readHeroic();
    void readEmulators();
    void readMine();
    void readOurs();
    void joinVersions();        // a game from nOS Native and the same one from Steam are one title
    QJsonObject trophies(const QVariantMap &game) const;
    void saveMine() const;
    QVariantMap find(const QString &id) const;
    QJsonObject known(const QVariantMap &emu) const;
    QString settingsKey(const QVariantMap &emu) const;
    QStringList command(const QVariantMap &emu, const QString &game) const;
    void saveSettings() const;
    QJsonArray m_table;         // emulators nOS knows
    QJsonObject m_settings;     // what was chosen for each
    QString dataDir() const;

    QVariantList m_games, m_emulators;
    QVariantList m_mine;        // what games.json holds: id, name, path, art, last, seconds
    bool m_steam = false, m_heroic = false, m_proton = false;
    QString m_getting, m_playing;
    QString m_space;            // the Windows space being made, while it is
    QString m_after;            // the game to start once Proton is in
    QTimer m_look;
    QProcess m_job, m_game;
    QElapsedTimer m_clock;
};
