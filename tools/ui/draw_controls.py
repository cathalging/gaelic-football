"""Draws the menu controls (buttons, panels, sliders, icons) as pixel art.

    pip install pillow
    python tools/ui/draw_controls.py

Then run tools/ui/build_theme.gd if a margin or a file name changed. Each picture is drawn
one pixel per art pixel and saved SCALE times larger, because Godot draws a stretched
box's corners at the size they have in the file.
"""
from pathlib import Path
from PIL import Image

SCALE = 4
OUT = Path(__file__).resolve().parents[2] / "assets" / "sprites" / "ui"

CLEAR = (0, 0, 0, 0)
OUTLINE = (22, 20, 30)
SLATE = {"top": (92, 100, 128), "face": (58, 63, 88), "low": (40, 43, 63)}
SLATE_LIT = {"top": (126, 137, 170), "face": (76, 83, 114), "low": (52, 57, 82)}
SLATE_OFF = {"top": (52, 55, 72), "face": (42, 44, 60), "low": (34, 36, 50)}
GREEN = {"top": (116, 200, 104), "face": (50, 136, 58), "low": (34, 96, 48)}
PANEL = {"top": (66, 71, 96), "face": (32, 34, 50), "low": (24, 25, 38)}
ROW_LIT = {"top": (84, 158, 84), "face": (40, 84, 58), "low": (30, 62, 48)}
WELL = {"top": (18, 18, 28), "face": (24, 25, 38), "low": (52, 56, 78)}
GOLD = (255, 200, 60)
CREAM = (255, 250, 232)


def save(name, img):
    big = img.resize((img.width * SCALE, img.height * SCALE), Image.NEAREST)
    big.save(OUT / f"{name}.png")


def canvas(w, h):
    return Image.new("RGBA", (w, h), CLEAR)


def slab(w, h, tone, lip=2, drop=0):
    """An outlined block with notched corners, lit along the top and dark along the bottom.
    `drop` leaves empty rows at the top, so that a pressed button sinks."""
    img = canvas(w, h)
    top = drop
    for y in range(top, h):
        for x in range(w):
            edge_x, edge_y = min(x, w - 1 - x), min(y - top, h - 1 - y)
            if edge_x + edge_y == 0:
                continue
            if edge_x == 0 or edge_y == 0 or edge_x + edge_y == 2 and edge_x == edge_y == 1:
                colour = OUTLINE
            elif y - top == 1:
                colour = tone["top"]
            elif h - 2 - y < lip:
                colour = tone["low"]
            else:
                colour = tone["face"]
            img.putpixel((x, y), (*colour, 255))
    return img


def frame(w, h, colour):
    """A hollow outline, drawn over a control to show it has the focus."""
    img = canvas(w, h)
    for y in range(h):
        for x in range(w):
            ex, ey = min(x, w - 1 - x), min(y, h - 1 - y)
            if ex + ey >= 1 and (min(ex, ey) == 0 or ex == ey == 1):
                img.putpixel((x, y), (*colour, 255))
    return img


def art(rows, colours):
    img = canvas(len(rows[0]), len(rows))
    for y, row in enumerate(rows):
        for x, key in enumerate(row):
            if key != ".":
                img.putpixel((x, y), (*colours[key], 255))
    return img


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    save("button", slab(12, 12, SLATE))
    save("button_hover", slab(12, 12, SLATE_LIT))
    save("button_pressed", slab(12, 12, GREEN, lip=1, drop=1))
    save("button_disabled", slab(12, 12, SLATE_OFF, lip=1))
    save("focus", frame(12, 12, GOLD))
    save("panel", slab(12, 12, PANEL, lip=1))
    save("panel_highlight", slab(12, 12, ROW_LIT, lip=1))
    save("well", slab(12, 12, WELL, lip=1))
    save("tab_selected", slab(12, 12, GREEN, lip=1))
    save("slider_track", slab(8, 6, WELL, lip=1))
    save("slider_fill", slab(8, 6, GREEN, lip=1))
    save("grabber", slab(6, 10, SLATE_LIT, lip=1))
    save("grabber_lit", slab(6, 10, {"top": CREAM, "face": GOLD, "low": (196, 132, 40)}, lip=1))

    ink = {"#": CREAM, "o": OUTLINE}
    arrow = ["...##", "..###", ".####", "#####", ".####", "..###", "...##"]
    save("arrow_left", art(arrow, ink))
    save("arrow_right", art([r[::-1] for r in arrow], ink))
    save("arrow_down", art(["#######", ".#####.", "..###..", "...#..."], ink))

    box = slab(9, 9, WELL, lip=1)
    save("check_off", box)
    ticked = box.copy()
    for x, y in ((2, 4), (3, 5), (4, 6), (5, 5), (5, 4), (6, 3), (6, 2), (2, 5), (3, 6), (4, 5)):
        ticked.putpixel((x, y), (*GOLD, 255))
    save("check_on", ticked)


main()
