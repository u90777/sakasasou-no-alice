"""本編の12話の絵を作る。使い方: python3 tools/art/gen_story.py (cairosvg、numpy、scipy が要る)
- 思い出の場面 assets/placeholder/mem_*.png (1280x720。下の3分の1は、文の板が重なる)
- 登場人物と小物の下絵 tools/art/flat/ → この後 repaint.py npc_shimai npc_kancho npc_tomo story_ を動かす"""
import io, math, pathlib, sys, zlib
import cairosvg, numpy as np
from PIL import Image
from scipy import ndimage as nd
ROOT = pathlib.Path(__file__).resolve().parents[2]
FLAT, OUT = ROOT / "tools/art/flat", ROOT / "assets/placeholder"
src = (pathlib.Path(__file__).parent / "gen_stage456.py").read_text(encoding="utf-8").split("# ---------------------------------------------------------------- 敵")[0]
exec(src.replace("ONLY = set(sys.argv[1:])", "ONLY = set()"))
OUT = ROOT / "assets/placeholder"
CR, WD, GO = "#fbf7ea", "#a8734a", "#d9b77a"
body = lambda col: shadow(48, 240) + L(110, 206, 108, 234, 13) + L(146, 206, 148, 234, 13) + P("M72 214 L90 128 Q128 106 166 128 L184 214 Z", col) + P("M90 140 L70 186 M166 140 L186 186", stroke_width=13)
hat = P("M84 62 Q128 46 172 62 L166 70 H90 Z", "#3d4048") + P("M98 60 L102 26 Q128 16 154 26 L158 60 Z", "#4a4e58") + P("M99 54 H157", stroke="#8a6a3c", stroke_width=5)
coat = P("M128 118 V210", stroke_width=4) + C(136, 150, 4, GO) + C(136, 174, 4, GO) + P("M106 120 L128 146 L150 120", "#5f646f")
add("npc_shimai", body("#767c88") + C(128, 84, 31, "#2b2c38") + P("M94 92 Q128 122 162 92 L166 122 Q128 138 90 122 Z", "#5f646f") + hat + coat + C(116, 84, 3.4, "#e8dfc4", stroke="none") + C(140, 84, 3.4, "#e8dfc4", stroke="none") + P("M184 176 q22 6 18 38 q-20 12 -36 0 q-2 -30 18 -38 Z", "#a08a68") + L(178, 180, 194, 180, 5))
add("npc_kancho", body("#767c88") + C(128, 84, 31, "#e9d3b8") + hat + coat + eyes(128, 82, 24, 5) + P("M108 98 Q118 92 128 98 Q138 92 148 98 Q138 108 128 102 Q118 108 108 98 Z", "#cfd3da") + R(92, 144, 28, 14, GO, 3) + P("M186 184 v22 m-7 0 h14", stroke=GO, stroke_width=6) + C(186, 180, 8, "none", stroke=GO, stroke_width=5))
add("npc_tomo", body("#d9a441") + P("M88 92 Q82 44 128 42 Q174 44 168 92 L170 112 H86 Z", "#6b3f2e") + C(128, 86, 30, "#f0d6bb") + P("M96 82 Q100 54 130 56 Q160 56 160 82 Q140 66 126 72 Q108 78 96 82 Z", "#6b3f2e") + eyes(128, 88, 24, 5) + P("M120 101 q8 6 16 0", stroke_width=4))
add("story_cup", shadow(50, 214), E(128, 200, 66, 14, "#c9a06a"), P("M84 112 H172 L164 190 Q128 206 92 190 Z", "#e9e2d2"), E(128, 112, 44, 12, "#8a6a3a"), P("M88 150 H168", stroke="#5b7f86", stroke_width=6), P("M110 84 q-10 -14 2 -28 M138 86 q-10 -16 4 -32", stroke="#d8d2c6", stroke_width=5))
add("story_hanky", shadow(60, 204), P("M60 118 L150 84 L206 150 L112 196 Z", "#cfe0ea"), P("M76 122 L148 96 L190 148 L114 184 Z", stroke="#7fa0b8", stroke_width=4), P("M150 84 L144 128 L206 150 Z", "#eef5f8"))
add("story_marks", *[E(x, y, 20, 9, "#5a4a3a") for x, y in ((84, 126), (168, 126), (70, 190), (182, 190))], P("M104 158 H148 M136 146 L150 158 L136 170", stroke="#7a6248", stroke_width=7))
add("story_page", shadow(46, 214), P("M74 70 L176 60 L188 176 L166 168 L150 186 L128 174 L106 192 L82 180 Z", CR), *[L(92, y, 168, y - 7, 4, "#8d9bb5") for y in (98, 120, 142)], P("M150 62 L176 60 L178 84 Z", "#d9d0b8"))
add("story_sewbox", shadow(64, 212), R(66, 120, 124, 84, "#b5533c", 10), P("M66 124 L84 76 H208 L190 124 Z", "#d2765c"), R(94, 98, 22, 26, "#c23f3a", 3), R(126, 98, 22, 26, "#3f7f97", 3), P("M150 104 q40 20 26 84 q-6 24 -40 18", stroke="#c23f3a", stroke_width=5), C(128, 160, 9, GO))
add("story_key", shadow(44, 212), C(128, 88, 30, "none", stroke=GO, stroke_width=17), P("M128 118 V194 M128 168 H156 M128 190 H150", stroke=GO, stroke_width=17), P("M128 60 q26 -26 44 -6", stroke="#c23f3a", stroke_width=6))
add("story_shirt", shadow(74, 214), P("M88 66 L56 100 L78 128 L88 118 V206 H172 V112 L182 128 L202 98 L166 66 L128 84 Z", CR), P("M128 84 L122 204", stroke_width=4), *[C(x, y, 5, "#5b7f86") for x, y in ((132, 106), (118, 130), (131, 152), (116, 176))], P("M104 70 L128 92 L154 70", "#e4ddca"))
for n, svg in A.items():
    if n.startswith(("npc_shimai", "npc_kancho", "npc_tomo", "story_")):
        cairosvg.svg2png(bytestring=svg.encode(), write_to=str(FLAT / (n + ".png")))

# ================ 思い出の場面
W, H = 1280, 720
I2 = "#2a2030"
rect = lambda x, y, w, h, c, r=0, o=1: f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{c}" opacity="{o}"/>'
poly = lambda pts, c, o=1: f'<polygon points="{pts}" fill="{c}" opacity="{o}"/>'
path = lambda d, c="none", s="none", w=0, o=1: f'<path d="{d}" fill="{c}" stroke="{s}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" opacity="{o}"/>'
circ = lambda x, y, r, c, o=1: f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}" opacity="{o}"/>'
ell = lambda x, y, a, b, c, o=1: f'<ellipse cx="{x}" cy="{y}" rx="{a}" ry="{b}" fill="{c}" opacity="{o}"/>'
grad = lambda i, a, b: f'<linearGradient id="{i}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>'
def who(x, y, k, coat, hair, face=0, sit=False, arm="", back=False, mood="", long=True, skin="#f0d0b2"):
    """人。x,y は足元(座る時は腰の下)。face は顔の向き(-1〜1)"""
    s = "" if sit else rect(-24, -46, 17, 48, "#3a3444", 6) + rect(8, -46, 17, 48, "#3a3444", 6)
    h = -150 if not sit else -112
    s += path(f"M-44 {h + 108} Q-46 {h + 34} -20 {h + 16} Q0 {h + 6} 20 {h + 16} Q46 {h + 34} 44 {h + 108} Q0 {h + 122} -44 {h + 108} Z", coat)
    s += path(f"M-30 {h + 40} Q-40 {h + 74} -34 {h + 104}", s="#000000", w=5, o=.14) + path(f"M30 {h + 40} Q40 {h + 74} 34 {h + 104}", s="#000000", w=5, o=.14)
    hy = h - 24
    if long: s += path(f"M-39 {hy + 2} Q-42 {hy - 42} 0 {hy - 44} Q42 {hy - 42} 39 {hy + 2} L41 {hy + 46} Q0 {hy + 58} -41 {hy + 46} Z", hair)
    else: s += circ(0, hy - 4, 39, hair)
    if not back:
        fx = face * 11
        s += ell(fx * .4, hy + 4, 32, 33, skin) + path(f"M-36 {hy + 2} Q-34 {hy - 38} 4 {hy - 38} Q36 {hy - 36} 36 {hy + 2} Q{18 + fx} {hy - 20} {fx} {hy - 16} Q{-20 + fx} {hy - 14} -36 {hy + 2} Z", hair)
        ey = hy + 8
        if mood == "closed": s += path(f"M{fx - 16} {ey} q5 5 10 0 M{fx + 7} {ey} q5 5 10 0", s=I2, w=3.4)
        elif mood == "smile": s += path(f"M{fx - 16} {ey + 3} q5 -7 10 0 M{fx + 7} {ey + 3} q5 -7 10 0", s=I2, w=3.6)
        else: s += circ(fx - 11, ey, 3.8, I2) + circ(fx + 12, ey, 3.8, I2)
        s += ell(fx - 20, ey + 9, 6, 3.6, "#e08a72", .5) + ell(fx + 21, ey + 9, 6, 3.6, "#e08a72", .5)
        s += path(f"M{fx - 5} {ey + 14} q6 5 11 0" if mood == "smile" else f"M{fx - 5} {ey + 17} q6 -3 11 0", s=I2, w=3)
        if mood == "tear": s += path(f"M{fx - 13} {ey + 6} q-6 12 0 15 q6 -3 0 -15", "#bfe0f2")
    s += arm.replace("SKIN", skin)
    return f'<g transform="translate({x} {y}) scale({k})">{s}</g>'
T_, Y_ = ("#d9a441", "#6b3f2e"), ("#3f5f96", "#25222e")      # 友だち(電話の人)と、あなた
tomo = lambda x, y, k, **a: who(x, y, k, *T_, **a)
you = lambda x, y, k, **a: who(x, y, k, *Y_, **{"long": False, **a})
cup = lambda x, y, k=1, st=True: f'<g transform="translate({x} {y}) scale({k})">' + path("M-18 -26 H18 L14 0 Q0 6 -14 0 Z", "#f3ede0") + ell(0, -26, 18, 5, "#9a6b3a") + path("M18 -20 q13 2 -2 14", s="#f3ede0", w=5) + (path("M-6 -38 q-7 -10 2 -20 M8 -38 q-7 -12 3 -24", s="#fff6e0", w=3.5, o=.6) if st else "") + "</g>"
phone = lambda x, y, k=1, on=True, r=0: f'<g transform="translate({x} {y}) rotate({r}) scale({k})">' + rect(-13, -24, 26, 48, "#2a2836", 5) + rect(-10, -19, 20, 36, "#ffe9a8" if on else "#4a5570", 2) + "</g>"
def win(x, y, w, h, sky, extra=""):
    return rect(x - 12, y - 12, w + 24, h + 24, "#7a5238", 4) + rect(x, y, w, h, sky) + extra + rect(x + w / 2 - 4, y, 8, h, "#7a5238") + rect(x, y + h / 2 - 4, w, 8, "#7a5238") + rect(x - 20, y + h + 8, w + 40, 13, "#8f6345", 3)
def town(y, cols, lit, seed, n=16):
    r = np.random.default_rng(seed); s = ""; x = -20
    while x < W:
        w = int(r.integers(70, 130)); h = int(r.integers(60, 190)); c = cols[int(r.integers(len(cols)))]
        s += rect(x, y - h, w, h + 400, c) + poly(f"{x - 6},{y - h} {x + w + 6},{y - h} {x + w / 2},{y - h - 34}", c)
        for i in range(2):
            for j in range(max(1, h // 56)):
                if r.random() < lit: s += rect(x + 16 + i * (w - 52), y - h + 18 + j * 50, 20, 24, "#ffd98a", 2)
        x += w + 4
    return s
room = lambda wall, floor, line=440: rect(0, 0, W, H, wall) + rect(0, line, W, H - line, floor) + rect(0, line - 14, W, 14, "#000000", 0, .14) + "".join(rect(0, line + 34 + i * 46, W, 3, "#000000", 0, .10) for i in range(6))
lamp = lambda x, y: path(f"M{x} 0 V{y - 34}", s="#3a2c28", w=5) + poly(f"{x - 48},{y} {x + 48},{y} {x + 24},{y - 38} {x - 24},{y - 38}", "#c9784a") + ell(x, y + 2, 46, 8, "#fff0b8")
table = lambda x, y, w, c="#9a6843": rect(x + 26, y + 16, 17, 200, "#6f4a30") + rect(x + w - 43, y + 16, 17, 200, "#6f4a30") + rect(x, y, w, 22, c, 6) + rect(x, y + 18, w, 8, "#000000", 0, .2)
chair = lambda x, y, c="#8a5c3c", f=1: f'<g transform="translate({x} {y}) scale({f} 1)">' + rect(-44, -150, 13, 200, c, 4) + rect(-44, -146, 13, 66, c) + rect(-42, -60, 92, 15, c, 4) + rect(38, -50, 12, 100, c, 3) + rect(-40, -132, 10, 60, "#000000", 0, .12) + "</g>"
S = {}
# (絵, 光の中心, 光の強さ, 全体の色)
S["tea"] = (room("#d99a5e", "#8c5a3c") + win(150, 90, 230, 200, "url(#a)", town(290, ["#7c4a5c", "#6b4054"], .4, 3).replace('height="', 'height="').join(['<svg x="150" y="90" width="230" height="200" viewBox="150 90 230 200">', "</svg>"])) + rect(470, 120, 330, 14, "#7a5238") + "".join(cup(510 + i * 62, 120, .8, False) for i in range(5)) + rect(880, 60, 260, 380, "#c98a55", 6) + rect(898, 80, 224, 160, "#b87a48", 4) + rect(898, 256, 224, 168, "#b87a48", 4) + circ(1100, 250, 7, GO) + lamp(640, 66) + tomo(560, 470, 1.45, face=.4, mood="smile", arm=path("M28 -108 Q56 -92 66 -68", s="#d9a441", w=17) + circ(68, -64, 9, "SKIN")) + table(400, 430, 560) + path("M650 392 q-6 -46 46 -46 q50 0 46 46 q-4 34 -46 34 q-42 0 -46 -34 Z", "#5b7f86") + path("M742 376 q32 -4 34 -30 M668 350 q28 -34 56 0", s="#46656b", w=9) + cup(500, 430, 1.3) + cup(860, 430, 1.3) + chair(1030, 500, f=-1), (640, 150), 1.0, "#ffb866")
S["bus"] = (rect(0, 0, W, H, "url(#b)") + circ(980, 250, 70, "#ffe2a0") + town(400, ["#6a4468", "#573a5e", "#7d4f6c"], .35, 8) + rect(0, 440, W, 300, "#5a4a5c") + rect(0, 470, W, 6, "#e8d6b0", 0, .3) + rect(170, 130, 420, 22, "#39495e", 4) + rect(190, 150, 14, 300, "#39495e") + rect(556, 150, 14, 300, "#39495e") + rect(204, 160, 352, 230, "#a8c4d4", 0, .25) + rect(230, 370, 310, 20, WD, 4) + rect(250, 388, 14, 56, "#4a3a34") + rect(506, 388, 14, 56, "#4a3a34") + tomo(360, 400, 1.35, sit=True, face=.5, mood="tear", arm=path("M22 -72 Q40 -84 24 -112", s="#d9a441", w=17) + poly("8,-124 42,-130 38,-96 14,-100", "#dcebf3")) + rect(650, 190, 10, 256, "#39495e") + circ(655, 180, 34, "#c23f3a") + rect(628, 170, 54, 18, CR, 3) + you(860, 452, 1.4, face=-.6, mood="smile", arm=path("M-30 -108 Q-62 -128 -58 -166", s="#3f5f96", w=17) + circ(-58, -172, 10, "SKIN")) + path("M1010 220 H1300 V440 H1010 Q996 440 996 424 V240 Q996 220 1010 220 Z", "#c96a4a") + rect(1024, 246, 100, 84, "#ffe9a8", 6) + rect(1140, 246, 100, 84, "#ffe9a8", 6) + circ(1090, 444, 34, "#2b2836") + circ(1090, 444, 15, "#8a8794"), (980, 250), .9, "#ff9a6a")
S["chairs"] = (room("#cfd6c0", "#a88a62") + win(120, 80, 300, 210, "#bfe2f0", circ(200, 130, 26, "#ffffff", .8) + circ(236, 134, 32, "#ffffff", .8)) + win(520, 80, 300, 210, "#bfe2f0", circ(700, 150, 30, "#ffffff", .8)) + rect(920, 90, 280, 180, "#46695c", 4) + rect(908, 80, 304, 12, WD) + path("M950 140 q50 -20 100 0 M950 176 H1140 M950 206 H1090", s="#dfeadf", w=4, o=.6) + you(500, 440, 1.4, sit=True, face=-.2, mood="smile", arm=path("M30 -76 Q50 -92 38 -118", s="#3f5f96", w=17)) + phone(545, 266, 1) + table(340, 420, 330) + rect(430, 396, 90, 26, "#c23f3a", 4) + rect(436, 400, 78, 14, "#fff6e0", 2) + chair(1010, 478, f=-1) + tomo(880, 480, 1.4, face=-.8, arm=path("M26 -108 Q58 -92 74 -64", s="#d9a441", w=17) + circ(76, -60, 9, "SKIN")) + path("M730 470 q40 -14 84 -4 M744 482 h16 m30 0 h16", s="#6f5a40", w=5, o=.7), (420, 180), .7, "#fff0c0")
S["note"] = (room("#a8704a", "#6b4632") + "".join(rect(40 + i * 200, 40, 180, 330, "#7a4c32", 4) + "".join(rect(52 + i * 200 + b * 19, 60 + j * 104, 15, 78, ["#c23f3a", "#3f7f97", "#d9a441", "#6d8a5a", "#8d86bd", "#e4d8bc"][(i * 3 + b * 5 + j) % 6], 1) for b in range(8) for j in range(3)) + "".join(rect(46 + i * 200, 138 + j * 104, 168, 9, "#5a3724") for j in range(3)) for i in range(6)) + lamp(640, 90) + tomo(430, 460, 1.5, sit=True, face=.6, arm=path("M26 -78 Q60 -60 92 -40", s="#d9a441", w=17) + circ(96, -38, 9, "SKIN")) + you(860, 460, 1.5, sit=True, face=-.6, mood="smile", arm=path("M-26 -78 Q-54 -58 -78 -42", s="#3f5f96", w=17) + circ(-82, -40, 9, "SKIN")) + table(270, 424, 760) + poly("530,416 638,404 640,428 520,430", CR) + poly("642,404 752,416 762,430 640,428", "#efe6cf") + path("M552 418 l66 -7 M660 412 l74 8", s="#7a8bb0", w=3) + rect(770, 414, 34, 13, "#e08a9a", 3) + path("M590 398 l26 -34", s="#d6b25e", w=7), (640, 140), 1.0, "#ffcf80")
S["night"] = (room("#2e3560", "#232748") + win(700, 60, 360, 270, "#1c2450", circ(980, 120, 28, "#f4ecc8") + "".join(circ(720 + (i * 83) % 330, 76 + (i * 47) % 130, 1.8, "#ffffff", .8) for i in range(18)) + '<svg x="700" y="60" width="360" height="270" viewBox="700 60 360 270">' + town(330, ["#141a3c", "#1a2148"], 0, 5) + rect(812, 238, 18, 20, "#ffd98a") + "</svg>") + rect(80, 330, 470, 150, "#4c4478", 14) + rect(70, 210, 26, 270, "#5a3f3a", 6) + rect(110, 290, 160, 66, "#d8d8ee", 22) + path("M120 380 Q330 300 560 372 V486 H120 Z", "#6a62a0") + tomo(330, 420, 1.45, sit=True, face=.7, arm=path("M26 -76 Q52 -80 60 -100", s="#d9a441", w=17) + circ(62, -104, 9, "SKIN")) + phone(424, 250, 1.1) + rect(590, 400, 90, 90, "#5a3f3a", 4) + circ(636, 374, 26, "#c23f3a") + circ(636, 374, 19, CR) + path("M636 374 V362 M636 374 l8 4", s=I2, w=3), (424, 250), .8, "#9fb4ff")
S["voicemail"] = (room("#7a5a78", "#52405e") + win(130, 70, 260, 230, "url(#n)", '<svg x="130" y="70" width="260" height="230" viewBox="130 70 260 230">' + town(300, ["#33305c", "#2b2a50"], .5, 12) + "</svg>") + lamp(860, 90) + path("M520 330 Q520 280 580 280 H1010 Q1070 280 1070 330 V470 H520 Z", "#8a4a4a") + rect(490, 370, 70, 116, "#a05a56", 18) + rect(1030, 370, 70, 116, "#a05a56", 18) + rect(556, 400, 480, 70, "#a86660", 10) + you(790, 440, 1.5, sit=True, face=-.3, mood="closed", arm="") + table(170, 430, 290) + phone(320, 398, 1.7, True, 78) + circ(352, 376, 15, "#c23f3a") + path("M352 368 v9 m0 6 v1", s="#ffffff", w=4) + cup(230, 430, 1.1, False), (320, 390), .8, "#ffc890")
S["cafe"] = (room("#b98a62", "#7a553c") + win(330, 60, 620, 270, "url(#c)", '<svg x="330" y="60" width="620" height="270" viewBox="330 60 620 270">' + town(330, ["#c49a78", "#b48a70", "#d2ab86"], .0, 21) + "</svg>") + lamp(180, 110) + lamp(1100, 110) + tomo(420, 470, 1.5, sit=True, face=.5, mood="") + you(870, 470, 1.5, sit=True, face=.7, mood="smile", arm=path("M30 -78 Q54 -94 40 -122", s="#3f5f96", w=17)) + phone(930, 282, 1.1) + table(480, 436, 330, "#a87850") + cup(560, 436, 1.3) + cup(730, 436, 1.3) + path("M620 434 h54 l-10 -30 h-34 Z", "#f3dcc0") + circ(647, 400, 8, "#c23f3a"), (640, 200), .9, "#ffdca0")
S["post"] = (rect(0, 0, W, H, "url(#r)") + town(410, ["#4c5a70", "#43506a", "#56657a"], .3, 33) + rect(0, 420, W, 320, "#47536a") + "".join(ell(140 + (i * 211) % 1100, 450 + (i * 37) % 60, 60, 7, "#8fa3bd", .35) for i in range(9)) + rect(780, 250, 130, 200, "#b8372f", 14) + path("M770 262 Q845 190 920 262 Z", "#c94a40") + rect(806, 290, 78, 12, "#4a1a18", 4) + rect(816, 330, 58, 60, "#d9665a", 4) + tomo(600, 460, 1.55, face=.7, arm=path("M28 -108 Q56 -96 74 -104", s="#d9a441", w=17) + circ(78, -106, 9, "SKIN") + poly("70,-136 116,-128 110,-98 64,-106", CR) + rect(98, -126, 11, 12, "#c23f3a") + path("M-30 -108 Q-44 -130 -34 -156", s="#d9a441", w=17)) + path("M548 220 V120", s="#3a3444", w=7) + path("M410 130 Q440 20 550 14 Q664 20 692 130 Q650 104 622 130 Q586 104 550 130 Q514 104 480 130 Q446 104 410 130 Z", "#7a4f7e") + "".join(path(f"M{(i * 97) % 1300} {(i * 61) % 460} l-7 34", s="#dfe9f5", w=2.4, o=.45) for i in range(90)), (100, 100), .5, "#b8cdf0")
S["station"] = (rect(0, 0, W, H, "url(#m)") + circ(230, 150, 60, "#fff6d8") + path("M0 330 Q320 290 640 326 T1280 312 V480 H0 Z", "#8fae7a") + "".join(circ(60 + i * 118, 332 + (i % 3) * 8, 30 + (i % 4) * 7, "#7a9c68") for i in range(12)) + rect(0, 430, W, 300, "#b9a58c") + rect(0, 430, W, 12, "#f2d264") + rect(260, 110, 760, 24, "#5b7f86", 4) + rect(300, 134, 16, 300, "#6f8f96") + rect(964, 134, 16, 300, "#6f8f96") + rect(560, 150, 200, 62, CR, 5) + rect(560, 194, 200, 18, "#5b7f86") + rect(400, 380, 300, 20, WD, 4) + rect(420, 398, 14, 50, "#4a3a34") + rect(664, 398, 14, 50, "#4a3a34") + tomo(480, 410, 1.45, sit=True, face=.8, mood="smile", arm=path("M26 -76 Q54 -70 66 -86", s="#d9a441", w=17) + circ(70, -90, 9, "SKIN") + '<g transform="rotate(-12 80 -110)">' + rect(62, -124, 50, 24, "#f7e2a0", 2) + rect(74, -138, 50, 24, "#f3c98a", 2) + "</g>") + '<g transform="rotate(12 1130 440)">' + you(1130, 456, 1.3, face=-.8, mood="", arm=path("M-28 -108 Q-58 -96 -66 -120 M28 -108 Q58 -92 74 -70", s="#3f5f96", w=17)) + "</g>" + path("M1218 330 h44 M1210 370 h56 M1220 410 h40", s="#ffffff", w=6, o=.7), (230, 150), .9, "#fff2c8")
S["sewing"] = (room("#7d5a4c", "#553c38") + win(130, 80, 220, 220, "#232a52", circ(290, 130, 20, "#f4ecc8")) + rect(920, 120, 240, 20, "#5a3a2c") + "".join(rect(934 + i * 36, 62 + (i % 2) * 10, 26, 58 - (i % 2) * 10, c, 3) for i, c in enumerate(["#c23f3a", "#3f7f97", "#d9a441", "#6d8a5a", "#8d86bd", "#d98aa0"])) + lamp(640, 90) + tomo(500, 470, 1.55, sit=True, face=.5, mood="smile", arm=path("M26 -76 Q58 -66 78 -52", s="#d9a441", w=17) + circ(82, -50, 9, "SKIN")) + you(880, 470, 1.55, sit=True, face=-.5, mood="smile", **{}) + table(340, 440, 680) + path("M560 436 Q600 366 700 372 Q770 380 790 436 Z", "#3f5f96") + circ(676, 402, 9, "#ffe9a8") + path("M676 402 Q650 340 626 384", s="#e0483f", w=4) + path("M626 384 l-10 16", s="#e8e8f0", w=4) + rect(410, 408, 40, 32, "#c23f3a", 4), (640, 140), 1.0, "#ffc070")
S["door"] = (room("#c7b59a", "#8d7862") + rect(500, 50, 260, 400, "#8a5a42", 6) + rect(520, 70, 220, 380, "#e8c98a") + rect(520, 70, 220, 380, "url(#d)", 0, .8) + path("M740 70 L850 110 V470 L740 450 Z", "#7a4a34") + circ(836, 292, 7, GO) + rect(560, 456, 160, 20, "#9a5a4a", 6) + rect(900, 180, 110, 60, CR, 4) + rect(1080, 330, 90, 120, "#a8734a", 6) + path("M1125 330 q-50 -60 -14 -110 M1125 330 q40 -70 26 -120 M1125 330 q4 -60 -4 -140", s="#6d8a5a", w=12) + you(600, 462, 1.6, face=.6, mood="smile", arm=path("M28 -108 Q56 -100 74 -110", s="#3f5f96", w=17) + circ(78, -112, 9, "SKIN")) + tomo(884, 466, 1.6, face=-.6, mood="smile", arm=path("M-28 -108 Q-54 -88 -70 -98", s="#d9a441", w=17) + circ(-74, -100, 9, "SKIN")) + circ(748, 268, 14, "none") + path("M744 268 v34 h12 m-12 -12 h9", s="#ffd34d", w=7) + f'<circle cx="744" cy="258" r="11" fill="none" stroke="#ffd34d" stroke-width="7"/>', (630, 230), 1.0, "#ffe0a0")
S["call"] = (room("#d88a5c", "#7c5044") + win(130, 80, 320, 240, "url(#a)", '<svg x="130" y="80" width="320" height="240" viewBox="130 80 320 240">' + town(320, ["#7c4a5c", "#6b4054"], .5, 44) + "</svg>") + circ(1000, 150, 52, "#5a3a2c") + circ(1000, 150, 43, CR) + path("M1000 150 V178 M1000 150 V120", s=I2, w=5) + who(640, 476, 1.75, "#f6f0e2", "#6b3f2e", face=.4, arm=path("M-2 -128 L-6 -48", s="#c9bfa8", w=3) + "".join(circ(x, y, 3.6, "#5b7f86") for x, y in ((2, -116), (-9, -98), (1, -80), (-10, -62))) + path("M30 -108 Q56 -128 40 -164", s="#f6f0e2", w=18) + circ(40, -168, 10, "SKIN") + rect(34, -196, 15, 38, "#2a2836", 5)) + table(820, 430, 330) + path("M900 430 q0 -40 60 -42 q60 2 60 42 Z", "#3a3444") + circ(960, 408, 14, CR) + path("M890 396 q70 -46 140 0", s="#3a3444", w=0) + "".join(f'<circle cx="716" cy="190" r="{r}" fill="none" stroke="#ffe9a8" stroke-width="5" opacity="{o}" stroke-dasharray="{r * 1.2} {r * 5}" />' for r, o in ((30, .9), (48, .6), (66, .35))), (290, 200), 1.0, "#ffa860")
DEFS = "<defs>" + grad("a", "#f7a45c", "#f8d08a") + grad("b", "#5d4a86", "#f3a06a") + grad("n", "#26284e", "#5a4a7a") + grad("c", "#f6dca8", "#f2c08a") + grad("r", "#5d6c88", "#8fa0b8") + grad("m", "#a8d6ea", "#fbe6c0") + grad("d", "#fff2c8", "#f0b86a") + "</defs>"

def paint_scene(name):
    body_, (lx, ly), pw, col = S[name]
    png = cairosvg.svg2png(bytestring=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W * 2}" height="{H * 2}">{DEFS}{body_}</svg>'.encode())
    a = np.asarray(Image.open(io.BytesIO(png)).convert("RGB")).astype(np.float32) / 255
    h, w = a.shape[:2]; rng = np.random.default_rng(zlib.crc32(name.encode())); g = nd.gaussian_filter
    n = lambda s1, s2: (lambda z: z / (z.std() + 1e-6))(g(rng.standard_normal((h // 2, w // 2)).astype(np.float32), (s1 / 2, s2 / 2)).repeat(2, 0).repeat(2, 1))
    # 筆の跡: ふちを少しゆらし、色にむらを付ける
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dx, dy = n(14, 14) * 2.6 + n(4, 4) * 1.1, n(14, 14) * 2.6 + n(4, 4) * 1.1
    a = np.stack([nd.map_coordinates(a[..., i], [yy + dy, xx + dx], order=1, mode="nearest") for i in range(3)], -1)
    soft = np.stack([g(a[..., i], 5) for i in range(3)], -1)
    # 形のふちに、やわらかい陰と、光のあたる縁を付ける
    lum = soft @ np.array([.3, .59, .11], np.float32)
    rel = np.clip((g(lum, 3) - np.roll(g(lum, 9), (10, 10), (0, 1))) * 1.3, -.16, .16)
    a = a * (1 + .030 * n(3, 26) + .045 * n(40, 60))[..., None] + rel[..., None] * .55
    a = a * .86 + soft * .14
    # 明かり
    d = np.hypot((xx / 2 - lx) / W, (yy / 2 - ly) / W)
    c = np.array([int(col[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255
    glow = np.exp(-(d / .30) ** 2)[..., None] * pw
    shade = 1 - .50 * np.clip((d - .18) / .62, 0, 1)[..., None]
    a = a * shade * (1 + .05 * glow) + c * glow * .10
    hi = np.stack([g(np.clip(a[..., i] - .72, 0, 1), 26) for i in range(3)], -1)
    a = a + hi * .30
    v = np.clip(1.12 - .62 * (((xx / w - .5) / .72) ** 2 + ((yy / h - .42) / .74) ** 2), 0, 1)[..., None]
    a = np.clip(a * v + rng.normal(0, .010, (h, w, 1)), 0, 1)
    a = a * a * (3 - 2 * a) * .35 + a * .65
    Image.fromarray((a * 255 + .5).astype(np.uint8)).resize((W, H), Image.LANCZOS).save(OUT / f"mem_{name}.png", optimize=True)

if __name__ == "__main__":
    from multiprocessing import Pool
    want = sys.argv[1:] or list(S)
    with Pool(4) as p: p.map(paint_scene, want)
    print(len(want), "枚")
