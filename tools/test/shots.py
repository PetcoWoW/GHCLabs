# Wireframes of GHCLabs' screens and how much of each is dead space, from the load test's record of where every
# text and box landed (GHC_SHOTS). The game isn't drawing these: boxes are frames, letters are the test's estimates.
#   GHC_SHOTS=/tmp/shots.json GHC_LOOK=cozy GHC_TEXT=0 python3 tools/test/labtest.py .
#   python3 tools/test/shots.py /tmp/shots.json out_dir [key ...]
import json, os, sys
from PIL import Image, ImageDraw, ImageFont

CELL = 8      # px of the window per grid cell
REACH = 16    # a cell this close to a text or a control counts as used


def font(size):
    for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/dejavu/DejaVuSans.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, max(8, int(size * 0.92)))
    return ImageFont.load_default()


def dead(shot):
    """share of the window that's empty: no text or control within REACH px"""
    l, r, t, b = shot["root"]
    w, h = int((r - l) // CELL), int((t - b) // CELL)
    if w <= 0 or h <= 0:
        return 0.0, []
    used = [[False] * w for _ in range(h)]
    marks = [x["ink"] for x in shot["texts"]] + [x["rect"] for x in shot["boxes"] if "Button" in x["kind"] or x["kind"] == "EditBox" or x.get("ink")]
    for (ml, mr, mt, mb) in marks:
        x0, x1 = int((ml - REACH - l) // CELL), int((mr + REACH - l) // CELL)
        y0, y1 = int((t - mt - REACH) // CELL), int((t - mb + REACH) // CELL)
        for y in range(max(0, y0), min(h, y1 + 1)):
            row = used[y]
            for x in range(max(0, x0), min(w, x1 + 1)):
                row[x] = True
    empty = sum(1 for row in used for c in row if not c)
    return empty / float(w * h), used


def draw(shot, path):
    l, r, t, b = shot["root"]
    W, H = int(r - l), int(t - b)
    img = Image.new("RGB", (W, H), (24, 22, 28))
    d = ImageDraw.Draw(img)
    share, used = dead(shot)
    # dead space in dark red
    for y, row in enumerate(used):
        for x, c in enumerate(row):
            if not c:
                d.rectangle([x * CELL, y * CELL, x * CELL + CELL - 1, y * CELL + CELL - 1], fill=(58, 26, 30))
    for bx in shot["boxes"]:
        bl, br, bt, bb = bx["rect"]
        col = (90, 140, 200) if "Button" in bx["kind"] else (200, 200, 120) if bx["kind"] == "EditBox" else (70, 70, 84)
        d.rectangle([bl - l, t - bt, br - l, t - bb], outline=col)
    for tx in shot["texts"]:
        il, ir, it, ib = tx["ink"]
        d.text((il - l, t - it), tx["text"][:120], fill=(230, 228, 220), font=font(tx.get("size") or 12))
    d.text((6, H - 18), "%s   dead space %d%%" % (shot["key"], round(share * 100)), fill=(255, 120, 120), font=font(12))
    img.save(path)
    return share


# the screens people use, filled with test mode's made-up guild, and the most of each that may be empty
MAIN = ["v13 me full", "v13 full mine", "v13 full history", "v13 full rules", "v13 full bis", "v13 full roster",
        "v13 full board", "v13 full oroster", "v13 full people", "roster hyjal", "roster ony"]
CAP = 0.35
# (Update 12) Me is pared down on purpose (Jay: too much going on): a little more room there
CAPS = {"v13 me full": 0.40}


def check(path):
    """--check: one line per main screen; exit 1 if one is over the cap"""
    shots = {s["key"]: s for s in json.load(open(path))}
    bad = 0
    for key in MAIN:
        s = shots.get(key)
        if not s:
            print("%-24s missing" % key)
            bad += 1
            continue
        share, _ = dead(s)
        cap = CAPS.get(key, CAP)
        over = share > cap
        bad += over
        print("%-24s %3d%%%s" % (key, round(share * 100), "  over %d%%" % round(cap * 100) if over else ""))
    return 1 if bad else 0


def main():
    if sys.argv[1] == "--check":
        sys.exit(check(sys.argv[2]))
    shots = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    want = sys.argv[3:]
    os.makedirs(out, exist_ok=True)
    seen = set()
    for s in shots:
        if want and s["key"] not in want:
            continue
        if s["key"] in seen:
            continue
        seen.add(s["key"])
        name = s["key"].replace(" ", "_").replace("/", "-")
        share = draw(s, os.path.join(out, name + ".png"))
        print("%-32s dead %3d%%" % (s["key"], round(share * 100)))


if __name__ == "__main__":
    main()
