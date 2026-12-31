"""段階4〜6の効果音を作る。使い方: python3 tools/art/gen_sounds456.py (numpyが要る)"""
import pathlib, wave
import numpy as np
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "sounds"
SR = 22050
rng = np.random.default_rng(7)
def t(s): return np.arange(int(SR * s)) / SR
def env(x, a=.005, d=None):
    n = len(x); e = np.exp(-np.arange(n) / SR / (d or n / SR / 4)); k = max(1, int(a * SR)); e[:k] *= np.linspace(0, 1, k); e[-200:] *= np.linspace(1, 0, 200); return x * e
def tone(f0, f1, s, kind="sin", d=None):
    x = t(s); f = np.linspace(f0, f1, len(x)); p = 2 * np.pi * np.cumsum(f) / SR
    y = {"sin": np.sin(p), "sq": np.tanh(3 * np.sin(p)) * .6, "tri": 2 / np.pi * np.arcsin(np.sin(p)), "bell": np.sin(p) + .5 * np.sin(2.76 * p) + .25 * np.sin(5.4 * p)}[kind]
    return env(y, d=d)
def noise(s, d=None, lp=1):
    y = rng.standard_normal(int(SR * s)); y = np.convolve(y, np.ones(lp) / lp, "same") * lp ** .5; return env(y, d=d) * .5
def sweep(s, lp, d):
    """刃が空気を切る音: 先に細く、すぐ強く"""
    y = noise(s, d, lp); n = len(y); return y * np.clip(np.arange(n) / (n * .12), .15, 1)
def seq(*parts, gap=.0):
    g = np.zeros(int(SR * gap)); return np.concatenate([z for p in parts for z in (p, g)])
def mix(*p):
    n = max(map(len, p)); r = np.zeros(n)
    for q in p: r[:len(q)] += q
    return r
def save(name, y, vol=.55):
    y = y / max(1e-6, np.abs(y).max()) * vol
    with wave.open(str(OUT / (name + ".wav")), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y * 32767).astype("<i2").tobytes())
S = {
    # 敵ごとの合図(同時に鳴っても聞き分けられるよう、高さと形を変える)
    "sig_ceiling_01": tone(300, 110, .5, "tri"), "sig_ceiling_02": seq(*[tone(f, f, .09, "bell") for f in (900, 1100, 1300, 1500, 1700)]),
    "sig_valley_01": seq(noise(.12, lp=6), noise(.2, lp=12)), "sig_valley_02": tone(500, 1300, .28, "sin"),
    "sig_receiver_01": seq(tone(1000, 1000, .32, "sq", 1)), "sig_receiver_02": seq(*[tone(f, f, .12, "tri", 1) for f in (784, 659, 523)]),
    "sig_ear_01": seq(*[tone(f, f, .05, "sq") for f in (700, 800, 900, 1000, 1150)]), "sig_ear_02": noise(.8, 2, 9)[::-1].copy(),
    "sig_sleep_01": tone(170, 90, .6, "tri", 1), "sig_sleep_02": seq(*[noise(.07, lp=3) for _ in range(5)], gap=.05),
    "sig_mail_01": seq(noise(.16, lp=2), tone(260, 420, .16, "sq")), "sig_mail_02": tone(520, 180, .7, "sq", 1),
    "sig_sewn_01": seq(tone(240, 240, .1, "sq"), tone(240, 240, .1, "sq"), tone(320, 320, .2, "sq"), gap=.05), "sig_sewn_02": mix(tone(660, 700, .6, "sin", 1), tone(990, 1040, .6, "sin", 1) * .5),
    "sig_desert_01": seq(tone(440, 440, .15, "tri"), tone(350, 350, .3, "tri")), "sig_desert_02": seq(*[tone(1500, 1200, .07, "bell") for _ in range(3)], gap=.06),
    "gavel": mix(noise(.18, .03, 4), tone(210, 150, .2, "tri", .05)), "stitch": seq(*[noise(.03, lp=2) for _ in range(7)], gap=.03),
    "applause": sum(np.pad(noise(.06, .012, 2), (o, int(SR * 2.4) - o - int(SR * .06))) for o in rng.integers(0, int(SR * 2.2), 170)),
    "bell_call": seq(tone(1568, 1568, .5, "bell"), tone(1318, 1318, .7, "bell")), "broadcast": seq(*[tone(f, f, .28, "bell") for f in (523, 659, 784, 1046)]),
    "door_open": mix(noise(.3, lp=10), tone(130, 210, .4, "tri")), "drink": seq(*[tone(320 + 60 * i, 420 + 60 * i, .09) for i in range(4)], gap=.04),
    "page_turn": noise(.45, .2, 3), "plate_break": mix(noise(.3, .05, 1), *[tone(f, f, .3, "bell", .06) for f in (2100, 2750, 3300)]), "quest_done": seq(*[tone(f, f, .14, "bell") for f in (659, 784, 988)]),
    "step": mix(noise(.07, .014, 14), tone(120, 80, .07, "tri", .02) * .5),   # 足音(段階8)
    # 段階9。電話の向こうの音は、声の特徴を持たない、短くて静かな音だけにする
    "drip": mix(tone(1500, 700, .09, "sin", .02), np.pad(tone(900, 1150, .1, "sin", .03) * .5, (int(SR * .05), 0))),
    "receiver_up": seq(noise(.05, .015, 5), noise(.09, .03, 9), gap=.05), "line_end": mix(tone(330, 330, .22, "sin", .09), tone(660, 660, .22, "sin", .05) * .2),
    "breath": noise(1.3, 5, 24) * np.hanning(int(SR * 1.3)), "creak": tone(190, 330, .28, "sq", .3) * (.6 + .4 * np.sign(np.sin(2 * np.pi * 34 * t(.28)))),
    "bed_creak": seq(tone(150, 230, .2, "sq", .2), tone(220, 130, .35, "sq", .3), gap=.06),
    # 戦いのキレ
    "slash_1": mix(sweep(.13, 2, .03), tone(2600, 900, .1, "sin", .02) * .25), "slash_2": mix(sweep(.13, 1, .03), tone(3100, 1100, .1, "sin", .02) * .25),
    "slash_3": mix(sweep(.24, 3, .06), tone(900, 160, .22, "tri", .05) * .6), "pierce": mix(sweep(.26, 1, .05), tone(3600, 500, .2, "sin", .05) * .5, np.pad(tone(200, 60, .16, "tri", .05), (int(SR * .06), 0))),
    "clash": mix(noise(.05, .008), *[tone(f, f * .995, .5, "bell", .12) * a for f, a in ((1870, 1), (2790, .7), (4130, .4))]),
    # 楽器(基準のド。高さは再生の速さで変える)
    "inst_01": mix(tone(1046, 1046, .7, "sin", .8), noise(.7, .4, 1) * .12), "inst_02": tone(523, 523, .8, "bell", .2),
    "inst_03": mix(tone(150, 131, .5, "tri", .12), noise(.06, .02, 5)), "inst_04": tone(523, 523, .9, "tri", .22),
}
import sys
for k, v in S.items():
    if len(sys.argv) < 2 or k in sys.argv[1:]: save(k, v)
print(len(S))
