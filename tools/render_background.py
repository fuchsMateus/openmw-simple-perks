"""Builds the perk screen assets from layout.json.

- textures/SimplePerks/background.png: the background with the lines and sockets, in the style of
  Morrowind's windows (dark brown, gold lines and rings). Drawn at half resolution and scaled up
  without smoothing, for a retro look close to the game's.
- textures/SimplePerks/*.png: white pieces (ring, disc, pip, lock) that the UI tints.
- scripts/SimplePerks/layout.lua: the final position of every perk, read by the Lua UI.
  Generated: do not edit by hand, edit layout.json and run this script.

Usage: python render_background.py   (needs Pillow)
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
LAYOUT = HERE / "layout.json"
MOD = HERE.parent
TEX = MOD / "textures" / "SimplePerks"
LUA_LAYOUT = MOD / "scripts" / "SimplePerks" / "layout.lua"

PIXEL = 2  # every drawn pixel becomes PIXEL x PIXEL in the final image

# Palette taken from Morrowind's windows
BG_DARK = (22, 16, 10)
BG_LIGHT = (58, 43, 27)
GOLD = (196, 160, 98)
GOLD_DARK = (120, 92, 52)
SHADOW = (10, 7, 4)
SOCKET_FILL = (30, 22, 14)

ROTATE = {
    # turns (x, y) of the upright tree, y up, into a screen offset (y down)
    "up": lambda x, y: (x, -y),
    "down": lambda x, y: (-x, y),
    "left": lambda x, y: (-y, -x),
    "right": lambda x, y: (y, x),
}


def tree_positions(layout):
    """Final positions (in the full-size image) of every node, per tree."""
    c = layout["canvas"] / 2
    s, rd = layout["scale"], layout["rootDistance"]
    out = {}
    for tree in layout["trees"]:
        rot = ROTATE[tree["direction"]]
        pos = {}
        for nid, (x, y) in tree["nodes"].items():
            dx, dy = rot(x * s, y * s + rd)
            pos[nid] = (c + dx, c + dy)
        out[tree["id"]] = pos
    return out


def background(size):
    """Brown background with a dark parchment grain and a vignette."""
    noise = Image.effect_noise((size, size), 48).filter(ImageFilter.GaussianBlur(1.2))
    coarse = Image.effect_noise((size // 8, size // 8), 64).resize((size, size), Image.BILINEAR)
    mix = ImageChops.blend(noise, coarse, 0.55)
    dark = Image.new("RGB", (size, size), BG_DARK)
    light = Image.new("RGB", (size, size), BG_LIGHT)
    img = Image.composite(light, dark, mix.point(lambda v: int(v * 0.55)))
    # vignette: darkens the edges
    vig = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(vig)
    r = size * 0.62
    for i in range(40):
        k = i / 39
        rr = r * (1.15 - 0.55 * k)
        d.ellipse([size / 2 - rr, size / 2 - rr, size / 2 + rr, size / 2 + rr], fill=int(40 + 215 * k))
    vig = vig.filter(ImageFilter.GaussianBlur(size / 20))
    return Image.composite(img, Image.new("RGB", (size, size), SHADOW), vig)


def frame(d, size):
    """Double gold frame, like the game's windows."""
    for inset, color, w in ((3, SHADOW, 3), (4, GOLD_DARK, 1), (6, GOLD, 1), (9, GOLD_DARK, 1)):
        d.rectangle([inset, inset, size - 1 - inset, size - 1 - inset], outline=color, width=w)
    # diamond corners
    for cx, cy in ((9, 9), (size - 10, 9), (9, size - 10), (size - 10, size - 10)):
        d.polygon([(cx, cy - 5), (cx + 5, cy), (cx, cy + 5), (cx - 5, cy)], fill=GOLD, outline=SHADOW)


def edge(d, a, b, r_from, r_to, arrow=True):
    """Line from a to b, starting and ending at the edge of the rings."""
    ax, ay = a
    bx, by = b
    dist = math.hypot(bx - ax, by - ay)
    ux, uy = (bx - ax) / dist, (by - ay) / dist
    sx, sy = ax + ux * r_from, ay + uy * r_from
    ex, ey = bx - ux * (r_to + 1), by - uy * (r_to + 1)
    head = 6
    lx, ly = (ex - ux * head, ey - uy * head) if arrow else (ex, ey)
    d.line([(sx, sy), (lx, ly)], fill=SHADOW, width=4)
    d.line([(sx, sy), (lx, ly)], fill=GOLD_DARK, width=2)
    d.line([(sx, sy), (lx, ly)], fill=GOLD, width=1)
    if arrow:
        px, py = -uy, ux
        tri = [(ex, ey), (lx + px * 3.5, ly + py * 3.5), (lx - px * 3.5, ly - py * 3.5)]
        d.polygon(tri, fill=GOLD, outline=SHADOW)


def socket(d, p, r, root=False):
    """Dark socket under a perk. The ring itself is drawn by the UI (ring.png), tinted by
    the perk's state, so there is a single ring and it always lines up with the icon."""
    x, y = p
    d.ellipse([x - r - 1, y - r - 1, x + r + 1, y + r + 1], fill=SHADOW)
    d.ellipse([x - r + 1, y - r + 1, x + r - 1, y + r - 1], fill=SOCKET_FILL)


def hub(d, c, r):
    """Central circle the four trees branch out from."""
    x, y = c
    d.ellipse([x - r - 3, y - r - 3, x + r + 3, y + r + 3], fill=SHADOW)
    d.ellipse([x - r, y - r, x + r, y + r], fill=GOLD_DARK)
    d.ellipse([x - r + 1, y - r + 1, x + r - 1, y + r - 1], outline=GOLD)
    d.ellipse([x - r + 4, y - r + 4, x + r - 4, y + r - 4], fill=SOCKET_FILL, outline=GOLD_DARK)
    # Empty inside: only the free points number, drawn by the UI, sits in the middle.


def lua_str(v):
    return '"' + str(v).replace('\\', '\\\\').replace('"', '\\"') + '"'


def write_lua_layout(layout, positions):
    """Writes scripts/SimplePerks/layout.lua with the final positions (full image pixels)."""
    c = layout["canvas"] / 2
    out = ["-- Generated by tools/render_background.py from tools/layout.json. Do not edit by hand.",
           "return {",
           f"    canvas = {layout['canvas']},",
           f"    hub = {{ x = {c:g}, y = {c:g}, r = {layout['hubRadius']} }},",
           f"    nodeRadius = {layout['nodeRadius']},",
           f"    rootRadius = {layout['rootRadius']},",
           "    trees = {"]
    for tree in layout["trees"]:
        pos = positions[tree["id"]]
        root = next(iter(tree["nodes"]))
        out.append("        {")
        out.append(f"            id = {lua_str(tree['id'])}, name = {lua_str(tree['name'])}, direction = {lua_str(tree['direction'])},")
        out.append(f"            root = {lua_str(root)},")
        tx, ty = tree["title"]
        out.append(f"            title = {{ x = {tx}, y = {ty} }},")
        out.append("            order = { " + ", ".join(lua_str(n) for n in tree["nodes"]) + " },")
        out.append("            nodes = {")
        for nid in tree["nodes"]:
            x, y = pos[nid]
            out.append(f"                {nid} = {{ x = {round(x, 1):g}, y = {round(y, 1):g} }},")
        out.append("            },")
        out.append("            edges = {")
        for a, b in tree["edges"]:
            out.append(f"                {{ {lua_str(a)}, {lua_str(b)} }},")
        out.append("            },")
        out.append("        },")
    out += ["    },", "}", ""]
    LUA_LAYOUT.parent.mkdir(parents=True, exist_ok=True)
    LUA_LAYOUT.write_text("\n".join(out), encoding="utf-8", newline="\n")


def write_pieces():
    """White pieces with transparency; the UI tints them with props.color."""
    def save(img, name):
        img.save(TEX / name)

    n = 64
    # Ring: a thick band with a dark outline on both sides, drawn large and scaled down for
    # smooth edges. The band is opaque and wide enough to cover the corners of the square
    # icon (the UI sizes the icon so its corners fall in the middle of the band).
    big = 256
    ring = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(ring)
    def circle(rad, fill):
        c = big / 2
        d.ellipse([c - rad, c - rad, c + rad, c + rad], fill=fill)
    R = big / 2 - 1
    circle(R, (0, 0, 0, 255))                       # outer outline
    circle(R - 8, (255, 255, 255, 255))             # bright edge
    circle(R - 14, (196, 196, 196, 255))            # band body
    circle(R - 26, (255, 255, 255, 255))            # bright inner edge
    circle(R - 31, (0, 0, 0, 255))                  # inner outline
    circle(R - 38, (0, 0, 0, 0))                    # hole
    ring = ring.resize((n, n), Image.LANCZOS)
    save(ring, "ring.png")

    disc = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ImageDraw.Draw(disc).ellipse([1, 1, n - 2, n - 2], fill=(255, 255, 255, 255))
    save(disc, "disc.png")

    glow = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for i in range(12):
        a = int(150 * (1 - i / 12))
        gd.ellipse([i, i, n - 1 - i, n - 1 - i], outline=(255, 255, 255, a), width=1)
    save(glow, "glow.png")

    pip = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pip)
    pd.ellipse([0, 0, 15, 15], fill=(0, 0, 0, 255))
    pd.ellipse([2, 2, 13, 13], fill=(255, 255, 255, 255))
    save(pip, "pip.png")

    lock = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lock)
    ld.rectangle([2, 7, 13, 15], fill=(0, 0, 0, 255))
    ld.rectangle([3, 8, 12, 14], fill=(255, 255, 255, 255))
    ld.arc([4, 1, 11, 11], 180, 360, fill=(0, 0, 0, 255), width=3)
    ld.arc([5, 2, 10, 10], 180, 360, fill=(255, 255, 255, 255), width=1)
    ld.point([(7, 10), (8, 10), (7, 11), (8, 11)], fill=(0, 0, 0, 255))
    save(lock, "lock.png")

    # plain white: backgrounds and borders tinted by the UI
    save(Image.new("RGBA", (4, 4), (255, 255, 255, 255)), "white.png")

    # inventory button icon
    b = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    bd = ImageDraw.Draw(b)
    for rad, col in ((15, SHADOW), (14, GOLD)):
        pts = []
        for i in range(8):
            t = math.radians(i * 45 - 90)
            rr = rad if i % 2 == 0 else rad * 0.32
            pts.append((16 + math.cos(t) * rr, 16 + math.sin(t) * rr))
        bd.polygon(pts, fill=col)
    save(b, "button.png")


def main():
    layout = json.loads(LAYOUT.read_text(encoding="utf-8"))
    full = layout["canvas"]
    size = full // PIXEL
    k = 1 / PIXEL
    img = background(size)
    d = ImageDraw.Draw(img)
    frame(d, size)

    c = (size / 2, size / 2)
    hub_r = layout["hubRadius"] * k
    node_r = 10
    root_r = 13
    positions = {tid: {n: (x * k, y * k) for n, (x, y) in pos.items()} for tid, pos in tree_positions(layout).items()}

    # lines from the hub to each root
    for tree in layout["trees"]:
        root = next(iter(tree["nodes"]))
        edge(d, c, positions[tree["id"]][root], hub_r, root_r, arrow=False)

    # links inside each tree; the direction is clear since everything opens out from the root
    for tree in layout["trees"]:
        pos = positions[tree["id"]]
        root = next(iter(tree["nodes"]))
        for a, b in tree["edges"]:
            edge(d, pos[a], pos[b], root_r if a == root else node_r, node_r, arrow=False)

    # sockets on top of the lines
    for tree in layout["trees"]:
        pos = positions[tree["id"]]
        root = next(iter(tree["nodes"]))
        for nid, p in pos.items():
            socket(d, p, root_r if nid == root else node_r, root=nid == root)
    hub(d, c, hub_r)

    TEX.mkdir(parents=True, exist_ok=True)
    img = img.resize((full, full), Image.NEAREST)
    img.save(TEX / "background.png")
    write_pieces()
    write_lua_layout(layout, tree_positions(layout))
    print(f"Built: {TEX} and {LUA_LAYOUT}")


if __name__ == "__main__":
    main()
