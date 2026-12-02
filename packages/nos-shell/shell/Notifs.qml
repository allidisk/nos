pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: notifs
    property var popups: []
    readonly property var history: server.trackedNotifications.values
    function hide(n) { popups = popups.filter(p => p !== n); }
    function clear() { for (const n of Array.from(history)) n.dismiss(); }

    NotificationServer {
        id: server
        keepOnReload: false
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            n.tracked = true;
            n.closed.connect(() => notifs.hide(n));
            notifs.popups = [n].concat(notifs.popups.filter(p => p !== n)).slice(0, 4);
            Sfx.play("notify");
        }
    }
}
