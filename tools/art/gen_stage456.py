"""段階4〜6の仮の絵を作る。使い方: assets/fonts の書体を入れてから pip install cairosvg && python3 tools/art/gen_stage456.py
線は濃い紺 #1d1a26、256画素の絵で太さ5。塗りは平ら。元の形はこのファイルにあるので、SVGは別に置かない。"""
import math, pathlib, random, sys
import cairosvg

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "placeholder"
INK, RED, YEL = "#1d1a26", "#e4484d", "#ffd34d"
ONLY = set(sys.argv[1:])
A = {}


def el(tag, **k):
    return "<%s %s/>" % (tag, " ".join('%s="%s"' % (n.replace("_", "-"), v) for n, v in k.items()))
def P(d, f="none", **k): return el("path", d=d, fill=f, **k)
def R(x, y, w, h, f, r=4, **k): return el("rect", x=x, y=y, width=w, height=h, rx=r, fill=f, **k)
def C(x, y, r, f, **k): return el("circle", cx=x, cy=y, r=r, fill=f, **k)
def E(x, y, a, b, f, **k): return el("ellipse", cx=x, cy=y, rx=a, ry=b, fill=f, **k)
def L(x1, y1, x2, y2, w=5, c=INK): return el("line", x1=x1, y1=y1, x2=x2, y2=y2, stroke=c, stroke_width=w)
def N(*s): return '<g stroke="none">' + "".join(s) + "</g>"
def T(x, y, s, size=28, f=INK, rot=0):
    return '<text x="%s" y="%s" font-size="%s" font-family="Noto Sans JP" font-weight="700" text-anchor="middle" fill="%s" stroke="none" transform="rotate(%s %s %s)">%s</text>' % (x, y, size, f, rot, x, y, s)
def G(t, *s): return '<g transform="%s">%s</g>' % (t, "".join(s))
def shadow(rx=70, y=226): return N(E(128, y, rx, 13, INK, opacity=0.22))
def eyes(x, y, d=26, r=8): return C(x - d / 2, y, r, "#fff") + C(x + d / 2, y, r, "#fff") + N(C(x - d / 2, y, 3.5, INK), C(x + d / 2, y, 3.5, INK))
def legs(x1, x2, y=196, h=26): return L(x1, y, x1 - 4, y + h, 11) + L(x2, y, x2 + 4, y + h, 11)
def add(name, *s, size=256):
    A[name] = '<svg xmlns="http://www.w3.org/2000/svg" width="{0}" height="{0}" viewBox="0 0 {0} {0}"><g stroke="{1}" stroke-width="5" stroke-linejoin="round" stroke-linecap="round">{2}</g></svg>'.format(size, INK, "".join(s))
def two(name, f):
    add(name, f(False)); add(name + "_signal", f(True))


# ---------------------------------------------------------------- 敵
def chair(s):
    f = "#c86f5a" if s else "#a8734a"
    body = R(84, 40, 88, 84, f, 10) + R(100, 56, 56, 14, "#e8cfa0") + R(100, 82, 56, 14, "#e8cfa0") + R(72, 122, 112, 28, "#d6b25e", 8)
    lg = (L(84, 150, 50, 214, 13) + L(172, 150, 206, 214, 13) + L(106, 150, 96, 220, 13) + L(150, 150, 160, 220, 13)) if s else (L(84, 150, 78, 216, 13) + L(172, 150, 178, 216, 13) + L(106, 150, 104, 204, 13) + L(150, 150, 152, 204, 13))
    return shadow() + lg + body
two("falling_chair", chair)
def sheep(s):
    b = "".join(C(x, y, 30, "#f7f0dc") for x, y in ((78, 128), (110, 104), (148, 104), (180, 128), (150, 154), (106, 154), (128, 130)))
    lamps = "".join(P("M%d %d q-9 -18 0 -26 q9 8 0 26" % (x, y), YEL if s else "#a08a5a", stroke_width=5) for x, y in ((70, 96), (100, 74), (128, 66), (156, 74), (186, 96)))
    return shadow() + legs(92, 164, 176, 40) + legs(114, 142, 176, 40) + b + lamps + (N(*[C(x, y, 24, YEL, opacity=.45) for x, y in ((70, 82), (100, 60), (128, 52), (156, 60), (186, 82))]) if s else "") + E(60, 132, 20, 26, "#4a4252") + eyes(58, 128, 16, 6)
two("chandelier_sheep", sheep)
def book(s):
    if s:
        return shadow() + legs(100, 156) + P("M34 104 L122 40 L128 128 Z", "#8c3f3a") + P("M222 104 L134 40 L128 128 Z", "#8c3f3a") + P("M40 132 Q128 220 216 132 L206 190 Q128 214 50 190 Z", "#8c3f3a") + P("M52 128 Q128 160 204 128 Q128 196 52 128", "#f4ead0") + P("M118 148 h22 v52 l-11 -10 l-11 10 z", RED)
    return shadow() + legs(100, 156) + R(52, 74, 152, 120, "#8c3f3a", 10) + R(64, 86, 128, 100, "#f4ead0", 4) + R(52, 74, 152, 34, "#8c3f3a", 10) + T(128, 100, "辞書", 24, "#f4ead0") + eyes(128, 136, 44, 11) + L(98, 164, 158, 164, 6)
two("full_dictionary", book)
def fish(s):
    c = "#d9574a" if s else "#e59a5b"
    return shadow(48) + (N(R(22, 206, 212, 9, RED, 3)) if s else "") + G("rotate(%d 128 128)" % (-38 if s else 0), P("M48 104 H176 L216 128 L176 152 H48 L68 128 Z", c), L(92, 118, 150, 118, 4), L(92, 138, 138, 138, 4), C(182, 126, 7, "#fff"), N(C(183, 126, 3, INK)), P("M40 116 q-24 -6 -26 -24 M40 138 q-24 6 -26 24"))
two("bookmark_fish", fish)
def voice(s):
    w = 1.16 if s else 1
    return shadow(46) + G("translate(128 116) scale(%s)" % w, P("M-84 -62 H84 Q96 -62 96 -48 V34 Q96 48 84 48 H18 L-6 92 L-16 48 H-84 Q-96 48 -96 34 V-48 Q-96 -62 -84 -62 Z", "#f7f2e6" if not s else "#ffe2d6"), C(-40, -8, 21, "#34313f"), C(40, -8, 21, "#34313f"), C(-40, -8, 7, "#e0b64e"), C(40, -8, 7, "#e0b64e"), L(-40, 14, 40, 14, 5), "".join(L(x, 28, x, 38 + (6 if s else 0), 4) for x in (-22, -8, 6, 20)))
two("answering_voice", voice)
def bird(s):
    if s:
        return shadow(40) + G("rotate(52 128 128)", P("M44 108 q-6 44 26 44 q14 0 14 -18 h88 q0 18 14 18 q32 0 26 -44 q-84 -34 -168 0", "#34313f"), P("M206 118 l30 10 l-30 12 z", "#e0b64e"), P("M110 112 l-46 -56 l78 48 z", "#5c566b")) + N(C(178, 184, 0, "#fff"))
    return shadow(40) + P("M128 96 L60 34 L100 118 Z", "#5c566b") + P("M128 96 L196 34 L156 118 Z", "#5c566b") + P("M44 120 q-6 44 26 44 q14 0 14 -18 h88 q0 18 14 18 q32 0 26 -44 q-84 -34 -168 0", "#34313f") + P("M208 128 l28 10 l-28 12 z", "#e0b64e") + C(188, 130, 8, "#fff") + N(C(190, 130, 3.5, INK)) + T(56, 74, "♪", 30, "#e0b64e")
two("hold_bird", bird)
def moth(s):
    p = "¥9,999" if s else "¥98"
    f = "#f1c65c" if s else "#f4ead0"
    dy = -18 if s else 0
    return shadow(36) + P("M120 128 L36 %d L28 150 L112 164 Z" % (70 + dy), f) + P("M136 128 L220 %d L228 150 L144 164 Z" % (70 + dy), f) + C(44, 92 + dy, 6, "#b97862") + C(212, 92 + dy, 6, "#b97862") + E(128, 142, 13, 40, "#7a5a50") + L(122, 104, 106, 78, 4) + L(134, 104, 150, 78, 4) + T(74, 140, p, 24 if s else 30, INK, 8) + T(182, 140, p, 24 if s else 30, INK, -8)
two("price_moth", moth)
def chest(s):
    k = "translate(128 134) scale(%s) translate(-128 -134)" % (1.22 if s else 1)
    return shadow(82) + G(k, legs(84, 172, 192, 26), P("M56 66 H200 Q%d 130 200 196 H56 Q%d 130 56 66 Z" % ((226, 30) if s else (200, 56)), "#a8735c"), *["%s%s" % (R(68, y, 120, 32, "#c99a7c", 4), C(128, y + 16, 6, "#d9b77a")) for y in (76, 114, 152)]) + (P("M96 44 q-8 -14 0 -26 M128 38 q-8 -14 0 -26 M160 44 q-8 -14 0 -26", "none") if s else "")
two("breathing_chest", chest)
def pillow(s):
    b = P("M40 82 Q128 58 216 82 Q236 128 216 180 Q128 206 40 180 Q20 128 40 82 Z", "#f4f1ea") + P("M62 92 Q128 74 194 92", "none") + P("M58 168 Q128 188 198 168", "none", stroke="#7f77b5")
    f = C(98, 130, 9, "#fff") + C(158, 130, 9, "#fff") + N(C(98, 130, 4, INK), C(158, 130, 4, INK)) if s else P("M86 130 q12 10 24 0 M146 130 q12 10 24 0")
    return shadow(86) + G("rotate(%d 128 130)" % (18 if s else 0), b, f, E(128, 154, 10, 6 if not s else 11, "#7f77b5"))
two("turning_pillow", pillow)
def rail(s):
    y = (lambda x: 92 + (30 * math.sin(x / 24)) if s else 92 + (x - 128) * 0.14)
    pts = " ".join("%d,%.0f" % (x, y(x)) for x in range(28, 230, 8))
    posts = "".join(L(x, y(x), x + (8 if i % 2 else -8), 216, 10) for i, x in enumerate((56, 104, 152, 200)))
    return shadow(88, 220) + posts + el("polyline", points=pts, fill="none", stroke=INK, stroke_width=27) + el("polyline", points=pts, fill="none", stroke="#c98f4e", stroke_width=17) + eyes(212, y(212) - 2, 18, 7)
two("walking_rail", rail)
def frog(s):
    e = R(46, 104, 164, 92, "#f0e6cd", 6)
    flap = P("M46 106 L128 34 L210 106", "#e2d3ae") + P("M70 106 Q128 146 186 106 Z", "#7a3f3a") if s else P("M46 106 L128 160 L210 106 Z", "#e2d3ae")
    t = P("M116 118 h26 v92 h-26 z", RED) + R(110, 196, 38, 34, "#fff", 2, stroke_dasharray="6 4") if s else ""
    return shadow() + P("M58 176 L26 216 H72 Z", "#93a88c") + P("M198 176 L230 216 H184 Z", "#93a88c") + e + flap + C(82, 88, 17, "#93a88c") + C(174, 88, 17, "#93a88c") + N(C(82, 88, 7, INK), C(174, 88, 7, INK)) + t
two("envelope_frog", frog)
def stamp(s):
    dy = -26 if s else 0
    return shadow(74 if not s else 92) + G("translate(0 %d)" % dy, C(128, 58, 30, "#8c4a3a"), P("M112 84 H144 L152 140 H104 Z", "#8c4a3a"), R(64, 138, 128, 44, "#6d4a3a", 8), R(56, 180, 144, 24, "#c23f3a", 4), eyes(128, 160, 42, 9)) + (el("ellipse", cx=128, cy=226, rx=84, ry=16, fill="none", stroke=RED, stroke_width=6) + T(128, 236, "昨日", 24, RED) if s else "")
two("postmark_stamp", stamp)
def frame(s):
    pic = E(128, 126, 30, 34, "#e9c9a2") + P("M92 186 Q128 146 164 186 Z", "#3f7f97") + eyes(128, 120, 24, 5)
    pic += L(118, 140, 138, 140, 4) if s else C(146, 146, 11, "#c23f3a")
    return shadow() + legs(92, 164, 206, 20) + R(48, 50, 160, 160, "#d9a441" if not s else "#f1c65c", 6) + R(70, 72, 116, 116, "#cfe0dc", 2) + pic + (L(212, 40, 236, 22, 6, RED) + L(216, 66, 244, 62, 6, RED) + L(44, 40, 20, 22, 6, RED) + L(40, 66, 12, 62, 6, RED) if s else "")
two("frame_guard", frame)
def singer(s):
    d = P("M84 214 L112 124 H144 L172 214 Z", "#d94f5c") + L(128, 60, 128, 126, 8)
    u = P("M34 78 Q128 -28 222 78 Q206 64 191 78 Q175 64 159 78 Q144 64 128 78 Q112 64 97 78 Q81 64 65 78 Q50 64 34 78 Z", "#f4f1ea") if s else P("M128 12 L150 92 Q128 104 106 92 Z", "#f4f1ea")
    return shadow(54) + d + u + eyes(128, 146, 26, 7) + (E(128, 172, 9, 12, INK) if s else L(120, 170, 136, 170, 5)) + (T(48, 140, "♪", 40, RED) + T(208, 150, "♪", 40, RED) if s else "")
two("umbrella_singer", singer)
def shade(s):
    b = P("M92 208 L98 112 Q128 84 158 112 L164 208 Z", "#4b4658") + C(128, 74, 27, "#4b4658")
    seat = P("M58 150 h54 q8 0 8 8 v40 h-70 v-40 q0 -8 8 -8 z", "#5b7f86") + R(46, 178, 78, 20, "#7fa5ab", 6)
    if s: return shadow() + L(108, 200, 108, 222, 10) + L(148, 200, 148, 222, 10) + P("M92 206 L98 126 Q150 96 196 126 L190 150 Q160 138 160 206 Z", "#4b4658") + C(210, 130, 25, "#4b4658") + G("translate(-22 -14)", seat)
    return shadow() + L(108, 200, 108, 222, 10) + L(148, 200, 148, 222, 10) + b + G("translate(6 -6)", seat)
two("yielding_shadow", shade)
def strap(s):
    return shadow(40) + G("rotate(%d 128 30)" % (32 if s else 0), P("M112 22 H144 V112 H112 Z", "#e9e3d3"), L(112, 48, 144, 48, 4), L(112, 90, 144, 90, 4), P("M128 112 L188 200 H68 Z", "none", stroke=INK, stroke_width=25), P("M128 112 L188 200 H68 Z", "none", stroke="#d97f4e" if s else "#f4f1ea", stroke_width=15))
two("strap_swarm", strap)
def gphone(k):
    lg = "".join(L(x, 176, x + d, 220, 12) for x, d in (((78, -18), (106, 8), (150, -8), (178, 18)) if k == 1 else ((78, 10), (106, -12), (150, 12), (178, -10))))
    return N(C(128, 128, 104, YEL, opacity=.22)) + shadow() + lg + P("M52 178 Q56 100 100 96 H156 Q200 100 204 178 Z", "#e6b93c") + C(128, 140, 32, "#fff6d2") + "".join(C(128 + 21 * math.cos(a / 10 * math.tau), 140 + 21 * math.sin(a / 10 * math.tau), 3.4, INK) for a in range(9)) + G("rotate(%d 128 76)" % (8 if k == 1 else -4), P("M42 92 Q40 56 70 56 H186 Q216 56 214 92 H176 V80 H80 V92 Z", "#f1cd58"))
add("golden_phone_1", gphone(1)); add("golden_phone_2", gphone(2))

# ---------------------------------------------------------------- 裁判長
curls = "".join(C(x, y, 19, "#f4f1ea") for x, y in ((62, 84), (92, 58), (128, 48), (164, 58), (194, 84), (56, 118), (200, 118), (56, 152), (200, 152), (58, 184), (198, 184)))
def wig(s):
    gavel = G("rotate(%d 196 176)" % (-46 if s else 14), L(196, 176, 196, 84, 12, "#8c5a3a"), R(162, 60, 68, 36, "#8c5a3a", 6))
    return shadow(90, 236) + P("M62 210 V92 Q128 20 194 92 V210 Q172 176 164 120 Q128 96 92 120 Q84 176 62 210 Z", "#f4f1ea") + curls + gavel
two("judge_wig", wig)
def egg(s):
    return shadow(60, 238) + P("M84 176 Q88 220 112 224 V234 H144 V224 Q168 220 172 176 Z", "#9cc3d8") + P("M128 44 Q186 74 184 136 Q180 186 128 188 Q76 186 72 136 Q70 74 128 44 Z", "#fbf3df") + (P("M90 116 l18 14 l14 -20 l18 24 l16 -18 l18 14", "none") if s else "") + eyes(128, 136, 40, 7)
two("judge_egg", egg)
add("boiled_egg", E(128, 128, 62, 76, "#fbf3df"), N(E(108, 100, 14, 22, "#ffffff")))
add("court_desk", shadow(110, 238), R(20, 120, 216, 110, "#6d4a3a", 6), R(8, 100, 240, 28, "#8c5f48", 6), R(48, 146, 160, 60, "#8c5f48", 4), R(104, 160, 48, 32, "#f4f1ea", 4))
add("court_gate", shadow(104, 240), R(34, 60, 188, 176, "#cfe0e6", 4), P("M20 66 L128 12 L236 66 Z", "#e9f0f2"), R(94, 116, 68, 120, "#6d4a3a", 4), C(150, 178, 5, YEL), *[R(x, 70, 20, 166, "#ffffff", 3) for x in (46, 190)], P("M108 46 q8 -14 0 -20 M128 40 q8 -14 0 -20 M148 46 q8 -14 0 -20"))
add("verdict_sign", shadow(40), L(128, 120, 128, 224, 10, "#8c5a3a"), R(48, 40, 160, 90, "#fbf3df", 6), T(128, 98, "立つ所", 40))
add("audience_front", shadow(44, 238), P("M80 236 L92 140 Q128 116 164 140 L176 236 Z", "#8c93a0"), C(128, 96, 32, "#e9d3b8"), eyes(128, 94, 24, 5), P("M118 110 q10 8 20 0"), P("M92 170 L124 160 M164 170 L132 160", stroke_width=14))

# ---------------------------------------------------------------- 部品
add("upside_tree", N(E(128, 236, 74, 12, INK, opacity=.2)), P("M112 10 H144 L138 110 H118 Z", "#8a5f42"), C(128, 126, 46, "#7da35c"), C(86, 150, 38, "#7da35c"), C(170, 150, 38, "#7da35c"), C(128, 178, 40, "#8fb56d"))
add("ceiling_lamp", N(E(128, 238, 84, 12, "#fff0b8", opacity=.8)), L(128, 0, 128, 84, 7), P("M60 160 Q64 88 128 84 Q192 88 196 160 Z", "#d6b25e"), E(128, 160, 68, 13, "#fff3c8"), C(128, 172, 15, "#fff9e2"))
add("upside_table", shadow(90, 240), *[L(x, 14, x, 122, 12, "#7a5136") for x in (58, 198)], E(128, 130, 104, 24, "#c69c6d"), *[E(x, 152, 17, 8, "#f4f1ea") + L(x, 160, x, 184, 4) for x in (76, 128, 180)], P("M116 176 h24 l-4 26 h-16 z", "#a8434b"))
add("drop_wardrobe", shadow(66), R(68, 26, 120, 194, "#9a7350", 6), L(128, 34, 128, 210), C(118, 124, 5, YEL), C(138, 124, 5, YEL), P("M82 40 h32 v60 h-32 z M142 40 h32 v60 h-32 z", "#b98e66"))
add("book_cliff", shadow(110, 240), R(14, 30, 228, 206, "#6d4a3a", 4), *["".join(R(24 + i * 23, y + (i * 7 % 13), 19, 56 - (i * 7 % 13), c, 2) for i, c in enumerate(["#b5533c", "#d8c7a3", "#7c8f6a", "#3f5f78", "#d9a441", "#8c3f3a", "#efe4c6", "#5c566b", "#b5533c"]) if not (y == 104 and i == 5)) for y in (42, 104, 168)], *[L(18, y, 238, y, 6) for y in (100, 163, 228)])
add("bookmark_post", shadow(40), P("M92 14 H164 V214 L128 184 L92 214 Z", "#b5533c"), C(128, 42, 9, "#d8c7a3"), T(128, 126, "続", 48, "#f4ead0"))
add("inkwell", shadow(72), P("M58 122 Q56 218 74 222 H182 Q200 218 198 122 Z", "#34435c"), R(80, 88, 96, 38, "#50617e", 8), P("M136 98 Q150 20 214 12 Q206 62 146 100 Z", "#f4ead0"), L(146, 100, 200, 30, 4))
add("open_book", shadow(108, 220), P("M128 104 Q70 66 14 100 V204 Q70 172 128 208 Q186 172 242 204 V100 Q186 66 128 104 Z", "#f4ead0"), L(128, 104, 128, 206), *[L(34, y, 106, y + 6, 4, "#a89a7a") + L(150, y + 6, 222, y, 4, "#a89a7a") for y in (118, 138, 158)])
add("phone_tree", shadow(70, 238), P("M110 236 Q120 160 104 104 H152 Q136 160 148 236 Z", "#4b3f3a"), C(76, 86, 46, "#5f7466"), C(128, 58, 52, "#6f8877"), C(182, 86, 46, "#5f7466"), *[P("M%d %d q-20 30 2 44" % (x, y), stroke="#e0b64e", stroke_width=4) + P("M%d %d q-4 20 12 20 q8 0 8 -8 h20 q0 8 8 8 q16 0 12 -20 q-30 -16 -60 0" % (x - 26, y + 48), "#34313f") for x, y in ((66, 84), (134, 70), (196, 88))])
add("phonebook_stump", shadow(78), *[R(56 + (i % 2) * 8, 176 - i * 28, 136, 30, c, 4) + R(180, 182 - i * 28, 14, 18, "#f4ead0", 1) for i, c in enumerate(["#e0b64e", "#c9a24a", "#e0b64e", "#c9a24a"])], T(126, 116, "電話帳", 26))
add("cord_arch", shadow(100, 236), *[P("M36 232 Q30 60 128 44 Q226 60 220 232", "none", stroke=c, stroke_width=w) for c, w in ((INK, 26), ("#e0b64e", 16))], *[L(38 + i * 1.5, 210 - i * 26, 52 + i * 3, 204 - i * 26, 5) for i in range(5)], *[L(218 - i * 1.5, 210 - i * 26, 204 - i * 3, 204 - i * 26, 5) for i in range(5)])
add("phone_booth", shadow(66, 240), R(66, 28, 124, 208, "#a8434b", 6), R(80, 62, 96, 126, "#cfe0dc", 2), L(128, 62, 128, 188, 4), L(80, 124, 176, 124, 4), T(128, 54, "圏外", 22, "#fff"))
EAR = "M%d %d q-34 -6 -30 -44 q4 -36 38 -34 q34 4 28 40 q-4 20 -18 26 q-4 14 -18 12 z"
def ear(x, y, k=1.0, c="#e8b89c"): return G("translate(%s %s) scale(%s)" % (x, y, k), P("M0 34 q-34 -6 -30 -44 q4 -36 38 -34 q34 4 28 40 q-4 20 -18 26 q-4 14 -18 12 z", c), P("M-10 -8 q2 -20 20 -18 q16 4 8 20 q-8 8 -14 14"))
add("ear_tree", shadow(66, 238), P("M112 236 Q122 170 110 120 H146 Q136 170 146 236 Z", "#b97862"), ear(66, 96, 1.1), ear(190, 96, 1.1), ear(100, 58, 1.1), ear(158, 58, 1.1), ear(128, 108, 1.2, "#f0c7ad"))
add("ear_sapling", shadow(54), P("M64 172 H192 L178 224 H78 Z", "#b97862"), L(128, 172, 128, 120, 8, "#7d9a6a"), ear(104, 96, .9), ear(152, 88, 1.0))
add("ear_rock", shadow(92), P("M30 218 Q26 110 96 84 Q180 58 218 134 Q234 180 226 218 Z", "#c99480"), ear(128, 152, 1.7, "#e8b89c"))
add("horn_flower", shadow(44), L(128, 224, 128, 120, 10, "#7d9a6a"), P("M128 128 L62 40 Q128 6 194 40 Z", "#d9a86c"), E(128, 40, 66, 20, "#8c5a4a"), P("M128 190 q34 -26 52 0 q-28 18 -52 0", "#7d9a6a"))
add("blanket_hill", shadow(116, 230), P("M10 226 Q30 90 128 84 Q226 90 246 226 Z", "#b9b4d9"), P("M38 170 Q128 128 218 170 M22 206 Q128 164 234 206", stroke="#7f77b5"), R(92, 108, 28, 28, "#f4f1ea", 3), R(140, 128, 28, 28, "#7f77b5", 3))
add("giant_pillow", shadow(100), P("M26 112 Q128 74 230 112 Q242 168 230 214 Q128 236 26 214 Q14 168 26 112 Z", "#f4f1ea"), P("M82 150 Q128 176 174 150", stroke="#b9b4d9"))
add("alarm_clock", shadow(80, 240), G("rotate(16 128 140)", C(84, 58, 24, "#7f77b5"), C(172, 58, 24, "#7f77b5"), C(128, 140, 84, "#f4f1ea"), C(128, 140, 66, "#fffdf6"), L(128, 140, 128, 190, 7), L(128, 140, 128, 96, 5), T(128, 100, "12", 20)))
add("bedside", shadow(60), R(76, 130, 104, 92, "#8f86bf", 6), R(90, 146, 76, 26, "#b9b4d9", 3), C(128, 159, 5, YEL), L(128, 130, 128, 92, 8), P("M92 92 L110 40 H146 L164 92 Z", "#fff0b8"))
add("sunk_mailbox", shadow(74, 226), G("rotate(-13 128 220)", R(112, 150, 32, 80, "#7c4a3a", 3), P("M66 154 V84 Q66 44 128 44 Q190 44 190 84 V154 Z", "#c23f3a"), R(90, 84, 76, 13, INK, 4), T(128, 136, "〒", 34, "#fff")), P("M20 214 q28 -16 54 0 q28 16 54 0 q28 -16 54 0 q28 16 54 0 v24 h-216 z", "#f0e6cd"))
add("letter_pile", shadow(96), *[G("translate(%d %d) rotate(%d)" % t, R(-46, -28, 92, 56, "#f0e6cd", 3), P("M-46 -26 L0 10 L46 -26")) for t in ((70, 184, -8), (182, 186, 10), (128, 150, -3), (96, 118, 14), (150, 96, -12))])
add("sunk_counter", shadow(100, 234), G("rotate(5 128 200)", R(36, 60, 184, 160, "#8a7a5c", 6), R(56, 84, 144, 74, "#cfe0dc", 3), P("M56 158 h144 v14 h-144 z", "#c9b48a"), T(128, 128, "窓口", 38), R(36, 44, 184, 26, "#c23f3a", 4)), P("M14 212 q28 -14 56 0 q28 14 56 0 q28 -14 56 0 q28 14 56 0 v28 h-224 z", "#f0e6cd"))
add("great_mailbox", shadow(74, 240), R(56, 24, 144, 210, "#c23f3a", 22), R(82, 66, 92, 18, INK, 6), R(84, 116, 88, 88, "#a5342f", 4), T(128, 176, "〒", 58, "#fff"))
add("giant_button", shadow(98), E(128, 146, 104, 72, "#f4f1ea"), E(128, 138, 80, 52, "#e2dccb"), *[C(x, y, 10, "#3f7f97") for x, y in ((106, 122), (150, 122), (106, 154), (150, 154))], L(106, 122, 150, 154, 5, "#d94f5c"), L(150, 122, 106, 154, 5, "#d94f5c"))
add("pin_lighthouse", shadow(48, 240), P("M118 90 H138 L132 238 H124 Z", "#d5dbe0"), C(128, 58, 42, "#d94f5c"), N(C(114, 44, 10, "#f5a5ac")), P("M168 40 L236 16 M172 58 H244 M168 76 L236 100", stroke="#fff3c8", stroke_width=8))
add("spool", shadow(70), R(60, 40, 136, 28, "#c69c6d", 8), R(76, 66, 104, 128, "#d94f5c", 3), *[L(76, y, 180, y + 10, 4, "#a93844") for y in range(78, 184, 18)], R(60, 192, 136, 28, "#c69c6d", 8), P("M180 176 Q222 180 232 226", stroke="#d94f5c"))
add("cloth_wave", shadow(108, 224), P("M12 220 Q30 120 96 118 Q160 120 150 170 Q140 190 122 180 Q170 226 244 220 Z", "#5b9db4"), P("M28 206 Q46 136 96 134 Q130 136 134 158", stroke="#f4f1ea", stroke_dasharray="12 10"))
add("train_seat", shadow(112, 226), R(14, 78, 228, 88, "#5b7f86", 14), R(8, 152, 240, 44, "#7fa5ab", 10), *[L(x, 86, x, 192, 4) for x in (90, 166)], *[L(x, 196, x, 222, 11) for x in (34, 222)])
add("strap_rack", shadow(100, 236), L(24, 236, 24, 30, 12), L(232, 236, 232, 30, 12), L(18, 34, 238, 34, 13), *[L(x, 36, x, 88, 9, "#e9e3d3") + P("M%d 88 l24 38 h-48 z" % x, "none", stroke_width=9) for x in (72, 128, 184)])
add("station_sign", shadow(80, 238), L(52, 236, 52, 80, 11), L(204, 236, 204, 80, 11), R(22, 48, 212, 98, "#f7f3e6", 5), N(R(24, 104, 208, 16, "#5b7f86", 0)), T(128, 92, "つぎ", 36), P("M196 128 l18 6 l-18 6", stroke_width=4))
add("ticket_gate", shadow(90, 236), R(34, 96, 58, 134, "#e9e3d3", 6), R(164, 96, 58, 134, "#e9e3d3", 6), P("M92 130 L122 142 V184 L92 192 Z", "#d97f4e"), P("M164 130 L134 142 V184 L164 192 Z", "#d97f4e"), R(44, 108, 38, 15, INK, 3))

# ---------------------------------------------------------------- 街と小物
add("receptionist", shadow(44, 240), P("M78 238 L90 142 Q128 118 166 142 L178 238 Z", "#a8434b"), P("M112 132 L128 158 L144 132", "#fff"), R(104, 108, 48, 26, "#d9b77a", 6), P("M70 108 Q70 50 128 50 Q186 50 186 108 Z", "#d9b77a"), R(118, 34, 20, 18, "#d9b77a", 8), N(E(104, 76, 11, 17, "#f5e2b4")))
add("town_mirror", shadow(56), R(70, 24, 116, 196, "#d9b77a", 56), R(84, 40, 88, 164, "#cfe6ee", 44), P("M100 150 L150 76 M114 170 L160 104", stroke="#fff", stroke_width=7))
add("weather_glasses", shadow(88), *[P("M%d 110 h44 l-7 90 h-30 z" % x, c) for x, c in ((32, "#bfe3f2"), (106, "#f1cd58"), (180, "#cfc9e6"))], P("M38 92 q16 -28 32 0", "#fff"), C(128, 84, 15, "#ffb14d"), P("M194 60 l-12 24 h18 l-10 24", stroke="#e0b64e"))
add("lost_window", shadow(84), R(34, 40, 188, 180, "#8a6a4a", 6), R(54, 78, 148, 84, "#34313f", 3), T(128, 68, "お忘れ物", 26, "#fff"), P("M76 160 q0 -44 28 -44 q28 0 24 44", "#d9574a"), R(146, 124, 34, 36, "#9cc3d8", 3), R(28, 160, 200, 18, "#b98e66", 3))
add("drawer_wall", shadow(98, 236), R(24, 20, 208, 214, "#8a5f42", 6), *["%s%s" % (R(36 + c * 64, 32 + r * 49, 56, 40, "#b98658", 3), C(64 + c * 64, 54 + r * 49, 5, YEL)) for r in range(4) for c in range(3)])
add("quest_board", shadow(84, 238), L(56, 236, 56, 60, 11), L(200, 236, 200, 60, 11), R(26, 36, 204, 136, "#b98658", 6), *[G("rotate(%d %d %d)" % (a, x, y), R(x - 24, y - 30, 48, 60, "#f7f3e6", 2), L(x - 12, y - 8, x + 12, y - 8, 4), L(x - 12, y + 8, x + 8, y + 8, 4), C(x, y - 26, 5, RED)) for x, y, a in ((66, 102, -5), (128, 106, 3), (190, 100, -2))])
add("running_bed_1", shadow(110, 232), *[L(x, 178, x + d, 224, 11) for x, d in ((44, -18), (74, 14), (184, -14), (214, 18))], R(20, 126, 216, 54, "#8a5f42", 8), R(22, 104, 212, 38, "#f4f1ea", 10), R(92, 98, 144, 52, "#5b7f86", 10), R(28, 88, 58, 32, "#fff", 12), R(12, 70, 16, 114, "#8a5f42", 6), R(230, 96, 14, 86, "#8a5f42", 6))
add("running_bed_2", shadow(100, 232), *[L(x, 178, x + d, 222, 11) for x, d in ((44, 18), (74, -14), (184, 16), (214, -18))], R(20, 122, 216, 54, "#8a5f42", 8), R(22, 100, 212, 38, "#f4f1ea", 10), R(92, 94, 144, 52, "#5b7f86", 10), R(28, 84, 58, 32, "#fff", 12), R(12, 66, 16, 114, "#8a5f42", 6), R(230, 92, 14, 86, "#8a5f42", 6))
add("notice_paper", N(E(128, 206, 66, 9, INK, opacity=.18)), G("rotate(-6 128 128)", P("M62 44 H194 V190 L168 212 H62 Z", "#fbf7ea"), P("M194 190 H168 V212", "#e2dac2"), T(128, 82, "お知らせ", 26), *[L(82, y, 174, y, 5, "#8b8496") for y in (106, 130, 154)]))
add("lamp_switch", shadow(44), R(114, 130, 28, 92, "#d9b77a", 4), R(76, 32, 104, 116, "#f7f3e6", 12), R(106, 56, 44, 68, "#e2dac2", 6), R(106, 56, 44, 36, "#a8434b", 6))
add("treasure_chest", shadow(84), P("M42 116 Q42 58 100 58 H156 Q214 58 214 116 Z", "#a8734a"), R(38, 112, 180, 100, "#8a5f42", 6), L(38, 116, 218, 116, 6), R(108, 98, 40, 46, "#e0b64e", 5), C(128, 122, 6, INK))
add("lost_item", N(C(128, 132, 88, YEL, opacity=.25)), shadow(46), P("M62 104 H194 L182 210 H74 Z", "#9cc3d8"), P("M96 104 Q96 60 128 60 Q160 60 160 104"), P("M186 116 l34 20 l-12 24 l-36 -14 z", "#fbf7ea"), T(128, 172, "?", 54))
add("event_plate", shadow(98, 214), E(128, 158, 106, 56, "#f7f4ec"), E(128, 152, 70, 34, "#e4ecf0"), P("M92 150 q36 -34 74 0 q-38 20 -74 0", "#c98f4e"))
add("event_parcel", shadow(74), R(56, 92, 144, 120, "#c69c6d", 5), R(116, 92, 24, 120, "#f0e6cd", 0), L(56, 132, 200, 132, 5), P("M108 92 q-34 -34 6 -34 q14 10 14 34 q0 -24 14 -34 q40 0 6 34", "#c23f3a"))
add("walking_house", shadow(88, 238), legs(94, 162, 200, 32), R(48, 104, 160, 104, "#efe4c6", 4), P("M30 110 L128 28 L226 110 Z", "#a8434b"), R(112, 144, 36, 64, "#6d4a3a", 3), R(64, 128, 34, 34, "#ffe9a8", 2), R(162, 128, 34, 34, "#ffe9a8", 2), R(170, 44, 20, 38, "#8c5a4a", 2))
add("stray_window", shadow(60, 236), R(58, 28, 140, 196, "#8a6a4a", 5), R(74, 44, 108, 164, "#ffe9a8", 2), L(128, 44, 128, 208), L(74, 126, 182, 126), P("M74 44 q34 60 0 104 z M182 44 q-34 60 0 104 z", "#d9574a"))
add("small_self", shadow(40), P("M84 214 L96 128 H160 L172 214 Z", "#50617e"), L(128, 128, 128, 108, 8), P("M84 108 L104 50 H152 L172 108 Z", "#c9c3b4"))

# ---------------------------------------------------------------- 街の8人
def person(name, col, head, extra=""):
    add(name, shadow(48, 240), L(110, 206, 108, 234, 13), L(146, 206, 148, 234, 13), P("M76 212 L92 128 Q128 108 164 128 L180 212 Z", col), P("M90 140 L70 186 M166 140 L186 186", stroke_width=13), head, extra)
person("npc_nemu", "#b9b4d9", P("M66 52 Q128 30 190 52 Q202 84 190 114 Q128 132 66 114 Q54 84 66 52 Z", "#f4f1ea") + P("M96 84 q9 8 18 0 M142 84 q9 8 18 0"), P("M34 148 q16 -20 26 0 q-12 14 -26 0", "#fff", stroke_width=3))
person("npc_kado", "#5b7f86", R(72, 30, 112, 92, "#b98658", 4) + P("M62 34 L128 14 L194 34 Z", "#c99a6c") + P("M84 78 q14 -14 28 0 q14 14 28 0 q14 -14 28 0", stroke="#9cd3ea", stroke_width=7) + P("M84 100 q14 -14 28 0 q14 14 28 0 q14 -14 28 0", stroke="#9cd3ea", stroke_width=7))
add("npc_yoru", N(E(128, 234, 62, 12, INK, opacity=.5)), P("M74 226 L92 124 Q128 100 164 124 L182 226 Z", "#2b2838"), C(128, 84, 33, "#2b2838"), eyes(128, 82, 26, 6), P("M196 60 Q236 128 196 200 M196 60 V200", stroke="#c69c6d"))
person("npc_thirteen", "#8c93a0", C(128, 80, 33, "#e9d3b8") + R(94, 36, 68, 24, "#a8434b", 3) + eyes(128, 82, 26, 5), R(98, 132, 60, 74, "#d5dbe0", 2) + L(128, 132, 128, 206, 4) + T(128, 126, "13", 18, "#fff"))
person("npc_milk", "#7c5a4a", C(128, 92, 29, "#e9d3b8") + P("M68 72 Q128 90 188 72 L166 64 V20 H90 V64 Z", "#34435c") + E(128, 38, 22, 15, "#fff") + N(C(118, 34, 6, INK), C(140, 44, 5, INK)) + eyes(128, 94, 24, 5), L(188, 186, 220, 100, 9, "#d5dbe0"))
person("npc_mochi", "#34313f", E(128, 80, 50, 41, "#fffdf6") + P("M162 52 L128 80 L178 84", "#e9e2cf") + eyes(120, 88, 30, 5), P("M110 124 L128 142 L146 124 L146 144 L128 142 L110 144 Z", "#a8434b"))
person("npc_line", "#3f7f97", C(128, 82, 33, "#e9d3b8") + P("M82 68 Q128 20 174 68 L196 76 H60 Z", "#d9c07a") + eyes(128, 82, 26, 5) + P("M128 100 Q150 130 206 128 V204", stroke_width=3) + C(206, 208, 7, RED))
add("npc_beginner", shadow(48, 240), P("M108 200 V230 M148 200 V230", stroke_width=15), R(88, 224, 34, 14, "#9a8f7c", 4), R(134, 224, 34, 14, "#9a8f7c", 4), L(92, 232, 106, 238, 3, "#6b6152"), L(146, 238, 162, 230, 3, "#6b6152"), P("M86 206 L96 128 Q128 110 160 128 L170 206 Z", "#a9b8a0"), P("M94 138 L78 188 M162 138 L178 188", stroke_width=12), C(128, 84, 32, "#e9cdb0"), P("M94 82 Q98 42 132 46 Q168 46 162 84 Q144 62 118 68 Q104 72 94 82 Z", "#5a463c"), N(C(117, 90, 4, INK), C(140, 90, 4, INK)), P("M121 102 q8 5 15 0", stroke_width=4))

# ---------------------------------------------------------------- 主人公(服は白で描き、ゲーム内で色を付ける)
POSE = {"idle": ((108, 104), (148, 152), 60), "walk1": ((104, 88), (150, 172), 48), "walk2": ((116, 132), (140, 126), 74), "attack": ((104, 82), (152, 176), -12)}
for pose, (a, b, sw) in POSE.items():
    add("hero_legs_" + pose, L(a[0], 196, a[1], 226, 13), L(a[1], 228, a[1] + 12, 228, 11), L(b[0], 196, b[1], 226, 13), L(b[1], 228, b[1] + 12, 228, 11))
    add("hero_arms_" + pose, P("M100 136 Q84 154 84 176", stroke_width=14), G("translate(152 142) rotate(%d)" % sw, L(0, 0, 26, 0, 14), P("M30 -8 H98 L112 0 L98 8 H30 Z", "#eef3f7"), R(24, -17, 9, 34, "#d9b77a", 2)))
CL = {
    "apron": P("M92 128 H164 L184 208 Q128 222 72 208 Z", "#c9c9d2") + P("M106 128 V146 H92 V200 Q128 210 164 200 V146 H150 V128", "#ffffff") + P("M100 160 h22 v18 h-22 z", "#ececf0"),
    "tailcoat": P("M94 126 H162 L172 190 L196 226 L146 204 H110 L60 226 L84 190 Z", "#ffffff") + P("M112 126 L128 166 L144 126 Z", "#f6e7e7") + N(C(128, 178, 4.5, INK), C(128, 194, 4.5, INK)),
    "overall": P("M92 128 H164 L168 206 H88 Z", "#ffffff") + P("M106 128 V152 M150 128 V152 M88 160 H168 M128 172 V206") + R(110, 146, 36, 24, "#dcdce4", 3),
    "pajama": P("M90 126 H166 L176 212 H80 Z", "#ffffff") + "".join(L(x, 132, x - (128 - x) * .16, 208, 4, "#b9b9c6") for x in (102, 116, 142, 156)) + L(128, 128, 128, 210, 4) + N(C(136, 150, 4, INK), C(136, 176, 4, INK)),
}
for k, v in CL.items(): add("hero_cloth_" + k, v)
HD = L(128, 128, 128, 98, 9, "#c9a04e")
SH = {
    "round": P("M76 98 Q80 34 128 32 Q176 34 180 98 Z", "#fff"), "triangle": P("M70 98 L128 20 L186 98 Z", "#fff"),
    "cylinder": R(82, 34, 92, 66, "#fff", 5), "flower": P("M72 96 Q58 66 84 58 Q84 28 112 36 Q128 14 144 36 Q172 28 172 58 Q198 66 184 96 Q170 108 156 96 Q142 108 128 96 Q114 108 100 96 Q86 108 72 96 Z", "#fff"),
    "wave": P("M88 36 H168 L188 92 q-10 14 -20 0 q-10 14 -20 0 q-10 14 -20 0 q-10 14 -20 0 q-10 14 -20 0 q-10 14 -20 0 Z", "#fff"), "inverted": P("M68 34 H188 L156 100 H100 Z", "#fff"),
    "hat": P("M94 30 H162 V84 H94 Z", "#fff") + R(66, 82, 124, 17, "#fff", 8) + N(R(96, 68, 64, 12, "#b9b9c6", 0)), "cloth": P("M84 34 Q128 24 172 34 L190 104 L170 92 L150 108 L128 94 L106 108 L86 92 L66 104 Z", "#fff") + P("M108 40 L102 88 M148 40 L154 88", stroke_width=3),
}
for k, v in SH.items(): add("hero_shade_" + k, v)
add("hero_neck", HD, R(112, 96, 32, 10, "#d9b77a", 4))


# ---------------------------------------------------------------- 地面(4辺がつながる512画素)
def ground(name, base, draw, seed):
    rnd = random.Random(seed); s = [el("rect", x=0, y=0, width=512, height=512, fill=base)]
    def tile(f):  # 端をまたぐ物は反対側にも描く
        for dx in (-512, 0, 512):
            for dy in (-512, 0, 512):
                s.append(G("translate(%d %d)" % (dx, dy), f))
    draw(rnd, tile)
    A[name] = '<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><g stroke-linecap="round" stroke="none">%s</g></svg>' % "".join(s)
def scat(n, f):
    def d(r, t):
        for _ in range(n): t(f(r, r.randrange(512), r.randrange(512)))
    return d
def st(d, c, w=4, **k): return P(d, "none", stroke=c, stroke_width=w, **k)
ground("ground_ceiling_1", "#efe9dc", lambda r, t: [t(st("M%d 0 V512 M0 %d H512" % (i, i), "#ddd4c0", 4)) for i in range(0, 512, 128)] + [t(E(r.randrange(512), r.randrange(512), 13, 13, "#e2d9c4")) for _ in range(9)], 1)
ground("ground_ceiling_2", "#d9dfc2", scat(60, lambda r, x, y: st("M%d %d q4 14 0 22 M%d %d q6 10 4 18" % (x, y, x + 9, y), "#b9c795")), 2)
ground("ground_valley_1", "#d8c7a3", lambda r, t: [t(st("M%d %d H%d" % (20 + r.randrange(30), y, 460 + r.randrange(30)) + " " , "#c0ad86", 5, stroke_dasharray="%d %d" % (30 + r.randrange(40), 14))) for y in range(16, 512, 32)], 3)
ground("ground_valley_2", "#e4d6b4", lambda r, t: [t(st("M256 0 V512", "#b9a47a", 9))] + [t(st("M%d %d h%d" % (x, y, 110 + r.randrange(70)), "#cbb98f", 5)) for x in (30, 290) for y in range(28, 500, 40)], 4)
ground("ground_receiver_1", "#5f7466", scat(26, lambda r, x, y: st("M%d %d q12 -16 24 0 q12 16 24 0 q12 -16 24 0" % (x, y), "#6d8475", 5)), 5)
ground("ground_receiver_2", "#566a5e", scat(34, lambda r, x, y: C(x, y, 5 + r.randrange(6), "#667d6e") + C(x + 18, y + 4, 4, "#4c5f54")), 6)
ground("ground_ear_1", "#e3b7a0", scat(28, lambda r, x, y: st("M%d %d q-14 -18 4 -24 q20 0 12 20" % (x, y), "#d3a28a", 5)), 7)
ground("ground_ear_2", "#d9ad90", scat(56, lambda r, x, y: st("M%d %d q5 -16 14 -19" % (x, y), "#c0967b", 4)), 8)
ground("ground_sleep_1", "#b9b4d9", lambda r, t: [t(st("M0 %d q64 -34 128 0 t128 0 t128 0 t128 0" % y, "#a9a3cd", 6)) for y in range(32, 512, 64)], 9)
ground("ground_sleep_2", "#c6c1e2", lambda r, t: [t(R(x + 5, y + 5, 118, 118, "#bab4da" if (x + y) // 128 % 2 else "#d0cbe9", 12)) for x in range(0, 512, 128) for y in range(0, 512, 128)], 10)
ground("ground_mail_1", "#93a88c", scat(20, lambda r, x, y: G("translate(%d %d) rotate(%d)" % (x, y, r.randrange(-40, 40)), R(-24, -15, 48, 30, "#a7b99e", 2), st("M-24 -14 L0 5 L24 -14", "#869b7f", 3))), 11)
ground("ground_mail_2", "#a5b699", scat(24, lambda r, x, y: E(x, y, 34 + r.randrange(16), 10, "#98aa8c")), 12)
ground("ground_sewn_1", "#3f7f97", lambda r, t: [t(st("M0 %d q64 -26 128 0 t128 0 t128 0 t128 0" % y, "#5593aa", 5, stroke_dasharray="18 14")) for y in range(40, 512, 86)], 13)
ground("ground_sewn_2", "#4a8aa1", lambda r, t: [t(st("M%d -10 L%d 522" % (x, x), "#e8e4d8", 4, stroke_dasharray="16 16")) for x in (128, 384)] + [t(st("M-10 256 H522", "#d98f96", 4, stroke_dasharray="16 16"))], 14)
ground("ground_desert_1", "#d9a866", lambda r, t: [t(st("M0 %d q64 -20 128 0 t128 0 t128 0 t128 0" % y, "#cb9853", 5)) for y in range(30, 512, 60)], 15)
ground("ground_desert_2", "#cfa066", lambda r, t: [t(R(0, y, 512, 14, "#bd8d52", 0)) for y in (90, 346)] + [t(R(x, y - 16, 12, 46, "#b4844b", 2)) for y in (90, 346) for x in range(10, 512, 64)], 16)

for name, svg in A.items():
    if ONLY and name not in ONLY: continue
    cairosvg.svg2png(bytestring=svg.encode(), write_to=str(OUT / (name + ".png")))
print(len(A), "枚")
