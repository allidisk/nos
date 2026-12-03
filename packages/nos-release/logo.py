#!/usr/bin/env python3
"""Draws the nOS logo for fastfetch: the n, O and S tiles from the boot screen, in text.

Each tile is 14 by 14 pixels; a line of text holds two rows of pixels, using half blocks in full colour.
Run it to remake logo.txt:  python3 logo.py > logo.txt
"""

TEAL, YELLOW, DARK, INK, WHITE = (0x00, 0xB8, 0xA3), (0xFF, 0xC8, 0x33), (0x26, 0x28, 0x2E), (0x16, 0x18, 0x1C), (0xFF, 0xFF, 0xFF)
SIZE = 14

LETTERS = {
    "n": ["........", "........",
          "XXXXXXX.", "XX....XX", "XX....XX", "XX....XX", "XX....XX", "XX....XX"],
    "O": ["..XXXX..", ".XX..XX.", "XX....XX", "XX....XX", "XX....XX", "XX....XX", ".XX..XX.", "..XXXX.."],
    "S": [".XXXXXXX", "XX......", "XX......", ".XXXXXX.", "......XX", "......XX", "......XX", "XXXXXXX."],
}


def inside(shape, x, y):
    px, py = x + 0.5, y + 0.5
    if shape == "circle":
        return (px - 7) ** 2 + (py - 7) ** 2 <= 49
    r = 4.0   # rounded square, like the tiles' corners
    cx = r if px < r else SIZE - r if px > SIZE - r else px
    cy = r if py < r else SIZE - r if py > SIZE - r else py
    return (px - cx) ** 2 + (py - cy) ** 2 <= r * r


def tile(shape, fill, letter, ink):
    grid = [[fill if inside(shape, x, y) else None for x in range(SIZE)] for y in range(SIZE)]
    for row, line in enumerate(LETTERS[letter]):
        for col, c in enumerate(line):
            if c == "X":
                grid[3 + row][3 + col] = ink
    return grid


def fg(c): return f"\x1b[38;2;{c[0]};{c[1]};{c[2]}m"
def bg(c): return f"\x1b[48;2;{c[0]};{c[1]};{c[2]}m"


def main():
    tiles = [tile("square", TEAL, "n", INK), tile("circle", YELLOW, "O", INK), tile("square", DARK, "S", WHITE)]
    gap = 2
    for line in range(SIZE // 2):
        out = ""
        for i, t in enumerate(tiles):
            if i:
                out += " " * gap
            for x in range(SIZE):
                top, low = t[2 * line][x], t[2 * line + 1][x]
                if top is None and low is None:
                    out += " "
                elif top == low:
                    out += fg(top) + "█\x1b[0m"
                elif top is None:
                    out += fg(low) + "▄\x1b[0m"
                elif low is None:
                    out += fg(top) + "▀\x1b[0m"
                else:
                    out += fg(top) + bg(low) + "▀\x1b[0m"
        print(out)


if __name__ == "__main__":
    main()
