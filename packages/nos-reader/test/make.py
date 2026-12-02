#!/usr/bin/env python3
"""Writes the PDFs the tests read: plain objects, no libraries."""
import sys

def pdf(path, pages, outline=(), links=()):
    """pages: (width, height, [(x, y, size, text)]). links: (page, rect, target page or url)."""
    objs = [None, None, b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    kids, n = [], len(pages)
    page_no = lambda i: 4 + i * 2
    for i, (w, h, lines) in enumerate(pages):
        s = b"0.2 0.5 0.8 rg 40 40 80 30 re f 0 g\n" + b"".join(b"BT /F1 %d Tf %d %d Td (%s) Tj ET\n" % (z, x, y, t.encode("latin1")) for x, y, z, t in lines)
        an = b""
        for p, r, to in links:
            if p == i:
                act = b"/Dest [%d 0 R /XYZ 0 %d 0]" % (page_no(to), pages[to][1]) if isinstance(to, int) else b"/A << /S /URI /URI (%s) >>" % to.encode()
                an += b"<< /Type /Annot /Subtype /Link /Rect [%d %d %d %d] /Border [0 0 0] %s >> " % (*r, act)
        objs.append(b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %d %d] /Resources << /Font << /F1 3 0 R >> >> /Contents %d 0 R /Annots [%s] >>" % (w, h, page_no(i) + 1, an))
        objs.append(b"<< /Length %d >>\nstream\n%s\nendstream" % (len(s), s))
        kids.append(b"%d 0 R" % page_no(i))
    first = 4 + n * 2
    if outline:
        for i, (t, p) in enumerate(outline):
            nx = b"/Next %d 0 R" % (first + 2 + i) if i + 1 < len(outline) else b""
            pv = b"/Prev %d 0 R" % (first + i) if i else b""
            objs.append(None)
            objs[-1] = b"<< /Title (%s) /Parent %d 0 R %s %s /Dest [%d 0 R /Fit] >>" % (t.encode("latin1"), first, nx, pv, page_no(p))
        objs.insert(first - 1, b"<< /Type /Outlines /First %d 0 R /Last %d 0 R /Count %d >>" % (first + 1, first + len(outline), len(outline)))
    objs[0] = b"<< /Type /Catalog /Pages 2 0 R %s >>" % (b"/Outlines %d 0 R" % first if outline else b"")
    objs[1] = b"<< /Type /Pages /Count %d /Kids [%s] >>" % (n, b" ".join(kids))
    out, at = b"%PDF-1.4\n", []
    for i, o in enumerate(objs):
        at.append(len(out))
        out += b"%d 0 obj\n%s\nendobj\n" % (i + 1, o)
    x = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1) + b"".join(b"%010d 00000 n \n" % a for a in at)
    out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, x)
    open(path, "wb").write(out)

d = sys.argv[1]
text = lambda i: [(72, 700, 30, f"Chapter {i + 1}"), (72, 650, 14, "The quick brown fox jumps over the lazy dog."), (72, 630, 14, f"Second line on page {i + 1}, with a needle in it." if i % 5 == 2 else "Second line."), (72, 560, 14, "Go to page four"), (72, 540, 14, "nos.invalid")]
pages = [(612, 792, text(i)) if i != 3 else (792, 612, [(72, 500, 30, "A wide page"), (72, 450, 14, "Sideways words.")]) for i in range(40)]
pdf(f"{d}/book.pdf", pages, [(f"Chapter {i + 1}", i) for i in range(40) if i % 4 == 0], [(0, (70, 555, 200, 575), 3), (0, (70, 535, 160, 555), "https://nos.invalid/page?a=1"), (1, (70, 535, 160, 555), "file:///etc/passwd")])
pdf(f"{d}/one.pdf", [(200, 200, [(20, 100, 20, "Tiny")])])
pdf(f"{d}/long.pdf", [(612, 792, [(72, 700, 12, f"page {i}")]) for i in range(1500)])
open(f"{d}/broken.pdf", "wb").write(open(f"{d}/book.pdf", "rb").read()[:3000])
open(f"{d}/not.pdf", "w").write("hello")
