// Exercises the real engine on real files, checking the disk after every step.
#include "../src/engine.h"
#include "../src/foldermodel.h"
#include <QApplication>
#include <QClipboard>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QMimeData>
#include <QTextStream>
#include <functional>

static int failures = 0;
static QTextStream out(stdout);
static void check(const char *what, bool ok) { out << (ok ? "ok    " : "FAIL  ") << what << Qt::endl; if (!ok) ++failures; }
static bool until(const std::function<bool()> &done, int ms = 6000) {
    QElapsedTimer t; t.start();
    while (t.elapsed() < ms) { QCoreApplication::processEvents(QEventLoop::AllEvents, 50); if (done()) return true; }
    return false;
}
static void settle(Engine &e) { until([&] { return e.jobs().isEmpty(); }); until([] { return false; }, 250); }
static void put(const QString &p, const QByteArray &d) { QFile f(p); f.open(QIODevice::WriteOnly); f.write(d); }
static QByteArray get(const QString &p) { QFile f(p); f.open(QIODevice::ReadOnly); return f.readAll(); }
static QUrl U(const QString &p) { return QUrl::fromLocalFile(p); }

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    const QString d = QDir::homePath() + "/toadstool-test";
    QDir(d).removeRecursively();
    QDir().mkpath(d + "/A/inner"); QDir().mkpath(d + "/B");
    put(d + "/one.txt", "one"); put(d + "/A/one.txt", "older");
    Engine e;
    auto has = [&](const QString &rel) { return QFileInfo::exists(d + '/' + rel); };
    auto entries = [&] { return QDir(QDir::homePath()).entryList({"toadstool-test*"}).size(); };

    e.newFolder(U(d)); settle(e);              check("new folder", has("New folder"));
    e.newFolder(U(d + "/")); settle(e);        check("second new folder, trailing slash", QDir(d).entryList({"New folder*"}).size() == 2);
    check("rename accepted", e.rename(U(d + "/New folder"), "Renamed here")); settle(e);
    check("renamed in place", has("Renamed here") && !has("New folder"));
    check("nothing leaked into the parent", entries() == 1);
    e.rename(U(d + "/Renamed here/"), "Again"); settle(e);  check("rename with trailing slash", has("Again") && entries() == 1);
    e.rename(U(d + "/one.txt"), "50% #1 ? ok.txt"); settle(e); check("special characters", has("50% #1 ? ok.txt"));
    e.rename(U(d + "/50% #1 ? ok.txt"), "one.txt"); settle(e); check("and back", has("one.txt"));
    check("slash refused", !e.rename(U(d + "/one.txt"), "a/b")); check("slash asks", !e.question().isEmpty()); e.answer("ok");
    check("dot-dot refused", !e.rename(U(d + "/one.txt"), "..")); e.answer("ok");
    put(d + "/two.txt", "two");
    check("existing name refused", !e.rename(U(d + "/one.txt"), "two.txt")); e.answer("ok"); check("both survive", get(d + "/one.txt") == "one" && get(d + "/two.txt") == "two");

    auto copyTo = [&](const QString &src, const QString &dst) { e.drop({U(src)}, U(dst), true); };
    copyTo(d + "/one.txt", d + "/A"); check("conflict asks", until([&] { return !e.question().isEmpty(); }));
    check("conflict names the file", e.question().value("title").toString().contains("one.txt"));
    e.answer("both"); settle(e); check("keep both", get(d + "/A/one.txt") == "older" && QDir(d + "/A").entryList({"one*.txt"}).size() == 2);
    copyTo(d + "/one.txt", d + "/A"); until([&] { return !e.question().isEmpty(); }); e.answer("skip"); settle(e); check("skip keeps old", get(d + "/A/one.txt") == "older");
    copyTo(d + "/one.txt", d + "/A"); until([&] { return !e.question().isEmpty(); }); e.answer("cancel"); settle(e); check("stop keeps old", get(d + "/A/one.txt") == "older" && e.question().isEmpty());
    copyTo(d + "/one.txt", d + "/A"); until([&] { return !e.question().isEmpty(); }); e.answer("replace"); settle(e); check("replace", get(d + "/A/one.txt") == "one" && has("one.txt"));

    e.drop({U(d + "/two.txt")}, U(d + "/B"), false); settle(e); check("move", has("B/two.txt") && !has("two.txt"));
    e.undo(); settle(e); check("undo move", !has("B/two.txt") && has("two.txt"));
    e.drop({U(d + "/A")}, U(d + "/A/inner"), false); settle(e); check("folder into itself refused", has("A/inner") && !has("A/inner/A"));
    e.drop({U(d + "/two.txt")}, U(d), false); settle(e); check("drop in place does nothing", get(d + "/two.txt") == "two" && QDir(d).entryList({"two*"}).size() == 1);

    e.copyToClipboard({U(d + "/two.txt")}, false); e.paste(U(d + "/B")); settle(e); check("copy and paste", has("B/two.txt") && has("two.txt"));
    e.copyToClipboard({U(d + "/B/two.txt")}, true); e.paste(U(d + "/A")); settle(e); check("cut and paste", has("A/two.txt") && !has("B/two.txt"));
    check("cut pastes once", !e.canPaste());

    e.trash({U(d + "/two.txt")}); settle(e); check("trash", !has("two.txt"));
    e.undo(); settle(e); check("undo trash", get(d + "/two.txt") == "two");
    e.trash({U(d + "/two.txt")}); settle(e);
    FolderModel t; t.setUrl(QUrl("trash:/")); until([&] { return t.count() > 0; });
    QUrl found; for (int i = 0; i < t.count(); ++i) if (t.data(t.index(i, 0), FolderModel::NameRole).toString() == "two.txt") found = t.urlAt(i);
    check("listed in trash", !found.isEmpty());
    e.putBack({found}); settle(e); check("put back", get(d + "/two.txt") == "two");
    e.deleteForever({U(d + "/two.txt")}); e.answer("cancel"); settle(e); check("delete, then keep", has("two.txt"));
    e.deleteForever({U(d + "/two.txt")}); e.answer("yes"); settle(e); check("delete for good", !has("two.txt"));

    FolderModel m; m.setUrl(U(d)); until([&] { return !m.loading() && m.count() > 0; });
    check("folders sort first", m.isDirAt(0));
    put(d + "/live.txt", "x"); check("new files appear by themselves", until([&] { return m.rowOf(U(d + "/live.txt")) >= 0; }));
    m.selectAll(); check("select all", m.selectedCount() == m.count());
    QFile::remove(d + "/live.txt"); check("vanished files leave the selection", until([&] { return m.rowOf(U(d + "/live.txt")) < 0 && m.selectedCount() == m.count(); }));
    m.setQuery("one"); check("find", m.count() == 1);
    QDir(d).removeRecursively();
    out << (failures ? "FAILED " : "ALL PASSED ") << failures << Qt::endl;
    return failures ? 1 : 0;
}
