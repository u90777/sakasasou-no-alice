"""画面の枠、ボタン、丸いボタンの面と輪、体力の棒の絵(assets/placeholder/uf_*.png)。使い方: python3 tools/art/gen_frames.py"""
import pathlib
import numpy as np
from PIL import Image
from scipy import ndimage as nd
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/placeholder"
S = 4
rng = np.random.default_rng(5)
def rr(w, h, inset, rad):
    """角の丸い四角の、縁からの距離(内側が正)"""
    y, x = np.mgrid[0:h * S, 0:w * S] / S + .5 / S
    qx = np.abs(x - w / 2) - (w / 2 - inset - rad); qy = np.abs(y - h / 2) - (h / 2 - inset - rad)
    return -(np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - rad)
aa = lambda d: np.clip(d * S + .5, 0, 1)
def save(n, rgb, a):
    im = Image.fromarray((np.dstack([np.clip(rgb, 0, 1), np.clip(a, 0, 1)]) * 255 + .5).astype(np.uint8), "RGBA").convert("RGBa")
    im.resize((im.width // S, im.height // S), Image.LANCZOS).convert("RGBA").save(OUT / f"uf_{n}.png", optimize=True)
def over(c, col, m): return c * (1 - m[..., None]) + np.asarray(col) * m[..., None]
hexc = lambda s: np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)]) / 255
G0, G1, G2 = hexc("#6e5024"), hexc("#d8ae5e"), hexc("#fff0bf")
def gold(d, w, yk):
    """丸みのある金の線。d は線の外側の縁からの距離"""
    t = np.clip(d / w, 0, 1); k = np.sin(t * np.pi)
    up = np.clip(.5 + (.5 - yk) * 1.1, 0, 1)
    c = G0 + (G1 - G0) * k[..., None]; hi = np.exp(-((t - .38) / .16) ** 2) * (.25 + .75 * up)
    return c + (G2 - c) * (hi * .85)[..., None]
def frame(n, w, h, rad, lo, hi, line, shadow, inner=True, a=.95, glow=None):
    d = rr(w, h, 5, rad); H, W = d.shape; yk = np.linspace(0, 1, H)[:, None] * np.ones((1, W))
    grain = nd.gaussian_filter(rng.standard_normal((H, W)), 1.6 * S, mode="wrap"); grain /= grain.std()
    c = hexc(hi) + (hexc(lo) - hexc(hi)) * (yk ** .8)[..., None]
    c = c * (1 + .05 * grain[..., None]); c = c * (1 - .34 * np.exp(-np.clip(d - line, 0, 99) / 4.0))[..., None]
    if glow: c = c + hexc(glow) * (.26 * np.clip(1 - yk * 1.4, 0, 1) * np.clip((d - line) / 6, 0, 1))[..., None]
    if inner:                                                        # 内側の細い線
        e = d - line - 3.2; c = over(c, G1 * .8, aa(e) * aa(1.0 - e) * .55)
    m = aa(d) * aa(line - d); c = c * (1 - m[..., None]) + gold(d, line, yk) * m[..., None]
    c = over(c, hexc("#120e18"), aa(d) * aa(.9 - d))
    ds = rr(w, h, 5, rad); sh = nd.shift(nd.gaussian_filter(aa(ds), 2.2 * S), (2 * S, 0), order=1) * shadow
    al = aa(d) * np.where(d > line, a, 1.0); out = al + (1 - al) * sh
    save(n, (c * al[..., None] + np.array([.03, .02, .06]) * ((1 - al) * sh)[..., None]) / np.maximum(out, 1e-4)[..., None], out)
frame("panel", 96, 96, 11, "#15111d", "#2b2338", 3.0, .6)
frame("card", 72, 72, 8, "#1c1727", "#33293f", 1.7, .35, False, .97)
frame("btn", 72, 72, 10, "#241b31", "#4b3b5e", 2.6, .55, False, 1, "#9a86b8")
frame("btn_on", 72, 72, 10, "#5c3f22", "#a87a35", 3.2, .6, False, 1, "#ffe9a8")
frame("btn_down", 72, 72, 10, "#54416a", "#2c2139", 2.6, .3, False, 1)
# 丸いボタンの面(白黒。使う所で色を掛ける)と、金の輪
n = 160; y, x = np.mgrid[0:n * S, 0:n * S] / S - n / 2 + .5 / S; q = np.hypot(x, y); R = n / 2 - 7
l = np.clip(1 - np.hypot(x + R * .34, y + R * .46) / (R * 1.75), 0, 1)
g = .40 + .72 * l ** 1.15; g = g * (1 - .40 * np.clip((q - R * .72) / (R * .28), 0, 1) ** 2)
g += .20 * np.exp(-((q - R * .90) / 3.0) ** 2) * np.clip((x + y) / R, 0, 1)
al = aa(R - q); sh = nd.shift(nd.gaussian_filter(al, 2.6 * S), (2.5 * S, 0), order=1) * .55; o = al + (1 - al) * sh
save("disc", np.repeat((g * al / np.maximum(o, 1e-4))[..., None], 3, 2), o)
d = R + 1.5 - q; yk = (y / R + 1) / 2; c = gold(d, 6.0, yk)
c = over(c, hexc("#140f1a"), np.maximum(aa(d) * aa(1.2 - d), aa(d - 5.0) * aa(6.4 - d)))
save("ring", c, aa(d) * aa(6.4 - d))
# 体力の棒: 溝と、つやのある中身(白黒)
def bar(n_, inset, rad, f):
    d = rr(48, 24, inset, rad); yk = (np.linspace(0, 1, d.shape[0])[:, None] * np.ones((1, d.shape[1]))); save(n_, *f(d, yk))
bar("slot", 0, 8, lambda d, y: (np.dstack([hexc("#0d0a13")[i] + (.13 * y + .10 * aa(1.4 - d) * y) for i in range(3)]), aa(d)))
bar("fill", 2, 6, lambda d, y: (np.repeat(((.60 + .55 * np.exp(-((y - .30) / .16) ** 2) + .16 * np.exp(-((y - .86) / .07) ** 2)) * (1 - .3 * aa(1.2 - d)))[..., None], 3, 2), aa(d)))
# 街の床(石畳。白黒で、使う所で街の色を掛ける)、敷物の縁、受付台の木
def wrapnoise(h, w, a, b): z = nd.gaussian_filter(rng.standard_normal((h, w)), (a, b), mode="wrap"); return z / z.std()
def tile():
    n = 384; y, x = np.mgrid[0:n, 0:n]; dist = np.full((n, n), 1e9); second = dist.copy(); val = np.zeros((n, n)); dx = np.zeros((n, n)); dy = np.zeros((n, n))
    for r_ in range(6):
        for c_ in range(5):
            px = (c_ + .5 * (r_ % 2) + rng.uniform(-.14, .14)) * n / 5; py = (r_ + .5 + rng.uniform(-.14, .14)) * n / 6; v = rng.uniform(-1, 1)
            ax = (x - px + n / 2) % n - n / 2; ay = (y - py + n / 2) % n - n / 2; dd = np.maximum(np.abs(ax) * .92, np.abs(ay) * 1.12) * .7 + np.hypot(ax, ay) * .36
            m = dd < dist; second = np.where(m, dist, np.minimum(second, dd)); dist = np.where(m, dd, dist); val = np.where(m, v, val); dx = np.where(m, ax, dx); dy = np.where(m, ay, dy)
    gap = second - dist; g_ = .86 + .055 * val + .030 * wrapnoise(n, n, 5, 8) + .018 * wrapnoise(n, n, 1, 3)
    g_ = g_ + .09 * np.exp(-((gap - 6) / 3.5) ** 2) * np.clip(-(dx + dy) / 26, -1, 1); g_ = g_ * (1 - .42 * np.exp(-(gap / 3.0) ** 2))
    rgb = np.dstack([g_ * 1.02, g_, g_ * .97]); Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(OUT / "uf_paving.png", optimize=True)
tile()
def wood():
    w, h = 400, 96; y = np.linspace(0, 1, h)[:, None] * np.ones((1, w)); g_ = .78 + .05 * wrapnoise(h, w, 1.2, 26) + .03 * wrapnoise(h, w, 5, 60)
    x = np.arange(w)[None, :] % 100; g_ = g_ * (1 - .22 * y) * np.where(y > .24, 1 - .45 * np.exp(-((x - 50 + 0) / 0.1) ** 2 * 0), 1)
    e = np.minimum(np.abs(x - 6), np.abs(x - 94)); f = np.minimum(np.abs(y * h - 36), np.abs(y * h - 82)); box = (x > 6) & (x < 94) & (y * h > 36) & (y * h < 82)
    d = np.where(box, np.minimum(e, f), 99); g_ = g_ * (1 - .5 * np.exp(-(d / 1.6) ** 2)) + .10 * np.exp(-((d - 5) / 2.2) ** 2) * np.where(y * h > 60, 1, -.6)
    top = y * h < 24; g_ = np.where(top, 1.10 + .05 * wrapnoise(h, w, 1.2, 30) - .10 * np.exp(-(y * h / 2.) ** 2), g_); g_ = g_ * (1 - .55 * np.exp(-((y * h - 27) / 4.5) ** 2) * (y * h >= 24))
    rgb = np.dstack([g_ * 1.05, g_, g_ * .93]); Image.fromarray((np.clip(rgb, 0, 1) * 255 * .92).astype(np.uint8)).save(OUT / "uf_counter.png", optimize=True)
wood()
def rug():
    d = rr(96, 96, 2, 6); H = d.shape[0]; yk = np.linspace(0, 1, H)[:, None] * np.ones((1, H)); nz = wrapnoise(H, H, 1.5 * S, 1.5 * S)
    c = np.ones((H, H, 3)) * .72 * (1 + .07 * nz)[..., None]; m = aa(d - 17) * aa(20 - d); c = c * (1 - m[..., None]) + gold(d - 17, 3, yk) * m[..., None]; m = aa(d) * aa(3.4 - d); c = c * (1 - m[..., None]) + gold(d, 3.4, yk) * m[..., None]
    c = c * (1 - .35 * np.exp(-((d - 16) / 2.2) ** 2))[..., None]; al = aa(d) * aa(20 - d); sh = np.exp(-np.clip(d - 20, 0, 99) / 5) * .32 * aa(d - 20); o = al + (1 - al) * sh
    save("rug", c * (al / np.maximum(o, 1e-4))[..., None], o)
rug()
print("11枚")
