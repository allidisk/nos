// Pretend controllers, for trying Controller Setup on a computer with none. Not installed.
//   fakepad left|right|pad|script [address]
// It presses its buttons one after another and turns its sticks in circles until stopped.
#include <cmath>
#include <cstdio>
#include <cstring>
#include <libevdev/libevdev-uinput.h>
#include <libevdev/libevdev.h>
#include <unistd.h>
#include <vector>

int main(int argc, char **argv) {
    const char *kind = argc > 1 ? argv[1] : "pad";
    libevdev *d = libevdev_new();
    std::vector<int> keys;
    std::vector<int> axes;
    if (!strcmp(kind, "left")) {
        libevdev_set_name(d, "Nintendo Switch Left Joy-Con");
        libevdev_set_id_product(d, 0x2006);
        keys = {BTN_DPAD_UP, BTN_DPAD_DOWN, BTN_DPAD_LEFT, BTN_DPAD_RIGHT, BTN_TL, BTN_TL2, BTN_SELECT, BTN_THUMBL, BTN_Z};
        axes = {ABS_X, ABS_Y};
    } else if (!strcmp(kind, "right")) {
        libevdev_set_name(d, "Nintendo Switch Right Joy-Con");
        libevdev_set_id_product(d, 0x2007);
        keys = {BTN_SOUTH, BTN_EAST, BTN_NORTH, BTN_WEST, BTN_TR, BTN_TR2, BTN_START, BTN_MODE, BTN_THUMBR};
        axes = {ABS_RX, ABS_RY};
    } else {  // pad, or script
        libevdev_set_name(d, "Pretend Controller");
        libevdev_set_id_product(d, 0x0001);
        keys = {BTN_SOUTH, BTN_EAST, BTN_NORTH, BTN_WEST, BTN_TL, BTN_TR, BTN_SELECT, BTN_START, BTN_MODE, BTN_THUMBL, BTN_THUMBR, BTN_TRIGGER_HAPPY1};
        axes = {ABS_X, ABS_Y, ABS_RX, ABS_RY, ABS_Z, ABS_RZ, ABS_HAT0X, ABS_HAT0Y};
    }
    libevdev_set_phys(d, argc > 2 ? argv[2] : "aa:bb:cc:00:00:01");   // uinput cannot set an address; Controller Setup falls back to this
    libevdev_set_id_bustype(d, BUS_BLUETOOTH);
    libevdev_set_id_vendor(d, 0x057e);
    for (int k : keys) libevdev_enable_event_code(d, EV_KEY, k, nullptr);
    for (int a : axes) {
        input_absinfo info{};
        const bool hat = a == ABS_HAT0X || a == ABS_HAT0Y, pull = a == ABS_Z || a == ABS_RZ;
        info.minimum = hat ? -1 : pull ? 0 : -32767;
        info.maximum = hat ? 1 : pull ? 255 : 32767;
        libevdev_enable_event_code(d, EV_ABS, a, &info);
    }
    const bool script = !strcmp(kind, "script");
    if (script) libevdev_set_name(d, "Scripted Controller"), libevdev_set_id_vendor(d, 0x045e);
    libevdev_uinput *u;
    if (libevdev_uinput_create_from_device(d, LIBEVDEV_UINPUT_OPEN_MANAGED, &u) < 0) { perror("uinput"); return 1; }
    std::printf("%s is %s\n", libevdev_get_name(d), libevdev_uinput_get_devnode(u));
    std::fflush(stdout);
    // fakepad script: one press per line from stdin: south east north west tl tr mode start up down left right,
    // or "stick x y" (-1..1), and an optional hold time in ms ("mode 1500").
    if (script) {
        char line[128];
        while (std::fgets(line, sizeof line, stdin)) {
            char what[32] = {};
            double a = 0, b = 0;
            int n = std::sscanf(line, "%31s %lf %lf", what, &a, &b);
            if (n < 1) continue;
            if (!strcmp(what, "rstick")) {
                libevdev_uinput_write_event(u, EV_ABS, ABS_RX, int(a * 32767));
                libevdev_uinput_write_event(u, EV_ABS, ABS_RY, int(b * 32767));
                libevdev_uinput_write_event(u, EV_SYN, SYN_REPORT, 0);
                continue;
            }
            if (!strcmp(what, "stick")) {
                libevdev_uinput_write_event(u, EV_ABS, ABS_X, int(a * 32767));
                libevdev_uinput_write_event(u, EV_ABS, ABS_Y, int(b * 32767));
                libevdev_uinput_write_event(u, EV_SYN, SYN_REPORT, 0);
                continue;
            }
            const struct { const char *name; int type, code, value; } map[] = {
                {"south", EV_KEY, BTN_SOUTH, 1}, {"east", EV_KEY, BTN_EAST, 1}, {"north", EV_KEY, BTN_NORTH, 1}, {"west", EV_KEY, BTN_WEST, 1},
                {"tl", EV_KEY, BTN_TL, 1}, {"tr", EV_KEY, BTN_TR, 1}, {"mode", EV_KEY, BTN_MODE, 1}, {"start", EV_KEY, BTN_START, 1},
                {"up", EV_ABS, ABS_HAT0Y, -1}, {"down", EV_ABS, ABS_HAT0Y, 1}, {"left", EV_ABS, ABS_HAT0X, -1}, {"right", EV_ABS, ABS_HAT0X, 1}};
            for (const auto &m : map) {
                if (strcmp(m.name, what)) continue;
                libevdev_uinput_write_event(u, m.type, m.code, m.value);
                libevdev_uinput_write_event(u, EV_SYN, SYN_REPORT, 0);
                usleep(n >= 2 ? int(a * 1000) : 80000);
                libevdev_uinput_write_event(u, m.type, m.code, 0);
                libevdev_uinput_write_event(u, EV_SYN, SYN_REPORT, 0);
            }
        }
        return 0;
    }
    for (long t = 0;; ++t) {
        const double a = t * 0.08;
        for (int ax : axes) {
            int v = 0;
            if (ax == ABS_X || ax == ABS_RX) v = int(std::cos(a) * 30000);
            else if (ax == ABS_Y || ax == ABS_RY) v = int(std::sin(a) * 30000);
            else if (ax == ABS_Z || ax == ABS_RZ) v = int((std::sin(a) + 1) * 127);
            else if (ax == ABS_HAT0X) v = (t / 10) % 4 == 1 ? 1 : (t / 10) % 4 == 3 ? -1 : 0;
            else if (ax == ABS_HAT0Y) v = (t / 10) % 4 == 0 ? -1 : (t / 10) % 4 == 2 ? 1 : 0;
            libevdev_uinput_write_event(u, EV_ABS, ax, v);
        }
        if (t % 10 == 0) {
            const int now = keys[(t / 10) % keys.size()], before = keys[(t / 10 + keys.size() - 1) % keys.size()];
            libevdev_uinput_write_event(u, EV_KEY, before, 0);
            libevdev_uinput_write_event(u, EV_KEY, now, 1);
        }
        libevdev_uinput_write_event(u, EV_SYN, SYN_REPORT, 0);
        usleep(100000);
    }
}
