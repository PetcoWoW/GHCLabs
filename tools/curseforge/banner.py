# The CurseForge page's banner and square logo (Update 17), made as Wolf makes its banner: the logo in a gold ring,
# the name and what it is. python3 tools/curseforge/banner.py <logo png> <banner png> <square png>
import sys
from PIL import Image, ImageDraw, ImageFont
F = "/usr/share/fonts/truetype/google-fonts/"
S = 2
bold = lambda n: ImageFont.truetype(F + "Poppins-Bold.ttf", n * S)
reg = lambda n: ImageFont.truetype(F + "Poppins-Regular.ttf", n * S)
med = lambda n: ImageFont.truetype(F + "Poppins-Medium.ttf", n * S)
GOLD, CREAM, SOFT = (201, 160, 82), (246, 236, 214), (214, 198, 170)


def ringed(size):
    """The logo inside a gold ring."""
    # a mug is square: shrink it so the round ring doesn't cut its handle and rim
    inner = int(size * 0.74) * S
    logo = Image.open(sys.argv[1]).convert("RGBA").resize((inner, inner), Image.LANCZOS)
    out = Image.new("RGBA", ((size + 16) * S, (size + 16) * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(out)
    d.ellipse([0, 0, out.width - 1, out.height - 1], fill=GOLD)
    d.ellipse([4 * S, 4 * S, out.width - 4 * S - 1, out.height - 4 * S - 1], fill=(20, 14, 9))
    off = (out.width - inner) // 2
    out.paste(logo, (off, off), logo)
    return out


def backdrop(w, h):
    img = Image.new("RGB", (w * S, h * S))
    d = ImageDraw.Draw(img)
    for y in range(h * S):
        t = y / (h * S)
        d.line([(0, y), (w * S, y)], fill=(int(46 - 18 * t), int(34 - 14 * t), int(22 - 9 * t)))
    d.rounded_rectangle([6 * S, 6 * S, (w - 6) * S, (h - 6) * S], radius=26 * S, outline=GOLD, width=4 * S)
    return img, d


# the banner, 1200 x 300
W, H = 1200, 300
img, d = backdrop(W, H)
r = ringed(184)
img.paste(r, (40 * S, 50 * S), r)
x = 272 * S
d.text((x, 40 * S), "FOR WOW FOREVER", font=med(22), fill=GOLD)
d.text((x, 70 * S), "GHCLabs: raid loot for friends", font=bold(46), fill=CREAM)
d.text((x, 132 * S), "Who should roll on each drop and why, and who showed up ready.", font=reg(22), fill=SOFT)
cx = x
for chip in ["Made for Get Some Help", "Master loot", "Free"]:
    w = d.textlength(chip, font=med(22)) + 36 * S
    first = chip.startswith("Made")
    d.rounded_rectangle([cx, 196 * S, cx + w, 246 * S], radius=14 * S, fill=(120, 72, 170) if first else (62, 50, 34),
                        outline=(196, 150, 240) if first else (120, 96, 60), width=2 * S)
    d.text((cx + 18 * S, 205 * S), chip, font=med(22), fill=(255, 255, 255))
    cx += w + 14 * S
img.resize((W, H), Image.LANCZOS).save(sys.argv[2], optimize=True)

# the square logo, 400 x 400
Q = 400
img, d = backdrop(Q, Q)
r = ringed(250)
img.paste(r, ((Q * S - r.width) // 2, 34 * S), r)
t = "GHCLabs"
d.text(((Q * S - d.textlength(t, font=bold(44))) // 2, 304 * S), t, font=bold(44), fill=CREAM)
img.resize((Q, Q), Image.LANCZOS).save(sys.argv[3], optimize=True)
