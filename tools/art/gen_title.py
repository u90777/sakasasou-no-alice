"""題名の画面の背景。塗り直した絵を並べて描く。使い方: python3 tools/art/gen_title.py (repaint.py の後)"""
import pathlib
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
import cairosvg, io
from repaint import paint
ROOT = pathlib.Path(__file__).resolve().parents[2]; A = ROOT / "assets/placeholder"
W, H, Y = 1920, 1080, 366; rng = np.random.default_rng(12)
def nz(a, b): z = nd.zoom(nd.gaussian_filter(rng.standard_normal((H // 4, W // 4)), (a / 4, b / 4)), 4, order=1); return z / z.std()
y, x = np.mgrid[0:H, 0:W].astype(np.float32); hx = lambda s: np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)]) / 255
wide, fine, cloud = nz(26, 60), nz(5, 22), nz(60, 190)
# 上の階: 壁紙と、明かりの差す部屋
t = np.clip(y / Y, 0, 1)[..., None]; up = hx("#8d7a64") * (1 - t) + hx("#d9c49c") * t
stripe = .5 + .5 * np.sin(x / 1920 * np.pi * 2 * 30); up = up * (1 - .07 * (stripe > .5))[..., None]
dia = np.abs(((x + 32) % 64) - 32) + np.abs((y % 96) - 48) * .8; up = up * (1 - .10 * np.exp(-((dia - 12) / 3.) ** 2))[..., None]
sun = np.exp(-(((x - 620) / 520) ** 2 + ((y - 250) / 210) ** 2))[..., None]; up = up * (.70 + .52 * sun) * (1 + .05 * wide + .02 * fine)[..., None]
wain = (y > Y - 74); up = np.where(wain[..., None], up * hx("#b08a66") * 1.1, up); up = up * (1 - .5 * np.exp(-((y - (Y - 76)) / 3.0) ** 2))[..., None] * (1 - .25 * np.exp(-(np.abs((x % 120) - 60) / 2.) ** 2) * wain)[..., None]
# 下の夜: 深い青と、流れる雲、星
q = np.clip((y - Y) / (H - Y), 0, 1)[..., None]; dn = hx("#2c3a78") * (1 - q) ** 1.2 + hx("#0b0d22") * q ** .8
dn = dn * (1 + .16 * cloud + .07 * wide + .02 * fine)[..., None] + hx("#5b4a8e") * (.20 * np.clip(cloud, 0, 2) * (1 - q[..., 0]))[..., None]
c = np.where((y < Y)[..., None], up, dn)
for _ in range(150):
    sx, sy, r = rng.uniform(0, W), rng.uniform(Y + 120, H), rng.uniform(.7, 2.2); x0, y0 = int(sx) - 12, int(sy) - 12
    if x0 < 0 or y0 < 0 or x0 + 25 > W or y0 + 25 > H: continue
    yy, xx = np.mgrid[0:25, 0:25]; g = np.exp(-((xx - 12) ** 2 + (yy - 12) ** 2) / (2 * r * r)); c[y0:y0 + 25, x0:x0 + 25] += g[..., None] * hx("#ffeccb") * rng.uniform(.25, .9)
base = c.copy()
LX, LY = 1466, 800      # 明かり
d = np.hypot(x - LX, (y - LY) * 1.05); low = (y > Y); c += (np.exp(-(d / 95) ** 1.5) * .75 + np.exp(-(d / 300) ** 1.4) * .42)[..., None] * hx("#ffd98c") * np.where(low, 1, .15)[..., None]
# 床の板: 上から見ると床、下から見ると天井
m = np.exp(-(np.clip(np.abs(y - Y) - 9, 0, 99) / 1.2) ** 2)[..., None]; wood = hx("#5d3b2a") * (1 + .16 * fine)[..., None] * np.where(y < Y - 3, 1.5, .75)[..., None]; c = c * (1 - m) + wood * m
c = c * (1 - .55 * np.exp(-np.clip(y - Y - 10, 0, 999) / 26) * low)[..., None]
im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
def put(sp, cx, foot, s, flip=False, base=.90, shadow=True):
    sp = sp.resize((s, s), Image.LANCZOS); sp = sp.transpose(Image.FLIP_TOP_BOTTOM) if flip else sp
    top = int(foot - s * base) if not flip else int(foot - s * (1 - base))
    if shadow:
        a = np.asarray(sp)[..., 3].astype(np.float32); big = Image.fromarray(a.astype(np.uint8)).transform((s * 2, s), Image.AFFINE, (1, 1.6, -s * 1.6 * base + 0, 0, 2.6, -s * 1.6 * base), Image.BILINEAR)
        sh = Image.new("RGBA", (s * 2, s), (24, 16, 34, 0)); sh.putalpha(Image.fromarray((nd.gaussian_filter(np.asarray(big).astype(np.float32), 4) * .42).astype(np.uint8))); im.alpha_composite(sh, (int(cx - s / 2), top), (0, 0)) if cx + s * 1.5 < W and cx > s / 2 else None
    im.alpha_composite(sp, (int(cx - s / 2), top))
load = lambda n: Image.open(A / (n + ".png")).convert("RGBA")
for n, cx, s in (("clock", 170, 330), ("sofa", 470, 300), ("landmark_kettle", 800, 190), ("chandelier_sheep", 1080, 210), ("bathtub", 1330, 230), ("umbrella", 1560, 240), ("treasure_chest", 1780, 220)): put(load(n), cx, Y - 6, s)
def flower(s, seed):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{s}" height="{s}" viewBox="0 0 256 256"><g stroke="#1d1a26" stroke-width="5" stroke-linejoin="round" stroke-linecap="round"><path d="M122 0 Q136 60 126 128" fill="none" stroke-width="15"/><path d="M122 0 Q136 60 126 128" fill="none" stroke="#7d9e6e" stroke-width="7"/><path d="M130 62 Q160 40 186 74 Q152 88 130 62Z" fill="#7d9e6e"/><path d="M126 118 Q70 132 52 206 Q84 184 98 186 Q104 216 126 240 Q146 214 154 186 Q172 186 204 206 Q184 132 126 118Z" fill="#fbf7ea"/><path d="M98 186 Q104 160 120 140 M154 186 Q148 160 132 140" fill="none" stroke-width="3"/><circle cx="126" cy="196" r="13" fill="#e6b84e"/></g></svg>'
    return paint(Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode()))).convert("RGBA"), seed)
for i, cx in enumerate(range(40, W, 104)):
    if abs(cx - LX) < 150: continue
    s = int(rng.uniform(150, 232)); f = flower(s, i).rotate(rng.uniform(-7, 7), Image.BICUBIC, center=(s / 2, 0)); k = np.exp(-abs(cx - LX) / 420); arr = np.asarray(f).astype(np.float32); arr[..., :3] *= np.array([.62, .68, .92]) + k * np.array([.5, .38, .02]); im.alpha_composite(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA"), (int(cx - s / 2), Y + 6))
hero = load("hero_idle"); arr = np.asarray(hero).copy(); im2 = Image.fromarray(arr, "RGBA"); put(im2, LX, Y + 10, 500, True, .93, False)
a = np.asarray(im.convert("RGB")).astype(np.float32) / 255; b = np.stack([nd.gaussian_filter(np.clip(a[..., i] - .62, 0, 1), 26) for i in range(3)], -1); a = a + b * .8
v = ((x / W - .5) ** 2 * 1.2 + (y / H - .5) ** 2 * 1.3); a = a * (1 - .62 * np.clip(v * 2 - .12, 0, 1))[..., None]; a = a * a * (3 - 2 * a) * .35 + a * .65
Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((1440, 810), Image.LANCZOS).save(ROOT / "assets/title/title_background.png", optimize=True)
# 始まりの場面の背景: 飾りの無い、上の階の床と、下の夜。床の高さは 96/720
b = np.where(m > .02, base * (1 - m) + wood * m, base); b = b * (1 - .55 * np.exp(-np.clip(y - Y - 10, 0, 999) / 26) * low)[..., None]
f = lambda a_, h_: np.asarray(Image.fromarray((np.clip(a_, 0, 1) * 255).astype(np.uint8)).resize((1280, h_), Image.LANCZOS))
o = np.vstack([f(b[Y + 6 - 150:Y + 6], 100), f(b[Y + 6:], 620)]).astype(np.float32) / 255
yy, xx = np.mgrid[0:720, 0:1280].astype(np.float32); o = o * (1 - .5 * np.clip((xx / 1280 - .5) ** 2 * 2.6 + (yy / 720 - .45) ** 2 * 1.2, 0, 1))[..., None]
Image.fromarray((np.clip(o, 0, 1) * 255).astype(np.uint8)).save(ROOT / "assets/title/prologue_back.png", optimize=True)
svg = '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256"><g stroke="#1d1a26" stroke-width="6" stroke-linejoin="round"><path d="M24 244 L24 150 Q48 138 72 152 Q78 190 110 206 Q124 216 122 244Z" fill="#7a4b3a"/><path d="M134 244 L134 150 Q158 138 182 152 Q188 190 220 206 Q234 216 232 244Z" fill="#7a4b3a"/><path d="M24 158 Q48 170 72 158 M134 158 Q158 170 182 158 M62 196 L88 186 M172 196 L198 186" fill="none"/></g></svg>'
paint(Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode()))).convert("RGBA"), 5).resize((128, 128), Image.LANCZOS).save(A / "prologue_shoes.png", optimize=True)
# 逆さに咲く花(花だけ。茎はゲームが描く)
flower(256, 3).crop((40, 112, 216, 256)).resize((88, 72), Image.LANCZOS).save(A / "fx_flower.png", optimize=True)
