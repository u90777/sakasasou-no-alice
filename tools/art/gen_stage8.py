"""段階8の仮の絵を作る。使い方: assets/fonts の書体を入れてから pip install cairosvg && python3 tools/art/gen_stage8.py [名前…]
主(_08)と珍しい敵(_07)は「ふつう」と「攻撃の合図」の2枚。合図は、色だけでなく形も変える。"""
import pathlib, sys
_a7 = (pathlib.Path(__file__).parent / "gen_stage7.py").read_text(encoding="utf-8").split("# ---------------------------------------------------------------- ほかの敵48種類")[0]
exec(_a7)
GO, DK, SK = "#d6b25e", "#34313f", "#a9cfe0"
def moon_eyes(x, y, d, r): return C(x - d / 2, y, r, W) + C(x + d / 2, y, r, W) + N(C(x - d / 2, y, r * .45, INK), C(x + d / 2, y, r * .45, INK))
def spark(x, y, k=1): return P("M%s %s l%s %s l%s %s l%s %s l%s %s l%s %s l%s %s l%s %s Z" % (x, y - 14 * k, 4 * k, 10 * k, 10 * k, 4 * k, -10 * k, 4 * k, -4 * k, 10 * k, -4 * k, -10 * k, -10 * k, -4 * k, 10 * k, -4 * k), YEL, stroke_width=3)


# ---------------------------------------------------------------- 珍しい敵(逃げるだけ。2枚目は驚いた時)
def rare(n, f): two("en_" + n, lambda s: f(s) + spark(206, 52, 1.2 if s else .9) + spark(48, 78, .7))
rare("parlor_07", lambda s: shadow(60) + legs(102, 156, 200, 18) + (P("M54 122 L72 48 H188 L204 122 Z", "#5b84b8") if s else "") + "".join(G("rotate(%d 128 130)" % a, R(82, 62, 92, 60, W, 3), L(98, 80, 158, 80, 4), L(98, 94, 140, 94, 3, GY)) for a in ((-16, 14, 0) if s else (0,))) + R(52, 112, 154, 92, "#33507a", 8) + eyes(128, 152, 40) + L(112, 178, 144, 178))
rare("seabed_07", lambda s: shadow(84, 232) + G("rotate(%d 128 130)" % (-14 if s else 0), P("M30 98 H226 Q218 190 176 198 H80 Q38 190 30 98 Z", GO), R(20, 84, 216, 22, "#f1d68a", 10), eyes(128, 142, 50, 10), P("M108 172 q20 14 40 0")) + ("".join(L(x, 40, x, 66, 6) for x in (92, 128, 164)) if s else ""))
rare("ceiling_07", lambda s: "".join(G("translate(%d %d) rotate(%d)" % q, P("M-24 38 Q-34 -6 -18 -34 Q0 -50 18 -34 Q32 -4 18 38 Q0 54 -24 38 Z", "#e8d9bb"), *[C(-20 + i * 10, -50 - (4 - abs(i - 2)) * 2, 6, "#e8d9bb") for i in range(5)], eyes(0, -4, 20, 7)) for q in (((84, 128, -28), (172, 128, 28)) if s else ((90, 154, -8), (166, 116, 8)))) + shadow(60))
rare("valley_07", lambda s: shadow(50) + legs(104, 152, 196, 22) + R(60, 54, 136, 146, W, 4) + (P("M196 54 l-34 0 l34 34 Z", CR)) + T(128, 160, "誤", 100, RED if s else INK, 180 if s else 0) + moon_eyes(128, 70, 34, 7))
add("en_valley_07b", shadow(40), legs(108, 148, 184, 20), R(76, 76, 104, 112, W, 4), T(128, 156, "植", 70, "#6d6878"), moon_eyes(128, 88, 28, 6))
rare("receiver_07", lambda s: shadow(60) + legs(104, 152, 192, 24) + P("M44 74 H212 V196 H44 Z", RED) + R(56, 86, 144, 98, "#ffe7a8", 2) + T(128, 134, "当選", 42, RED) + eyes(128, 158, 34, 8) + ("".join(L(128 + 62 * dx, 56, 128 + 78 * dx, 22, 8, c) for dx, c in ((-1, YEL), (-.4, BL), (.4, GR), (1, PK))) if s else C(128, 62, 14, YEL)))
rare("ear_07", lambda s: shadow(44) + P("M84 208 Q68 70 128 48 Q188 70 172 208 q-16 -14 -30 0 q-14 14 -28 0 q-14 -14 -30 0 Z", "#e9eef2", opacity=.8) + (L(106, 116, 122, 116, 5) + L(134, 116, 150, 116, 5) if not s else eyes(128, 112, 34, 9)) + L(128, 134, 128, 160, 9, PK) + P("M100 152 q18 -14 34 -4"))
rare("sleep_07", lambda s: shadow(62) + "".join(P("M%d %d q0 -26 18 -26 q18 0 18 26 l-4 30 h-28 Z" % (x, y), GO) for x, y in ((54, 100 if s else 108), (90, 94 if s else 108), (126, 94 if s else 108), (162, 100 if s else 108))) + "".join(P("M%d %d q0 28 18 28 q18 0 18 -28 l-4 -26 h-28 Z" % (x, 174 if s else 162), "#e9c976") for x in (54, 90, 126, 162)) + eyes(128, 66, 40, 9) + (P("M36 140 l-14 6 M220 140 l14 6 M38 120 l-16 -4 M218 120 l16 -4", stroke_width=6)))
rare("mail_07", lambda s: shadow(74) + legs(92, 164, 190, 24) + R(38, 72, 180, 124, "#e9dfc4", 4) + P("M38 72 L128 %d L218 72" % (26 if s else 138)) + R(116, 116, 24, 60, "#c8505a", 2) + eyes(74, 132, 24, 7) + (C(128, 60, 18, GO) + C(166, 42, 12, GO) if s else C(182, 138, 15, GO)))
rare("sewn_07", lambda s: shadow(46) + G("rotate(%d 128 128)" % (18 if s else 0), P("M120 132 L%d 24 L132 118 Z" % (70 if s else 112), "#dfe6ec"), P("M136 132 L%d 24 L124 118 Z" % (186 if s else 144), "#c6d0da"), C(98, 182, 26, "none", stroke="#8d96a4", stroke_width=15), C(158, 182, 26, "none", stroke="#8d96a4", stroke_width=15), L(118, 160, 128, 130, 14, "#8d96a4"), L(138, 160, 128, 130, 14, "#8d96a4"), C(128, 130, 8, YEL)) + eyes(98, 182, 16, 6) + eyes(158, 182, 16, 6))
rare("desert_07", lambda s: shadow(66) + R(68, 40, 120, 116, "#3f7a6a", 16) + R(80, 52, 96, 32, W, 8) + R(58, 140, 140, 42, "#4f927f", 12) + L(76, 182, 72, 218, 12) + L(180, 182, 184, 218, 12) + eyes(128, 110, 40) + (P("M92 160 q36 -26 72 0", "#2f5f52") if s else P("M100 158 q28 10 56 0", stroke_width=4)))
rare("inside_out_07", lambda s: shadow(54) + R(74, 34, 108, 182, "#5b7f96", 4) + (P("M74 34 L38 56 V226 L74 216 Z", "#7fa3b8") + R(82, 42, 92, 166, "#fff3cf", 2) if s else R(88, 52, 80, 60, "#fff3cf", 2) + eyes(128, 136) + C(164, 154, 7, YEL)) + R(98, 176, 60, 20, W, 2) + T(128, 192, "留守", 16))
rare("iron_07", lambda s: shadow(60) + P("M92 62 L44 92 L62 126 L84 114 V208 H172 V114 L194 126 L212 92 L164 62 Q128 88 92 62 Z", "#ffffff") + eyes(128, 136, 36) + G("rotate(%d 172 92)" % (30 if s else 0), L(150, 78, 176, 104, 4), R(166, 100, 40, 54, YEL, 3), T(186, 134, "新", 24)) + (P("M60 50 q-12 -10 -4 -24 M196 50 q12 -10 4 -24", stroke="#8fc4dc", stroke_width=6) if s else ""))


# ---------------------------------------------------------------- 主
def boss(n, f): two("en_" + n, f)
def _sofa(s):
    b = P("M44 150 Q%s 128 40 Q%s 212 150 Z" % (("10 30", "246 30") if s else ("50 34", "206 34")), "#a8434f")
    return shadow(100) + G("translate(0 %d)" % (-10 if s else 0), b, "".join(C(x, y, 6, GO) for x, y in ((92, 86), (128, 74), (164, 86), (110, 116), (146, 116)))) + R(26, 120, 44, 84, "#8c3440", 18) + R(186, 120, 44, 84, "#8c3440", 18) + R(60, 150, 136, 50, "#b9505c", 12) + L(48, 204, 44, 224, 12) + L(208, 204, 212, 224, 12) + moon_eyes(128, 96, 56, 13) + P("M100 172 h56", stroke_width=6) + P("M112 200 l16 -14 l16 14 l-16 24 Z", GO)
boss("parlor_08", _sofa)
def _tide(s):
    t = "M20 212 Q30 %d 92 %d Q150 %d 176 %d Q150 %d 176 %d Q220 %d 236 212 Z" % ((60, 40, 20, 70, 74, 112, 120) if s else (120, 96, 80, 110, 114, 138, 150))
    return shadow(108, 218) + P(t, "#d8c69a") + "".join(P("M%d %d q24 -14 48 0" % q, stroke="#a8925e", stroke_width=5) for q in ((44, 180), (108, 192), (160, 180), (70, 154))) + moon_eyes(98, 118 if s else 142, 40, 11) + P("M20 212 q18 -20 36 0 q18 -20 36 0 q18 -20 36 0 q18 -20 36 0 q18 -20 36 0 q18 -20 36 0", W)
boss("seabed_08", _tide)
def _ceil(s):
    foot = G("translate(128 %d)" % (170 if s else 104), P("M-60 34 Q-74 -30 -30 -44 H34 Q72 -30 60 34 Q0 60 -60 34 Z", "#4a4252"), P("M-60 20 Q0 44 60 20"), R(-26, -84, 52, 48, "#6d7a94", 4))
    return R(16, 14, 224, 26, "#efe6d2", 3) + "".join(L(x, 40, x, 60, 6, GY) for x in (48, 208)) + (P("M60 40 l12 24 l-14 14 M196 40 l-10 20 l14 18", stroke_width=5) if s else "") + foot + moon_eyes(128, 178 if s else 112, 44, 11) + shadow(60, 236)
boss("ceiling_08", _ceil)
def _scroll(s):
    h = 96 if s else 40
    return shadow(80) + R(62, 82, 132, 40 + h, W, 2) + "".join(L(82, 136 + i * 16, 174 - (i % 2) * 24, 136 + i * 16, 4, "#8a7f6a") for i in range(h // 18)) + R(38, 48, 180, 52, "#c8a468", 20) + C(38, 74, 14, BR) + C(218, 74, 14, BR) + moon_eyes(128, 72, 44, 11) + R(48, 112 + h, 160, 24, "#c8a468", 12) + T(128, 118, "前書き", 20, RED)
boss("valley_08", _scroll)
def _pbx(s):
    return shadow(92) + R(38, 40, 180, 172, "#4a5a52", 12) + "".join(G("translate(%d %d)" % (x, y - (8 if s and i % 3 == 0 else 0)), P("M-22 8 q-6 -20 22 -20 q28 0 22 20 l-12 2 q0 -10 -10 -10 q-10 0 -10 10 Z", YEL if s and i % 3 == 0 else DK, stroke_width=4)) for i, (x, y) in enumerate([(76, 66), (128, 66), (180, 66), (76, 94), (128, 94), (180, 94)])) + moon_eyes(128, 132, 52, 13) + "".join(C(70 + i * 23, 172, 7, (RED if (i % 2 == 0) == s else CR), stroke_width=3) for i in range(6)) + P("M40 196 q-26 6 -20 28 M216 196 q26 6 20 28", stroke_width=7)
boss("receiver_08", _pbx)
def _doctor(s):
    ch = (128, 128) if s else (196, 200)
    return shadow(76) + P("M70 212 Q62 110 104 100 H152 Q194 110 186 212 Z", W) + L(128, 118, 128, 212, 4) + ear(128, 58, 1.35) + eyes(126, 74, 26, 7) + P("M96 104 Q88 160 128 160 Q%d 160 %d %d" % (164 if s else 196, ch[0], ch[1]), stroke_width=7) + P("M96 104 Q88 160 128 160 Q%d 160 %d %d" % (164 if s else 196, ch[0], ch[1]), stroke="#5b84b8", stroke_width=3) + C(ch[0], ch[1], 30 if s else 18, "#c9cfd6") + C(ch[0], ch[1], 14 if s else 9, YEL if s else GY)
boss("ear_08", _doctor)
def _late(s):
    ev = [(84, 96), (128, 74), (172, 96), (104, 134), (152, 134), (128, 170)]
    return shadow(88) + P("M36 206 Q16 40 128 30 Q240 40 220 206 q-16 18 -31 0 q-15 18 -31 0 q-15 18 -30 0 q-15 18 -31 0 q-15 18 -31 0 q-15 18 -30 0 Z", "#4b4378") + P("M176 48 q24 6 20 32 q-24 2 -28 -14 Z", YEL) + "".join((C(x, y, 15, W) + N(C(x, y, 6, INK)) if s or i == 1 else P("M%d %d q14 10 28 0" % (x - 14, y), stroke=W)) for i, (x, y) in enumerate(ev))
boss("sleep_08", _late)
def _sender(s):
    w = "".join(P("M%d %d q10 -14 18 0 q8 14 18 0 q10 -14 18 0 q8 12 20 -2" % (x, y), stroke=(RED if s else "#b9ae94"), stroke_width=(7 if s else 3)) for x, y in ((60, 132), (128, 150), (68, 170), (124, 184)))
    return shadow(94) + legs(86, 170, 200, 22) + R(26, 68, 204, 138, W, 5) + P("M26 68 L128 %d L230 68" % (22 if s else 126), "#efe6d0") + w + moon_eyes(128, 100 if not s else 88, 50, 12) + C(202, 90, 13, "none", stroke=RED)
boss("mail_08", _sender)
def _whale(s):
    st = "".join(L(46 + i * 18, 160 + 10 * math.sin(i * .7), 56 + i * 18, 160 + 10 * math.sin(i * .7), 6, YEL if s else W) for i in range(9))
    return shadow(104, 222) + P("M20 150 Q24 70 118 66 Q196 66 206 130 L236 92 L240 150 L206 158 Q190 208 112 208 Q26 206 20 150 Z", "#7d93b8") + P("M24 160 Q110 176 200 156 Q186 206 112 206 Q34 202 24 160 Z", "#d9e0ea") + st + moon_eyes(66, 124, 34, 10) + R(126, 84, 40, 32, "#c98a8a", 3) + "".join(L(x, 80, x, 88, 3) + L(x, 112, x, 120, 3) for x in (134, 146, 158)) + (P("M104 62 q-10 -26 -30 -26 M112 62 q6 -28 30 -26", stroke_width=6) if s else "")
boss("sewn_08", _whale)
def _bus(s):
    seat = lambda x, y, k: G("translate(%d %d) scale(%s)" % (x, y, k), R(-22, -34, 44, 44, "#3f7a6a", 8), R(-24, 6, 48, 16, "#4f927f", 5), C(-10, -14, 5, W, stroke_width=3), C(10, -14, 5, W, stroke_width=3))
    if s: return shadow(104) + "".join(G("rotate(%d 128 132)" % a, seat(128, 52, 1.05)) for a in range(0, 360, 60)) + C(128, 132, 26, YEL) + T(128, 144, "満", 32)
    return shadow(104) + R(20, 54, 216, 142, "#c98a4a", 22) + R(34, 68, 188, 74, SK, 8) + "".join(seat(62 + i * 44, 116, .86) for i in range(4)) + T(128, 176, "満 員", 30, W) + C(68, 200, 20, DK) + C(188, 200, 20, DK)
boss("desert_08", _bus)
def _lord(s):
    keys = "".join(G("rotate(%d 128 122)" % a, L(128, 122, 128, 204 if a or not s else 214, 9, GO), C(128, 122 + 6, 5, GO), R(130, 186, 18, 12, GO, 2)) for a in (-56, -28, 28, 56))
    big = G("rotate(180 128 122)", L(128, 122, 128, 208, 17, INK), L(128, 122, 128, 208, 10, YEL), R(131, 184, 26, 18, YEL, 2)) if s else L(128, 122, 128, 208, 9, GO) + R(130, 188, 18, 12, GO, 2)
    return shadow(70) + keys + big + C(128, 104, 60, "none", stroke=INK, stroke_width=24) + C(128, 104, 60, "none", stroke="#8d96a4", stroke_width=14) + P("M82 50 L128 18 L174 50 V72 H82 Z", "#b0525a") + moon_eyes(128, 104, 46, 13) + P("M112 132 h32", stroke_width=6)
boss("inside_out_08", _lord)
def _bleach(s):
    noz = G("translate(150 40) rotate(%d)" % (62 if s else 0), R(-8, -16, 62, 26, "#4f7fb8", 6), P("M54 -12 l22 -6 v26 l-22 -4 Z", RED))
    return shadow(72) + P("M70 212 V112 Q70 74 112 72 H144 Q186 74 186 112 V212 Z", W) + R(106, 34, 44, 40, "#4f7fb8", 5) + noz + R(82, 132, 92, 56, "#4f7fb8", 5) + T(128, 170, "漂白", 34, W) + moon_eyes(128, 102, 44, 11) + ("".join(C(x, y, r, SK) for x, y, r in ((214, 116, 9), (228, 146, 7), (206, 152, 6))) if s else "")
boss("iron_08", _bleach)


# ---------------------------------------------------------------- 道の景色
def pages(x, y, w, h, c): return R(x, y, w, h, c, 4) + R(x + w - 14, y + 5, 10, h - 10, W, 1, stroke_width=3)
def books(*r): return "".join(G("rotate(%d %d %d)" % (a, x + w / 2, y + 14), pages(x, y, w, 28, c)) for x, y, w, c, a in r)
PILE = ((58, 186, 144, "#8c4f5a", 0), (68, 158, 128, "#4f6a8c", 2), (60, 130, 140, "#7f9b6a", -2), (76, 102, 110, "#b98a4a", 3), (70, 74, 120, "#6f6796", -3))
add("spool_tower", shadow(56), *[E(128, 204 - i * 60, 56 - i * 6, 13, BR) + R(88 + i * 4, 154 - i * 60, 80 - i * 8, 44, c, 4) + "".join(L(90 + i * 4, 164 + k * 11 - i * 60, 166 - i * 4, 160 + k * 11 - i * 60, 3, W) for k in range(3)) + E(128, 150 - i * 60, 56 - i * 6, 12, "#c69c6d") for i, c in ((0, BL), (1, PK), (2, GY))])
add("ear_strap", L(128, 0, 128, 96, 14, "#8a7f6a"), P("M96 128 Q96 92 128 92 Q160 92 160 128 L172 196 H84 Z", "none", stroke_width=20), P("M96 128 Q96 92 128 92 Q160 92 160 128 L172 196 H84 Z", "none", stroke=W, stroke_width=11), ear(128, 158, .8))
add("sewn_envelope", R(38, 74, 180, 120, "#efe6cf", 4), P("M38 74 L128 146 L218 74"), *["".join(L(x, y - 9, x, y + 9, 5, "#5b74a8") for x in range(48, 216, 24)) for y in (74, 194)])
add("book_pile", shadow(80), books(*PILE))
add("corded_book", shadow(76), P("M128 84 Q86 58 34 76 V196 Q88 178 128 204 Q168 178 222 196 V76 Q170 58 128 84 Z", W), L(128, 84, 128, 204), *[L(54, y, 108, y + 4, 3, "#8a7f6a") + L(148, y + 4, 202, y, 3, "#8a7f6a") for y in (104, 122, 140, 158)], *[P("M128 %d q-34 -18 0 -14 q34 6 0 14" % y, stroke=DK, stroke_width=7) for y in (100, 122, 144, 166, 188)], P("M128 200 q30 40 70 20", stroke=DK, stroke_width=7))
add("upright_sofa", shadow(50), G("rotate(90 128 128)", R(36, 76, 184, 78, "#6d8a74", 20), R(24, 116, 40, 70, "#567060", 14), R(192, 116, 40, 70, "#567060", 14), R(58, 138, 140, 42, "#84a38b", 8)))
add("blanket_chair", shadow(64), R(84, 34, 88, 96, BR, 8), P("M54 224 Q56 96 128 88 Q200 96 202 224 q-18 -14 -37 0 q-18 14 -37 0 q-18 -14 -37 0 q-18 14 -37 0 Z", "#8d7cc0"), P("M62 176 Q128 156 194 176", stroke=W, stroke_width=9), P("M112 58 q8 7 16 0 M136 58 q8 7 16 0", stroke_width=4))
add("pillow_book", shadow(86), pages(74, 158, 136, 34, "#8c4f5a"), P("M40 172 l20 26 l18 -26", RED), P("M30 118 Q38 74 128 80 Q218 74 226 118 Q230 156 212 164 Q128 178 44 164 Q26 156 30 118 Z", W), P("M60 108 q24 -10 48 0 M150 138 q22 8 44 0", stroke="#a9a3b0", stroke_width=4))
def shelf(*s): return shadow(82) + R(40, 24, 176, 196, BR, 5) + "".join(R(52, y, 152, 48, "#4a342c", 2) for y in (36, 96, 156)) + "".join(s)
def spines(y, cs, x=58, w=16, h=40): return "".join(R(x + i * (w + 2), y + 6 + (i % 3) * 3, w, h - (i % 3) * 3, c, 1, stroke_width=3) for i, c in enumerate(cs))
CS = [BL, W, PK, GR, GY, "#8c4f5a", "#4f6a8c", W]
add("warm_shelf", shelf(spines(36, CS), spines(96, CS[3:] + CS[:3]), spines(156, CS[::-1]), R(128, 100, 18, 42, "#f29a4a", 1), N(C(137, 120, 44, YEL, opacity=.35)), P("M130 90 q-8 -10 0 -18 q8 -8 0 -16", stroke=YEL, stroke_width=5)))
add("walking_letter", shadow(52), L(100, 176, 82, 218, 11), L(150, 176, 172, 214, 11), P("M82 220 h-18 M172 216 h18", stroke_width=9), G("rotate(-6 128 126)", R(48, 76, 160, 106, W, 4), P("M48 76 L128 138 L208 76"), eyes(128, 156, 34, 8), R(176, 84, 22, 26, RED, 1)))
add("crossing_bar", shadow(50), R(112, 40, 32, 176, YEL, 4), *[R(112, y, 32, 22, DK, 0) for y in (62, 106, 150, 194)], G("rotate(45 128 48)", R(66, 40, 124, 18, YEL, 3)), G("rotate(-45 128 48)", R(66, 40, 124, 18, YEL, 3)), C(94, 98, 15, "#7a2f36"), C(162, 98, 15, "#7a2f36"))


# ---------------------------------------------------------------- 合わない鍵の、鍵穴
def hole(x, y, k=1): return N(C(x, y, 9 * k, INK), P("M%s %s L%s %s H%s Z" % (x, y, x - 8 * k, y + 24 * k, x + 8 * k), INK))
def cloud(x, y, k=1, c=W): return G("translate(%s %s) scale(%s)" % (x, y, k), P("M-78 26 Q-98 -14 -56 -20 Q-46 -58 -4 -48 Q38 -62 50 -22 Q92 -16 78 26 Q0 42 -78 26 Z", c))
add("cloud_door", shadow(66), P("M66 216 V92 Q66 34 128 34 Q190 34 190 92 V216 Z", "#8fb4cf"), cloud(110, 100, .55), cloud(152, 164, .45), C(170, 140, 9, GO), hole(170, 152, .8))
add("milk_hat", shadow(84), E(128, 178, 100, 26, DK), P("M70 176 L78 62 H178 L186 176 Q128 194 70 176 Z", DK), E(128, 62, 50, 13, W), P("M72 150 Q128 168 184 150 L185 172 Q128 190 71 172 Z", "#8c3f4a"), hole(128, 110))
add("puddle_hole", E(128, 164, 104, 46, "#6fa3c0"), E(118, 156, 74, 28, SK), P("M60 148 q30 -20 70 -20", stroke=W, stroke_width=5), hole(128, 154, 1.2))
add("stump_book", shadow(76), P("M56 212 Q70 150 66 104 H190 Q186 150 200 212 Q128 230 56 212 Z", "#8a6248"), E(128, 104, 62, 22, W), *[E(128, 104, r, r * .35, "none", stroke_width=3, stroke="#a8925e") for r in (46, 30, 15)], *[L(76, y, 180, y + 3, 3, "#e9dfc4") for y in (134, 148, 162)], T(128, 196, "電話帳", 24, W))
add("clock_back", shadow(56), R(70, 22, 116, 196, "#7a4c3a", 8), R(84, 38, 88, 164, "#a8734a", 3), *[C(x, y, r, GO) + C(x, y, r * .35, INK) for x, y, r in ((114, 76, 22), (146, 104, 17), (116, 134, 14))], hole(128, 168))
add("locked_book", shadow(70), R(50, 60, 156, 148, "#6f3f4a", 8), R(62, 192, 140, 12, W, 2), *[P(d, GO) for d in ("M50 60 h28 l-28 28 Z", "M206 60 h-28 l28 28 Z")], R(150, 112, 62, 44, GO, 5), hole(180, 126, .9), T(102, 144, "秘", 40, YEL))
add("locked_envelope", shadow(80), R(32, 74, 192, 132, "#efe6cf", 4), P("M32 74 L128 150 L224 74"), P("M108 132 v-14 q0 -20 20 -20 q20 0 20 20 v14", stroke_width=9), R(98, 130, 60, 46, GO, 6), hole(128, 144, .9))
add("zip_wave", shadow(100, 214), P("M20 206 Q48 80 128 84 Q208 88 236 206 Z", "#7da9c8"), P("M20 206 q18 -20 36 0 q18 -20 36 0 q18 -20 36 0 q18 -20 36 0 q18 -20 36 0 q18 -20 36 0", W), L(128, 88, 128, 188, 12, DK), *[L(118 if i % 2 else 128, 98 + i * 10, 128 if i % 2 else 138, 98 + i * 10, 5, YEL) for i in range(9)], R(114, 116, 28, 22, GO, 4), hole(128, 146, .8))
add("seat_box", shadow(84), R(38, 46, 180, 74, "#3f7a6a", 14), R(30, 112, 196, 30, "#4f927f", 9), R(42, 142, 172, 66, BR, 4), hole(128, 164))
add("giant_cuff", shadow(84), P("M40 60 H216 L204 150 H52 Z", W), P("M34 146 H222 V210 H34 Z", "#e6ebf0"), L(34, 162, 222, 162, 3, GY), L(34, 196, 222, 196, 3, GY), C(164, 178, 15, GO), hole(92, 168, .8))
add("shadow_hole", N(E(128, 168, 98, 44, INK, opacity=.75)), C(128, 152, 17, YEL), P("M128 156 L112 198 H144 Z", YEL))
def pn(x, y, t, on=False): return C(x, y, 17, YEL if on else CR) + T(x, y + 8, t, 20)
add("lift_panel", shadow(76), R(52, 18, 152, 200, "#8d96a4", 6), R(64, 30, 128, 34, DK, 3), T(128, 55, "▼ 下", 22, YEL), R(64, 74, 60, 144, "#c9cfd6", 0), R(126, 74, 36, 144, "#c9cfd6", 0), pn(183, 92, "5"), pn(183, 128, "6", True), hole(183, 164, .8))
add("meeting_door", shadow(66), R(60, 26, 136, 192, "#a8734a", 4), R(78, 46, 100, 46, W, 3), T(128, 78, "会議中", 27, RED), C(176, 134, 8, GO), hole(176, 150, .8), T(128, 196, "壱", 34, CR))
add("drain", E(128, 152, 94, 52, "#b9c3ce"), E(128, 152, 70, 37, "#5d7480"), *[L(128 - 62 * math.cos(a), 152 - 32 * math.sin(a), 128 + 62 * math.cos(a), 152 + 32 * math.sin(a), 7, "#dfe6ea") for a in (0, .8, 1.57, 2.35)], C(128, 150, 21, GO), hole(128, 144, .9))
add("patient_umbrella", shadow(60), L(128, 70, 128, 196, 8, BR), P("M128 196 q0 18 -16 18 q-12 0 -12 -12", stroke_width=8), P("M40 122 Q52 46 128 40 Q204 46 216 122 Q186 104 170 122 Q148 104 128 122 Q108 104 86 122 Q70 104 40 122 Z", "#9fc6b0"), eyes(128, 84, 34), G("rotate(-20 176 74)", R(150, 64, 48, 18, "#e8d2b0", 8)), hole(128, 142, .8), P("M96 150 h64", stroke_width=0))
add("book_pot", shadow(70), L(74, 208, 70, 224, 9), L(182, 208, 186, 224, 9), P("M44 130 H212 Q214 212 176 212 H80 Q42 212 44 130 Z", DK), E(128, 130, 84, 20, "#c9a35f"), books((86, 84, 88, "#8c4f5a", -8), (82, 56, 92, BL, 5)), hole(128, 162))
add("blank_frame", shadow(80), R(34, 40, 188, 166, GO, 4), R(54, 60, 148, 126, W, 2), hole(128, 112))
add("key_key", shadow(46), C(128, 72, 46, GO), C(128, 72, 24, W), R(116, 116, 24, 100, GO, 3), R(140, 172, 32, 16, GO, 2), R(140, 196, 24, 16, GO, 2), hole(128, 62, 1.1))
add("odd_key", shadow(40), C(110, 80, 32, "#b9c3ce"), C(110, 80, 14, W), G("rotate(-18 128 150)", R(118, 100, 14, 110, "#b9c3ce", 3), R(132, 160, 26, 12, "#b9c3ce", 2), P("M132 184 h16 v-8 h12 v20 h-28 Z", "#b9c3ce")), T(182, 76, "?", 52, RED))


# ---------------------------------------------------------------- 街の設備、市場、家、迷宮
def drawer(x, y, w, h, c="#c69c6d", o=0): return R(x, y + o, w, h, c, 4) + (P("M%d %d h%d l-8 -%d h-%d Z" % (x, y + o, w, o, w - 16), INK) if o else "") + C(x + w / 2, y + o + h / 2, 7, GO)
add("maze_drawer", shadow(86), R(38, 22, 180, 196, BR, 6), drawer(52, 36, 70, 44), drawer(134, 36, 70, 44), drawer(52, 144, 152, 58), R(52, 90, 152, 46, INK, 2), drawer(44, 96, 168, 46, "#d8b88c", 20), N(E(128, 108, 56, 7, YEL, opacity=.6)))
add("job_rack", shadow(88), L(44, 44, 44, 216, 11, BR), L(212, 44, 212, 216, 11, BR), L(36, 56, 220, 56, 12, BR), G("translate(78 62)", L(0, 0, 0, 128, 12, "#c9cfd6"), L(-20, 92, 20, 92, 11, GO), L(0, 92, 0, 124, 11, BR)), G("translate(128 62)", P("M0 0 V140 q0 14 -14 14", stroke_width=7), P("M-26 96 L0 6 L26 96 Q0 80 -26 96 Z", "#5b74a8")), G("translate(180 62)", P("M-10 0 Q44 70 -10 140", stroke_width=10), P("M-10 0 Q44 70 -10 140", stroke="#a8734a", stroke_width=5), L(-10, 0, -10, 140, 3)))
def counter(c, t, *s): return shadow(96) + "".join(s) + R(26, 134, 204, 80, c, 4) + R(18, 122, 220, 20, W, 5) + T(128, 188, t, 32, W)
add("buy_counter", counter("#8c4f5a", "買取", R(98, 74, 70, 48, "#b9c3ce", 5), R(108, 58, 50, 22, DK, 3), P("M56 122 L64 88 H88 L94 122 Z", GO), C(196, 108, 14, GO)))
add("shop_shelf", counter("#4f7a6a", "売場", *[R(x, y, w, 122 - y, c, 4) for x, y, w, c in ((40, 80, 40, RED), (88, 58, 30, BL), (126, 88, 46, YEL), (182, 66, 32, PU))]))
add("word_counter", counter("#5b6a96", "言葉", *[G("rotate(%d %d 80)" % (r, x), R(x - 25, 54, 50, 54, W, 3), T(x, 94, t, 34, f)) for x, t, r, f in ((66, "赤", -8, RED), (128, "影", 4, INK), (190, "窓", 9, "#4f7fb8"))]))
add("card_table", shadow(92), L(70, 146, 58, 220, 12, BR), L(186, 146, 198, 220, 12, BR), E(128, 134, 104, 38, "#4f7a5e"), E(128, 128, 92, 30, "#6b9a78"), *[G("rotate(%d %d 118)" % (r, x), R(x - 17, 96, 34, 46, W, 3), T(x, 129, t, 26, f)) for x, t, r, f in ((82, "3", -14, RED), (128, "7", 3, "#4f7fb8"), (174, "1", 14, "#b98a1a"))])
add("cloud_case", shadow(88), R(36, 40, 184, 176, "#dfeaf2", 5), R(36, 188, 184, 28, "#8fb4cf", 3), cloud(98, 96, .5), cloud(160, 150, .55), L(56, 60, 84, 60, 5, W), P("M36 128 H220", stroke_width=4))
add("planter", shadow(84), P("M30 116 H226 L212 208 H44 Z", "#b06a4a"), R(22, 100, 212, 24, "#c98a68", 5), N(E(128, 104, 92, 9, "#5a4238")))
add("coin_dish", shadow(66), E(128, 176, 84, 28, "#4f6a8c"), E(128, 168, 66, 18, "#6f8fb8"), *[E(x, y, 19, 11, c) for x, y, c in ((104, 164, GO), (140, 170, "#c9cfd6"), (126, 154, GO), (156, 158, GO))])
add("sleepy_door", shadow(62), G("rotate(-5 128 128)", R(68, 36, 120, 182, "#8d7cc0", 54), R(84, 54, 88, 148, "#a596d4", 40), P("M100 108 q12 10 24 0 M134 108 q12 10 24 0"), E(130, 136, 9, 7, INK), C(166, 154, 7, YEL)), T(204, 58, "Z", 34, "#6f6796"), T(222, 32, "z", 24, "#6f6796"))
def fishy(x, y, c): return G("translate(%d %d)" % (x, y), P("M-15 0 q12 -16 24 0 q-12 16 -24 0 M-15 0 l-9 -9 v18 Z", c, stroke_width=3))
add("fish_shelf", shelf(*[fishy(74 + i * 36, 62 + (i % 2) * 6, c) for i, c in enumerate((BL, PK, YEL, GR))], spines(96, CS), *[fishy(74 + i * 36, 182 - (i % 2) * 8, c) for i, c in enumerate((GR, W, RED, PU))]))
add("sewn_button", shadow(60), C(128, 132, 78, BL), C(128, 132, 58, "#a9c4dc"), *[C(x, y, 9, INK) for x in (110, 146) for y in (114, 150)], P("M110 114 L146 150 M146 114 L110 150", stroke=W, stroke_width=6))


# ---------------------------------------------------------------- 家具
def fu(i, *s): add("furn_%02d" % i, *s)
fu(15, shadow(40), P("M98 212 Q74 170 108 140 V112 H148 V140 Q182 170 158 212 Z", BL), L(128, 112, 118, 60, 5, GR), L(130, 112, 150, 74, 5, GR), C(116, 52, 16, PK), C(116, 52, 6, YEL), C(154, 66, 13, YEL))
fu(16, shadow(50), P("M64 206 q64 -40 128 0 Z", BR), P("M128 190 q-40 -30 0 -54 q40 -22 0 -46", stroke_width=15), P("M128 190 q-40 -30 0 -54 q40 -22 0 -46", stroke="#d9c79a", stroke_width=8), C(128, 66, 32, YEL), N(C(128, 66, 48, YEL, opacity=.3)))
fu(17, shadow(74), R(36, 60, 184, 140, "#3f7a6a", 14), R(54, 76, 148, 100, SK, 10), P("M54 156 q40 -40 78 -10 q30 -26 70 4 v26 H54 Z", GR), L(128, 76, 128, 176))
fu(18, shadow(70), R(56, 92, 144, 120, DK, 5), R(48, 78, 160, 28, "#4a4556", 5), N(R(74, 122, 108, 74, "#0f0d16", 4)), eyes(128, 158, 30, 7))
fu(20, shadow(94), P("M24 196 Q24 120 128 116 Q232 120 232 196 Z", PK), *[P("M128 196 L%d 124" % x, stroke_width=4) for x in (52, 90, 128, 166, 204)], P("M44 124 Q50 40 128 38 Q206 40 212 124 Q128 98 44 124 Z", "#f3cfc8"), E(128, 146, 60, 18, W))
fu(45, shadow(92), *[P("M%d %d l52 %d v150 l-52 %d Z" % (24 + i * 52, 48 + (i % 2) * 14, 14 - (i % 2) * 28, -(14 - (i % 2) * 28)), W) + "".join(R(36 + i * 52, y, 28, 17, CR, 1, stroke_width=3) for y in (76, 104, 132, 160)) for i in range(4)])
fu(46, shadow(60), R(76, 22, 104, 116, "#8c3440", 14), P("M76 40 Q128 4 180 40", stroke=GO, stroke_width=8), R(66, 132, 124, 34, "#a8434f", 9), L(76, 166, 72, 216, 11, GO), L(180, 166, 184, 216, 11, GO), T(128, 92, "上", 44, YEL))
fu(47, L(128, 0, 128, 60, 4), L(128, 60, 64, 96, 4), L(128, 60, 192, 96, 4), P("M34 104 H222 Q216 172 176 178 H80 Q40 172 34 104 Z", GO), R(26, 92, 204, 18, "#f1d68a", 8))
fu(48, shadow(84), R(34, 56, 188, 152, "#e4eef2", 6), N(R(42, 176, 172, 26, "#d8c69a", 2)), fishy(88, 98, RED), fishy(152, 126, BL), fishy(98, 152, YEL), P("M186 176 q-12 -26 0 -48 q12 -20 0 -34", stroke=GR, stroke_width=6))
fu(49, shadow(90), *[R(28 + i * 34, 180 - i * 34, 204 - i * 34, 34, ("#c69c6d", BR)[i % 2], 1) for i in range(5)], P("M44 140 L190 6", stroke=W, stroke_width=6))
fu(50, shadow(66), R(50, 30, 156, 184, "#5b6a7c", 5), R(68, 50, 120, 84, W, 2), P("M68 92 Q128 66 188 92", stroke_width=4), T(128, 84, "苦情", 26), R(80, 146, 96, 14, INK, 2), R(94, 176, 68, 22, YEL, 3))
fu(51, L(60, 22, 196, 22, 11, BR), R(66, 26, 124, 180, W, 2), T(128, 84, "誤", 46), L(98, 66, 158, 86, 6, RED), T(128, 144, "正", 46), T(128, 190, "表", 38), L(54, 206, 202, 206, 13, BR))
fu(52, shelf(spines(36, [CR] * 8), spines(96, [CR] * 3), spines(156, [CR])))
fu(53, shadow(72), R(46, 86, 164, 124, RED, 6), E(128, 88, 46, 15, INK), T(128, 170, "抽選", 46, W), P("M136 88 l30 -48 l24 14 l-32 42 Z", YEL))
fu(54, shadow(70), P("M114 216 Q124 150 116 90 H140 Q132 150 142 216 Z", BR), *[G("translate(%d %d) rotate(%d)" % q, P("M-24 8 q-6 -22 24 -22 q30 0 24 22 l-12 2 q0 -10 -12 -10 q-12 0 -12 10 Z", c, stroke_width=4)) for q, c in (((128, 34, 0), RED), ((76, 58, -24), DK), ((180, 58, 24), DK), ((58, 104, -50), W), ((198, 104, 50), W), ((104, 84, -10), BL), ((158, 92, 14), GR))])
fu(55, shadow(80), R(38, 36, 180, 180, "#cfd6dc", 5), *[R(52, y, 152, 44, "#aeb8c0", 2) for y in (48, 104, 160)], G("translate(128 120)", P("M-22 24 V-10 q0 -22 22 -22 q22 0 22 22 V24", "#e9eef2", opacity=.85)), L(128, 104, 128, 122, 7, PK))
fu(56, shadow(80), R(34, 52, 188, 152, BR, 4), R(50, 68, 156, 120, W, 2), T(128, 118, "異常", 44), T(128, 168, "なし", 44))
fu(57, shadow(70), R(44, 40, 168, 172, "#7a4c3a", 26), C(128, 100, 44, W), L(128, 100, 128, 70, 6), L(128, 100, 150, 108, 6), *[R(70 + i * 24, 156, 20, 20, GO, 4, stroke_width=3) + R(70 + i * 24, 178, 20, 18, "#e9c976", 4, stroke_width=3) for i in range(5)])
fu(58, shadow(56), P("M92 60 q36 -48 72 0", stroke_width=10), R(66, 60, 124, 150, "#2f3358", 12), P("M146 96 q-46 4 -36 48 q10 28 44 20 q-34 -28 -8 -68 Z", YEL), *[C(x, y, 3.5, W, stroke_width=0) for x, y in ((92, 92), (166, 122), (96, 178), (168, 186))])
fu(59, shadow(76), E(128, 142, 82, 58, PK), P("M62 104 l-8 -34 l34 16 Z", PK), L(94, 192, 92, 218, 14), L(162, 192, 164, 218, 14), E(56, 144, 17, 21, "#f3cfc8"), eyes(88, 122, 26, 7), R(118, 82, 42, 9, INK, 3), C(196, 62, 17, "none", stroke_width=4, stroke_dasharray="6 9"))
fu(60, shadow(50), L(128, 130, 128, 218, 15, BR), P("M58 140 V88 Q58 48 100 48 H198 V140 Z", RED), R(74, 86, 54, 12, INK, 3), T(162, 116, "私", 38, W), R(80, 66, 44, 26, W, 2))
fu(61, shadow(88), R(28, 50, 100, 158, "#a9c4dc", 3), R(128, 62, 100, 158, "#a9c4dc", 3), P("M28 130 q50 -40 100 0", stroke=W, stroke_width=8), P("M128 142 q50 -40 100 0", stroke=W, stroke_width=8), P("M128 40 V226", stroke=RED, stroke_width=6, stroke_dasharray="12 12"))
fu(62, shadow(84), L(128, 14, 128, 216, 11, BR), P("M134 24 Q240 90 218 186 H134 Z", W), P("M122 44 Q46 110 44 186 H122 Z", "#d9e0ea"), T(172, 150, "来週", 28, "#5b74a8"), R(70, 206, 116, 14, BR, 4))
fu(63, shadow(70), R(66, 42, 124, 104, "#7f9b6a", 16), P("M54 142 Q128 178 202 142 V188 H54 Z", "#94b07c"), L(70, 188, 66, 218, 12), L(186, 188, 190, 218, 12), P("M100 92 q28 -12 56 0", stroke_width=4))
fu(64, shadow(66), P("M48 34 H116 V214 H48 Z", "#c9b48f"), P("M140 34 H208 V214 H140 Z", "#c9b48f"), N(R(118, 34, 20, 180, YEL, 0, opacity=.8)), *[L(x, y, x + 50, y, 3, "#a8925e") for x in (57, 149) for y in (80, 126, 170)])
fu(65, shadow(66), R(46, 38, 164, 158, BR, 4), R(60, 52, 136, 130, YEL, 2), L(128, 52, 128, 182, 6), L(60, 116, 196, 116, 6), R(36, 194, 184, 18, "#c69c6d", 3), P("M60 52 q26 60 0 130 M196 52 q-26 60 0 130", W))
fu(66, L(76, 26, 180, 26, 13, BR), C(128, 64, 30, "none", stroke_width=9), *[G("rotate(%d 128 74)" % a, L(128, 90, 128, 186, 9, c), R(130, 168, 20, 11, c, 2), C(128, 98, 12, c)) for a, c in ((-34, "#b9c3ce"), (-12, GO), (12, "#b9c3ce"), (34, GO))])
fu(67, shadow(72), R(48, 92, 160, 120, "#6f6796", 5), P("M48 92 L70 62 H186 L208 92 Z", "#8d84b4"), R(114, 62, 28, 150, YEL, 0), C(128, 128, 25, RED), T(128, 138, "済", 28, W))
fu(68, shadow(72), *[P("M%d 120 h48 l-5 86 h-38 Z" % x, W) + E(x + 24, 120, 24, 9, c) for x, c in ((40, W), (104, GY), (168, "#e9eef2"))], P("M98 40 l50 -20 l10 24 l-50 20 Z", BR), L(152, 44, 186, 92, 9, BR))


# ---------------------------------------------------------------- 技の絵
def skill(n, c, *s): add(n, R(8, 8, 240, 240, c, 40), *s)
UM = lambda: G("rotate(24 128 128)", P("M54 128 Q62 60 128 52 Q194 60 202 128 Q182 112 165 128 Q146 112 128 128 Q110 112 91 128 Q74 112 54 128 Z", BL), L(128, 126, 128, 206, 9))
skill("skill_mage_1", "#54638c", *[G("translate(%d %d)" % q, P("M-16 -26 H16 L11 26 H-11 Z", W), E(0, -26, 16, 6, BR)) for q in ((76, 84), (128, 128), (180, 172))], P("M44 116 L88 170 M108 60 L190 126", stroke=YEL, stroke_width=8))
skill("skill_mage_2", "#7a5a50", P("M72 104 H172 L160 208 H84 Z", W), P("M172 122 q42 2 34 36 q-8 24 -42 20", stroke_width=11), E(122, 104, 50, 13, CR), *[P("M%d 80 q-12 -16 0 -30 q12 -12 0 -26" % x, stroke=W, stroke_width=8) for x in (96, 122, 148)])
skill("skill_mage_3", "#5b7a8c", UM(), P("M40 206 q88 -40 176 0", stroke=SK, stroke_width=11), P("M56 226 q72 -28 144 0", stroke=SK, stroke_width=8))
skill("skill_mage_4", "#8c6a4a", P("M40 104 H216 Q210 190 172 194 H84 Q46 190 40 104 Z", GO), R(32, 90, 192, 20, "#f1d68a", 9), *[P("M%d 30 l-8 26 h16 l-8 26" % x, stroke=YEL, stroke_width=8) for x in (84, 128, 172)])
def arw(x, y, r, k=1): return G("translate(%d %d) rotate(%d) scale(%s)" % (x, y, r, k), L(-70, 0, 60, 0, 9, BR), P("M52 -16 L84 0 L52 16 Z", "#dfe6ec"), P("M-70 0 l-18 -16 h20 l14 16 l-14 16 h-20 Z", RED))
skill("skill_archer_1", "#5e7a56", arw(128, 74, 0), arw(128, 128, 0), arw(128, 182, 0))
skill("skill_archer_2", "#6a5a7a", P("M88 150 q-6 -70 44 -76 q50 6 44 76 q-44 26 -88 0 Z", PU), P("M42 190 H214", stroke=W, stroke_width=9), P("M202 112 q24 -40 -10 -66 M192 46 l-10 22 M192 46 l24 6", stroke=YEL, stroke_width=9))
skill("skill_archer_3", "#8c5a50", arw(126, 128, -32, 1.25), P("M54 60 l22 22 M200 196 l-22 -22", stroke=YEL, stroke_width=9), C(196, 80, 24, "none", stroke=W, stroke_width=8))
skill("skill_archer_4", "#4f6a8c", *[arw(x, y, 70, .62) for x, y in ((76, 74), (132, 60), (188, 78), (102, 138), (162, 142))], E(128, 214, 82, 18, "none", stroke=YEL, stroke_width=8))

if __name__ == "__main__":
    want = set(sys.argv[1:])
    for n, svg in A.items():
        if want and n not in want: continue
        cairosvg.svg2png(bytestring=svg.encode(), write_to=str(OUT / (n + ".png")))
    print(len(A))
