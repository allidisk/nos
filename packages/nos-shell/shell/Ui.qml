pragma Singleton
import QtQuick
import Quickshell

// What is open, and on which screen.
Singleton {
    id: ui
    property bool homeOpen: false
    property bool quickOpen: false
    property bool keysOpen: false  // the on-screen keyboard
    property var screen: Quickshell.screens[0] ?? null
    property var question: null   // { title, text, yes, action }
    property bool overGame: false  // Home opened over a game, by holding a controller's Home button

    function toggleHome(where) {
        if (where) screen = where;
        quickOpen = false;
        homeOpen = !homeOpen;
        Sfx.play(homeOpen ? "home" : "close");
    }
    function toggleQuick(where) {
        if (where) screen = where;
        homeOpen = false;
        quickOpen = !quickOpen;
        Sfx.play(quickOpen ? "tap" : "close");
    }
    function closeAll() { homeOpen = false; quickOpen = false; keysOpen = false; }
    function ask(q) { closeAll(); question = q; Sfx.play("oops"); }
}
