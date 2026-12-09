pragma Singleton
import QtQuick
import Nos.Core

// The theme contract: components read these and nothing else (see ROADMAP.md).
QtObject {
    readonly property var duos: [
        ["Lagoon", "#00b8a3", "#ffc833"], ["Sherbet", "#ff8a5c", "#ffd9e3"], ["Orchard", "#7ccb3f", "#ff9eb5"],
        ["Skate", "#5aa9ff", "#ffe04a"], ["Grape", "#a98bff", "#b9e94a"], ["Pebble", "#9aa5b8", "#f2b880"]]
    readonly property var duo: duos[Math.max(0, Math.min(duos.length - 1, Settings.duo))]
    readonly property bool dark: Settings.dark
    // Stronger contrast (Settings, Accessibility): darker words and lines, and cards that stand off the background.
    readonly property bool strong: Settings.contrast

    readonly property color a: duo[1]
    readonly property color b: duo[2]
    readonly property color ink: strong ? (dark ? "#ffffff" : "#0e0f11") : dark ? "#f3f4f6" : "#26282e"
    readonly property color soft: strong ? (dark ? "#d9dce3" : "#33363d") : dark ? "#a8adb9" : "#646873"
    readonly property color bg: strong ? (dark ? "#111215" : "#cfd1d6") : dark ? "#24262b" : "#e9eaec"
    readonly property color card: dark ? "#32353c" : "#ffffff"
    readonly property color well: strong ? (dark ? "#202227" : "#e2e3e7") : dark ? "#292c32" : "#f1f2f4"
    readonly property color line: strong ? (dark ? "#8f949e" : "#6f747e") : dark ? "#454952" : "#d9dbe0"
    readonly property color onColor: "#16181c"
    readonly property color stop: "#ff7a66"
    readonly property color shade: dark ? "#66000000" : "#261b1e28"
    readonly property var tiles: ["#ffd25e", "#6fd3c5", "#ffa9bd", "#a9c8ff", "#c9ced8", "#b9e28a", "#cbb8ff", "#ffbf9b"]

    readonly property int rSmall: 8
    readonly property int r: 14
    readonly property int rLarge: 22
    readonly property int fast: Settings.motion ? 120 : 0
    readonly property int med: Settings.motion ? 260 : 0
    readonly property int spring: Easing.OutBack
    readonly property int out: Easing.OutCubic
    readonly property string font: "Nunito"
}
