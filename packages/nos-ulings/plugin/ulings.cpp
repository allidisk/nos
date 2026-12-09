// Nos.Ulings: the parts every program needs to show Ulings.
//   UlingShape  a smooth body shape, made here (round to boxy, tapered, pointed, pinched)
//   UlingSkin   a picture drawn from SVG and wrapped onto a shape: colors, pattern and face
//   Ulings      the saved collection in ~/.local/share/nos/ulings (read by anyone, changed by Uling Studio)
#include <QBuffer>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileSystemWatcher>
#include <QFileInfo>
#include <QJsonArray>
#include <QMatrix4x4>
#include <QQmlListReference>
#include <QtQuick3D/QQuick3DObject>
#include <functional>
#include <QImage>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QQmlEngine>
#include <QQmlExtensionPlugin>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QStandardPaths>
#include <QSvgRenderer>
#include <QTimer>
#include <QUuid>
#include <QVector3D>
#include <QtQuick3D/QQuick3DGeometry>
#include <QtQuick3D/QQuick3DTextureData>
#include <cmath>
#include <unistd.h>

// ---------- A smooth shape: a superellipsoid, then squeezed. UVs wrap around it with the front (+z) in the middle.
class UlingShape : public QQuick3DGeometry {
    Q_OBJECT
    Q_PROPERTY(QVector3D size READ size WRITE setSize NOTIFY shapeChanged)   // width, height, depth
    Q_PROPERTY(double round READ round WRITE setRound NOTIFY shapeChanged)    // 1 a ball, 0 nearly a box
    Q_PROPERTY(double taper READ taper WRITE setTaper NOTIFY shapeChanged)    // above 0 wider at the top, below 0 wider at the bottom
    Q_PROPERTY(double point READ point WRITE setPoint NOTIFY shapeChanged)    // draws the top in to a soft point
    Q_PROPERTY(double pinch READ pinch WRITE setPinch NOTIFY shapeChanged)    // a waist in the middle
    Q_PROPERTY(double flat READ flat WRITE setFlat NOTIFY shapeChanged)       // flattens the bottom so it stands
    Q_PROPERTY(int detail READ detail WRITE setDetail NOTIFY shapeChanged)
    Q_PROPERTY(double aspect READ aspect NOTIFY shapeChanged)  // how to stretch a picture drawn on it so circles stay round
public:
    UlingShape() { rebuild(); }
    QVector3D size() const { return m_size; }
    void setSize(const QVector3D &v) { if (v != m_size) { m_size = v; changed(); } }
    double round() const { return m_round; }
    void setRound(double v) { if (v != m_round) { m_round = v; changed(); } }
    double taper() const { return m_taper; }
    void setTaper(double v) { if (v != m_taper) { m_taper = v; changed(); } }
    double point() const { return m_point; }
    void setPoint(double v) { if (v != m_point) { m_point = v; changed(); } }
    double pinch() const { return m_pinch; }
    void setPinch(double v) { if (v != m_pinch) { m_pinch = v; changed(); } }
    double flat() const { return m_flat; }
    void setFlat(double v) { if (v != m_flat) { m_flat = v; changed(); } }
    double aspect() const { return m_aspect; }
    int detail() const { return m_detail; }
    void setDetail(int v) { v = qBound(8, v, 128); if (v != m_detail) { m_detail = v; changed(); } }
    // How wide the shape is at a height (-1 bottom to 1 top), as a share of its full width. For placing parts on it.
    Q_INVOKABLE double widthAt(double t) const { t = qBound(-1.0, t, 1.0); return squeeze(t) * profile(std::asin(spow(t, 1 / e()))); }
    // The height (-1 to 1) where the top surface is a given share of the full width out from the middle.
    Q_INVOKABLE double topAt(double out) const { for (double t = 1; t > -1; t -= 0.005) if (widthAt(t) >= out) return t; return 0; }
Q_SIGNALS:
    void shapeChanged();
private:
    static double spow(double v, double e) { return std::copysign(std::pow(std::abs(v), e), v); }
    double e() const { return 0.22 + 0.78 * qBound(0.0, m_round, 1.0); }
    double profile(double lat) const { return std::pow(std::abs(std::cos(lat)), e()); }
    double squeeze(double t) const {
        double s = 1 + m_taper * t;
        if (t > 0) s *= 1 - m_point * t * t;
        s *= 1 - m_pinch * std::exp(-t * t * 9);
        return qMax(0.02, s);
    }
    void changed() { rebuild(); Q_EMIT shapeChanged(); }
    void rebuild() {
        const int rows = m_detail, cols = m_detail * 2;
        const double ex = e();
        QList<QVector3D> pos, nor;
        QList<QVector2D> uv;
        for (int i = 0; i <= rows; ++i) {
            const double v = double(i) / rows, lat = (v - 0.5) * M_PI;
            double y = spow(std::sin(lat), ex);
            const double r = std::pow(std::abs(std::cos(lat)), ex);
            const double s = squeeze(y);
            y = qMax(y, -1 + 0.35 * m_flat); // cut flat underneath, to stand on
            for (int j = 0; j <= cols; ++j) {
                const double u = double(j) / cols, lon = (u - 0.5) * 2 * M_PI + M_PI / 2;
                const double x = r * spow(std::cos(lon), ex) * s, z = r * spow(std::sin(lon), ex) * s;
                pos << QVector3D(x * m_size.x() / 2, y * m_size.y() / 2, z * m_size.z() / 2);
                uv << QVector2D(u, v);
                nor << QVector3D();
            }
        }
        const int w = cols + 1;
        // Lay the skin by distance over the surface, not by angle, so pictures keep their shape on boxy bodies too:
        // across, by the way round each ring; up, by the way up each line from bottom to top.
        for (int i = 0; i <= rows; ++i) {
            QList<double> run{0};
            for (int j = 1; j <= cols; ++j) run << run.last() + (pos[i * w + j] - pos[i * w + j - 1]).length();
            if (run.last() > 1e-6) for (int j = 0; j <= cols; ++j) uv[i * w + j].setX(run[j] / run.last());
        }
        for (int j = 0; j <= cols; ++j) {
            QList<double> run{0};
            for (int i = 1; i <= rows; ++i) run << run.last() + (pos[i * w + j] - pos[(i - 1) * w + j]).length();
            if (run.last() > 1e-6) for (int i = 0; i <= rows; ++i) uv[i * w + j].setY(run[i] / run.last());
        }
        // How much taller than wide one picture unit is on the surface, at the front: the way round the middle
        // against twice the way up the front (the picture is twice as wide as tall).
        {
            double round = 0, up = 0;
            const int mid = rows / 2, front = cols / 2;
            for (int j = 1; j <= cols; ++j) round += (pos[mid * w + j] - pos[mid * w + j - 1]).length();
            for (int i = 1; i <= rows; ++i) up += (pos[i * w + front] - pos[(i - 1) * w + front]).length();
            m_aspect = up > 0 ? round / (2 * up) : 1;
        }
        QList<quint32> idx;
        for (int i = 0; i < rows; ++i)
            for (int j = 0; j < cols; ++j) {
                const quint32 a = i * w + j, b = a + 1, c = a + w, d = c + 1;
                idx << a << c << b << b << c << d;
            }
        for (qsizetype k = 0; k + 2 < idx.size(); k += 3) {
            const QVector3D n = QVector3D::crossProduct(pos[idx[k + 1]] - pos[idx[k]], pos[idx[k + 2]] - pos[idx[k]]);
            for (int m = 0; m < 3; ++m) nor[idx[k + m]] += n;
        }
        for (int i = 0; i <= rows; ++i) { // the seam at the back: both edges share one normal
            QVector3D n = nor[i * w] + nor[i * w + cols];
            nor[i * w] = nor[i * w + cols] = n;
        }
        for (int end : {0, rows}) { // the poles: one normal for the whole ring
            QVector3D n;
            for (int j = 0; j <= cols; ++j) n += nor[end * w + j];
            if (n.isNull()) n = QVector3D(0, end ? 1 : -1, 0);
            for (int j = 0; j <= cols; ++j) nor[end * w + j] = n;
        }
        QByteArray vb(pos.size() * 8 * sizeof(float), Qt::Uninitialized);
        float *p = reinterpret_cast<float *>(vb.data());
        QVector3D lo(1e9, 1e9, 1e9), hi(-1e9, -1e9, -1e9);
        for (qsizetype k = 0; k < pos.size(); ++k) {
            const QVector3D n = nor[k].normalized();
            *p++ = pos[k].x(); *p++ = pos[k].y(); *p++ = pos[k].z();
            *p++ = n.x(); *p++ = n.y(); *p++ = n.z();
            *p++ = uv[k].x(); *p++ = uv[k].y();
            for (int a = 0; a < 3; ++a) { lo[a] = qMin(lo[a], pos[k][a]); hi[a] = qMax(hi[a], pos[k][a]); }
        }
        QByteArray ib(reinterpret_cast<const char *>(idx.constData()), idx.size() * sizeof(quint32));
        clear();
        setStride(8 * sizeof(float));
        setPrimitiveType(PrimitiveType::Triangles);
        addAttribute(Attribute::PositionSemantic, 0, Attribute::F32Type);
        addAttribute(Attribute::NormalSemantic, 3 * sizeof(float), Attribute::F32Type);
        addAttribute(Attribute::TexCoord0Semantic, 6 * sizeof(float), Attribute::F32Type);
        addAttribute(Attribute::IndexSemantic, 0, Attribute::U32Type);
        setVertexData(vb);
        setIndexData(ib);
        setBounds(lo, hi);
        update();
    }
    QVector3D m_size{100, 100, 100};
    double m_round = 1, m_taper = 0, m_point = 0, m_pinch = 0, m_flat = 0, m_aspect = 1;
    int m_detail = 48;
};

// ---------- A drawn skin: SVG in, texture out. The SVG's own size sets the shape of the picture.
class UlingSkin : public QQuick3DTextureData {
    Q_OBJECT
    Q_PROPERTY(QString svg READ svg WRITE setSvg NOTIFY svgChanged)
    Q_PROPERTY(int pixels READ pixels WRITE setPixels NOTIFY svgChanged) // width of the picture made
public:
    QString svg() const { return m_svg; }
    void setSvg(const QString &s) { if (s != m_svg) { m_svg = s; schedule(); Q_EMIT svgChanged(); } }
    int pixels() const { return m_pixels; }
    void setPixels(int p) { if (p != m_pixels) { m_pixels = qBound(16, p, 4096); schedule(); Q_EMIT svgChanged(); } }
Q_SIGNALS:
    void svgChanged();
private:
    // Many properties change together while a Uling is set up; draw once after they settle.
    void schedule() { if (!m_pending) { m_pending = true; QTimer::singleShot(0, this, [this] { m_pending = false; draw(); }); } }
    void draw() {
        QSvgRenderer r(m_svg.toUtf8());
        if (!r.isValid()) return;
        const QSizeF vb = r.viewBoxF().size();
        // The height steps by one row on every other redraw: a new size makes Qt Quick 3D build a fresh texture.
        // Redrawn at the same size, it only replaces the full-size level and small views keep showing the old
        // picture from the stale mipmaps (pictures taken in Uling Studio came out with the old face).
        m_flip = !m_flip;
        const QSize px(m_pixels, qMax(1, int(m_pixels * vb.height() / qMax(1.0, vb.width()))) + (m_flip ? 1 : 0));
        QImage img(px, QImage::Format_RGBA8888_Premultiplied);
        img.fill(Qt::transparent);
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing);
        r.render(&p);
        p.end();
        img = img.convertToFormat(QImage::Format_RGBA8888).mirrored(); // textures start at the bottom row
        setSize(px);
        setFormat(Format::RGBA8);
        setHasTransparency(true);
        setTextureData(QByteArray(reinterpret_cast<const char *>(img.constBits()), img.sizeInBytes()));
    }
    QString m_svg;
    int m_pixels = 1024;
    bool m_pending = false;
    bool m_flip = false;
};

// ---------- The collection
class Ulings : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)   // every saved Uling, oldest first
    Q_PROPERTY(QString me READ me NOTIFY changed)            // the id of the one that is "me", or empty
    Q_PROPERTY(QString folder READ folder CONSTANT)
    Q_PROPERTY(int revision READ revision NOTIFY changed)    // goes up whenever anything changes, pictures too
public:
    Ulings() {
        m_dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/nos/ulings");
        QDir().mkpath(m_dir);
        m_watch.addPath(m_dir);
        // Another program (Uling Studio) saving: read again, once the writes settle.
        m_settle.setSingleShot(true);
        m_settle.setInterval(150);
        connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
        connect(&m_settle, &QTimer::timeout, this, &Ulings::load);
        load();
    }
    QVariantList list() const { return m_list; }
    QString me() const { return m_me; }
    QString folder() const { return m_dir; }
    int revision() const { return m_rev; }

    Q_INVOKABLE QVariantMap get(const QString &id) const {
        for (const QVariant &v : m_list) if (v.toMap().value("id") == id) return v.toMap();
        return {};
    }
    // The picture of a Uling (a file URL that changes when the picture does), or empty if it has none yet.
    Q_INVOKABLE QString picture(const QString &id) const {
        const QString f = picturePath(id);
        return QFile::exists(f) ? QStringLiteral("file://") + f + QStringLiteral("?") + QString::number(m_rev) : QString();
    }
    Q_INVOKABLE QString picturePath(const QString &id) const { return m_dir + '/' + clean(id) + QStringLiteral(".png"); }

    // Changes. Only Uling Studio calls these; other programs only read.
    Q_INVOKABLE QString save(QVariantMap u) {
        if (clean(u.value("id").toString()).isEmpty()) u["id"] = QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);
        if (!u.contains("made")) u["made"] = QDateTime::currentSecsSinceEpoch();
        u["version"] = 1;
        QSaveFile f(m_dir + '/' + clean(u["id"].toString()) + QStringLiteral(".json"));
        if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(QJsonObject::fromVariantMap(u)).toJson()); f.commit(); }
        if (m_me.isEmpty()) setMe(u["id"].toString());
        load();
        return u["id"].toString();
    }
    Q_INVOKABLE void remove(const QString &id) {
        QFile::remove(m_dir + '/' + clean(id) + QStringLiteral(".json"));
        QFile::remove(picturePath(id));
        if (id == m_me) setMe(m_list.size() > 1 ? (m_list[0].toMap()["id"] == id ? m_list[1] : m_list[0]).toMap()["id"].toString() : QString());
        load();
    }
    Q_INVOKABLE void setMe(const QString &id) {
        QSaveFile f(m_dir + QStringLiteral("/me"));
        if (f.open(QIODevice::WriteOnly)) { f.write(clean(id).toUtf8()); f.commit(); }
        load();
        publishMe();
    }
    // Write a Uling as a glTF binary (.glb) that game engines and 3D programs can open: every visible part with its
    // place, color and roughness, and the body's skin (colors, pattern, face) as an embedded picture. Pass the Uling
    // item itself (UlingView.figure), standing still. Sizes are in metres: a Uling is about 1.2 m tall.
    Q_INVOKABLE bool exportModel(QObject *uling, const QString &file) const {
        auto *root = qobject_cast<QQuick3DObject *>(uling);
        if (!root) return false;
        const QMatrix4x4 toRoot = root->property("sceneTransform").value<QMatrix4x4>().inverted();
        QByteArray bin;
        QJsonArray nodes, meshes, materials, accessors, views, images, textures, kids;
        auto pad = [&bin] { while (bin.size() % 4) bin.append('\0'); };
        auto view = [&](const QByteArray &bytes, int target) {
            pad();
            QJsonObject v{{"buffer", 0}, {"byteOffset", int(bin.size())}, {"byteLength", int(bytes.size())}};
            if (target) v["target"] = target;
            bin.append(bytes);
            views.append(v);
            return int(views.size() - 1);
        };
        std::function<void(QQuick3DObject *)> walk = [&](QQuick3DObject *o) {
            if (o != root && !o->property("visible").toBool()) return;
            auto *geo = qobject_cast<QQuick3DGeometry *>(o->property("geometry").value<QObject *>());
            if (geo && geo->stride() == 8 * int(sizeof(float)) && !geo->indexData().isEmpty()) {
                // Split the interleaved vertices (position, normal, uv) into three accessors.
                const QByteArray vd = geo->vertexData();
                const int count = int(vd.size() / geo->stride());
                const float *f = reinterpret_cast<const float *>(vd.constData());
                QByteArray pos, nor, uv;
                QVector3D lo(1e9f, 1e9f, 1e9f), hi(-1e9f, -1e9f, -1e9f);
                for (int i = 0; i < count; ++i) {
                    const float *v = f + i * 8;
                    pos.append(reinterpret_cast<const char *>(v), 12);
                    nor.append(reinterpret_cast<const char *>(v + 3), 12);
                    uv.append(reinterpret_cast<const char *>(v + 6), 8);
                    for (int k = 0; k < 3; ++k) { lo[k] = qMin(lo[k], v[k]); hi[k] = qMax(hi[k], v[k]); }
                }
                const QByteArray id = geo->indexData();
                const int a = int(accessors.size());
                accessors.append(QJsonObject{{"bufferView", view(pos, 34962)}, {"componentType", 5126}, {"count", count}, {"type", "VEC3"},
                                             {"min", QJsonArray{lo.x(), lo.y(), lo.z()}}, {"max", QJsonArray{hi.x(), hi.y(), hi.z()}}});
                accessors.append(QJsonObject{{"bufferView", view(nor, 34962)}, {"componentType", 5126}, {"count", count}, {"type", "VEC3"}});
                accessors.append(QJsonObject{{"bufferView", view(uv, 34962)}, {"componentType", 5126}, {"count", count}, {"type", "VEC2"}});
                accessors.append(QJsonObject{{"bufferView", view(id, 34963)}, {"componentType", 5125}, {"count", int(id.size() / 4)}, {"type", "SCALAR"}});

                // The material: its color, or the drawn skin.
                QJsonObject pbr{{"metallicFactor", 0.0}};
                QQmlListReference mats(o, "materials");
                QObject *m = mats.isValid() && mats.count() > 0 ? mats.at(0) : nullptr;
                if (m) {
                    const QColor c = m->property("baseColor").value<QColor>();
                    pbr["baseColorFactor"] = QJsonArray{c.redF(), c.greenF(), c.blueF(), c.alphaF()};
                    pbr["roughnessFactor"] = m->property("roughness").toDouble();
                    QObject *tex = m->property("baseColorMap").value<QObject *>();
                    auto *td = tex ? qobject_cast<QQuick3DTextureData *>(tex->property("textureData").value<QObject *>()) : nullptr;
                    if (td && td->format() == QQuick3DTextureData::RGBA8 && !td->textureData().isEmpty()) {
                        // The rows are stored bottom first, as Qt Quick 3D reads them; glTF reads its pictures top first and
                        // its texture coordinates from the top, so the two flips cancel and the coordinates stay as they are.
                        const QByteArray px = td->textureData();
                        const QImage img(reinterpret_cast<const uchar *>(px.constData()), td->size().width(), td->size().height(), QImage::Format_RGBA8888);
                        QByteArray png;
                        QBuffer b(&png);
                        b.open(QIODevice::WriteOnly);
                        img.save(&b, "PNG");
                        images.append(QJsonObject{{"bufferView", view(png, 0)}, {"mimeType", "image/png"}});
                        textures.append(QJsonObject{{"source", int(images.size() - 1)}});
                        pbr["baseColorTexture"] = QJsonObject{{"index", int(textures.size() - 1)}};
                        pbr["baseColorFactor"] = QJsonArray{1, 1, 1, 1};
                    }
                }
                materials.append(QJsonObject{{"pbrMetallicRoughness", pbr}});
                QJsonObject prim;
                prim["attributes"] = QJsonObject{{"POSITION", a}, {"NORMAL", a + 1}, {"TEXCOORD_0", a + 2}};
                prim["indices"] = a + 3;
                prim["material"] = int(materials.size() - 1);
                QJsonObject mesh;
                mesh["primitives"] = QJsonArray{prim};
                meshes.append(mesh);
                const QMatrix4x4 t = toRoot * o->property("sceneTransform").value<QMatrix4x4>();
                QJsonArray mx;
                for (int i = 0; i < 16; ++i) mx.append(double(t.constData()[i]));  // column by column, as glTF wants
                nodes.append(QJsonObject{{"mesh", int(meshes.size() - 1)}, {"matrix", mx}});
                kids.append(int(nodes.size() - 1));
            }
            for (QQuick3DObject *c : o->childItems()) walk(c);
        };
        walk(root);
        if (meshes.isEmpty()) return false;
        // One node on top holds the rest, turning centimetres into metres.
        nodes.append(QJsonObject{{"name", root->property("uling").toMap().value("name").toString()}, {"scale", QJsonArray{0.01, 0.01, 0.01}}, {"children", kids}});
        pad();
        QJsonObject gltf{{"asset", QJsonObject{{"version", "2.0"}, {"generator", "nOS Ulings"}}},
                         {"scene", 0}, {"scenes", QJsonArray{QJsonObject{{"nodes", QJsonArray{int(nodes.size() - 1)}}}}},
                         {"nodes", nodes}, {"meshes", meshes}, {"materials", materials}, {"accessors", accessors},
                         {"bufferViews", views}, {"buffers", QJsonArray{QJsonObject{{"byteLength", int(bin.size())}}}}};
        if (!images.isEmpty()) { gltf["images"] = images; gltf["textures"] = textures; }
        QByteArray json = QJsonDocument(gltf).toJson(QJsonDocument::Compact);
        while (json.size() % 4) json.append(' ');
        auto u32 = [](QByteArray &to, quint32 v) { for (int i = 0; i < 4; ++i) to.append(char((v >> (8 * i)) & 0xff)); };
        QByteArray glb;
        u32(glb, 0x46546C67); u32(glb, 2); u32(glb, quint32(12 + 8 + json.size() + 8 + bin.size()));
        u32(glb, quint32(json.size())); u32(glb, 0x4E4F534A); glb.append(json);
        u32(glb, quint32(bin.size())); u32(glb, 0x004E4942); glb.append(bin);
        QDir().mkpath(QFileInfo(file).absolutePath());
        QSaveFile out(file);
        if (!out.open(QIODevice::WriteOnly)) return false;
        out.write(glb);
        return out.commit();
    }
    // After Uling Studio saves a new picture of a Uling.
    Q_INVOKABLE void pictureSaved(const QString &id) { if (id == m_me) publishMe(); ++m_rev; Q_EMIT changed(); }

    // A new Uling put together at random, not saved.
    Q_INVOKABLE QVariantMap random() const {
        auto *g = QRandomGenerator::global();
        static const QStringList colors = {"#ffc833", "#5fd0c0", "#ff9a7a", "#a98bff", "#8fd15b", "#7db8ff", "#ff7fb0", "#ffa64d", "#c9e86a", "#8ae0ff"};
        static const QStringList names = {"Pim", "Tollo", "Bix", "Mabli", "Nubb", "Fenna", "Quill", "Roo", "Sprig", "Dottle", "Wim", "Lumo", "Kip", "Tansy", "Oba", "Zuzu"};
        const QString color = colors[g->bounded(colors.size())];
        QString second;
        do second = colors[g->bounded(colors.size())]; while (second == color);
        return {{"name", names[g->bounded(names.size())]}, {"body", g->bounded(6)}, {"tall", 0.3 + g->bounded(40) / 100.0},
                {"wide", 0.3 + g->bounded(40) / 100.0}, {"color", color}, {"second", second}, {"pattern", g->bounded(6)},
                {"eyes", g->bounded(8)}, {"mouth", g->bounded(7)}, {"blush", g->bounded(4) == 0},
                {"eyeHeight", (g->bounded(60) - 30) / 100.0}, {"eyeGap", (g->bounded(60) - 30) / 100.0}, {"eyeSize", (g->bounded(60) - 30) / 100.0},
                {"mouthHeight", (g->bounded(40) - 20) / 100.0}, {"mouthSize", (g->bounded(40) - 20) / 100.0}, {"top", g->bounded(7)}, {"arms", g->bounded(4)}, {"legs", g->bounded(4)},
                {"tail", g->bounded(5)}, {"hat", g->bounded(3) ? 0 : 1 + g->bounded(5)}, {"neck", g->bounded(3) ? 0 : 1 + g->bounded(3)},
                {"wear", colors[g->bounded(colors.size())]}, {"mood", g->bounded(4)}};
    }
Q_SIGNALS:
    void changed();
private:
    static QString clean(const QString &id) {
        QString out;
        for (const QChar c : id) if (c.isLetterOrNumber() || c == '-') out += c;
        return out.left(40);
    }
    void load() {
        QVariantList all;
        const auto files = QDir(m_dir).entryInfoList({QStringLiteral("*.json")}, QDir::Files, QDir::Name);
        for (const QFileInfo &fi : files) {
            QFile f(fi.filePath());
            if (fi.size() > 65536 || !f.open(QIODevice::ReadOnly)) continue;
            QVariantMap u = QJsonDocument::fromJson(f.readAll()).object().toVariantMap();
            if (u.isEmpty()) continue;
            u["id"] = fi.completeBaseName();
            all << u;
        }
        std::stable_sort(all.begin(), all.end(), [](const QVariant &a, const QVariant &b) { return a.toMap()["made"].toLongLong() < b.toMap()["made"].toLongLong(); });
        QFile mf(m_dir + QStringLiteral("/me"));
        QString me = mf.open(QIODevice::ReadOnly) ? clean(QString::fromUtf8(mf.readAll().trimmed())) : QString();
        bool found = false;
        for (const QVariant &v : all) if (v.toMap()["id"] == me) found = true;
        if (!found) me.clear();
        m_list = all;
        m_me = me;
        ++m_rev;
        Q_EMIT changed();
    }
    // "Me" as a picture anyone may show: the sign-in screen reads it from the shared profiles folder.
    void publishMe() {
        const QString shared = QStringLiteral("/var/lib/nos/profiles/%1.png").arg(getuid());
        const QString mine = picturePath(m_me);
        QImage img;
        if (m_me.isEmpty() || !img.load(mine)) { QFile::remove(shared); return; }
        QSaveFile f(shared);
        if (!f.open(QIODevice::WriteOnly)) return;
        img.scaled(256, 256, Qt::KeepAspectRatio, Qt::SmoothTransformation).save(&f, "PNG");
        f.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther);
        f.commit();
    }
    QString m_dir, m_me;
    QVariantList m_list;
    int m_rev = 0;
    QFileSystemWatcher m_watch;
    QTimer m_settle;
};

class NosUlingsPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterType<UlingShape>(uri, 1, 0, "UlingShape");
        qmlRegisterType<UlingSkin>(uri, 1, 0, "UlingSkin");
        qmlRegisterSingletonType<Ulings>(uri, 1, 0, "Ulings", [](QQmlEngine *, QJSEngine *) -> QObject * { return new Ulings; });
    }
};
#include "ulings.moc"
