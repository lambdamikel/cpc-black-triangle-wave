#!/usr/bin/env python3
"""sprview.py out.png -- draw every SPR_* bitmap of src/tables.asm (sector 1 palette)"""
import re, sys, os
from PIL import Image
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, '..', 'src', 'tables.asm')).read().split('\n')
# CPC firmware colours as RGB
RGB = [(0,0,0),(0,0,128),(0,0,255),(128,0,0),(128,0,128),(128,0,255),(255,0,0),(255,0,128),(255,0,255),
       (0,128,0),(0,128,128),(0,128,255),(128,128,0),(128,128,128),(128,128,255),(255,128,0),(255,128,128),
       (255,128,255),(0,255,0),(0,255,128),(0,255,255),(128,255,0),(128,255,128),(128,255,255),(255,255,0),
       (255,255,128),(255,255,255)]
INKS = [0, 1, 2, 11, 19, 9, 18, 14, 26, 24, 15, 12, 3, 8, 20, 26]   # sector 1
def pens(b):
    l = ((b >> 7) & 1) | ((b >> 2) & 2) | ((b >> 3) & 4) | ((b << 2) & 8)
    r = ((b >> 6) & 1) | ((b >> 1) & 2) | ((b >> 2) & 4) | ((b << 3) & 8)
    return l, r
sprites = []
i = 0
while i < len(src):
    m = re.match(r'(SPR_\w+_\d+):', src[i])
    if m:
        vals = []
        j = i + 1
        while j < len(src) and src[j].strip().startswith('db'):
            vals += [int(v) for v in src[j].split('db')[1].split(',')]
            j += 1
        w, h = vals[0], vals[1]
        sprites.append((m.group(1), w, h, vals[2:2 + w * h]))
        i = j
    else:
        i += 1
Z = 3
W = sum(s[1] * 4 * Z + 8 for s in sprites)
Hh = max(s[2] for s in sprites) * Z + 8
img = Image.new('RGB', (W, Hh), (40, 40, 60))
x0 = 4
for name, w, h, d in sprites:
    for y in range(h):
        for c in range(w):
            for side, p in enumerate(pens(d[y * w + c])):
                if p:
                    for dx in range(2 * Z):
                        for dy in range(Z):
                            img.putpixel((x0 + (2 * c + side) * 2 * Z + dx, 4 + y * Z + dy), RGB[INKS[p]])
    x0 += w * 4 * Z + 8
img.save(sys.argv[1])
print(len(sprites), 'sprites')
