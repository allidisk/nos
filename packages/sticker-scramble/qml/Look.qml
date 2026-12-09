pragma Singleton
import QtQuick

// Colors, type and sizes for the whole game.
QtObject {
    readonly property string font: "Nunito"
    readonly property color ink: "#26282e"
    readonly property color soft: "#6b6f7a"
    readonly property color paper: "#fffaf0"
    readonly property color card: "#ffffff"
    readonly property color sky: "#bfe6ff"
    readonly property color sea: "#7cc7e8"
    readonly property color grass: "#9ad66b"
    readonly property color sand: "#f3e3b5"
    readonly property color shade: "#33000000"
    // Each seat has its own color, used for its panel, its cards and its team.
    readonly property var seat: ["#ff7a66", "#3fb8a8", "#f2b705", "#9b7bff"]
    readonly property var seatName: ["Coral", "Teal", "Sun", "Violet"]
    // The colors of the spaces on the trail.
    readonly property var space: ({ sticker: "#ffd23f", two: "#ff9f43", gust: "#e8eef2", trade: "#4ecdc4",
                                    card: "#b388ff", surprise: "#ff8fc7", start: "#ffffff" })
    readonly property var spaceName: ({ sticker: "Sticker", two: "Two stickers", gust: "Gust", trade: "Trade",
                                        card: "Card", surprise: "Surprise", start: "Start" })
    readonly property int r: 18
}
