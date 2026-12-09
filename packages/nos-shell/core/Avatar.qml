import QtQuick
import Nos.Core

// A face made of simple shapes, or a Uling picture when there is one. Shows the current user unless told otherwise.
Image {
    property int shape: Settings.avatarShape
    property int skin: Settings.avatarColor
    property int face: Settings.avatarFace
    property string picture: Settings.avatarPicture   // a data: URL from a Uling, or empty for the shape face
    readonly property var skins: ["#ffc833", "#5fd0c0", "#ff9a7a", "#a98bff", "#8fd15b", "#7db8ff"]
    readonly property var bodies: [
        '<circle cx="50" cy="50" r="46"/>',
        '<rect x="6" y="6" width="88" height="88" rx="30"/>',
        '<path d="M50 3c15 20 43 33 43 56a43 38 0 0 1-86 0C7 36 35 23 50 3z"/>',
        '<circle cx="50" cy="24" r="21"/><circle cx="24" cy="46" r="21"/><circle cx="76" cy="46" r="21"/><circle cx="34" cy="75" r="21"/><circle cx="66" cy="75" r="21"/><circle cx="50" cy="52" r="26"/>']
    readonly property string pen: 'fill="none" stroke="#26282e" stroke-width="5" stroke-linecap="round"'
    readonly property var faces: [
        '<circle cx="36" cy="50" r="6"/><circle cx="64" cy="50" r="6"/><path d="M38 66q12 11 24 0" ' + pen + '/>',
        '<path d="M28 52q8-11 16 0M56 52q8-11 16 0M42 67h16" ' + pen + '/>',
        '<circle cx="36" cy="50" r="10" fill="#fff"/><circle cx="64" cy="50" r="10" fill="#fff"/><circle cx="38" cy="51" r="5"/><circle cx="62" cy="51" r="5"/><circle cx="50" cy="70" r="5"/>',
        '<rect x="26" y="43" width="22" height="13" rx="6"/><rect x="52" y="43" width="22" height="13" rx="6"/><rect x="44" y="46" width="12" height="4"/><path d="M42 68q10 5 18-3" ' + pen + '/>']
    sourceSize: Qt.size(width * 2, height * 2)
    source: picture !== "" ? picture : Settings.drawing('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><g fill="'
        + (skins[skin] ?? skins[0]) + '">' + (bodies[shape] ?? bodies[0]) + '</g><g fill="#26282e">' + (faces[face] ?? faces[0]) + '</g></svg>')
}
