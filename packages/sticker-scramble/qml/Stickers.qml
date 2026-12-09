pragma Singleton
import QtQuick

// Six sets of four stickers. A sticker is its id: "set.item", for example "fruit.2".
// Each is drawn as a small SVG inside a 100 x 100 view, with a white edge like a real sticker.
QtObject {
    readonly property var sets: [
        { id: "fruit", name: "Fruit", items: ["Apple", "Pear", "Cherries", "Lemon"] },
        { id: "bugs", name: "Bugs", items: ["Ladybird", "Bee", "Snail", "Beetle"] },
        { id: "shells", name: "Shells", items: ["Spiral shell", "Scallop", "Cone shell", "Clam"] },
        { id: "leaves", name: "Leaves", items: ["Oak leaf", "Maple leaf", "Fern", "Ginkgo leaf"] },
        { id: "sweets", name: "Sweets", items: ["Lolly", "Doughnut", "Cupcake", "Wrapped sweet"] },
        { id: "rocks", name: "Rocks", items: ["Geode", "Pebble", "Crystal", "Fossil"] }]
    readonly property int setBonus: 5

    function all() { const out = []; for (const s of sets) for (let i = 0; i < 4; ++i) out.push(s.id + "." + i); return out; }
    function random() { const s = sets[Math.floor(Math.random() * sets.length)]; return s.id + "." + Math.floor(Math.random() * 4); }
    function setOf(id) { return sets.find(s => s.id === id.split(".")[0]); }
    function nameOf(id) { const s = setOf(id); return s ? s.items[Number(id.split(".")[1])] : ""; }

    // Points: one per sticker, and a bonus for every full set of four (two of everything makes two sets).
    function score(list) { return list.length + fullSets(list) * setBonus; }
    function fullSets(list) {
        let n = 0;
        for (const s of sets) {
            let least = 99;
            for (let i = 0; i < 4; ++i) least = Math.min(least, list.filter(x => x === s.id + "." + i).length);
            n += least;
        }
        return n;
    }
    // How much a sticker would add to a book: used by the computer players to choose.
    function worth(list, id) { return score(list.concat([id])) - score(list); }

    function url(id) { return "data:image/svg+xml," + encodeURIComponent(svg(id)); }
    function svg(id) {
        const [set, n] = id.split(".");
        const art = draw[set] ? draw[set][Number(n)] : "";
        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><g stroke="#ffffff" stroke-width="10" stroke-linejoin="round" fill="#ffffff">'
            + art.replace(/fill="[^"]*"/g, 'fill="#ffffff"').replace(/stroke="#26282e"/g, 'stroke="#ffffff"') + '</g>'
            + '<g stroke-linejoin="round" stroke-linecap="round">' + art + '</g></svg>';
    }
    readonly property string k: 'stroke="#26282e" stroke-width="3"'
    readonly property var draw: ({
        fruit: [
            '<path d="M50 30c-14-8-34 0-34 22 0 20 14 34 24 34 5 0 7-2 10-2s5 2 10 2c10 0 24-14 24-34 0-22-20-30-34-22z" fill="#ff5a4f" ' + k + '/><path d="M50 30c0-8 4-14 10-16" fill="none" ' + k + '/><path d="M52 24c8-10 20-8 22-4-6 6-14 8-22 4z" fill="#7ccf55" ' + k + '/>',
            '<path d="M50 22c-8 0-10 12-12 20-2 10-14 14-14 28 0 12 12 18 26 18s26-6 26-18c0-14-12-18-14-28-2-8-4-20-12-20z" fill="#c9e05a" ' + k + '/><path d="M50 22v-10" fill="none" ' + k + '/><path d="M52 16c6-6 14-4 16 0-6 4-12 4-16 0z" fill="#7ccf55" ' + k + '/>',
            '<path d="M36 64c4-20 14-36 30-46M66 18c0 16 2 30 0 44" fill="none" ' + k + '/><circle cx="34" cy="70" r="15" fill="#e8384f" ' + k + '/><circle cx="66" cy="68" r="15" fill="#e8384f" ' + k + '/><path d="M66 18c8-6 18-4 20 2-8 4-14 4-20-2z" fill="#7ccf55" ' + k + '/>',
            '<path d="M18 52c0-18 16-30 32-30s32 12 32 30-16 28-32 28-32-10-32-28z" fill="#ffe14d" ' + k + '/><path d="M16 52l-6-2M84 52l6-2" fill="none" ' + k + '/>'],
        bugs: [
            '<circle cx="50" cy="56" r="28" fill="#ff4d4d" ' + k + '/><path d="M50 28v56" fill="none" ' + k + '/><path d="M34 30c4-10 28-10 32 0z" fill="#26282e" ' + k + '/><circle cx="38" cy="50" r="5" fill="#26282e"/><circle cx="62" cy="50" r="5" fill="#26282e"/><circle cx="40" cy="70" r="5" fill="#26282e"/><circle cx="60" cy="70" r="5" fill="#26282e"/>',
            '<ellipse cx="50" cy="58" rx="22" ry="26" fill="#ffcf33" ' + k + '/><path d="M30 52h40M29 64h42M33 76h34" fill="none" stroke="#26282e" stroke-width="7"/><ellipse cx="30" cy="34" rx="14" ry="10" fill="#dff4ff" ' + k + '/><ellipse cx="70" cy="34" rx="14" ry="10" fill="#dff4ff" ' + k + '/>',
            '<path d="M14 78h64c6 0 10-6 8-12" fill="#b8e07a" ' + k + '/><circle cx="46" cy="56" r="22" fill="#d9925b" ' + k + '/><path d="M46 56c0-8 10-8 10 0s-14 12-18 2 6-18 16-14" fill="none" ' + k + '/><path d="M78 66v-18M86 64v-16" fill="none" ' + k + '/>',
            '<ellipse cx="50" cy="58" rx="24" ry="28" fill="#3f8f6b" ' + k + '/><path d="M50 30v56" fill="none" ' + k + '/><circle cx="50" cy="28" r="10" fill="#26282e"/><path d="M44 20l-8-10M56 20l8-10M26 50l-12-6M74 50l12-6M26 68l-12 4M74 68l12 4" fill="none" ' + k + '/>'],
        shells: [
            '<path d="M50 84c-20 0-34-14-34-32 0-16 12-28 28-28 12 0 22 10 22 22 0 10-8 18-18 18-8 0-14-6-14-14 0-6 4-10 10-10" fill="#ffd9c2" ' + k + '/><path d="M78 80c-6 4-16 4-28 4" fill="none" ' + k + '/>',
            '<path d="M50 84l-30-40c8-16 52-16 60 0z" fill="#ffb3a7" ' + k + '/><path d="M50 84l-18-42M50 84V36M50 84l18-42" fill="none" ' + k + '/><path d="M40 84h20l-4 8h-12z" fill="#ffb3a7" ' + k + '/>',
            '<path d="M50 14l22 66c-12 8-32 8-44 0z" fill="#f6e0b5" ' + k + '/><path d="M40 44h20M34 62h32" fill="none" ' + k + '/>',
            '<path d="M14 58c0-20 16-34 36-34s36 14 36 34c-12 10-60 10-72 0z" fill="#c3d9ff" ' + k + '/><path d="M30 34c4 10 6 20 6 30M50 26v38M70 34c-4 10-6 20-6 30" fill="none" ' + k + '/>'],
        leaves: [
            '<path d="M50 86V14c-10 6-8 14-16 14 2 10-10 10-8 20 6 4-6 14 4 18-2 8 10 10 8 16 6-2 8 4 12 4 4 0 6-6 12-4-2-6 10-8 8-16 10-4-2-14 4-18 2-10-10-10-8-20-8 0-6-8-16-14z" fill="#8fbf4a" ' + k + '/><path d="M50 30v58" fill="none" ' + k + '/>',
            '<path d="M50 86V60L22 70l8-14-16-10 16-4-6-18 18 10 8-24 8 24 18-10-6 18 16 4-16 10 8 14-28-10" fill="#ff7a3d" ' + k + '/>',
            '<path d="M30 88c20-20 34-46 40-74" fill="none" ' + k + '/><path d="M38 76l-14-6M44 66l-16-10M52 54l-14-14M58 42l-10-14M64 30l-6-12M44 72l14 2M50 62l18-2M56 50l16-6M62 38l12-8" fill="none" stroke="#5aa64a" stroke-width="8"/>',
            '<path d="M50 86V54C36 54 16 40 16 22c12-4 22 4 34 16 12-12 22-20 34-16 0 18-20 32-34 32" fill="#ffd84d" ' + k + '/><path d="M50 38v16" fill="none" ' + k + '/>'],
        sweets: [
            '<path d="M50 56v34" fill="none" stroke="#26282e" stroke-width="6"/><circle cx="50" cy="38" r="26" fill="#ff8fc7" ' + k + '/><path d="M50 38c0-8 12-8 12 0s-18 12-22 0 10-22 20-18" fill="none" stroke="#ffffff" stroke-width="5"/>',
            '<circle cx="50" cy="52" r="32" fill="#e6b07a" ' + k + '/><path d="M22 46c10-14 46-14 56 0 0 10-10 6-14 12-6-4-10 6-16 2-6 4-10-6-16-2-4-6-10-2-10-12z" fill="#ff9cc9" ' + k + '/><circle cx="50" cy="52" r="10" fill="#ffffff" ' + k + '/>',
            '<path d="M24 54h52l-8 32H32z" fill="#7fc7ff" ' + k + '/><path d="M20 54c0-20 12-30 30-30s30 10 30 30z" fill="#fff0f5" ' + k + '/><circle cx="50" cy="20" r="7" fill="#ff4d4d" ' + k + '/>',
            '<ellipse cx="50" cy="50" rx="22" ry="16" fill="#ffcf33" ' + k + '/><path d="M28 50l-18-12v24zM72 50l18-12v24z" fill="#ffcf33" ' + k + '/>'],
        rocks: [
            '<path d="M14 60l12-30 24-12 24 12 12 30-36 24z" fill="#8a7fa8" ' + k + '/><path d="M30 54l10-18 10 22 10-22 10 18-20 18z" fill="#c9a8ff" ' + k + '/>',
            '<path d="M18 62c0-18 18-30 36-30s28 10 28 24-14 26-34 26-30-6-30-20z" fill="#b9bcc4" ' + k + '/><path d="M40 52c6-4 14-4 20 0" fill="none" stroke="#ffffff" stroke-width="5"/>',
            '<path d="M50 10l18 22-6 54H38l-6-54z" fill="#9fe7ff" ' + k + '/><path d="M32 32h36M50 10v76" fill="none" ' + k + '/>',
            '<circle cx="50" cy="52" r="34" fill="#d8c3a5" ' + k + '/><path d="M50 52c0-6 8-6 8 0s-14 10-16 0 10-16 20-12 12 16 4 26-26 10-30-4" fill="none" ' + k + '/>']
    })
}
