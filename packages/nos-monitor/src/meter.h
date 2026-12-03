#pragma once
#include <QHash>
#include <QList>
#include <QObject>
#include <QProcess>
#include <QSet>
#include <QTimer>
#include <QVariant>

// How hard the computer is working, and what is running. Read from /proc and /sys once a second; nothing here changes the system,
// except end(), which only reaches programs of the person signed in.
class Meter : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap cpu READ cpu NOTIFY ticked)
    Q_PROPERTY(QVariantMap memory READ memory NOTIFY ticked)
    Q_PROPERTY(QVariantList gpus READ gpus NOTIFY ticked)
    Q_PROPERTY(QVariantList disks READ disks NOTIFY ticked)
    Q_PROPERTY(QVariantMap network READ network NOTIFY ticked)
    Q_PROPERTY(QVariantList programs READ programs NOTIFY listed)
    Q_PROPERTY(QVariantList background READ background NOTIFY listed)
    Q_PROPERTY(QVariantList others READ others NOTIFY listed)
    Q_PROPERTY(int uptime READ uptime NOTIFY ticked)
public:
    Meter();
    QVariantMap cpu() const { return m_cpu; }
    QVariantMap memory() const { return m_memory; }
    QVariantList gpus() const { return m_gpus; }
    QVariantList disks() const { return m_disks; }
    QVariantMap network() const { return m_network; }
    QVariantList programs() const { return m_programs; }
    QVariantList background() const { return m_background; }
    QVariantList others() const { return m_others; }
    int uptime() const { return m_uptime; }

    // Asks a program, with everything it started, to close (force: makes it stop at once). Returns false if it isn't ours.
    Q_INVOKABLE bool end(int pid, bool force);
    // Whether a program that was asked to close is still there.
    Q_INVOKABLE bool alive(int pid) const;

Q_SIGNALS:
    void ticked();
    void listed();

private:
    struct Proc { int pid = 0, ppid = 0; uint uid = 0; QString comm, exe, arg0, arg1, qsPath; quint64 ticks = 0, start = 0; qint64 rss = 0; };
    struct App { QString name, icon; };
    struct GpuCard { QString path, name, vendor; QList<double> history; };
    struct Disk { QString name, model; bool removable = false; quint64 read = 0, wrote = 0; QList<double> rh, wh; };

    void tick();
    void list();
    void readCpu();
    void readMemory();
    void readGpus();
    void readDisks();
    void readNetwork();
    void findGpus();
    void readApps();
    App appFor(const Proc &p) const;
    static void push(QList<double> &h, double v);
    static QVariantList asList(const QList<double> &h);

    QTimer m_tick, m_list;
    QVariantMap m_cpu, m_memory, m_network;
    QVariantList m_gpus, m_disks, m_programs, m_background, m_others;
    int m_uptime = 0;

    QList<quint64> m_cpuBusy, m_cpuAll;      // [0] is the whole processor, then each core
    QList<double> m_cpuHistory, m_memHistory, m_downHistory, m_upHistory;
    QString m_cpuName, m_cpuTemp;
    quint64 m_rx = 0, m_tx = 0;
    qint64 m_netAt = 0, m_diskAt = 0;
    QList<GpuCard> m_cards;
    QHash<QString, Disk> m_diskState;
    QProcess m_nvidia;
    QHash<QString, QVariantMap> m_nvidiaNow;  // by PCI address

    QHash<QString, App> m_apps;               // what a program is called, by the command it runs
    QSet<QString> m_named;                    // commands whose entry is named after them
    QHash<int, quint64> m_lastTicks;          // per process, from the last listing
    qint64 m_listAt = 0, m_appsAt = 0;
    QHash<int, QList<int>> m_groups;          // a program's first process, and everything under it
    uint m_me = 0;
    long m_hz = 100;
    int m_cores = 1;
    qint64 m_page = 4096;
};
