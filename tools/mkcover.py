"""mkcover.py scr inc png -- the BLACK TRIANGLE WAVE loading screen (CPC mode 0)

An original picture: a dusk sky over the spire field and a big black
triangle passing overhead, with three white corner lights and a red light
in the middle, and the game's name in angular lettering. Then the loader
lets the MCPC's wire-frame head (LambdaMikel's logo, from The Wrath of the
MCPC, tools/mcpchead.txt) materialise in the sky, one segment per frame,
behind the triangle and the spires.

scr: 16384 bytes of screen memory for #C000 (firmware mode 0 layout)
inc: assembler source for the loader: palette, fade-in, the head's segments
png: preview in CPC colours, with the head as it is when loading is done
(and scr with -done: that screen as bytes, for checking the loader)
"""
import sys
import math
import random
import numpy as np
from PIL import Image, ImageDraw

W, H = 160, 200                 # mode 0 pixels; one pixel is 2 units wide
SS = 4                          # supersampling for the shapes
HZ = 146                        # horizon line

# ink: firmware colour (9 G + 3 R + B, levels 0..2)
INKS = [0, 1, 4, 7, 6, 15, 24,  # 0-6 sky from black to the horizon glow
        3,                      # 7 dark red: rims, the lettering's depth
        0,                      # 8 black for things in front of the sky
        26,                     # 9 white: bright stars, highlights
        26, 26, 26,             # 10-12 the corner lights (switched on one by one)
        6,                      # 13 the red light (flashes)
        2,                      # 14 bright blue: ground grid
        14]                     # 15 pastel blue: the MCPC's head
SKY = [0, 1, 2, 3, 4, 5, 6]     # the head is drawn over these only
OBJ = 8
HEAD = 15
LIGHTS = [10, 11, 12]
RED = 13

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 + 1 / 32


def rgb(c):
    g, r, b = c // 9, c // 3 % 3, c % 3
    lv = (0, 0x70, 0xF0)
    return lv[r], lv[g], lv[b]


def dith(x, y, f):
    """True with density f (ordered dither on mode 0 pixels)"""
    return f > BAYER[y % 4][x % 4]


img = np.zeros((H, W), dtype=np.uint8)


def mask_of(draw_fn):
    """coverage >= 1/2 of shapes drawn in units (x 0..320, y 0..200)"""
    im = Image.new('L', (W * SS, H * SS), 0)
    d = ImageDraw.Draw(im)
    draw_fn(d, lambda pts: [(x * SS / 2, y * SS) for x, y in pts])
    a = np.asarray(im, dtype=np.float32).reshape(H, SS, W, SS).mean(axis=(1, 3))
    return a >= 128


# ---------------------------------------------------------------- the sky
GLOWX = 228                     # the sun went down behind the right side


def skyval(x, y):
    """position in the sky gradient, 0 = black .. 6.99 = brightest"""
    ux = x * 2 + 1
    h = (HZ - y) / HZ           # 1 at the top, 0 at the horizon
    t = 0.9 + 5.7 * (1 - h) ** 2.4
    g = math.exp(-((ux - GLOWX) / 120) ** 2 - ((y - HZ) / 38) ** 2)
    t += 1.6 * g
    # a few long thin clouds, dark against the glow
    for cy, th, amp, ph in ((HZ - 12, 2.2, 1.6, 0.3), (HZ - 23, 1.6, 1.3, 2.1), (HZ - 6, 1.4, 1.2, 4.0)):
        yy = cy + 2.5 * math.sin(ux / 37 + ph) + 1.5 * math.sin(ux / 13 + ph * 3)
        w = th * (0.6 + 0.4 * math.sin(ux / 51 + ph * 2))
        if abs(y - yy) < w:
            t -= amp * (1 - abs(y - yy) / w)
    return max(0.0, min(6.99, t))


for y in range(HZ):
    for x in range(W):
        t = skyval(x, y)
        i = int(t)
        if i < 6 and dith(x, y, t - i):
            i += 1
        img[y, x] = SKY[i]
for x in range(W):              # the hottest line right at the horizon
    ux = x * 2 + 1
    if abs(ux - GLOWX) < 70 and dith(x, HZ - 1, 1 - abs(ux - GLOWX) / 70):
        img[HZ - 1, x] = 6

rnd = random.Random(1989)
for _ in range(70):             # stars where the sky is dark enough
    x, y = rnd.randrange(W), rnd.randrange(HZ - 40)
    if skyval(x, y) < 1.6:
        if rnd.random() < 0.5:
            img[y, x] = 9

# ---------------------------------------------------------------- 3D view
F = 200.0                       # focal length (units)
PITCH = math.atan2(HZ - 100, F)  # looking up so the horizon sits at HZ
EYE = 18.0
CP, SP = math.cos(PITCH), math.sin(PITCH)


def proj(X, Y, Z):
    yc = Y * CP - Z * SP
    zc = Y * SP + Z * CP
    return 160 + F * X / zc, 100 - F * yc / zc, zc


# ground: dark, with a perspective grid fading out towards the horizon
gmask = np.zeros((H, W), dtype=bool)
gmask[HZ:, :] = True
img[gmask] = OBJ
for x in range(W):
    for y in range(HZ, H):
        Z = EYE * F / max(0.5, (y + 0.5 - HZ)) / CP  # distance of this ground line
        X = (x * 2 + 1 - 160) * Z / F
        fade = min(1.0, 260 / Z)
        on = (abs((X + 1e4) % 60 - 30) > 30 - 1.2 * Z / F * 2) or ((Z % 90) < 1.4 * Z * Z / (F * EYE * 6))
        if on and dith(x, y, fade):
            img[y, x] = 14 if Z < 220 else 1
for x in range(W):              # the glow reflected on the far ground
    ux = x * 2 + 1
    if abs(ux - GLOWX) < 90 and dith(x, HZ, 0.8 - abs(ux - GLOWX) / 110):
        img[HZ, x] = 7

# the spires: black against the sky, lit on the side facing the glow
spires = []
srnd = random.Random(7)
for i in range(30):             # the far field
    Z = srnd.uniform(1400, 4200)
    spires.append((Z, srnd.uniform(-1.3, 1.3) * Z * 0.85, srnd.uniform(60, 170), srnd.uniform(20, 34)))
for X, Z, h, w in ((-330, 520, 175, 40), (-250, 860, 150, 36), (330, 600, 165, 40),
                   (470, 980, 140, 36), (95, 1150, 120, 32), (-110, 1350, 100, 30)):
    spires.append((Z, X, h, w))
spires.sort(reverse=True)
for Z, X, h, w in spires:
    q = [proj(X - w / 2, -EYE, Z), proj(X + w / 2, -EYE, Z), proj(X + w / 2, h - EYE, Z), proj(X - w / 2, h - EYE, Z)]
    x0, x1 = q[0][0], q[1][0]
    yb, yt = q[0][1], q[3][1]    # upright at this size
    m = mask_of(lambda d, t: d.polygon(t([(x0, yb), (x1, yb), (x1, yt), (x0, yt)]), fill=255))
    img[m] = OBJ
    ys, xs = np.nonzero(m)
    if len(xs):
        side = 1 if (x0 + x1) / 2 < GLOWX else -1
        edge = xs.max() if side > 0 else xs.min()
        for y in range(ys.min(), ys.max() + 1):
            if (y - ys.min()) % 3 != 2 and m[y, edge] and y > HZ - 30:
                img[y, edge] = 7

# ---------------------------------------------------------------- the craft
R = 320.0                       # corner distance from the middle
C = (85.0, 240.0, 700.0)       # middle (X right, Y up, Z ahead)
YAW = math.radians(208)         # where the nose points
BANK = (0.10, -0.06)            # dY per unit of X and Z
THICK = 16.0


def corner(k, dy=0.0):
    a = YAW + k * 2 * math.pi / 3
    dx, dz = R * math.sin(a), R * math.cos(a)
    return (C[0] + dx, C[1] + dy + BANK[0] * dx + BANK[1] * dz, C[2] + dz)


low = [proj(*corner(k)) for k in range(3)]
print('  corners', [(round(p[0]), round(p[1]), round(p[2])) for p in low])
top = [proj(*corner(k, THICK)) for k in range(3)]
# the rim: every side face that faces the eye shows above the underside
body = mask_of(lambda d, t: [d.polygon(t([low[k][:2], low[(k + 1) % 3][:2], top[(k + 1) % 3][:2], top[k][:2]]), fill=255) for k in range(3)])
under = mask_of(lambda d, t: d.polygon(t([p[:2] for p in low]), fill=255))
body |= under
rim = body & ~under
img[body] = OBJ
ys, xs = np.nonzero(rim)
for y, x in zip(ys, xs):        # the side faces catch a little of the glow
    if dith(x, y, 0.45):
        img[y, x] = 7
# the underside: black, a touch lighter towards the glow
ys, xs = np.nonzero(under)
x0, x1 = xs.min(), xs.max()
for y, x in zip(ys, xs):
    f = 0.22 * max(0.0, (x - x0) / (x1 - x0) - 0.45)
    if dith(x, y, f):
        img[y, x] = 7
# panel lines from the corners to the middle
mid = proj(*[(sum(corner(k)[i] for k in range(3)) / 3) for i in range(3)])
for k in range(3):
    m = mask_of(lambda d, t: d.line(t([low[k][:2], mid[:2]]), fill=255, width=1))
    for y, x in zip(*np.nonzero(m & under)):
        if (x + y) % 2 == 0:
            img[y, x] = 7


def light(p, ink, core, halo):
    """a light at unit position p: a solid core and a dithered glow"""
    cx, cy = p[0] / 2, p[1]
    for y in range(int(cy - halo - 2), int(cy + halo + 3)):
        for x in range(int(cx - halo), int(cx + halo + 2)):
            if not (0 <= x < W and 0 <= y < H):
                continue
            d = math.hypot((x + 0.5 - cx) * 2, (y + 0.5 - cy) * 1.1)
            if d <= core:
                img[y, x] = ink
            elif d <= halo * 2 and img[y, x] in (OBJ, 7) and dith(x, y, 0.55 * (1 - (d - core) / (halo * 2 - core)) ** 1.5):
                img[y, x] = ink
    # a short flare left and right
    for dx in (-2, -1, 1, 2) if core >= 3 else ():
        x = int(cx) + dx
        if 0 <= x < W:
            img[int(cy), x] = ink


for k in range(3):              # the lights sit a little inside the corners
    p = low[k]
    q = (p[0] + (mid[0] - p[0]) * 0.13, p[1] + (mid[1] - p[1]) * 0.13)
    light(q, LIGHTS[k], 3.2 + 1.5 * (p[2] < 520), 5)
light(mid, RED, 2.6, 6)

# ---------------------------------------------------------------- the name
GLYPHS = {                      # 'X': a corner that stays square
    'A': ["####", "#..#", "####", "#..#", "#..#"],
    'B': ["X##.", "#..#", "###.", "#..#", "X##."],
    'C': ["####", "#...", "#...", "#...", "####"],
    'E': ["####", "#...", "###.", "#...", "####"],
    'G': ["####", "#...", "#.##", "#..#", "####"],
    'I': ["#", "#", "#", "#", "#"],
    'K': ["#..#", "#.#.", "##..", "#.#.", "#..#"],
    'L': ["#...", "#...", "#...", "#...", "####"],
    'N': ["#..#", "##.#", "#.##", "#..#", "#..#"],
    'R': ["####", "#..#", "####", "#.#.", "#..#"],
    'T': ["###", ".#.", ".#.", ".#.", ".#."],
    'V': ["X...X", "X...X", "X...X", ".X.X.", "..X.."],
    'W': ["X...X", "X...X", "X.X.X", "X.X.X", ".X.X."],
}
face = np.zeros((H, W), dtype=bool)
ftop = np.zeros((H, W)) # each letter's top and bottom line, for the shading
fbot = np.zeros((H, W))


def name_line(text, cw, ch, gap, ty, chamfer):
    """one line of the name: cells of cw pixels by ch lines, centred"""
    total = sum(len(GLYPHS[c][0]) * cw + gap if c != ' ' else 3 * gap for c in text) - gap
    x = (W - total) // 2
    for c in text:
        if c == ' ':
            x += 3 * gap
            continue
        g = GLYPHS[c]
        gw, gh = len(g[0]), len(g)

        def cell(cx, cy):
            return 0 <= cx < gw and 0 <= cy < gh and g[cy][cx] in '#X'
        for cy in range(gh):
            for cx in range(gw):
                if not cell(cx, cy):
                    continue
                for yy in range(ch):
                    for xx in range(cw):
                        # cut the outer corners of the strokes at 45 degrees
                        cut = False
                        for sx, sy, ex, ey in ((-1, -1, xx, yy), (1, -1, cw - 1 - xx, yy), (-1, 1, xx, ch - 1 - yy), (1, 1, cw - 1 - xx, ch - 1 - yy)):
                            if chamfer and g[cy][cx] == '#' and not cell(cx + sx, cy) and not cell(cx, cy + sy) and ex * 2 + ey < 2:
                                cut = True
                        if not cut:
                            py, px = ty + cy * ch + yy, x + cx * cw + xx
                            face[py, px] = True
                            ftop[py, px], fbot[py, px] = ty, ty + ch * 5
        x += gw * cw + gap


name_line("BLACK TRIANGLE", 2, 3, 2, 152, False)   # too small for cut corners
name_line("WAVE", 3, 3, 3, 172, True)

# depth: the letters extruded down and to the right in dark red
depth = np.zeros_like(face)
for k in (1, 2, 3):
    depth[k:, k // 2:] |= face[:-k, :W - k // 2]
outline = np.zeros_like(face)
for dy in (-1, 0, 1):
    for dx in (-1, 0, 1):
        outline |= np.roll(np.roll(face | depth, dy, 0), dx, 1)
img[outline] = OBJ
img[depth & ~face] = 7
ys, xs = np.nonzero(face)
for y, x in zip(ys, xs):
    t = (y - ftop[y, x]) / (fbot[y, x] - ftop[y, x] - 1)    # yellow at the top, red below
    v = 6.0 - 2.6 * t
    i = int(v)
    if dith(x, y, v - i):
        i += 1
    img[y, x] = SKY[min(6, i)]
    if not face[y - 1, x]:
        img[y, x] = 9

# the credit line under the name, in the head's colour
TINY = {
    '(': [".#", "#.", "#.", "#.", ".#"], ')': ["#.", ".#", ".#", ".#", "#."],
    '0': ["###", "#.#", "#.#", "#.#", "###"], '2': ["###", "..#", "###", "#..", "###"],
    '6': ["###", "#..", "###", "#.#", "###"], 'A': ["###", "#.#", "###", "#.#", "#.#"],
    'B': ["##.", "#.#", "##.", "#.#", "##."], 'C': ["###", "#..", "#..", "#..", "###"],
    'D': ["##.", "#.#", "#.#", "#.#", "##."], 'E': ["###", "#..", "##.", "#..", "###"],
    'I': ["#", "#", "#", "#", "#"], 'K': ["#.#", "#.#", "##.", "#.#", "#.#"],
    'L': ["#..", "#..", "#..", "#..", "###"], 'M': ["#...#", "##.##", "#.#.#", "#...#", "#...#"],
    'U': ["#.#", "#.#", "#.#", "#.#", "###"], '&': [".#..", "#.#.", ".#..", "#.##", ".##."],
    ' ': ["", "", "", "", ""],
}
CREDIT = "(C) 2026 CLAUDE & LAMBDAMIKEL"
CY = 193
cw = sum(max(1, len(TINY[c][0])) + 1 for c in CREDIT) - 1
x = (W - cw) // 2
img[CY - 1:CY + 6, x - 2:x + cw + 2] = OBJ
for c in CREDIT:
    g = TINY[c]
    for gy, row in enumerate(g):
        for gx, ch in enumerate(row):
            if ch == '#':
                img[CY + gy, x + gx] = HEAD
    x += max(1, len(g[0])) + 1

# ---------------------------------------------------------------- output


def pixbits(ink, right):
    v = 0
    for bit, sh in ((0, 7), (1, 3), (2, 5), (3, 1)):
        if ink >> bit & 1:
            v |= 1 << (sh - right)
    return v


def scraddr(x, y):
    return 0xC000 + (y // 8) * 80 + (y % 8) * 2048 + x // 2


scr = bytearray(16384)
for y in range(H):
    for x in range(W):
        scr[scraddr(x, y) - 0xC000] |= pixbits(int(img[y, x]), x & 1)
open(sys.argv[1], 'wb').write(scr)

# ---------------------------------------------------------------- the MCPC
HCX, HBOT = 40.5, 141           # middle (pixels) and the line of the chin
HS = 1.03                       # lines per unit (the head is 135 high)
HXS = HS * 0.75 / 1.45 * 1.3    # pixels per unit: Wrath's proportions, a bit
                                # wider for mode 0's coarse pixels


def load_head(path):
    secs, cur = {}, None
    for line in open(path):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        if line in ('HEAD', 'EYES'):
            cur = secs.setdefault(line, [])
            continue
        tok = [t.strip() for t in line.split(',')]
        i = 0
        while i + 1 < len(tok):
            if tok[i] == 'origin':
                cur.append([])
                i += 2
                continue
            x, y = float(tok[i]), float(tok[i + 1])
            i += 2
            if x == -1:
                break
            cur[-1].append((x, y))
    return secs


def rnd2(v):
    return int(math.floor(v + 0.5))


def hpt(x, y, side):
    return rnd2(HCX + side * x * HXS), rnd2(HBOT - y * HS)


secs = load_head(sys.argv[0].rsplit('/', 1)[0] + '/mcpchead.txt')
pairs = []
for poly in secs['HEAD'] + secs['EYES']:
    for a, b in zip(poly, poly[1:]):
        pairs.append([hpt(*a, 1) + hpt(*b, 1), hpt(*a, -1) + hpt(*b, -1)])
for pr in pairs:
    for x0, y0, x1, y1 in pr:
        assert 0 <= min(x0, x1) and max(x0, x1) < W and 0 <= min(y0, y1) and max(y0, y1) < H


def hplot(x, y):
    if y < HZ and img[y, x] in SKY:
        img[y, x] = HEAD


def hline(x0, y0, x1, y1):
    """the loader's line: Bresenham, every octant"""
    dx, sx = abs(x1 - x0), 1 if x0 < x1 else -1
    ady, sy = abs(y1 - y0), 1 if y0 < y1 else -1
    err = dx - ady
    while True:
        hplot(x0, y0)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 + ady >= 0:
            err -= ady
            x0 += sx
        if dx - e2 >= 0:
            err += dx
            y0 += sy


for pr in pairs:
    for seg in pr:
        hline(*seg)
eyes = []                       # red pupils, 1 pixel by 3 lines, last of all
for side in (1, -1):
    ex, ey = hpt(24, 90.3, side)
    for y in (ey - 1, ey, ey + 1):
        eyes.append((ex, y))
        img[y, ex] = RED
done = bytearray(16384)         # the screen when the loader is finished
for y in range(H):
    for x in range(W):
        done[scraddr(x, y) - 0xC000] |= pixbits(int(img[y, x]), x & 1)
open(sys.argv[1].replace('.scr', '-done.scr'), 'wb').write(done)


# fade in: blue first, then red, then green (dusk turning into night in
# reverse), the lights stay off
CAPS = [(1, 0, 0), (1, 1, 0), (1, 1, 1), (2, 1, 1), (2, 2, 1), (2, 2, 2)]
steps = []
for bc, rc, gc in CAPS:
    row = []
    for i, c in enumerate(INKS):
        g, r, b = c // 9, c // 3 % 3, c % 3
        row.append(0 if i in LIGHTS or i == RED else 9 * min(g, gc) + 3 * min(r, rc) + min(b, bc))
    steps.append(row)
with open(sys.argv[2], 'w') as f:
    f.write('; generated by tools/mkcover.py -- do not edit\n')
    f.write('COVSTEPS equ %d\n' % len(steps))
    f.write('COVFADE:\n')
    for row in steps:
        f.write('        db ' + ','.join(str(v) for v in row) + '\n')
    f.write('COVLIGHTS: db %s\n' % ','.join(str(i) for i in LIGHTS))
    f.write('COVRED  equ %d\n' % RED)
    f.write('COVREDC equ %d\n' % INKS[RED])
    f.write('COVWHITE equ %d\n' % INKS[LIGHTS[0]])
    f.write('HZ      equ %d\n' % HZ)
    f.write('HEADSEG:                       ; x0,y0,x1,y1 right half, then left\n')
    for pr in pairs:
        f.write('        db ' + ','.join(str(v) for seg in pr for v in seg) + '\n')
    f.write('        db #FF\n')
    f.write('EYEN    equ %d\n' % len(eyes))
    f.write('EYEPIX:                        ; address, keep mask, ink bits\n')
    for x, y in eyes:
        f.write('        dw #%04X\n        db #%02X,#%02X\n' % (scraddr(x, y), 0xFF ^ (0x55 if x & 1 else 0xAA), pixbits(RED, x & 1)))

pal = [rgb(c) for c in INKS]
out = Image.new('RGB', (W, H))
out.putdata([pal[v] for v in img.flatten()])
out.resize((W * 4, H * 2), Image.NEAREST).save(sys.argv[3])
print('  cover: %d inks used, head: %d segment pairs' % (len(set(img.flatten().tolist())), len(pairs)))
