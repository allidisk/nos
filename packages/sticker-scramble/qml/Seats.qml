pragma Singleton
import QtQuick

// Who is holding what. A device is "kb1" (arrows, Space or Enter, Escape), "kb2" (W A S D, E or Shift, Q)
// or a controller ("pad:" and its event device). Each of the four seats is driven by one device, or by the computer.
// Buttons: "a" (act), "b" (back), "start", and "left", "right", "up", "down" (from the D-pad, keys or a flicked stick).
QtObject {
    id: seats
    property var device: ["", "", "", ""]
    property int revision: 0
    // Before a device has a seat, its presses still arrive here, so it can join.
    signal devicePress(string dev, string button)
    signal press(int seat, string button)

    property var axes: ({})        // device -> { x, y } from -1 to 1
    property var keysDown: ({})

    function seatOf(dev) { return device.indexOf(dev); }
    function setDevice(seat, dev) {
        const d = device.slice();
        const was = d.indexOf(dev);
        if (was >= 0 && dev !== "") d[was] = "";
        d[seat] = dev;
        device = d;
        ++revision;
    }
    function clear() { device = ["", "", "", ""]; ++revision; }
    // The stick or keys of a seat, for minigames: { x, y }, x to the right, y down.
    function axis(seat) { const a = axes[device[seat]]; return a ? a : { x: 0, y: 0 }; }
    function held(seat, button) { return !!keysDown[device[seat] + ":" + button]; }

    function report(dev, button, down) {
        const k = dev + ":" + button;
        if (!!keysDown[k] === down) return;
        keysDown[k] = down;
        if (!down) return;
        devicePress(dev, button);
        const s = seatOf(dev);
        if (s >= 0) press(s, button);
    }
    function stick(dev, x, y) { axes[dev] = { x: x, y: y }; }

    // Keyboard: the window passes every key here.
    function key(event, down) {
        if (event.isAutoRepeat) return false;
        const one = { [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
                      [Qt.Key_Space]: "a", [Qt.Key_Return]: "a", [Qt.Key_Enter]: "a", [Qt.Key_Escape]: "b", [Qt.Key_Backspace]: "b", [Qt.Key_P]: "start" };
        const two = { [Qt.Key_A]: "left", [Qt.Key_D]: "right", [Qt.Key_W]: "up", [Qt.Key_S]: "down",
                      [Qt.Key_E]: "a", [Qt.Key_Shift]: "a", [Qt.Key_Q]: "b", [Qt.Key_Tab]: "start" };
        let dev = "", b = one[event.key];
        if (b) dev = "kb1"; else { b = two[event.key]; if (b) dev = "kb2"; }
        if (!dev) return false;
        report(dev, b, down);
        const h = n => !!keysDown[dev + ":" + n];
        stick(dev, (h("right") ? 1 : 0) - (h("left") ? 1 : 0), (h("down") ? 1 : 0) - (h("up") ? 1 : 0));
        return true;
    }
}
