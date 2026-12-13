"""Draws the simple crop pictures shown on the Crop card (assets/crops/<crop>.png, 192x192, transparent).
Usage: python tool/make_crop_icons.py   (needs Pillow). Edit the drawing code to change a picture."""
import math, os
from PIL import Image, ImageDraw, ImageChops

S, W = 4, 192
G, GD, GL = '#4F8A2E', '#2F5F1D', '#8DB84F'
OUT = 'assets/crops'


def new():
    im = Image.new('RGBA', (W * S, W * S), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def P(*pts): return [(x * S, y * S) for x, y in pts]


def ell_pts(cx, cy, rx, ry, ang=0, n=72):
    a = math.radians(ang)
    out = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x, y = rx * math.cos(t), ry * math.sin(t)
        out.append((cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)))
    return out


def ell(d, cx, cy, rx, ry, fill, ang=0): d.polygon(P(*ell_pts(cx, cy, rx, ry, ang)), fill=fill)


def leaf(d, x0, y0, x1, y1, w, fill, n=18):
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy) or 1
    nx, ny = -dy / L, dx / L
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        b = w * math.sin(math.pi * t) ** 0.8
        left.append((x0 + dx * t + nx * b, y0 + dy * t + ny * b))
        right.append((x0 + dx * t - nx * b, y0 + dy * t - ny * b))
    d.polygon(P(*(left + right[::-1])), fill=fill)


def line(d, pts, w, fill):
    d.line(P(*pts), fill=fill, width=int(w * S), joint='curve')
    for x, y in pts:
        r = w * S / 2
        d.ellipse([x * S - r, y * S - r, x * S + r, y * S + r], fill=fill)


def save(im, name):
    im.resize((W, W), Image.LANCZOS).save(f'{OUT}/{name}.png')


def wheat(name, grain, awns):
    im, d = new()
    line(d, [(96, 188), (96, 70)], 4, '#8A9A3C')
    for i in range(6):
        y = 76 + i * 18
        for sx in (-1, 1):
            leaf(d, 96, y + 12, 96 + sx * 20, y - 8, 7, grain)
            if awns: line(d, [(96 + sx * 20, y - 8), (96 + sx * 34, y - 34)], 1.5, '#B8A24A')
    leaf(d, 96, 78, 96, 28, 7, grain)
    if awns: line(d, [(96, 28), (96, 4)], 1.5, '#B8A24A')
    save(im, name)


def maize():
    im, d = new()
    ell(d, 96, 98, 28, 62, '#F2C230')
    for r in range(8):
        for c in range(4):
            ell(d, 83 + c * 9.5, 52 + r * 13, 3.6, 4.6, '#D9A21E')
    leaf(d, 92, 184, 56, 96, 15, G); leaf(d, 100, 184, 136, 96, 15, GD)
    save(im, 'maize')


def tomato():
    im, d = new()
    ell(d, 96, 110, 62, 56, '#D6402B'); ell(d, 74, 90, 16, 10, '#E8715C', -30)
    for k in range(5):
        a = math.radians(-90 + k * 72)
        leaf(d, 96, 62, 96 + 34 * math.cos(a), 62 + 22 * math.sin(a) + 6, 8, G)
    line(d, [(96, 62), (100, 40)], 4, GD)
    save(im, 'tomato')


def watermelon():
    im, d = new()
    d.pieslice([20 * S, 20 * S, 172 * S, 172 * S], 0, 180, fill='#2F7A2B')
    d.pieslice([27 * S, 27 * S, 165 * S, 165 * S], 0, 180, fill='#D8EBB8')
    d.pieslice([33 * S, 33 * S, 159 * S, 159 * S], 0, 180, fill='#E24B4B')
    for x, y in [(66, 118), (96, 128), (126, 118), (80, 100), (112, 100), (96, 150)]:
        ell(d, x, y, 4.5, 8, '#2A1A14', 15)
    save(im, 'watermelon')


def mango():
    im, d = new()
    ell(d, 96, 112, 48, 62, '#F2A62A', -25); ell(d, 108, 124, 32, 44, '#E4572E', -25)
    ell(d, 80, 90, 10, 22, '#F8D26A', -25)
    line(d, [(78, 56), (84, 44)], 4, GD); leaf(d, 84, 46, 138, 28, 13, G)
    save(im, 'mango')


def onion():
    im, d = new()
    d.polygon(P((78, 96), (96, 44), (114, 96)), fill='#9C4A86')
    ell(d, 96, 124, 52, 46, '#A24E8C')
    for dx in (-26, -9, 9, 26): line(d, [(96 + dx * 0.4, 84), (96 + dx, 124), (96 + dx * 0.6, 166)], 1.6, '#C98BB8')
    for dx in (-10, 0, 10): line(d, [(96 + dx, 168), (96 + dx * 1.6, 182)], 1.5, '#D9C9A0')
    leaf(d, 96, 50, 82, 8, 7, G); leaf(d, 96, 50, 112, 8, 7, GD)
    save(im, 'onion')


def garlic():
    im, d = new()
    d.polygon(P((80, 96), (96, 40), (112, 96)), fill='#EFE6D0')
    ell(d, 96, 126, 54, 46, '#F4EDDB')
    for dx in (-30, -14, 0, 14, 30): line(d, [(96 + dx * 0.3, 82), (96 + dx, 126), (96 + dx * 0.5, 168)], 1.6, '#C9B9D4')
    line(d, [(96, 40), (98, 16)], 4, '#CFC3A2')
    for dx in (-8, 0, 8): line(d, [(96 + dx, 170), (96 + dx * 1.5, 184)], 1.5, '#CDBB93')
    save(im, 'garlic')


def cucumber():
    im, d = new()
    ell(d, 96, 100, 24, 78, '#3F8E2F', 35); ell(d, 90, 96, 8, 60, '#5DAE45', 35)
    for x, y in [(78, 130), (96, 106), (112, 84), (88, 90), (104, 120), (120, 64)]: ell(d, x, y, 2.4, 2.4, '#A6D58B')
    line(d, [(140, 44), (152, 30)], 5, '#7A8A33')
    save(im, 'cucumber')


def banana():
    im, d = new()
    for off, col in [(0, '#F4D03F'), (-14, '#E9C32C')]:
        a = Image.new('L', im.size, 0); b = Image.new('L', im.size, 0)
        ImageDraw.Draw(a).polygon(P(*ell_pts(96 + off, 104, 66, 54)), fill=255)
        ImageDraw.Draw(b).polygon(P(*ell_pts(96 + off, 78, 70, 56)), fill=255)
        m = ImageChops.subtract(a, b)
        im.paste(Image.new('RGBA', im.size, col), (0, 0), m)
    d = ImageDraw.Draw(im)
    im = im.rotate(-12, resample=Image.BICUBIC, center=(96 * S, 96 * S))
    save(im, 'banana')


def date_palm():
    im, d = new()
    d.polygon(P((88, 190), (104, 190), (101, 104), (92, 104)), fill='#8B5A2B')
    for y in range(116, 186, 14): line(d, [(90, y), (102, y)], 1.5, '#6B431D')
    for ang in (-165, -138, -112, -68, -42, -15):
        a = math.radians(ang)
        tx, ty = 97 + 70 * math.cos(a), 100 + 52 * math.sin(a) + (16 if abs(math.cos(a)) > .7 else 0)
        leaf(d, 97, 100, tx, ty, 11, G if ang % 2 else GD)
    leaf(d, 97, 100, 97, 22, 10, GL)
    for x, y in [(86, 110), (97, 117), (108, 110), (92, 124), (104, 124)]: ell(d, x, y, 5.5, 7.5, '#B5651D')
    save(im, 'date_palm')


def sorghum():
    im, d = new()
    line(d, [(96, 188), (96, 86)], 5, '#7C9A3B')
    leaf(d, 96, 158, 44, 112, 12, G); leaf(d, 96, 136, 148, 98, 12, GD)
    for r, cnt in enumerate((2, 3, 3, 2)):
        for c in range(cnt):
            ell(d, 96 + (c - (cnt - 1) / 2) * 15, 36 + r * 17, 9, 11, '#A5472B' if (r + c) % 2 else '#C0603A')
    save(im, 'sorghum')


def sugarcane():
    im, d = new()
    for x, tilt in [(66, -8), (96, 0), (128, 8)]:
        for k in range(5):
            y0 = 186 - k * 28
            ex = tilt * (186 - y0) / 130
            ell(d, x + ex, y0 - 12, 8.5, 15, '#6AA84F' if k % 2 else '#7DBA5E')
            line(d, [(x + ex - 8, y0 - 27), (x + ex + 8, y0 - 27)], 1.4, '#3E6B2E')
    for x, ex, sx in [(66, -6, -1), (96, 0, 1), (128, 6, 1)]:
        leaf(d, x + ex, 56, x + ex + sx * 52, 18, 8, G); leaf(d, x + ex, 56, x + ex - sx * 40, 14, 7, GD)
    save(im, 'sugarcane')


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    wheat('wheat', '#D9A23B', False); wheat('barley', '#C9B25A', True)
    maize(); tomato(); watermelon(); mango(); onion(); garlic(); cucumber(); banana(); date_palm(); sorghum(); sugarcane()
    print(sorted(os.listdir(OUT)))
