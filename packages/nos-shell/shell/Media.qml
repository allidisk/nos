pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Whatever is playing: our apps, Firefox, or anything else that says so.
Singleton {
    id: media
    readonly property var all: Mpris.players.values
    property var last: null
    // What is playing now; otherwise the last thing that was.
    readonly property var player: all.find(p => p.isPlaying) ?? (all.includes(last) ? last : all.find(p => p.playbackState !== MprisPlaybackState.Stopped) ?? null)
    readonly property bool any: player !== null && player.playbackState !== MprisPlaybackState.Stopped
    onPlayerChanged: if (player) last = player
    function toggle() { if (player && player.canTogglePlaying) player.togglePlaying(); }
    function next() { if (player && player.canGoNext) player.next(); }
    function previous() { if (player && player.canGoPrevious) player.previous(); }
}
