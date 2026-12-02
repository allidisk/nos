// Reads the PDFs made by make.py: pages, words, links, finding, drawing, locks and damage.
#include "book.h"
#include "pages.h"
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QGuiApplication>
#include <cstdio>

static int bad = 0;
#define CHECK(x) do { if (!(x)) { ++bad; std::printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)

static void wait(Book &b) { QElapsedTimer t; t.start(); while (b.searching() && t.elapsed() < 8000) QGuiApplication::processEvents(QEventLoop::AllEvents, 50); }

int main(int argc, char **argv) {
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    const QString d = QString::fromLocal8Bit(argv[1]) + QLatin1Char('/');
    Book b;
    CHECK(b.load(d + "book.pdf").isEmpty() && b.isOpen() && b.count() == 40 && b.outline().size() == 10);
    CHECK(b.outline()[1].toMap()["page"] == 4 && b.sizes()[3].toSizeF() == QSizeF(792, 612));
    // Words
    const QVariantMap all = b.choose(0, 0, -1, 0, 1e6);
    CHECK(all["text"].toString().startsWith("Chapter 1\nThe quick brown fox jumps over the lazy dog.\nSecond line."));
    const QVariantMap w = b.word(0, 110, 792 - 654);
    const QVariantMap fox = b.choose(0, w["x0"].toDouble(), w["y0"].toDouble(), w["x1"].toDouble(), w["y1"].toDouble());
    std::printf("word: %s\n", qPrintable(fox["text"].toString()));
    CHECK(fox["text"].toString() == "quick" && fox["rects"].toList().size() == 1);
    CHECK(b.choose(0, w["x1"].toDouble(), w["y1"].toDouble(), w["x0"].toDouble(), w["y0"].toDouble())["text"].toString() == "quick");   // dragged backwards
    CHECK(b.overText(0, 110, 792 - 654) && !b.overText(0, 500, 400));
    CHECK(b.choose(99, 0, 0, 1, 1)["text"].toString().isEmpty());
    // Links: inside, to the web, and never to a file
    const QVariantList l = b.links(0);
    CHECK(l.size() == 2 && l[0].toMap()["page"] == 3 && l[1].toMap()["url"] == "https://nos.invalid/page?a=1");
    CHECK(b.links(1).isEmpty() && b.links(-1).isEmpty() && b.links(4000).isEmpty());
    // Finding
    b.search("NEEDLE", false);
    wait(b);
    CHECK(b.hits().size() == 8 && b.hits()[0].toMap()["page"] == 2);
    b.search("NEEDLE", true);
    wait(b);
    CHECK(b.hits().isEmpty());
    b.search("fox", false);
    b.search("sideways", false);      // the first is dropped
    wait(b);
    CHECK(b.hits().size() == 1 && b.hits()[0].toMap()["page"] == 3);
    b.search("", false);
    CHECK(!b.searching() && b.hits().isEmpty());
    // Drawing
    auto doc = Poppler::Document::load(d + "book.pdf");
    std::atomic_bool stop = false;
    const QImage i = Pages::draw(doc->page(0).get(), QSize(612, 792), 0, false, &stop);
    CHECK(i.size() == QSize(612, 792) && i.pixelColor(300, 300) == QColor(Qt::white) && i.pixelColor(80, 792 - 55).blue() > 150);
    const QImage n = Pages::draw(doc->page(0).get(), QSize(612, 792), 0, true, &stop);
    CHECK(n.pixelColor(300, 300).lightness() < 60 && n.pixelColor(80, 792 - 55).blue() > n.pixelColor(80, 792 - 55).red());
    const QImage t = Pages::draw(doc->page(0).get(), QSize(792, 612), 1, false, &stop);
    CHECK(t.size() == QSize(792, 612) && t.pixelColor(55, 80).blue() > 150 && t.pixelColor(55, 80).red() < 120);
    CHECK(Pages::draw(doc->page(0).get(), QSize(90000, 90000), 0, false, &stop).height() <= 5001);
    stop = true;
    CHECK(Pages::draw(doc->page(0).get(), QSize(612, 792), 0, false, &stop).isNull());
    // Where one stopped
    b.setPlace({{"page", 7}, {"part", 0.5}});
    CHECK(b.load(d + "one.pdf").isEmpty() && b.count() == 1 && b.place().isEmpty());
    CHECK(b.load(d + "book.pdf").isEmpty() && b.place()["page"] == 7);
    // Changed underneath
    int again = 0;
    QObject::connect(&b, &Book::reloaded, [&again] { ++again; });
    QFile::remove(d + "copy.pdf");
    QFile::copy(d + "book.pdf", d + "copy.pdf");
    CHECK(b.load(d + "copy.pdf").isEmpty() && b.count() == 40);
    { QFile f(d + "copy.pdf"); QFile o(d + "one.pdf"); CHECK(o.open(QIODevice::ReadOnly) && f.open(QIODevice::WriteOnly)); f.write(o.readAll()); }
    for (QElapsedTimer x = [] { QElapsedTimer t; t.start(); return t; }(); !again && x.elapsed() < 4000;) QGuiApplication::processEvents(QEventLoop::AllEvents, 50);
    CHECK(again == 1 && b.count() == 1);
    // Not for us
    CHECK(!b.load(d + "not.pdf").isEmpty() && b.isOpen() && b.name() == "copy.pdf");
    CHECK(!b.load(d + "nothere.pdf").isEmpty() && !b.load(d).isEmpty());
    std::printf("broken: %s, %d pages\n", qPrintable(b.load(d + "broken.pdf")), b.count());
    // Locked
    CHECK(b.load(d + "locked.pdf").isEmpty() && b.locked() && !b.isOpen() && b.count() == 0 && b.links(0).isEmpty());
    CHECK(!b.unlock("wrong") && b.locked());
    CHECK(b.unlock("secret") && b.isOpen() && b.count() == 40);
    b.search("needle", false);
    wait(b);
    CHECK(b.hits().size() == 8);
    QElapsedTimer e;
    e.start();
    CHECK(b.load(d + "long.pdf").isEmpty() && b.count() == 1500);
    std::printf("1500 pages opened in %lld ms\n", e.elapsed());
    std::printf("%d failed\n", bad);
    return bad ? 1 : 0;
}
