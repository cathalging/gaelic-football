"""Draw the spectator sprites for the stands, pixel by pixel.

    pip install pillow
    python tools/sprites/draw_crowd.py

Writes assets/sprites/stadium/crowd.png and crowd_kit.png (the shirt and flag, in greys,
tinted per spectator in game). Cells are CELL px; columns are the poses, rows are the
looks, first seen from the front and then the same looks from behind. scenes/match/crowd.gd
relies on this layout.
"""
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets/sprites/stadium"
CELL = (13, 18)
POSES = 5   # resting, clapping, arms up, waving a flag, under an umbrella

SKINS = {"a": ((214, 152, 112), (172, 112, 80)), "b": ((236, 180, 140), (196, 136, 100)),
         "c": ((134, 86, 58), (100, 62, 42))}
# Skin, hair.
LOOKS = [("b", (78, 50, 34)), ("a", (40, 28, 26)), ("b", (176, 128, 70)),
         ("c", (30, 24, 26)), ("b", (150, 150, 156)), ("a", (146, 74, 40))]
OUTLINE = (24, 22, 32)
SHIRT, SHIRT_SHADE = (232, 232, 236), (170, 170, 184)

# o outline, h hair, s skin, d skin in shade, k shirt, j shirt in shade, f flag
HEAD_FRONT = ["....ooooo....", "...ohhhhho...", "...ohsssho...", "...osssddo...", "...osssddo...", "....osddo...."]
HEAD_BACK = ["....ooooo....", "...ohhhhho...", "...ohhhhho...", "...ohhhhho...", "...osssddo...", "....osddo...."]
BLANK = "............."
REST = ["..okkkkkjjo..", ".okkkkkkjjjo.", ".okokkkkjojo.", ".okokkkkjojo.", ".osokkkkjoso.", "..ookkkkjoo..", "...okkkkjo..."]
CLAP = ["..okkkkkjjo..", ".okkkkkkjjjo.", ".okokssdkojo.", ".okkksssjjjo.", "..ookkkkjoo..", "...okkkkjo...", "...okkkkjo..."]
BODY_UP = ["..okkkkkjjo..", "..okkkkkjjo..", "...okkkkjo...", "...okkkkjo...", "...okkkkjo...", "...okkkkjo...", "...okkkkjo..."]


UMBRELLA = ["....ooooo....", "..ookkkjkoo..", ".okkjkkjkkjo.", "okkkjkkjkkkjo", "ooooooooooooo"]


def arms_up(head):
    """The same head with both arms raised beside it."""
    rows = [BLANK, ".oo.......oo.", "osso.....osso", "osso" + head[0][4:9] + "osso"]
    for i, row in enumerate(head[1:]):
        left, right = ("oko", "ojo") if i > 0 else ("oso", "oso")
        rows.append(left + row[3:10] + right)
    return rows


def flag(rows):
    """Swap the raised right hand for one holding a small flag."""
    rows = list(rows)
    rows[0] = rows[0][:8] + "offfo"
    rows[1] = rows[1][:8] + "offfo"
    rows[2] = rows[2][:8] + "offfo"
    return rows


def pose_rows(pose, back):
    head = HEAD_BACK if back else HEAD_FRONT
    if pose == 0:
        rows = head + REST
    elif pose == 4:
        rows = UMBRELLA + head + REST
    elif pose == 1:
        rows = head + (REST if back else CLAP)
    else:
        rows = arms_up(head) + BODY_UP
        if pose == 3:
            rows = flag(rows)
    rows = [BLANK] * (CELL[1] - len(rows)) + rows
    assert len(rows) == CELL[1] and all(len(r) == CELL[0] for r in rows), (pose, back, rows)
    return rows


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    size = (CELL[0] * POSES, CELL[1] * len(LOOKS) * 2)
    body, kit = Image.new("RGBA", size), Image.new("RGBA", size)
    for row in range(len(LOOKS) * 2):
        skin, hair = LOOKS[row % len(LOOKS)]
        colours = {"o": OUTLINE, "h": hair, "s": SKINS[skin][0], "d": SKINS[skin][1]}
        for pose in range(POSES):
            for y, line in enumerate(pose_rows(pose, row >= len(LOOKS))):
                for x, c in enumerate(line):
                    at = (pose * CELL[0] + x, row * CELL[1] + y)
                    if c in colours:
                        body.putpixel(at, (*colours[c], 255))
                    elif c in "kjf":
                        kit.putpixel(at, (*(SHIRT_SHADE if c == "j" else SHIRT), 255))
    body.save(OUT / "crowd.png")
    kit.save(OUT / "crowd_kit.png")


if __name__ == "__main__":
    main()
