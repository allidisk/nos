import QtQuick
import QtQuick3D
import Nos.Ulings

// One Uling, standing on the ground (y = 0) and facing the camera (+z).
// Give it a saved Uling (Ulings.get(id)) or any map with the same keys; anything missing takes a default.
Node {
    id: root
    property var uling: ({})
    property bool still: false          // no idle movement and no blinking: for pictures
    property string action: ""          // "", "wave", "hop", "spin" or "walk"; set it again to repeat
    signal actionDone()

    // ---------- what it is made of
    function v(key, fallback) { const x = uling ? uling[key] : undefined; return x === undefined || x === null ? fallback : x; }
    readonly property int body: v("body", 0)
    readonly property color color: v("color", "#ffc833")
    readonly property color second: v("second", "#ffffff")
    readonly property color wear: v("wear", "#7db8ff")
    readonly property int pattern: v("pattern", 0)
    readonly property int eyes: v("eyes", 0)
    readonly property int mouth: v("mouth", 0)
    readonly property int top: v("top", 0)
    readonly property int arms: v("arms", 1)
    readonly property int legs: v("legs", 1)
    readonly property int tail: v("tail", 0)
    readonly property int hat: v("hat", 0)
    readonly property int neck: v("neck", 0)
    readonly property int mood: v("mood", 0)      // 0 bouncy, 1 calm, 2 wiggly, 3 sleepy

    // Body shapes: round, taper, point, pinch, flat
    readonly property var shapes: [
        [1.00, 0.00, 0.00, 0.00, 0.45],    // round
        [0.92, -0.08, 0.00, 0.10, 0.40],   // bean
        [0.30, 0.00, 0.00, 0.00, 0.30],    // block
        [0.85, -0.30, 0.45, 0.00, 0.55],   // gumdrop
        [0.95, -0.45, 0.00, 0.00, 0.45],   // pear
        [0.65, 0.12, 0.00, 0.06, 0.30]]    // tower
    readonly property var shape: shapes[body] ?? shapes[0]
    readonly property real w: 70 + v("wide", 0.5) * 60
    readonly property real h: (body === 5 ? 120 : 85) + v("tall", 0.5) * (body === 5 ? 70 : 60)
    readonly property real d: w * 0.86
    readonly property real legH: [0, 18, 46, 14][legs] ?? 0
    // Where the body's middle sits: its flat underside rests on the legs.
    readonly property real bottomCut: (-1 + 0.35 * shape[4]) * h / 2
    readonly property real mid: legH - bottomCut
    readonly property real topY: mid + h / 2
    // The height of the body's top surface a share of the half width out from the middle (0 the middle, 1 the edge).
    function surface(out) { root.shape; shapeGeo.aspect; return mid + shapeGeo.topAt(out) * h / 2; }
    // Where a piece of a given width (as a share of the half width) sits on the top: its base is set by the
    // surface under its outer edge, so on a sloping top it sinks in instead of hanging off.
    function seat(out, half) { return surface(Math.min(0.98, out + half * 0.5)) - (1 - shape[0]) * 4; }
    function halfWidth(y) { root.shape; shapeGeo.aspect; return shapeGeo.widthAt((y - mid) / (h / 2)) * w / 2; }

    // How far each top piece and hat sinks into the body, tuned piece by piece from renders.
    // Pieces in pairs sit closer together on pointed tops.
    readonly property real inward: 1 - shape[2] * 0.4
    // How high the tallest thing on top reaches, for framing.
    readonly property real reach: topY + Math.max([0, 24, 58, 30, 40, 26, 22][top] ?? 0, [0, 30, 36, 10, 14][hat] ?? 0)
    readonly property var topSink: [0, 1, 6, 3, 2, 3, 4]
    readonly property var hatSink: [0, 2, 1, -3, 2]

    // ---------- moving
    property real breath: 0
    property real sway: 0
    property real hopY: 0
    property real spinY: 0
    property real wave: 0
    property real step: 0
    property bool blink: false
    readonly property real pace: [1, 0.7, 1.3, 0.45][mood] ?? 1

    SequentialAnimation on breath { running: !root.still; loops: Animation.Infinite
        NumberAnimation { to: 1; duration: 1400 / root.pace; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: 1400 / root.pace; easing.type: Easing.InOutSine } }
    SequentialAnimation on sway { running: !root.still; loops: Animation.Infinite
        NumberAnimation { to: 1; duration: 2300 / root.pace; easing.type: Easing.InOutSine }
        NumberAnimation { to: -1; duration: 2300 / root.pace; easing.type: Easing.InOutSine } }
    Timer { running: !root.still && root.mood !== 3; repeat: true; interval: 2600 + Math.random() * 2400
        onTriggered: { root.blink = true; unblink.start(); interval = 2600 + Math.random() * 2400; } }
    Timer { id: unblink; interval: 130; onTriggered: root.blink = false }

    onActionChanged: if (action !== "") play()
    function play() {
        hop.stop(); spin.stop(); waving.stop(); walking.stop();
        ({ hop: hop, spin: spin, wave: waving, walk: walking })[action]?.start();
    }
    SequentialAnimation { id: hop; onFinished: { root.action = ""; root.actionDone(); }
        NumberAnimation { target: root; property: "hopY"; to: 40; duration: 260; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "hopY"; to: 0; duration: 300; easing.type: Easing.OutBounce } }
    SequentialAnimation { id: spin; onFinished: { root.spinY = 0; root.action = ""; root.actionDone(); }
        NumberAnimation { target: root; property: "spinY"; from: 0; to: 360; duration: 900; easing.type: Easing.InOutCubic } }
    SequentialAnimation { id: waving; onFinished: { root.action = ""; root.actionDone(); }
        NumberAnimation { target: root; property: "wave"; to: 1; duration: 250 }
        SequentialAnimation { loops: 3
            NumberAnimation { target: root; property: "wave"; to: 0.6; duration: 180 }
            NumberAnimation { target: root; property: "wave"; to: 1; duration: 180 } }
        NumberAnimation { target: root; property: "wave"; to: 0; duration: 250 } }
    SequentialAnimation { id: walking; onFinished: { root.step = 0; root.action = ""; root.actionDone(); }
        NumberAnimation { target: root; property: "step"; from: 0; to: 4 * Math.PI; duration: 1600 } }

    // ---------- the skin: colors, pattern and face, drawn and wrapped round the body (front in the middle)
    readonly property string ink: "#26282e"
    readonly property string pen: 'fill="none" stroke="' + ink + '" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"'
    // One eye, drawn round its own middle; side is -1 for the left eye and 1 for the right. Shut is for blinking.
    readonly property var eyeShapes: [
        (open, side) => open ? '<circle r="4.6"/>' : '<path d="M-5 0h10" ' + pen + '/>',                                   // dot
        (open, side) => open ? '<circle r="8" fill="#fff"/><circle cx="' + (-side) + '" cy="1" r="4.6"/><circle cx="' + (1.5 - side) + '" cy="-1" r="1.4" fill="#fff"/>'
                             : '<path d="M-7 1q7 5 14 0" ' + pen + '/>',                                                     // big and shiny
        (open, side) => open ? '<ellipse rx="3.6" ry="6"/>' : '<path d="M-5 0h10" ' + pen + '/>',                           // tall
        (open, side) => '<path d="M-5 1q5 4 10 0" ' + pen + '/>',                                                            // sleepy
        (open, side) => '<path d="M-5 2q5-6 10 0" ' + pen + '/>',                                                            // happy
        (open, side) => open ? '<rect x="-5" y="-2" width="10" height="4" rx="2"/>' : '<path d="M-5 0h10" ' + pen + '/>',  // calm
        (open, side) => open ? '<circle r="3.2"/>' : '<path d="M-4 0h8" ' + pen + '/>',                                     // small
        (open, side) => (open ? '<circle r="4.6"/>' : '<path d="M-5 0h10" ' + pen + '/>')
                        + '<path d="M' + (side * 4) + ' -4l' + (side * 4) + ' -3M' + (side * 5.5) + ' -1l' + (side * 4.5) + ' -1" ' + pen.replace('width="3"', 'width="2"') + '/>']  // lashes
    // Eyebrows, one over each eye (none unless picked).
    readonly property var browShapes: [
        side => '',
        side => '<path d="M-5 0h10" ' + pen + '/>',                                                   // straight
        side => '<path d="M-6 1q6-5 12 0" ' + pen + '/>',                                             // arched
        side => '<path d="' + (side > 0 ? 'M-5 -2L5 1' : 'M-5 1L5 -2') + '" ' + pen + '/>',          // worried: high in the middle
        side => '<path d="' + (side > 0 ? 'M-5 1L5 -2' : 'M-5 -2L5 1') + '" ' + pen + '/>',          // cross: low in the middle
        side => '<rect x="-6" y="-2.2" width="12" height="4.4" rx="2.2"/>']                          // thick
    readonly property int brows: v("brows", 0)
    // Glasses, round both eyes (none unless picked). r is the eye size, gap half the distance between eyes.
    readonly property var glassShapes: [
        (r, gap) => '',
        (r, gap) => '<circle cx="' + -gap + '" r="' + r + '"/><circle cx="' + gap + '" r="' + r + '"/>',                                        // round
        (r, gap) => '<rect x="' + (-gap - r) + '" y="' + (-r * 0.8) + '" width="' + 2 * r + '" height="' + 1.6 * r + '" rx="3"/><rect x="' + (gap - r) + '" y="' + (-r * 0.8) + '" width="' + 2 * r + '" height="' + 1.6 * r + '" rx="3"/>',  // square
        (r, gap) => '<circle cx="' + -gap + '" r="' + r * 1.3 + '"/><circle cx="' + gap + '" r="' + r * 1.3 + '"/>',                            // big
        (r, gap) => '<path d="M' + (-gap - r * 1.1) + ' ' + (-r * 0.6) + 'h' + 2.2 * r + 'q0 ' + 1.6 * r + ' ' + (-1.1 * r) + ' ' + 1.6 * r + 't' + (-1.1 * r) + ' ' + (-1.6 * r) + 'zM' + (gap - r * 1.1) + ' ' + (-r * 0.6) + 'h' + 2.2 * r + 'q0 ' + 1.6 * r + ' ' + (-1.1 * r) + ' ' + 1.6 * r + 't' + (-1.1 * r) + ' ' + (-1.6 * r) + 'z" fill="#2c2f36" fill-opacity=".85"/>']  // dark
    readonly property int glasses: v("glasses", 0)
    readonly property color glassColor: v("glassColor", "#26282e")
    // Facial hair, drawn round the mouth's middle (none unless picked).
    readonly property var hairShapes: [
        '',
        '<path d="M0 -6q-5-4-10-1t-8-1q2 6 8 6t10-4q4 4 10 4t8-6q-3 3-8 1t-10 1z"/>',                 // curly moustache
        '<path d="M-7 -7h14q0 4-7 4t-7-4z"/>',                                                         // little moustache
        '<path d="M-17 -4q2 18 17 20q15-2 17-20q-6 8-17 8t-17-8z"/>',                                   // beard
        '<path d="M-14 -6l-12-2M-14 -3h-12M-14 0l-11 3M14 -6l12-2M14 -3h12M14 0l11 3" fill="none" stroke-width="1.6" stroke-linecap="round"/>', // whiskers
        '<path d="M-4 6h8l-4 8z"/>']                                                                   // tuft
    readonly property int hair: v("hair", 0)
    readonly property color hairColor: v("hairColor", "#5a3e2b")
    // A mouth, drawn round its own middle.
    readonly property var mouthShapes: [
        '<path d="M-8 -2q8 8 16 0" ' + pen + '/>',                                                       // smile
        '<path d="M-11 -4h22q-2 10-11 10t-11-10z"/><path d="M-8 -3h16v3h-16z" fill="#fff"/>',          // grin
        '<ellipse rx="4.5" ry="5.5"/>',                                                                  // oh
        '<path d="M-4 0h8" ' + pen + '/>',                                                               // straight
        '<path d="M-5 -1q5 3 10 0" ' + pen + '/>',                                                       // little smile
        '<path d="M-8 -2q8 6 16 0" ' + pen + '/><path d="M2 0q3 7 7 1z" fill="#ff7f9a"/>',              // tongue
        '<path d="M-8 -2q4 5 8 0q4 5 8 0" ' + pen + '/>',                                                // wavy
        '']                                                                                              // none
    // Where things are on the face, from -1 to 1 (0 is the usual place): eyes up and down, apart, size; mouth the same.
    readonly property real eyeHeight: v("eyeHeight", 0)
    readonly property real eyeGap: v("eyeGap", 0)
    readonly property real eyeSize: v("eyeSize", 0)
    readonly property real mouthHeight: v("mouthHeight", 0)
    readonly property real mouthSize: v("mouthSize", 0)
    readonly property bool blush: v("blush", false)
    function faceSvg(open) {
        const eye = eyeShapes[eyes] ?? eyeShapes[0];
        const ey = -12 * eyeHeight, gap = 16 + 7 * eyeGap, es = 1 + 0.35 * eyeSize;
        const ms = 1 + 0.4 * mouthSize;
        // The mouth always stays below the eyes, however both are moved.
        const my = Math.max(14 - 9 * mouthHeight, ey + 7 * es + 5 * ms + 2);
        let s = "";
        if (blush) for (const side of [-1, 1]) s += '<ellipse cx="' + (side * (gap + 7)) + '" cy="' + (ey + 8) + '" rx="6" ry="3.5" fill="#ff8fa3" opacity=".7"/>';
        for (const side of [-1, 1]) s += '<g transform="translate(' + (side * gap) + ' ' + ey + ') scale(' + es + ')">' + eye(open, side) + '</g>';
        const brow = browShapes[brows] ?? browShapes[0];
        // Over the glasses' rims when there are glasses.
        const browY = ey - (glasses > 0 && glasses < 4 ? 9 * es * (glasses === 3 ? 1.3 : 1) + 5 : glasses === 4 ? 9 * es + 3 : 7 * es + 5);
        if (brows > 0) for (const side of [-1, 1]) s += '<g transform="translate(' + (side * gap) + ' ' + browY + ') scale(' + es + ')">' + brow(side) + '</g>';
        // A beard or tuft goes under the mouth; moustaches and whiskers over it.
        const hairSvg = hair > 0 ? '<g fill="' + hairColor + '" stroke="' + hairColor + '" transform="translate(0 ' + my + ') scale(' + ms + ')">' + (hairShapes[hair] ?? "") + '</g>' : "";
        const under = hair === 3 || hair === 5;
        if (under) s += hairSvg;
        s += '<g transform="translate(0 ' + my + ') scale(' + ms + ')">' + (mouthShapes[mouth] ?? "") + '</g>';
        if (!under) s += hairSvg;
        if (glasses > 0) {
            const r = 9 * es * (glasses === 3 ? 1.3 : 1);
            // The bridge: across the middle, or along the top for the dark ones.
            const bridge = glasses === 4 ? '<path d="M' + (-gap + 9.9 * es) + ' ' + (-5.4 * es) + 'H' + (gap - 9.9 * es) + '"/>'
                                         : '<path d="M' + (-gap + r) + ' 0H' + (gap - r) + '"/>';
            s += '<g fill="none" stroke="' + glassColor + '" stroke-width="2.2" transform="translate(0 ' + ey + ')">' + (glassShapes[glasses] ?? glassShapes[0])(9 * es, gap) + bridge + '</g>';
        }
        return s;
    }
    function patternSvg() {
        const c = second;
        switch (pattern) {
        case 1: return '<ellipse cx="200" cy="150" rx="62" ry="60" fill="' + c + '"/>';                        // belly
        case 2: { let s = ""; const dots = [[40,40],[95,120],[150,30],[260,40],[310,125],[355,60],[30,150],[120,175],[280,170],[370,175],[70,90],[330,15],[230,185],[170,185]];
                  for (const p of dots) s += '<circle cx="' + p[0] + '" cy="' + p[1] + '" r="11" fill="' + c + '"/>'; return s; }   // spots
        case 3: return '<rect y="118" width="400" height="16" fill="' + c + '"/><rect y="146" width="400" height="16" fill="' + c + '"/><rect y="174" width="400" height="26" fill="' + c + '"/>'; // stripes
        case 4: return '<path d="M0 0h400v46q-25 14-50 0t-50 0-50 0-50 0-50 0-50 0-50 0-50 0z" fill="' + c + '"/>';   // top
        case 5: return '<path d="M20 60q30-25 55 5t-10 50-45-15zM300 20q35 5 30 40t-45 15 15-55zM330 140q30 0 30 25t-35 25-20-25zM60 150q25-10 35 15t-20 30-30-20z" fill="' + c + '"/>'; // patches
        default: return "";
        }
    }
    function skinSvg(open) {
        // The picture is 400 x 200 and wraps once round the body; keep features round on tall or wide bodies.
        const squash = shapeGeo.aspect;
        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 200"><rect width="400" height="200" fill="' + color + '"/>'
            + patternSvg() + '<g fill="' + ink + '" transform="translate(200 82) scale(1 ' + squash.toFixed(3) + ')">' + faceSvg(open) + '</g></svg>';
    }
    UlingSkin { id: skinOpen; svg: root.skinSvg(true) }
    UlingSkin { id: skinShut; svg: root.skinSvg(false) }

    // ---------- parts
    component Part: Model {
        property alias size: g.size
        property alias round: g.round
        property alias taper: g.taper
        property alias point: g.point
        property alias pinch: g.pinch
        property color color: root.color
        geometry: UlingShape { id: g; detail: 20 }
        materials: PrincipledMaterial { baseColor: color; roughness: 0.6 }
    }

    Node {
        id: whole
        y: root.hopY
        eulerRotation.y: root.spinY + (root.action === "walk" ? 0 : root.sway * (root.mood === 2 ? 7 : 3))
        eulerRotation.z: root.action === "walk" ? Math.sin(root.step) * 4 : root.sway * (root.mood === 2 ? 3 : 0)

        // Body
        Model {
            id: bodyModel
            y: root.mid
            scale: Qt.vector3d(1 - root.breath * 0.012, 1 + root.breath * 0.025, 1 - root.breath * 0.012)
            geometry: UlingShape {
                id: shapeGeo
                size: Qt.vector3d(root.w, root.h, root.d)
                round: root.shape[0]; taper: root.shape[1]; point: root.shape[2]; pinch: root.shape[3]; flat: root.shape[4]
                detail: 56
            }
            materials: PrincipledMaterial {
                baseColorMap: Texture { textureData: root.blink ? skinShut : skinOpen; generateMipmaps: true; mipFilter: Texture.Linear }
                roughness: 0.55
            }
        }

        // ---------- on top
        Node {
            id: tops
            y: root.breath * root.h * 0.025 * 0.5
            // 1 round ears
            Node { visible: root.top === 1
                Repeater3D { model: [-1, 1]
                    Node { required property var modelData
                        x: modelData * root.w * 0.26 * root.inward; y: root.seat(0.52 * root.inward, 13 / (root.w / 2)) - root.topSink[1]
                        eulerRotation.z: -modelData * 22
                        Part { y: 9; size: Qt.vector3d(26, 24, 12); color: root.color }
                        Part { y: 9; z: 5; size: Qt.vector3d(15, 13, 4); color: root.second } } } }
            // 2 long ears
            Node { visible: root.top === 2
                Repeater3D { model: [-1, 1]
                    Node { required property var modelData
                        x: modelData * root.w * 0.18 * root.inward; y: root.seat(0.36 * root.inward, 8.5 / (root.w / 2)) - root.topSink[2]
                        eulerRotation.z: -modelData * 14
                        Part { y: 26; size: Qt.vector3d(17, 58, 11); taper: -0.15; color: root.color }
                        Part { y: 27; z: 4; size: Qt.vector3d(9, 44, 4); color: root.second } } } }
            // 3 horns
            Node { visible: root.top === 3
                Repeater3D { model: [-1, 1]
                    Node { required property var modelData
                        x: modelData * root.w * 0.22 * root.inward; y: root.seat(0.44 * root.inward, 7 / (root.w / 2)) - root.topSink[3]
                        eulerRotation.z: -modelData * 18
                        Part { y: 12; size: Qt.vector3d(14, 30, 14); taper: -0.2; point: 0.9; color: Qt.lighter(root.second, 1.15) } } } }
            // 4 antennae
            Node { visible: root.top === 4
                Repeater3D { model: [-1, 1]
                    Node { required property var modelData
                        x: modelData * root.w * 0.12 * root.inward; y: root.seat(0.24 * root.inward, 2 / (root.w / 2)) - root.topSink[4]
                        eulerRotation.z: -modelData * 16
                        Part { y: 15; size: Qt.vector3d(3.5, 32, 3.5); color: "#3a3d45" }
                        Part { y: 33; size: Qt.vector3d(11, 11, 11); color: root.second } } } }
            // 5 sprout
            Node { visible: root.top === 5
                y: root.topY - root.topSink[5]
                Part { y: 6; size: Qt.vector3d(3.5, 16, 3.5); color: "#5aa64b" }
                Part { x: -8; y: 15; eulerRotation.z: 55; size: Qt.vector3d(9, 20, 4); point: 0.6; color: "#7ccf5f" }
                Part { x: 8; y: 16; eulerRotation.z: -50; size: Qt.vector3d(9, 22, 4); point: 0.6; color: "#7ccf5f" } }
            // 6 crest: three soft spikes running front to back
            Node { visible: root.top === 6
                y: -root.topSink[6]
                Repeater3D { model: [-1, 0, 1]
                    Part { required property var modelData
                        z: modelData * root.d * 0.18 * root.inward; y: root.seat(Math.abs(modelData) * 0.36 * root.inward, 8 / (root.d / 2)) + 8 - Math.abs(modelData) * 1.5
                        size: Qt.vector3d(8, 24 - Math.abs(modelData) * 6, 16); point: 0.8; color: root.second } } }
        }

        // ---------- hats: each rests where the body is about as wide as the part of it that grips
        Node {
            y: root.breath * root.h * 0.0125
            // 1 beanie with a bobble
            Node { visible: root.hat === 1; y: root.surface(0.6) - root.hatSink[1] + (1 - root.shape[0]) * 10
                Part { y: 8; size: Qt.vector3d(root.w * 0.62, 30, root.d * 0.62); taper: -0.1; color: root.wear }
                Part { y: 0; size: Qt.vector3d(root.w * 0.66, 9, root.d * 0.66); round: 0.6; color: Qt.darker(root.wear, 1.12) }
                Part { y: 24; size: Qt.vector3d(13, 13, 13); color: "#ffffff" } }
            // 2 tall hat
            Node { visible: root.hat === 2; y: root.surface(0.45) - root.hatSink[2] + (1 - root.shape[0]) * 5
                Part { y: 1; size: Qt.vector3d(root.w * 0.7, 4, root.d * 0.7); round: 0.35; color: "#2c2f36" }
                Part { y: 17; size: Qt.vector3d(root.w * 0.38, 32, root.d * 0.38); round: 0.25; color: "#2c2f36" }
                Part { y: 7; size: Qt.vector3d(root.w * 0.39, 6, root.d * 0.39); round: 0.25; color: root.wear } }
            // 3 flower ring
            Node { visible: root.hat === 3; y: root.surface(0.4 * root.inward) - root.hatSink[3] + (1 - root.shape[0]) * 7
                Repeater3D { model: 7
                    Node { required property int index
                        eulerRotation.y: index * 360 / 7
                        Part { z: root.w * 0.2 * root.inward; y: 3; size: Qt.vector3d(15, 10, 15); color: index % 2 ? "#ffffff" : root.wear }
                        Part { z: root.w * 0.2 * root.inward; y: 8; size: Qt.vector3d(6, 5, 6); color: "#ffd25e" } } } }
            // 4 bow
            Node { visible: root.hat === 4; y: root.surface(0.3 * root.inward) - root.hatSink[4] + (1 - root.shape[0]) * 5; x: root.w * 0.12 * root.inward; eulerRotation.z: -12
                Part { x: -8; y: 6; eulerRotation.z: 90; size: Qt.vector3d(12, 16, 7); taper: 0.5; color: root.wear }
                Part { x: 8; y: 6; eulerRotation.z: -90; size: Qt.vector3d(12, 16, 7); taper: 0.5; color: root.wear }
                Part { y: 6; size: Qt.vector3d(7, 7, 7); color: Qt.darker(root.wear, 1.15) } }
        }

        // ---------- round the middle
        Node {
            id: middle
            readonly property real at: root.mid - root.h * 0.17   // under the mouth, clear of the face
            // Points spaced evenly round the body's own cross-section (round on round bodies, nearly square on
            // blocks), a little outside it, starting at the front.
            function beads(n) {
                const rx = root.halfWidth(at) + 2, rz = root.halfWidth(at) * 0.86 + 2, e = 0.22 + 0.78 * root.shape[0];
                const p = a => [rx * Math.sign(Math.sin(a)) * Math.pow(Math.abs(Math.sin(a)), e), rz * Math.sign(Math.cos(a)) * Math.pow(Math.abs(Math.cos(a)), e)];
                const steps = 720, pts = [], len = [0];
                for (let i = 0; i <= steps; ++i) pts.push(p(i * 2 * Math.PI / steps));
                for (let i = 1; i <= steps; ++i) len.push(len[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
                const out = [];
                for (let k = 0, i = 0; k < n; ++k) { const want = len[steps] * k / n; while (len[i] < want) ++i; out.push(pts[i]); }
                return out;
            }
            y: at
            // 1 scarf
            Node { visible: root.neck === 1
                Part { size: Qt.vector3d(root.halfWidth(middle.at) * 2 + 6, 12, (root.halfWidth(middle.at) * 2 + 6) * 0.86); round: Math.min(0.8, root.shape[0]); color: root.wear }
                Part { x: root.w * 0.18; y: -12; z: root.halfWidth(middle.at) * 0.86 + 2; eulerRotation.z: 8; size: Qt.vector3d(11, 24, 5); round: 0.6; color: root.wear } }
            // 2 bow tie
            Node { visible: root.neck === 2; z: root.halfWidth(middle.at) * 0.86
                Part { x: -7; eulerRotation.z: 90; size: Qt.vector3d(10, 13, 5); taper: 0.6; color: root.wear }
                Part { x: 7; eulerRotation.z: -90; size: Qt.vector3d(10, 13, 5); taper: 0.6; color: root.wear }
                Part { size: Qt.vector3d(5, 5, 5); color: Qt.darker(root.wear, 1.2) } }
            // 3 necklace of beads
            Node { visible: root.neck === 3
                Repeater3D { model: middle.beads(14)
                    Part { required property int index; required property var modelData
                        x: modelData[0]; z: modelData[1]
                        size: Qt.vector3d(6, 6, 6); color: index % 2 ? root.wear : "#ffffff" } } }
        }

        // ---------- arms
        Repeater3D { model: root.arms > 0 ? [-1, 1] : []
            Node { required property var modelData
                readonly property bool waving: modelData > 0 && root.wave > 0
                x: modelData * (root.halfWidth(root.mid) - 2); y: root.mid + (root.arms === 3 ? root.h * 0.1 : -root.h * 0.02)
                z: root.arms === 3 ? -root.d * 0.25 : 0
                eulerRotation.z: modelData * (waving ? 150 * root.wave : (root.arms === 2 ? 12 : 30)) + (root.action === "walk" ? 0 : root.sway * 3)
                eulerRotation.x: root.action === "walk" ? Math.sin(root.step + (modelData > 0 ? Math.PI : 0)) * 25 : 0
                // 1 nub, 2 long arm, 3 little wing
                Part { visible: root.arms === 1; x: modelData * 4; y: -6; size: Qt.vector3d(14, 20, 14); color: root.color }
                Part { visible: root.arms === 2; x: modelData * 2; y: -20; size: Qt.vector3d(10, 44, 10); color: root.color }
                Part { visible: root.arms === 2; x: modelData * 2; y: -42; size: Qt.vector3d(13, 13, 13); color: root.second }
                Part { visible: root.arms === 3; x: modelData * 10; y: 2; eulerRotation.z: modelData * 40; size: Qt.vector3d(30, 18, 5); point: 0.5; color: root.second } } }

        // ---------- tail (at the back)
        Node {
            y: root.mid - root.h * 0.22
            z: -root.halfWidth(root.mid - root.h * 0.22) * 0.86
            eulerRotation.y: root.still ? 0 : root.sway * 14
            Part { visible: root.tail === 1; z: -3; size: Qt.vector3d(20, 20, 20); color: root.second }
            Repeater3D { model: root.tail === 2 ? 4 : 0
                Part { required property int index
                    z: -6 - index * 7; y: index * index * 2.2; size: Qt.vector3d(12 - index, 12 - index, 12 - index); color: root.color } }
            Part { visible: root.tail === 3; z: -18; y: 2; eulerRotation.x: -70; size: Qt.vector3d(11, 42, 11); taper: -0.55; point: 0.5; color: root.color }
            Part { visible: root.tail === 4; z: -10; y: 6; eulerRotation.x: -30; size: Qt.vector3d(4, 30, 22); point: 0.4; color: root.second }
        }
    }

    // ---------- legs (do not hop with the body's bob, but do with hops)
    Node {
        y: root.hopY
        // 1 stubby, 2 long, 3 four little feet
        Repeater3D { model: root.legs === 1 || root.legs === 2 ? [-1, 1] : []
            Node { required property var modelData
                x: modelData * root.w * 0.2
                eulerRotation.x: root.action === "walk" ? Math.sin(root.step + (modelData > 0 ? Math.PI : 0)) * 22 : 0
                y: root.legH
                Part { y: -root.legH / 2; size: Qt.vector3d(root.legs === 2 ? 10 : 22, root.legH + 10, root.legs === 2 ? 10 : 22); color: root.color }
                Part { y: -root.legH + 3; z: 5; size: Qt.vector3d(root.legs === 2 ? 18 : 26, 10, root.legs === 2 ? 26 : 32); round: 0.8; color: root.second } } }
        Repeater3D { model: root.legs === 3 ? [[-1, 1], [1, 1], [-1, -1], [1, -1]] : []
            Node { required property var modelData
                x: modelData[0] * root.w * 0.24; z: modelData[1] * root.d * 0.22
                y: 7 + (root.action === "walk" ? Math.max(0, Math.sin(root.step + (modelData[0] * modelData[1] > 0 ? 0 : Math.PI))) * 6 : 0)
                Part { size: Qt.vector3d(16, 16, 18); color: root.second } } }
    }
}
