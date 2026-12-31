"""エリアごとの曲を作る。使い方: python3 tools/art/gen_music.py [名前…] (numpy と ffmpeg が要る)
全部、この場で組み立てた自作の曲。輪になるように作るので、つなぎ目が無い(余韻は頭に回り込む)。"""
import pathlib, subprocess, sys, tempfile, wave
import numpy as np
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "music"
SR = 32000
N = dict(zip("C Db D Eb E F Gb G Ab A Bb B".split(), range(12)))
SCALES = dict(major=(0, 2, 4, 5, 7, 9, 11), dorian=(0, 2, 3, 5, 7, 9, 10), minor=(0, 2, 3, 5, 7, 8, 10), lydian=(0, 2, 4, 6, 7, 9, 11), mixo=(0, 2, 4, 5, 7, 9, 10), phryd=(0, 1, 4, 5, 7, 8, 10), harm=(0, 2, 3, 5, 7, 8, 11))
hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)

def voice(kind, f, d, r):
    """音色。d=音の長さ(秒)。戻り値は波形"""
    rel = dict(box=1.6, glass=2.4, harp=1.3, mar=.5, pluck=.6, piano=1.4, pad=.9, reed=.12, accord=.12, flute=.18, bass=.15, tuba=.12, string=.35, bell=1.8, stab=.1).get(kind, .2)
    n = int(SR * (d + rel)); t = np.arange(n) / SR; w = 2 * np.pi * f * t
    s = lambda k, a, dec=None: a * np.sin(k * w) * (np.exp(-t / dec) if dec else 1)
    held = np.clip(t / .02, 0, 1) * np.clip((d + rel - t) / rel, 0, 1)
    if kind == "box": y = s(1, 1, .55) + s(3.01, .35, .22) + s(6.2, .12, .08)
    elif kind == "glass": y = s(1, .9, 1.1) + s(2.76, .3, .5) + s(5.4, .12, .2)
    elif kind == "bell": y = s(1, .8, .8) + s(2, .5, .5) + s(2.99, .35, .35) + s(4.2, .15, .15)
    elif kind == "harp": y = s(1, 1, .5) + s(2, .4, .3) + s(3, .2, .18) + s(4, .1, .1)
    elif kind == "mar": y = s(1, 1, .16) + s(3.93, .35, .05) + s(9.2, .08, .02)
    elif kind == "pluck": y = sum(s(k, 1 / k, .32 / k ** .6) for k in range(1, 7))
    elif kind == "piano": y = sum(s(k * (1 + .0004 * k * k), .9 / k ** 1.3, .9 / k ** .5) for k in range(1, 7))
    elif kind == "pad": y = held * np.clip(t / .5, 0, 1) * sum(np.sin(w * c + p) / 3 + .12 * np.sin(2 * w * c) for c, p in ((.997, 0), (1, 1), (1.003, 2)))
    elif kind == "string": y = np.clip(t / .12, 0, 1) * held * sum(np.sin(k * w + .15 * np.sin(2 * np.pi * 5.2 * t) * np.clip(t - .2, 0, 1)) / k ** 1.4 for k in range(1, 7)) * .7
    elif kind == "reed": y = held * sum(np.sin(k * w + .12 * np.sin(2 * np.pi * 4.8 * t)) / k ** 1.2 for k in (1, 3, 5, 7)) * .8
    elif kind == "accord": y = held * sum(np.sin(k * w * c) / k ** 1.3 for k in range(1, 6) for c in (.996, 1.004)) * .4
    elif kind == "flute": y = held * (np.sin(w + .1 * np.sin(2 * np.pi * 5 * t)) + .18 * np.sin(2 * w)) + held * np.convolve(r.standard_normal(n), np.ones(5) / 5, "same") * .05
    elif kind == "bass": y = held * (np.sin(w) + .35 * np.sin(2 * w) + .12 * np.sin(3 * w)) * np.exp(-t / 1.2)
    elif kind == "tuba": y = held * (np.sin(w) + .5 * np.sin(2 * w) + .3 * np.sin(3 * w)) * np.exp(-t / .5)
    elif kind == "stab": y = held * np.exp(-t / .25) * sum(np.sin(k * w) / k for k in range(1, 8)) * .7
    k = min(n, int(.004 * SR)); y[:k] *= np.linspace(0, 1, k); e = min(n, int(.03 * SR)); y[-e:] *= np.linspace(1, 0, e)
    return y

def drum(kind, r):
    def nz(s, lp, dec): n = int(SR * s); y = np.convolve(r.standard_normal(n), np.ones(lp) / lp, "same") * lp ** .5; return y * np.exp(-np.arange(n) / SR / dec)
    t = np.arange(int(SR * .3)) / SR
    return dict(kick=lambda: np.sin(2 * np.pi * (48 * t + 9 * (1 - np.exp(-t * 34)))) * np.exp(-t / .1), brush=lambda: nz(.14, 2, .04) * .35, tick=lambda: nz(.04, 1, .008) * .4, wood=lambda: np.sin(2 * np.pi * 820 * t) * np.exp(-t / .025) * .6, snare=lambda: nz(.2, 2, .06) * .5 + (np.sin(2 * np.pi * 190 * t) * np.exp(-t / .05))[:int(SR * .2)] * .4, shake=lambda: nz(.08, 1, .02) * .22, tom=lambda: np.sin(2 * np.pi * (90 * t + 6 * (1 - np.exp(-t * 20)))) * np.exp(-t / .14) * .8, page=lambda: nz(.3, 7, .09)[::-1] * .25)[kind]()

# 名前: 調, 音階, 速さ, 拍子(1小節の8分の数), 和音の進み(A, B), 旋律の音色, 飾りの音色, 伴奏の形, 低音, 敷く音, 打楽器, 旋律の細かさ, 種
T = {
 "valley":   ("D", "dorian", 96, 6, ([0, 3, 0, 4, 5, 3, 1, 4], [5, 2, 3, 0, 5, 3, 4, 4]), "reed", "harp", "waltz", "bass", None, {"page": [0], "brush": [2, 4]}, .55, 21),
 "ear":      ("G", "lydian", 84, 6, ([0, 1, 0, 5, 3, 1, 4, 0], [5, 1, 2, 5, 3, 1, 4, 4]), "flute", "mar", "arp", "bass", "pad", {"shake": [0, 3], "tick": [5]}, .5, 5),
 "receiver": ("E", "minor", 104, 8, ([0, 0, 5, 6, 0, 3, 5, 4], [3, 3, 0, 0, 5, 6, 4, 4]), "bell", "pluck", "pulse", "bass", "pad", {"tick": [2, 6], "kick": [0]}, .45, 33),
 "sleep":    ("F", "lydian", 66, 6, ([0, 4, 5, 1, 0, 2, 1, 4], [3, 0, 5, 1, 3, 2, 1, 4]), "box", "glass", "arp", "bass", "pad", {}, .35, 8),
 "mail":     ("G", "mixo", 116, 8, ([0, 3, 0, 6, 0, 3, 4, 0], [3, 0, 6, 3, 1, 4, 6, 4]), "accord", "mar", "oom", "tuba", None, {"wood": [2, 6], "brush": [2, 6], "kick": [0]}, .6, 14),
 "sewn":     ("A", "dorian", 100, 6, ([0, 3, 0, 6, 2, 3, 4, 0], [5, 3, 0, 4, 5, 3, 6, 4]), "string", "mar", "stitch", "bass", None, {"tick": [0, 1, 2, 3, 4, 5]}, .4, 27),
 "desert":   ("D", "phryd", 126, 8, ([0, 0, 1, 0, 3, 0, 1, 0], [5, 3, 1, 0, 5, 6, 1, 1]), "pluck", "wood", "train", "bass", "pad", {"shake": [0, 1, 2, 3, 4, 5, 6, 7], "kick": [0, 3], "wood": [6]}, .55, 41),
 "ceiling":  ("C", "lydian", 108, 6, ([0, 1, 0, 1, 5, 1, 4, 0], [2, 5, 1, 4, 2, 5, 1, 1]), "glass", "box", "waltz", "tuba", None, {"brush": [2, 4]}, .55, 52),
 "iron":     ("B", "minor", 72, 8, ([0, 5, 3, 4, 0, 5, 6, 2], [5, 2, 3, 0, 5, 6, 3, 4]), "glass", "harp", "arp", "bass", "pad", {"shake": [4]}, .35, 64),
 "inside":   ("Bb", "harm", 92, 8, ([0, 3, 4, 0, 5, 3, 4, 4], [3, 0, 1, 4, 3, 5, 4, 4]), "piano", "reed", "oom", "bass", None, {"brush": [2, 6], "tick": [3, 7]}, .5, 70),
 "town":     ("F", "major", 100, 8, ([0, 5, 1, 4, 0, 3, 1, 4], [3, 4, 2, 5, 1, 4, 0, 0]), "reed", "piano", "oom", "bass", None, {"brush": [2, 6], "tick": [0, 3, 4, 7]}, .55, 81),
 "strong":   ("C", "harm", 152, 8, ([0, 0, 5, 4, 0, 3, 5, 4], [3, 3, 0, 0, 5, 5, 4, 4]), "string", "stab", "drive", "bass", None, {"kick": [0, 3, 6], "snare": [2, 6], "shake": [0, 1, 2, 3, 4, 5, 6, 7]}, .7, 99),
}

def make(name):
    key, sc, bpm, bar, (A, B), lead, orn, comp, low, pad, dr, busy, seed = T[name]
    r = np.random.default_rng(seed); step = 60 / bpm / 2; root = 60 + N[key] - (12 if N[key] > 6 else 0); scale = SCALES[sc]
    deg = lambda d: root + 12 * (d // 7) + scale[d % 7]
    bars = A + A + B + A; L = int(round(len(bars) * bar * step * SR)); mix = np.zeros((2, L))
    def put(y, at, vol, pan=0.0):
        i = (int(at * step * SR) + np.arange(len(y))) % L
        np.add.at(mix[0], i, y * vol * np.sqrt(.5 - pan / 2)); np.add.at(mix[1], i, y * vol * np.sqrt(.5 + pan / 2))
    D = {k: drum(k, r) for k in dr}
    # 旋律: 2小節の動機を作り、繰り返しと、少し変えた形で8小節にする
    def motif():
        rh = []; p = 0
        while p < bar * 2:
            q = int(r.choice([1, 2, 3, 4] if bar == 8 else [1, 2, 3], p=[busy * .5, .5 - busy * .1, .3 - busy * .2, .2 - busy * .2] if bar == 8 else [busy * .5, .6 - busy * .2, .4 - busy * .3])); q = min(q, bar * 2 - p); rh.append((p, q)); p += q
        return rh, r.integers(-2, 3, len(rh))
    def phrase(ch):
        m1, m2 = motif(), motif(); out = []; cur = 4 + int(r.integers(0, 3))
        for h, (rh, mv) in enumerate((m1, m2, m1, m2)):
            for j, ((p, q), s) in enumerate(zip(rh, mv)):
                c = ch[h * 2 + p // bar]; cur += int(s)
                if p % (bar // 2) == 0 or q > 2:      # 強い拍は和音の音へ寄せる
                    cur = min((c + x + 7 * o for x in (0, 2, 4) for o in (-1, 0, 1, 2)), key=lambda z: (abs(z - cur), z))
                cur = max(1, min(12, cur)) if 1 <= cur <= 12 else (cur - 7 if cur > 12 else cur + 7)
                if h == 3 and j == len(rh) - 1: cur = min((c + x for x in (0, 2, 4, 7)), key=lambda z: abs(z - cur))
                if not (h % 2 == 1 and j > 0 and r.random() < .12): out.append((h * 2 * bar + p, q, cur))
        return out
    pa, pb = phrase(A), phrase(B); hi = 12 if lead in ("box", "glass", "bell", "flute") else 0
    for sec, (ph, ch) in enumerate(((pa, A), (pa, A), (pb, B), (pa, A))):
        o = sec * 8 * bar
        for p, q, d in ph:
            if sec == 0 and lead not in ("string",) and p < 0: continue
            put(voice(lead, hz(deg(d) + hi), q * step * .92, r), o + p, .30 * (.85 + .15 * (p % bar == 0)), .12)
            if sec in (1, 3) and q >= 2 and r.random() < .5: put(voice(orn if orn != "wood" else "mar", hz(deg(d + 2) + 12), step * .8, r), o + p + 1, .10, -.4)
        for b, c in enumerate(ch):
            at = o + b * bar; tri = [c, c + 2, c + 4]
            v = lambda k, d, s, vol, pan=0.0, oct=0: put(voice(k, hz(deg(d) + oct), s * step * .9, r), at_, vol, pan)
            if low:
                pat = {"waltz": [(0, 0, 2)], "oom": [(0, 0, 2), (4, 4, 2)], "arp": [(0, 0, bar - 1)], "pulse": [(i, 0, 1) for i in (0, 1, 3, 4, 6, 7)], "stitch": [(0, 0, 2), (3, 4, 2)], "train": [(0, 0, 1), (2, 0, 1), (3, 4, 1), (6, 0, 1)], "drive": [(i, 0 if i % 4 else 0, 1) for i in range(8)]}[comp]
                for p, x, l in pat: at_ = at + p; v(low, c + x - 7 * (1 if c + x > 5 else 0), l, .34, 0, -24)
            ok = "mar" if orn == "wood" else orn
            if comp in ("waltz", "oom"):
                for p in ((2, 4) if comp == "waltz" else (2, 6)):
                    at_ = at + p
                    for d in tri: v(ok, d, 1, .085, -.3, -12 if d > 6 else 0)
            elif comp in ("arp", "stitch"):
                order = [0, 1, 2, 1, 2, 1, 0, 1] if comp == "arp" else [0, 2, 1, 2, 0, 2]
                for p in range(bar):
                    at_ = at + p; v(ok, tri[order[p % len(order)]] + (7 if comp == "arp" and p == bar // 2 else 0), 1, .10, -.35 + .1 * (p % 3), 0)
            elif comp == "pulse":
                for p in (2, 5): at_ = at + p; [v(ok, d, 1, .07, -.3) for d in tri]
            elif comp == "train":
                for p in (1, 2, 5, 6): at_ = at + p; v(ok, tri[p % 3], 1, .09, -.3)
            elif comp == "drive":
                for p in (0, 3, 6): at_ = at + p; [v(ok, d, 1, .10, -.2) for d in tri]
                if sec >= 1:
                    for p in range(8): at_ = at + p; v("pluck", tri[p % 3] + 7, 1, .06, .4)
            if pad and sec != 0 or pad and name in ("sleep", "iron"):
                at_ = at; [v(pad, d, bar, .07, (-.4, 0, .4)[i], -12 if d > 6 else 0) for i, d in enumerate(tri)]
            for k, ps in dr.items():
                if k == "page" and b % 4: continue
                for p in ps:
                    if sec == 0 and b < 4 and name != "strong" and k == "kick": continue
                    put(D[k], at + p, .22 * (1 if p == ps[0] else .75), .25 if k in ("shake", "tick") else 0)
    # 部屋の響き(輪のまま畳み込むので、つなぎ目が出ない)
    n = int(SR * 1.8); wet = .30 if name in ("sleep", "iron", "ear", "receiver") else .17
    for c in range(2):
        ir = r.standard_normal(n) * np.exp(-np.arange(n) / SR / .42); ir = np.convolve(ir, np.ones(6) / 6, "same"); ir /= np.sqrt((ir ** 2).sum()); z = np.zeros(L); z[:n] = ir
        mix[c] += wet * np.fft.irfft(np.fft.rfft(mix[c]) * np.fft.rfft(z), L)
    mix = np.tanh(mix / np.sqrt((mix ** 2).mean()) * .11 * 1.15); mix *= .19 / np.sqrt((mix ** 2).mean()); mix = .9 * np.tanh(mix / .9); pk = np.abs(mix).max(); mix *= min(1, .85 / pk)
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        with wave.open(f.name, "wb") as w: w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((mix.T * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f.name, "-c:a", "libvorbis", "-q:a", "0", "-map_metadata", "-1", "-fflags", "+bitexact", str(OUT / f"bgm_{name}.ogg")], check=True)
    print("%-9s %5.1f秒 最大%.2f 平均%.3f つなぎ目の段差%.4f" % (name, L / SR, np.abs(mix).max(), np.sqrt((mix ** 2).mean()), np.abs(mix[:, 0] - mix[:, -1]).max()))
def heart():
    """体力が少ない時の、低い鼓動(効果音)"""
    t = np.arange(int(22050 * .55)) / 22050; y = np.zeros(len(t))
    for at, a in ((0, 1), (.2, .7)):
        u = np.clip(t - at, 0, None); y += a * np.sin(2 * np.pi * (58 * u + 2.5 * (1 - np.exp(-u * 30)))) * np.exp(-u / .07) * np.clip(u / .006, 0, 1) + a * .25 * np.sin(2 * np.pi * 150 * u) * np.exp(-u / .03) * np.clip(u / .006, 0, 1)
    y *= .6 / np.abs(y).max()
    with wave.open(str(OUT.parent / "sounds" / "heartbeat.wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050); w.writeframes((y * 32767).astype("<i2").tobytes())

if __name__ == "__main__":
    for n in sys.argv[1:] or T: make(n)
    heart()
