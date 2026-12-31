"""地面に散らす小さな物の下絵(tools/art/flat/gd_<エリア>.png)。横に6こま、1こま128画素。
使い方: python3 tools/art/gen_decor.py && python3 tools/art/repaint.py gd_ (cairosvg が要る)
こまの並びは、0〜3が草や小石などの地面の物、4と5がエリアらしい小物。"""
import math, pathlib, random
import cairosvg
OUT = pathlib.Path(__file__).resolve().parent / "flat"
K = "#1d1a26"
def P(d, f="none", w=4, c=K): return f'<path d="{d}" fill="{f}" stroke="{c}" stroke-width="{w}"/>'
def E(x, y, a, b, f, w=4, r=0): return f'<ellipse cx="{x}" cy="{y}" rx="{a}" ry="{b}" fill="{f}" stroke="{K}" stroke-width="{w}" transform="rotate({r} {x} {y})"/>'
def R(x, y, w, h, f, r=3, a=0): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{f}" stroke="{K}" stroke-width="4" transform="rotate({a} {x+w/2} {y+h/2})"/>'
def sh(rx=40, y=108): return f'<ellipse cx="64" cy="{y}" rx="{rx}" ry="9" fill="{K}" stroke="none" opacity=".2"/>'
def blade(x, y, h, lean, w, f): return P(f"M{x-w} {y} Q{x-w+lean*.3} {y-h*.6} {x+lean} {y-h} Q{x+w+lean*.45} {y-h*.5} {x+w} {y} Z", f, 3)
def tuft(seed, cols, n=9, h=58, spread=34, w=5):
    r = random.Random(seed); s = sh(spread + 8)
    xs = sorted((r.uniform(-1, 1) for _ in range(n)), key=lambda v: -abs(v))
    return s + "".join(blade(64 + x * spread, 108 + r.uniform(-3, 3), h * (1.1 - .5 * abs(x)) * r.uniform(.8, 1.1), x * 26 + r.uniform(-5, 5), w, r.choice(cols)) for x in xs)
def stones(seed, cols, n=4, big=22):
    r = random.Random(seed); s = sh(44)
    for i in range(n):
        a = big * r.uniform(.5, 1); x = 64 + (i - (n - 1) / 2) * 24 + r.uniform(-5, 5); y = 108 - a * .55
        s += P(f"M{x-a} {y+a*.5} Q{x-a*1.05} {y-a*.4} {x-a*.3} {y-a*.75} Q{x+a*.7} {y-a*.8} {x+a} {y} Q{x+a*1.05} {y+a*.6} {x} {y+a*.62} Z", r.choice(cols), 3.5)
    return s
def flower(seed, stem, pet, mid, n=3):
    r = random.Random(seed); s = tuft(seed, [stem], 6, 40, 28)
    for i in range(n):
        x = 64 + (i - (n - 1) / 2) * 28 + r.uniform(-4, 4); y = 108 - r.uniform(48, 74)
        s += P(f"M{x} {y} Q{x+3} {y+20} {64+(x-64)*.6} 108", "none", 4, stem) + "".join(E(x + 9 * math.cos(k * math.tau / 5), y + 9 * math.sin(k * math.tau / 5), 8, 7, pet, 2.5) for k in range(5)) + E(x, y, 5, 5, mid, 2)
    return s
def moss(seed, cols, n=9):
    r = random.Random(seed)
    return sh(48) + "".join(E(64 + r.uniform(-38, 38), 104 - r.uniform(0, 16), r.uniform(10, 18), r.uniform(8, 13), r.choice(cols), 3) for _ in range(n))
def sheets(seed, cols, n=3):
    r = random.Random(seed)
    return sh(44) + "".join(R(34 + r.uniform(-14, 22), 78 + i * 6, 46, 26, r.choice(cols), 1, r.uniform(-32, 32)) for i in range(n))
GR, DR = ["#7fa052", "#6b8f48", "#94b064"], ["#c9a35a", "#b48c48", "#dcbc72"]
cup = sh() + E(64, 100, 38, 10, "#f3eee0") + P("M38 70 H88 Q88 100 63 100 Q38 100 38 70 Z", "#f3eee0") + P("M88 76 q18 2 12 14 q-6 8 -16 4", "none", 5) + E(63, 70, 25, 7, "#9c5f33", 3)
key = sh() + E(38, 92, 15, 12, "#d9b04e", 4) + E(38, 92, 6, 5, "#8a6a2c", 3) + P("M53 90 L104 80 L106 88 L98 90 L100 98 L92 100 L90 92 L54 98 Z", "#d9b04e")
card = sh() + R(36, 66, 40, 48, "#f6f0df", 4, -24) + R(54, 64, 40, 48, "#f6f0df", 4, 14) + P("M74 78 q-10 -12 -12 2 q0 8 12 16 q12 -8 12 -16 q-2 -14 -12 -2", "#c8505a", 2)
shell = sh() + P("M64 104 Q24 96 30 64 Q44 40 64 42 Q84 40 98 64 Q104 96 64 104 Z", "#edc3a6") + "".join(P(f"M64 102 Q{64+i*13} 74 {64+i*15} 50", "none", 3, "#b77d63") for i in (-1.6, -.6, .6, 1.6))
star = sh() + P("M64 48 L75 76 L104 78 L82 95 L90 118 L64 104 L38 118 L46 95 L24 78 L53 76 Z", "#dd8a5c")
bottle = sh() + P("M28 92 L72 80 Q82 78 86 72 L104 66 L108 76 L92 84 Q88 92 78 98 L34 110 Q24 102 28 92 Z", "#7db3a6") + P("M44 90 L66 84 L68 94 L48 100 Z", "#f3ead0", 2)
coil = lambda c: sh() + "".join(E(34 + i * 10, 92 - 4 * math.sin(i), 10, 15, "none", 5, 12) for i in range(6)).replace(f'stroke="{K}"', f'stroke="{c}"') + P("M84 94 Q104 100 110 82", "none", 5, c)
dial = sh() + E(64, 86, 36, 26, "#e9e2cf") + "".join(E(64 + 23 * math.cos(a), 86 + 16 * math.sin(a), 4.5, 3.8, K, 1) for a in [i * .6 for i in range(9)]) + E(64, 86, 9, 7, "#b8453f", 3)
book = sh() + P("M20 92 Q42 78 64 90 Q86 78 108 92 L104 110 Q84 98 64 108 Q44 98 24 110 Z", "#f4ead0") + P("M64 90 V108", "none", 3) + "".join(P(f"M{30+i*2} {94+i*4} q14 -7 26 0", "none", 2, "#9a8a72") for i in range(2))
marker = sh(26) + P("M50 40 H78 V112 L64 98 L50 112 Z", "#b8453f")
ear = sh(30) + P("M52 108 Q34 84 42 58 Q56 34 80 48 Q96 66 80 82 Q72 88 74 98 Q66 112 52 108 Z", "#e6ae98") + P("M54 80 Q48 58 66 56 Q80 60 72 72 Q62 76 66 88", "none", 4, "#b27460")
note = sh(30) + E(46, 100, 13, 9, "#6d5a78", 3, -18) + E(86, 92, 13, 9, "#6d5a78", 3, -18) + P("M58 98 V52 L98 44 V90", "none", 6) + P("M58 52 L98 44 V54 L58 62 Z", "#6d5a78", 3)
pillow = sh(48) + P("M22 80 Q64 62 106 80 Q112 96 104 110 Q64 120 24 110 Q16 96 22 80 Z", "#efeaf6") + P("M36 88 Q64 78 92 88", "none", 3, "#a79fcb")
feather = lambda: sh(34) + "".join(P(f"M{30+i*22} 110 Q{26+i*26} 76 {52+i*24} 56 Q{64+i*20} 82 {34+i*22} 110 Z", "#f4f1fa", 3) + P(f"M{32+i*22} 108 Q{38+i*22} 84 {50+i*24} 62", "none", 2, "#a79fcb") for i in range(3))
env = sh() + R(28, 68, 72, 42, "#f6efdc", 3, -8) + P("M32 74 L66 94 L96 65", "none", 3.5) + E(66, 92, 7, 7, "#b8453f", 2.5)
reed = lambda s: tuft(s, ["#6f8f62", "#5d7d58", "#86a070"], 8, 84, 24, 4) + "".join(P(f"M{52+i*13} 100 L{50+i*15} 44", "none", 4, "#5d7d58") + E(50 + i * 15, 38, 6, 15, "#8a5a3a", 3, 6 * i) for i in range(3))
stamp = sh() + R(34, 60, 54, 48, "#f3ead6", 1, 12) + R(43, 68, 36, 32, "#5e93b0", 1, 12)
spool = sh(30) + R(42, 92, 44, 14, "#c79a62") + R(48, 62, 32, 32, "#b8453f") + "".join(P(f"M48 {68+i*7} L80 {71+i*7}", "none", 2.5, "#7e2b2b") for i in range(4)) + R(42, 50, 44, 14, "#c79a62")
btn = lambda c: sh(34) + E(64, 92, 34, 22, c) + E(64, 90, 23, 14, c, 2.5) + "".join(E(64 + x, 90 + y, 3.6, 3, K, 1) for x in (-7, 7) for y in (-4, 4))
threads = lambda s, c: sh(44) + "".join(P(f"M{18+i*8} {102-i*5} q{16} {-26-(s+i*7)%13} {34} {-4} q{18} {20} {34} {-10}", "none", 5, c[i % len(c)]) for i in range(4))
strap = sh(30) + P("M60 34 L64 72", "none", 7, "#8a8f98") + P("M64 70 L38 110 H92 Z", "none", 8, "#f1efe6") + P("M64 66 L34 112 H96 Z M64 80 L48 104 H82 Z", "none", 3)
ticket = sh() + R(28, 72, 66, 34, "#f0d9a0", 3, -12) + P("M44 88 L80 80 M46 98 L70 93", "none", 3, "#8a6a3c") + E(88, 78, 5, 5, "#b38a4c", 2.5)
cactus = sh(26) + P("M52 110 V58 Q52 40 64 40 Q76 40 76 58 V110 Z", "#7d9a66") + P("M52 88 H42 Q34 88 34 78 V70", "none", 13) + P("M52 88 H42 Q34 88 34 78 V70", "none", 7, "#7d9a66") + P("M64 50 V104", "none", 2.5, "#4f6b46")
bulb = sh(28) + P("M48 88 Q28 66 44 46 Q64 32 84 46 Q100 66 80 88 Z", "#fbe9b0") + R(48, 86, 32, 20, "#9a9aa2") + P("M54 80 L60 62 L68 62 L74 80", "none", 3, "#b98a3c")
tile = sh(44) + R(26, 78, 48, 26, "#eee8da", 1, -14) + R(58, 84, 44, 24, "#e2dac8", 1, 10)
snow = lambda s: moss(s, ["#f3f6fa", "#e3eaf2", "#d3deea"], 8)
wrinkle = sh(48) + "".join(P(f"M{18+i*6} {96-i*12} q24 -16 46 0 q22 14 {40-i*8} -4", "none", 6, ["#b9c8d8", "#cdd8e4", "#dfe7ef"][i]) for i in range(3))
peg = sh(30) + R(44, 52, 16, 58, "#d3a668", 5, -14) + R(66, 52, 16, 58, "#e0b87e", 5, 14) + R(52, 72, 26, 10, "#8a8f98", 3)
bubble = "".join(E(x, y, r, r, "#dcecf4", 3) for x, y, r in ((44, 90, 17), (76, 82, 23), (62, 58, 11), (100, 98, 10)))
brick = lambda s: sh(46) + R(22, 84, 40, 20, "#b9785c", 2, 4) + R(58, 88, 42, 20, "#a86a50", 2, -6) + (R(42, 66, 40, 20, "#c88a6a", 2, 9) if s else "")
frame = sh(36) + R(34, 48, 58, 60, "#c79a52", 2, 8) + R(44, 58, 38, 40, "#c8dbe4", 1, 8)
switch = sh(26) + R(42, 48, 44, 60, "#f0ead8", 5) + R(55, 62, 18, 30, "#d8cdb2", 3) + R(57, 64, 14, 13, "#fbf7ea", 2)
F = {
 "parlor": [tuft(1, GR), tuft(2, GR, 6, 40, 24), flower(3, "#6b8f48", "#f6efe0", "#e6b84e"), stones(4, ["#b9ae94", "#a39a86"]), cup, card],
 "parlor_night": [tuft(1, ["#4b628c", "#3c5279", "#6078a4"]), tuft(2, ["#4b628c", "#3c5279"], 6, 40, 24), flower(3, "#3c5279", "#dfe6fa", "#f2d27a"), stones(4, ["#5d6a8c", "#4d5878"]), cup, key],
 "seabed": [stones(5, ["#cdb48a", "#b89c76", "#dcc7a0"]), stones(6, ["#a8b0a2", "#8f9a92"], 3, 26), tuft(7, ["#c9b06a", "#b59a5a"], 7, 48, 26), moss(8, ["#c98f7a", "#dba690", "#b87c6c"], 6), shell, star],
 "receiver": [tuft(9, ["#4f8a68", "#3f7558", "#69a27e"], 11, 66), moss(10, ["#4a7d5e", "#5f9472", "#3b684e"]), tuft(11, ["#5d977a", "#4f8a68"], 6, 44, 24), stones(12, ["#77877e", "#66766e"]), coil("#2d2a3c"), dial],
 "valley": [tuft(13, DR), sheets(14, ["#f2e6c8", "#e8d8b2", "#f8f0dc"]), stones(15, ["#b7946a", "#a07f58"]), tuft(16, DR, 6, 38, 24), book, marker],
 "ear": [moss(17, ["#d9927e", "#e8a994", "#c67f6c"]), tuft(18, ["#8fa86a", "#7c9559"], 8, 46), flower(19, "#7c9559", "#f1c1b4", "#fbe9c0"), stones(20, ["#c49a88", "#b18674"]), ear, note],
 "sleep": [tuft(21, ["#a596d2", "#9080c0", "#beb2e2"]), feather(), moss(22, ["#c6bce6", "#d8d0f0", "#b2a6da"]), flower(23, "#8c7fbe", "#fdfbff", "#e9d27e"), pillow, key],
 "mail": [reed(24), reed(25), tuft(26, ["#6f8f62", "#86a070"], 8, 44), stones(27, ["#8b9a90", "#7a8a80"]), env, stamp],
 "sewn": [threads(3, ["#e8eef8", "#b9cbe8", "#d8574f"]), tuft(28, ["#5f86c0", "#7ea2d6", "#4b6fa8"], 8, 46), threads(8, ["#f0d27a", "#e8eef8"]), stones(29, ["#6f8fc0", "#5a78a8"]), spool, btn("#d9685c")],
 "desert": [stones(30, ["#d89a58", "#c28446", "#e6b070"]), tuft(31, ["#c9a050", "#b38a3e"], 8, 46), cactus, stones(32, ["#c98a4c", "#b5763a"], 5, 16), strap, ticket],
 "ceiling": [tuft(33, GR + ["#a8c07a"]), tile, tuft(34, GR, 6, 38, 24), flower(35, "#6b8f48", "#fff6d8", "#e6b84e"), bulb, switch],
 "iron": [snow(36), snow(37), wrinkle, tuft(38, ["#a9b9c9", "#c3cfdb"], 7, 40, 26), peg, bubble],
 "inside_out": [brick(True), brick(False), tuft(39, ["#8c9a6a", "#a3ae7e"], 7, 44), stones(40, ["#b0a08a", "#978872"]), frame, switch],
}
for n, a in F.items():
    svg = '<svg xmlns="http://www.w3.org/2000/svg" width="768" height="128"><g stroke-linejoin="round" stroke-linecap="round">' + "".join(f'<g transform="translate({i*128+6.4} 5) scale(.9)">{s}</g>' for i, s in enumerate(a)) + "</g></svg>"
    cairosvg.svg2png(bytestring=svg.encode(), write_to=str(OUT / f"gd_{n}.png"))
print(len(F), "枚")
