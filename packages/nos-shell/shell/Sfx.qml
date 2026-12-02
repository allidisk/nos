pragma Singleton
import QtQuick
import Quickshell
import Nos.Core

Singleton {
    function play(name) { Sound.play(name); }
}
