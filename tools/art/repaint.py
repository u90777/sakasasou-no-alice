"""平らに塗った下絵(tools/art/flat)に、立体の光と影、質感、色の付いた細い線を付けて、assets/placeholder に書き出す。
使い方: python3 tools/art/repaint.py [名前の頭…] (numpy、scipy、Pillow が要る)
下絵を作り直した時は、assets/placeholder に出た絵を tools/art/flat へ移してから、これを動かす。"""
import pathlib, sys, zlib
from multiprocessing import Pool
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC, OUT = ROOT / "tools/art/flat", ROOT / "assets/placeholder"
SKIP = ("ground_", "scenery_noise")
INK = np.array([29, 26, 38]) / 255.0
L = np.array([-.46, -.66, .60]); L /= np.linalg.norm(L)
g = nd.gaussian_filter
S = 2      # 大きくして描き、最後に縮める


def dome(d, r):
    """縁で急に立ち上がり、内側で平らになる、ふくらみ"""
    k = np.clip(d / r, 0, 1)
    return r * np.sqrt(np.clip(1 - (1 - k) ** 2, 0, 1))


def paint(im, seed, gd=False):
    w, h = im.size
    u = w / 256.0 * S if w >= 192 else w / 128.0 * S        # 下絵の1目盛り
    if gd:
        u = h / 128.0 * S
    big = im.convert("RGBa").resize((w * S, h * S), Image.BICUBIC).convert("RGBA")
    px = np.asarray(big).astype(np.float32) / 255.0
    rgb, a = px[..., :3], px[..., 3]
    solid = a > .62
    if solid.sum() < 40:
        return im
    ink = solid & (np.abs(rgb - INK).max(-1) < .13)
    r = max(2, int(round(4.0 * u)))
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    pad = np.pad(ink, r)
    core = nd.distance_transform_edt(pad)[r:-r, r:-r] > r      # 太い黒い所(腕や電話)は、線ではなく物
    thick = (nd.distance_transform_edt(~core) <= r + .5) & ink if core.any() else np.zeros_like(ink)
    line = nd.binary_dilation(ink & ~thick, iterations=1) & solid & ~thick
    body = solid & ~line
    if body.sum() < 40:
        return im
    inner = nd.binary_erosion(body, iterations=2)                 # 線とまじった色を拾わない
    far = nd.distance_transform_edt(~inner) if inner.any() else np.full(a.shape, 99.0)
    pick = inner | (body & (far > 2.6))
    idx = nd.distance_transform_edt(~pick, return_distances=False, return_indices=True)
    fill = rgb[idx[0], idx[1]]
    soft = np.stack([g(fill[..., i], .7 * u) for i in range(3)], -1)
    edge = np.abs(np.stack([nd.sobel(soft, 0), nd.sobel(soft, 1)])).max((0, -1)) > .30
    d = nd.distance_transform_edt(np.pad(~(line | edge | ~solid), 1))[1:-1, 1:-1]
    D = nd.distance_transform_edt(np.pad(solid, 1))[1:-1, 1:-1]
    H = g(dome(d, 20 * u), 3.2 * u) * .34 + g(dome(D, 52 * u), 5 * u) * .62
    nx, ny = -nd.sobel(H, 1) / 8, -nd.sobel(H, 0) / 8
    n = np.stack([nx, ny, np.ones_like(nx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    lit = n @ L / L[2]
    rng = np.random.default_rng(seed)
    brush = lambda s1, s2: (lambda z: np.clip(z / (z.std() + 1e-6), -2.5, 2.5))(g(rng.standard_normal(a.shape), (s1 * u, s2 * u)))
    fine, wide = brush(.5, 3.4), brush(4, 9)
    step = lambda lo, hi, v: (lambda k: k * k * (3 - 2 * k))(np.clip((v - lo) / (hi - lo), 0, 1))
    c = fill.copy()
    lum = (c @ np.array([.3, .59, .11]))[..., None]
    c = c + (1 - np.clip(lum / .22, 0, 1)) * np.array([.050, .046, .070])       # 黒い物にも形が見えるように
    c = c * (.93 + .035 * wide[..., None] * np.array([1.0, .6, -.3]) + .012 * fine[..., None])     # 絵の具のむら
    yk = np.linspace(0, 1, a.shape[0])[:, None]
    # 影は2段: 広くやわらかい陰と、筆で置いたような縁のある影。色は、元の色を深くして、少し青へ寄せる
    deep = c * c * .62 + c * np.array([.20, .20, .30]) + np.array([.004, .004, .018])
    v = lit + .035 * wide + .02 * fine
    m1 = (1 - step(.62, 1.02, v)) * .50
    m2 = (1 - step(.66, .80, v)) * .48
    m3 = step(.45, 1.05, yk + .04 * wide) * .30
    m4 = np.exp(-d / (3.0 * u)) * .16
    m = 1 - (1 - m1) * (1 - m2) * (1 - m3) * (1 - m4)
    c = c * (1 - m[..., None]) + deep * m[..., None]
    # 光は、左上の面にだけ、暖かい色で
    hot = step(1.06, 1.26, v) * .30 + step(1.22, 1.32, v) * .16
    warm = np.clip(c * np.array([1.22, 1.16, 1.02]) + np.array([.17, .14, .07]), 0, 1)
    c = c * (1 - hot[..., None]) + (warm * .75 + np.array([1, .95, .82]) * .25) * hot[..., None]
    rim = np.clip(n @ np.array([.74, .55, .05]), 0, 1) * np.exp(-((D - 6.5 * u) / (2.6 * u)) ** 2)
    c = c + rim[..., None] * (c * .8 + np.array([.10, .13, .20])) * .55          # 右下のふちに、床の照り返し
    fs = np.stack([g(fill[..., i], 2.2 * u) for i in range(3)], -1)
    lc = fs * fs * .30 + fs * .08 + INK * .52
    ln = g(line.astype(np.float32), .3 * u)
    wgt = np.clip(ln * 1.2, 0, 1) * np.where(D < 4.4 * u, .95, .80)
    c = c * (1 - wgt[..., None]) + lc * wgt[..., None]
    c = np.clip(c, 0, 1)
    # 半透明の所(下絵の影、湯気、明かり)は、ぼかして残す
    thin = a * ~solid
    lowdark = (rgb.max(-1) < .3) & ~solid & (a > .02)
    out_a = np.clip((nd.gaussian_filter(solid.astype(np.float32), .45 * u) - .42) / .40, 0, 1)      # 外の線を少し細く
    sh = g(np.where(lowdark & (nd.uniform_filter(lowdark.astype(np.float32), int(5 * u) | 1) > .5), a, 0), 3.2 * u)
    gl = np.where(lowdark, 0, thin)
    base = np.maximum(gl, 0)
    oa = out_a + (1 - out_a) * np.clip(sh * .9 + base, 0, 1)
    under = np.where((base > sh)[..., None], rgb, np.array([.09, .07, .13]))
    col = (c * out_a[..., None] + under * ((1 - out_a) * np.clip(sh * .9 + base, 0, 1))[..., None]) / np.maximum(oa, 1e-4)[..., None]
    res = (np.dstack([np.clip(col, 0, 1), np.clip(oa, 0, 1)]) * 255 + .5).astype(np.uint8)
    return Image.fromarray(res, "RGBA").convert("RGBa").resize((w, h), Image.LANCZOS).convert("RGBA")


def halo(im):
    """主人公の明かりの丸い縁を消し、外へ向かってなめらかに薄くする"""
    a = np.asarray(im).astype(np.float32); y, x = np.nonzero((a[..., 0] > 235) & (a[..., 1] > 205) & (a[..., 2] > 100) & (a[..., 2] < 175) & (a[..., 3] > 3) & (a[..., 3] < 140))
    if len(y) < 1500: return im
    k = im.width / 256; cy, cx = (y.max() + y.min()) / 2, (x.max() + x.min()) / 2; Y, X = np.mgrid[0:im.height, 0:im.width]
    t = np.clip((74 * k - np.hypot(X - cx, Y - 74 * k)) / (52 * k), 0, 1); m = np.zeros(a.shape[:2], bool); m[y, x] = True
    w = nd.gaussian_filter(m.astype(np.float32), .8 * k) * m; a[..., 3] *= 1 - w * (1 - t * t * (3 - 2 * t)); return Image.fromarray(a.astype(np.uint8), "RGBA")


def one(p):
    im = Image.open(p).convert("RGBA")
    out = im if p.stem.startswith(SKIP) else paint(im, zlib.crc32(p.stem.encode()), p.stem.startswith("gd_"))
    out = halo(out) if p.stem.startswith("hero_") else out
    out.save((pathlib.Path(sys.argv[1][2:]) if len(sys.argv) > 1 and sys.argv[1].startswith("o=") else OUT) / p.name, optimize=True)


if __name__ == "__main__":
    want = tuple(a for a in sys.argv[1:] if not a.startswith("o="))
    ps = [p for p in sorted(SRC.glob("*.png")) if not want or p.stem.startswith(want)]
    with Pool() as pool:
        pool.map(one, ps, 8)
    print(len(ps), "枚")
