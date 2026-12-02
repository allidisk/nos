#!/usr/bin/env python3
"""Writes the two terminal color schemes. Text colors are picked to stay readable on their background."""
import sys

DARK = dict(bg="1d1f24", fg="f3f4f6", normal="4a4e59 ff7a66 5fd0a0 ffc833 7db8ff c3a6ff 4fd6c6 d9dbe0", bright="7b8191 ff9d8d 8be3bd ffdb70 a9d0ff d8c5ff 86e8dc ffffff")
LIGHT = dict(bg="ffffff", fg="26282e", normal="26282e c2402c 1d7a4c 8a6100 1f5fbf 7345c9 007a6c 646873", bright="646873 d95843 2a9460 a87600 3a78d6 8a5fdc 00917f 26282e")

def rgb(h):
    return ",".join(str(int(h[i:i + 2], 16)) for i in (0, 2, 4))

for name, c in (("NosDark", DARK), ("NosLight", LIGHT)):
    out = ["[General]", f"Description={name}", "Opacity=1", "Wallpaper=", ""]
    for key, value in (("Background", c["bg"]), ("BackgroundIntense", c["bg"]), ("Foreground", c["fg"]), ("ForegroundIntense", c["fg"])):
        out += [f"[{key}]", f"Color={rgb(value)}", ""]
    for i, (n, b) in enumerate(zip(c["normal"].split(), c["bright"].split())):
        out += [f"[Color{i}]", f"Color={rgb(n)}", "", f"[Color{i}Intense]", f"Color={rgb(b)}", ""]
    with open(f"{sys.argv[1]}/{name}.colorscheme", "w") as f:
        f.write("\n".join(out))
