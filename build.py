#!/usr/bin/env python3
"""
HELLMATE build script.
Generates every custom asset procedurally (board flats, labels, title screen),
writes the UDMF arena map, and packs everything into hellmate.pk3.

Usage:  python3 build.py            -> dist/hellmate.pk3
"""
import io, os, math, random, struct, zipfile
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
DIST = os.path.join(HERE, "dist")

VERSION = "1.0"

SQ = 128            # map units per chess square (must match ZScript ChessGeo.SQ)
HALF = SQ * 4       # board half-size (512)
BORDER = HALF + 128 # label ring outer edge (640)
HALL = 1280         # arena wall position

FONT_PATHS = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf",
]

def font(size):
    for p in FONT_PATHS:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()

# ---------------------------------------------------------------- textures

def noise(size, scale, seed):
    """Smooth value noise: random field upscaled + blurred, tileable-ish."""
    rnd = random.Random(seed)
    small = max(2, size // scale)
    im = Image.new("L", (small, small))
    im.putdata([rnd.randint(0, 255) for _ in range(small * small)])
    # tile 3x3 then crop centre so the blur wraps cleanly
    big = Image.new("L", (small * 3, small * 3))
    for i in range(3):
        for j in range(3):
            big.paste(im, (i * small, j * small))
    big = big.resize((size * 3, size * 3), Image.BICUBIC)
    big = big.filter(ImageFilter.GaussianBlur(scale / 3))
    return big.crop((size, size, size * 2, size * 2))

def marble(base, vein, seed, size=SQ):
    n1 = noise(size, 16, seed)
    n2 = noise(size, 5, seed + 7)
    px = []
    a, b = n1.load(), n2.load()
    for y in range(size):
        for x in range(size):
            v = (a[x, y] / 255.0)
            # veins: thin bands where sin of warped coordinate crosses zero
            w = math.sin((x + y) * 0.06 + v * 9.0)
            veinamt = max(0.0, 1.0 - abs(w) * 9.0) * 0.55
            grain = (b[x, y] / 255.0 - 0.5) * 0.10
            k = 1.0 + grain
            px.append(tuple(int(max(0, min(255,
                (base[i] * (1 - veinamt) + vein[i] * veinamt) * k))) for i in range(3)))
    im = Image.new("RGB", (size, size))
    im.putdata(px)
    return im

def bevel(im, light, dark, w=3):
    d = ImageDraw.Draw(im)
    s = im.size[0]
    for i in range(w):
        d.line([(i, i), (s - 1 - i, i)], fill=light)
        d.line([(i, i), (i, s - 1 - i)], fill=light)
        d.line([(i, s - 1 - i), (s - 1 - i, s - 1 - i)], fill=dark)
        d.line([(s - 1 - i, i), (s - 1 - i, s - 1 - i)], fill=dark)
    return im

def glow_overlay(base, color, kind):
    s = base.size[0]
    ov = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    c = s // 2
    if kind == "sel":       # bright frame
        for i in range(14):
            a = int(230 * (1 - i / 14.0))
            d.rectangle([i, i, s - 1 - i, s - 1 - i], outline=color + (a,), width=1)
        ov = ov.filter(ImageFilter.GaussianBlur(1.2))
    elif kind == "mov":     # glowing orb
        for r in range(26, 0, -1):
            a = int(255 * (1 - r / 26.0) ** 0.6)
            d.ellipse([c - r, c - r, c + r, c + r], fill=color + (a,))
    elif kind == "cap":     # corner brackets + ring
        L = 34
        for (x, y, dx, dy) in [(4, 4, 1, 1), (s - 5, 4, -1, 1), (4, s - 5, 1, -1), (s - 5, s - 5, -1, -1)]:
            d.line([(x, y), (x + dx * L, y)], fill=color + (255,), width=7)
            d.line([(x, y), (x, y + dy * L)], fill=color + (255,), width=7)
        d.ellipse([c - 46, c - 46, c + 46, c + 46], outline=color + (200,), width=5)
        ov = ov.filter(ImageFilter.GaussianBlur(0.8))
    elif kind == "lst":     # soft tint
        d.rectangle([0, 0, s, s], fill=color + (95,))
    elif kind == "chk":     # radial blood glow
        for r in range(int(s * 0.72), 0, -2):
            a = int(235 * (1 - r / (s * 0.72)) ** 0.8)
            d.ellipse([c - r, c - r, c + r, c + r], fill=color + (a,))
    out = base.convert("RGBA")
    out.alpha_composite(ov)
    return out.convert("RGB")

def label_flat(text, base):
    im = base.copy()
    d = ImageDraw.Draw(im)
    f = font(78)
    bb = d.textbbox((0, 0), text, font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    x, y = (SQ - tw) / 2 - bb[0], (SQ - th) / 2 - bb[1]
    # Engraved: dark offset then bright face
    d.text((x + 3, y + 3), text, font=f, fill=(20, 6, 4))
    d.text((x, y), text, font=f, fill=(196, 150, 70))
    return im

def hall_flat():
    s = SQ
    im = Image.new("RGB", (s, s))
    n = noise(s, 8, 99)
    px = [(int(38 + v / 255 * 22), int(30 + v / 255 * 16), int(28 + v / 255 * 14)) for v in n.tobytes()]
    im.putdata(px)
    d = ImageDraw.Draw(im)
    for k in (0, 64):
        d.line([(0, k), (s, k)], fill=(14, 10, 10), width=3)
        d.line([(k, 0), (k, s)], fill=(14, 10, 10), width=3)
    return im

def border_flat():
    im = marble((60, 22, 18), (140, 60, 30), 4242)
    return bevel(im, (150, 90, 60), (20, 8, 6), 2)

def make_textures():
    out = {}
    light = bevel(marble((206, 196, 172), (150, 132, 110), 11), (235, 228, 210), (120, 108, 92))
    dark = bevel(marble((52, 40, 44), (120, 40, 34), 23), (90, 74, 76), (18, 12, 14))
    out["CHL0"], out["CHD0"] = light, dark
    variants = [("1", (255, 200, 40), "sel"), ("2", (60, 255, 90), "mov"),
                ("3", (255, 40, 30), "cap"), ("4", (60, 140, 255), "lst"),
                ("5", (230, 0, 0), "chk")]
    for suf, col, kind in variants:
        out["CHL" + suf] = glow_overlay(light, col, kind)
        out["CHD" + suf] = glow_overlay(dark, col, kind)
    b = border_flat()
    out["CHBRD"] = b
    for i, ch in enumerate("ABCDEFGH"):
        out["CHF" + ch] = label_flat(ch.lower(), b)
    for r in range(1, 9):
        out["CHR%d" % r] = label_flat(str(r), b)
    out["CHHALL"] = hall_flat()
    return out

def titlepic():
    W, H = 320, 200
    im = Image.new("RGB", (W, H), (8, 0, 0))
    d = ImageDraw.Draw(im)
    # perspective checkerboard floor
    hor = 92
    for row in range(14):
        z0, z1 = 1.0 + row * 0.55, 1.0 + (row + 1) * 0.55
        y0, y1 = hor + 110 / z1, hor + 110 / z0
        for col in range(-12, 12):
            xs = [W / 2 + (col * 40) / z for z in (z0, z1)]
            xe = [W / 2 + ((col + 1) * 40) / z for z in (z0, z1)]
            poly = [(xs[0], y1), (xe[0], y1), (xe[1], y0), (xs[1], y0)]
            lit = (row + col) % 2 == 0
            fade = max(0.15, 1 - row / 14)
            c = (int(200 * fade), int(185 * fade), int(160 * fade)) if lit else (int(70 * fade), int(14 * fade), int(10 * fade))
            d.polygon(poly, fill=c)
    # sky gradient
    for y in range(hor + 1):
        t = y / hor
        d.line([(0, y), (W, y)], fill=(int(20 + 120 * t), int(4 + 20 * t), 0))
    f = font(46)
    txt = "HELLMATE"
    bb = d.textbbox((0, 0), txt, font=f)
    x = (W - (bb[2] - bb[0])) / 2 - bb[0]
    glow = Image.new("RGB", (W, H))
    gd = ImageDraw.Draw(glow)
    gd.text((x, 18), txt, font=f, fill=(255, 80, 0))
    glow = glow.filter(ImageFilter.GaussianBlur(4))
    im = ImageChops.add(im, glow)
    d = ImageDraw.Draw(im)
    d.text((x + 2, 20), txt, font=f, fill=(40, 0, 0))
    d.text((x, 18), txt, font=f, fill=(255, 210, 120))
    f2 = font(13)
    sub = "CHESS  IN  THE  DOOM  ENGINE"
    bb = d.textbbox((0, 0), sub, font=f2)
    d.text(((W - (bb[2] - bb[0])) / 2, 72), sub, font=f2, fill=(230, 120, 60))
    f3 = font(10)
    cred = "BY SQUISHEYEZ   -   v" + VERSION
    bb = d.textbbox((0, 0), cred, font=f3)
    x3 = (W - (bb[2] - bb[0])) / 2
    d.rectangle([x3 - 6, 184, x3 + (bb[2] - bb[0]) + 6, 198], fill=(10, 0, 0))
    d.text((x3, 185), cred, font=f3, fill=(220, 190, 140))
    return im

# ---------------------------------------------------------------- map

def build_textmap():
    # Grid lines. Inside the board every 128; then border ring; then hall.
    xs = [-HALL, -BORDER] + [-HALF + i * SQ for i in range(9)] + [BORDER, HALL]
    ys = list(xs)
    nx, ny = len(xs) - 1, len(ys) - 1

    sectors = []   # dicts
    def add_sector(**kw):
        sectors.append(kw)
        return len(sectors) - 1

    # 1) the 64 board squares FIRST, so sector index == square index (a1=0 .. h8=63)
    cell_sector = {}
    for r in range(8):
        for f in range(8):
            lightsq = (f + r) % 2 == 1   # a1 (0,0) is dark
            s = add_sector(floor="CHL0" if lightsq else "CHD0", light=200, sq=r * 8 + f)
            cell_sector[(f + 2, r + 2)] = s
    # 2) label ring
    for i in range(nx):
        for j in range(ny):
            if (i, j) in cell_sector:
                continue
            inring = 1 <= i <= nx - 2 and 1 <= j <= ny - 2
            if not inring:
                continue
            f, r = i - 2, j - 2
            rot = 0.0
            if 0 <= f < 8 and j == 1:
                tex = "CHF" + "ABCDEFGH"[f]
            elif 0 <= f < 8 and j == ny - 2:
                tex, rot = "CHF" + "ABCDEFGH"[f], 180.0
            elif 0 <= r < 8 and i == 1:
                tex = "CHR%d" % (r + 1)
            elif 0 <= r < 8 and i == nx - 2:
                tex = "CHR%d" % (r + 1)
            else:
                tex = "CHBRD"
            cell_sector[(i, j)] = add_sector(floor=tex, light=170, rot=rot)
    # 3) hall: one sector for every remaining cell
    hall = add_sector(floor="CHHALL", light=150)
    for i in range(nx):
        for j in range(ny):
            cell_sector.setdefault((i, j), hall)

    verts, vindex = [], {}
    def V(x, y):
        k = (x, y)
        if k not in vindex:
            vindex[k] = len(verts)
            verts.append(k)
        return vindex[k]

    sides, lines = [], []
    def add_line(a, b, front, back):
        sf = len(sides); sides.append(dict(sector=front, mid=None if back is not None else "MARBLE1"))
        sb = None
        if back is not None:
            sb = len(sides); sides.append(dict(sector=back, mid=None))
        lines.append(dict(v1=V(*a), v2=V(*b), front=sf, back=sb))

    def cs(i, j):
        if 0 <= i < nx and 0 <= j < ny:
            return cell_sector[(i, j)]
        return None

    # vertical edges at xs[i], between cell (i-1,j) west and (i,j) east
    for i in range(nx + 1):
        for j in range(ny):
            w, e = cs(i - 1, j), cs(i, j)
            if w == e:
                continue
            x, y0, y1 = xs[i], ys[j], ys[j + 1]
            if e is not None:   # northward line -> front faces east
                add_line((x, y0), (x, y1), e, w)
            else:               # southward -> front faces west
                add_line((x, y1), (x, y0), w, None)
    # horizontal edges at ys[j], between (i,j-1) south and (i,j) north
    for j in range(ny + 1):
        for i in range(nx):
            s_, n_ = cs(i, j - 1), cs(i, j)
            if s_ == n_:
                continue
            y, x0, x1 = ys[j], xs[i], xs[i + 1]
            if n_ is not None:  # westward line -> front faces north
                add_line((x1, y), (x0, y), n_, s_)
            else:               # eastward -> front faces south
                add_line((x0, y), (x1, y), s_, None)

    things = []
    def thing(x, y, t, ang=0):
        things.append((x, y, t, ang))
    thing(0, -900, 1, 90)           # player 1 (white side)
    thing(0, 900, 2, 270)           # player 2
    # deathmatch starts, so "-deathmatch" can never fail to start the map
    for (x, y) in [(1000, 400), (-1000, 400), (1000, -400), (-1000, -400)]:
        thing(x, y, 11, 180 if x > 0 else 0)
    # torches around the hall
    for k in range(-1, 2):
        for (x, y) in [(k * 640, HALL - 64), (k * 640, -HALL + 64), (HALL - 64, k * 640), (-HALL + 64, k * 640)]:
            thing(x, y, 46)         # tall red torch
    for (x, y) in [(BORDER + 40, BORDER + 40), (-BORDER - 40, BORDER + 40), (BORDER + 40, -BORDER - 40), (-BORDER - 40, -BORDER - 40)]:
        thing(x, y, 2028)           # floor lamps at the board corners

    o = ['namespace = "zdoom";']
    for (x, y) in verts:
        o.append("vertex { x = %.1f; y = %.1f; }" % (x, y))
    for l in lines:
        s = "linedef { v1 = %d; v2 = %d; sidefront = %d;" % (l["v1"], l["v2"], l["front"])
        if l["back"] is not None:
            s += " sideback = %d; twosided = true;" % l["back"]
        else:
            s += " blocking = true;"
        o.append(s + " }")
    for sd in sides:
        s = "sidedef { sector = %d;" % sd["sector"]
        if sd["mid"]:
            s += ' texturemiddle = "%s";' % sd["mid"]
        o.append(s + " }")
    for sc in sectors:
        s = 'sector { heightfloor = 0; heightceiling = 640; texturefloor = "%s"; textureceiling = "F_SKY1"; lightlevel = %d; xscalefloor = 0.5; yscalefloor = 0.5;' % (sc["floor"], sc["light"])
        if sc.get("rot"):
            s += " rotationfloor = %.1f;" % sc["rot"]
        if "sq" in sc:
            s += " id = %d;" % (sc["sq"] + 1)
        o.append(s + " }")
    for (x, y, t, a) in things:
        o.append("thing { x = %.1f; y = %.1f; type = %d; angle = %d; skill1 = true; skill2 = true; skill3 = true; skill4 = true; skill5 = true; single = true; coop = true; dm = true; }" % (x, y, t, a))
    return "\n".join(o) + "\n"

def wad(lumps):
    """Build a PWAD from [(name, bytes)]."""
    data = b""
    dirs = []
    off = 12
    for name, b in lumps:
        dirs.append((off, len(b), name))
        data += b
        off += len(b)
    hdr = struct.pack("<4sii", b"PWAD", len(lumps), 12 + len(data))
    d = b"".join(struct.pack("<ii8s", o, s, n.encode().ljust(8, b"\0")) for o, s, n in dirs)
    return hdr + data + d

# ---------------------------------------------------------------- pack

def png(im):
    b = io.BytesIO()
    im.save(b, "PNG")
    return b.getvalue()

def main():
    os.makedirs(DIST, exist_ok=True)
    pk3 = os.path.join(DIST, "hellmate.pk3")
    with zipfile.ZipFile(pk3, "w", zipfile.ZIP_DEFLATED) as z:
        for root, _, files in os.walk(SRC):
            for fn in sorted(files):
                full = os.path.join(root, fn)
                z.write(full, os.path.relpath(full, SRC).replace(os.sep, "/"))
        for name, im in make_textures().items():
            z.writestr("flats/%s.png" % name, png(im))
        z.writestr("graphics/TITLEPIC.png", png(titlepic()))
        tm = build_textmap().encode()
        z.writestr("maps/MAP01.wad", wad([("MAP01", b""), ("TEXTMAP", tm), ("ENDMAP", b"")]))
    print("wrote", pk3, os.path.getsize(pk3), "bytes")

if __name__ == "__main__":
    main()
