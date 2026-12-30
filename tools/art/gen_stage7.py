"""段階7の仮の絵を作る。使い方: assets/fonts の書体を入れてから pip install cairosvg && python3 tools/art/gen_stage7.py [名前…]
敵は「ふつう」と「攻撃の合図」の2枚。合図は、色だけでなく形も変える。"""
import json, math, pathlib, random, sys
src = (pathlib.Path(__file__).parent / "gen_stage456.py").read_text(encoding="utf-8").split("# ---------------------------------------------------------------- 敵")[0]
exec(src.replace("ONLY = set(sys.argv[1:])", "ONLY = set()"))
ROOT = pathlib.Path(__file__).resolve().parents[2]
W, CR, BR, BL, GR, GY, PU, PK = "#fbf7ea", "#f4ead0", "#a8734a", "#7fa5c8", "#7f9b6a", "#b9b6bd", "#a08ac0", "#e8b0a8"
def ear(x, y, k=1.0, c="#e8b89c"): return G("translate(%s %s) scale(%s)" % (x, y, k), P("M0 34 q-34 -6 -30 -44 q4 -36 38 -34 q34 4 28 40 q-4 20 -18 26 q-4 14 -18 12 z", c), P("M-10 -8 q2 -20 20 -18 q16 4 8 20 q-8 8 -14 14"))
def mv(x, y, *s): return G("translate(%s %s)" % (x, y), *s)
def rot(a, *s, x=128, y=128): return G("rotate(%s %s %s)" % (a, x, y), *s)
def sc(k, *s, x=128, y=200): return G("translate(%s %s) scale(%s) translate(%s %s)" % (x, y, k, -x, -y), *s)


# ---------------------------------------------------------------- ほかの敵48種類と、新しい主な敵4種類
@lambda f: two("en_parlor_03", f)
def _(s):
    t = "".join(L(x, y, x + dx * (1 if s else .4), y - (34 if s else 12), 8, YEL) for x, y, dx in ((60, 120, -26), (196, 120, 26), (60, 186, -26), (196, 186, 26)))
    return shadow() + t + P("M54 116 Q128 92 202 116 Q222 152 202 190 Q128 212 54 190 Q34 152 54 116 Z", "#b0525a") + C(128, 152, 9, YEL) + eyes(128, 132, 44) + P("M104 186 q24 14 48 0")
@lambda f: two("en_parlor_04", f)
def _(s):
    a = lambda c: P("M-30 60 Q-40 -10 -20 -40 Q0 -62 20 -40 Q40 -10 30 60 Q0 78 -30 60 Z", c) + P("M-34 8 Q0 -26 34 8 L30 60 Q0 40 -30 60 Z", "#8c4f6a") + C(0, 20, 7, YEL)
    return shadow() + (mv(92, 146, a("#d9b0b8")) + mv(164, 146, a("#d9b0b8")) if s else mv(84, 156, G("rotate(-18)", a("#d9b0b8"))) + mv(172, 132, G("rotate(14)", a("#d9b0b8"))))
@lambda f: two("en_parlor_05", f)
def _(s):
    fl = "".join(L(128, 126, x, y, 6, GR) + C(x, y, 19, "#d9626a" if s else PK) + C(x, y, 7, YEL) for x, y in (((66, 96), (74, 58), (60, 128)) if s else ((92, 62), (128, 44), (166, 62))))
    return shadow(52) + fl + P("M90 126 H166 Q196 170 158 218 H98 Q60 170 90 126 Z", BL) + eyes(128, 172) + "".join(P("M%d 116 q-10 -12 0 -24 q10 -10 0 -22" % x, stroke_width=4, stroke=W) for x in (104, 152))
@lambda f: two("en_parlor_06", f)
def _(s):
    h = 74 if s else 38
    return shadow(92) + P("M22 212 Q60 %d 128 %d Q196 %d 234 212 Z" % (212 - h, 200 - h, 212 - h), "#8c3f4a") + "".join(P("M%d 206 q12 -%d 24 0" % (x, h // 2 + 6), stroke=YEL, stroke_width=4) for x in (52, 92, 132, 172)) + (eyes(128, 186 - h // 2, 40) if s else "")
@lambda f: two("en_seabed_03", f)
def _(s):
    pole = L(40, 60, 220, 96, 11, "#c9a35f") if s else L(196, 30, 196, 220, 11, "#c9a35f")
    return shadow() + legs(96, 140) + R(82, 110, 74, 88, BL, 16) + C(118, 88, 28, W) + eyes(118, 86, 22, 6) + pole + P("M44 96 Q80 84 104 96 L98 206 Q70 190 40 206 Z", W)
@lambda f: two("en_seabed_04", f)
def _(s):
    lid = P("M64 66 L30 18 H150 L190 66 Z", W) if s else R(58, 58, 140, 18, W, 6)
    return shadow() + legs(92, 164, 206, 14) + lid + R(56, 70, 144, 140, "#dfe6ea", 14) + C(128, 146, 44, YEL if s else "#5b7f96") + "".join(P("M128 146 q%d %d %d %d" % q, stroke=W) for q in ((22, -30, 36, -8), (-22, 30, -36, 8), (30, 22, 8, 36), (-30, -22, -8, -36))) + C(172, 90, 7, RED)
@lambda f: two("en_seabed_05", f)
def _(s):
    foot = lambda x, y, r: G("translate(%d %d) rotate(%d)" % (x, y, r), E(0, 6, 15, 26, "#6fa6c4"), *[C(-14 + i * 8, -24 - (4 - abs(i - 2)), 5, "#6fa6c4") for i in range(5)])
    if s: return foot(98, 206, 0) + foot(158, 206, 0) + P("M84 196 Q90 90 70 50 Q104 66 128 28 Q152 66 186 50 Q166 90 172 196 Z", "#a9d4ea", opacity=.9) + eyes(128, 120)
    return foot(76, 206, -14) + foot(118, 172, 10) + foot(150, 210, -8) + foot(194, 170, 12)
@lambda f: two("en_seabed_06", f)
def _(s):
    c = "#e4a0a6" if s else "#d6eaf2"
    return shadow(56) + C(128, 142, 66, c, opacity=.92) + P("M92 110 q14 -24 40 -26", stroke=W, stroke_width=9) + eyes(128, 142, 40, 9) + (L(106, 176, 150, 176) if s else P("M108 172 q20 16 40 0")) + C(196, 84, 14, c) + C(60, 92, 10, c)
@lambda f: two("en_ceiling_03", f)
def _(s):
    can = G("rotate(%d 176 150)" % (-52 if s else 0), R(150, 130, 52, 46, BL, 8), P("M202 146 l34 -22 v14 l-34 24 Z", BL), P("M150 138 q-28 8 0 30"))
    return shadow(48) + G("rotate(180 128 128)", legs(108, 142, 190, 30) + R(88, 104, 74, 94, GR, 14) + C(125, 82, 26, CR) + P("M88 74 Q125 22 162 74 Z", "#d8b86a")) + can
@lambda f: two("en_ceiling_04", f)
def _(s):
    bl = "".join(G("rotate(%d 128 128)" % a, R(118, 20, 20, 84, (YEL if s else BR), 9)) for a in ((0, 72, 144, 216, 288)))
    return shadow() + bl + C(128, 128, 30, "#d6b25e") + eyes(128, 126, 24, 7) + (N(C(128, 128, 104, YEL, opacity=.2)) if s else "")
@lambda f: two("en_ceiling_05", f)
def _(s):
    y = 70 if s else 96
    return shadow() + legs(100, 156, 200, 20) + P("M52 %d H204 L184 208 H72 Z" % 84, "#9fb4c0") + E(128, y + (6 if s else 0), 74, 16, "#5e93b8") + P("M56 84 Q128 6 200 84", stroke_width=7) + eyes(128, 144, 36) + (P("M50 80 q-14 18 -4 40 M206 80 q14 18 4 40", stroke="#5e93b8", stroke_width=10) if s else "")
@lambda f: two("en_ceiling_06", f)
def _(s):
    pin = lambda x, y, c: mv(x, y, P("M-5 40 L0 96 L5 40 Z", GY), E(0, 34, 26, 12, c), R(-14, -8, 28, 40, c, 6), E(0, -10, 24, 11, c))
    return shadow(74) + ("".join(N(E(x, 214, 18, 7, INK, opacity=.6)) for x in (70, 128, 186)) if s else "") + pin(70, 110 - (30 if s else 0), RED) + pin(186, 110 - (30 if s else 0), "#5b84b8") + pin(128, 122 - (30 if s else 0), YEL) + eyes(128, 130 - (30 if s else 0), 14, 5)
@lambda f: two("en_valley_03", f)
def _(s):
    arm = L(98, 128, 40, 116, 20, "#6b7a8c") if s else L(98, 128, 92, 170, 20, "#6b7a8c")
    return shadow() + legs(108, 150) + R(80, 92, 98, 112, "#6b7a8c", 22) + C(130, 72, 32, "#5a463c") + arm + G("rotate(8 190 128)", R(164, 104, 52, 40, CR), L(190, 104, 190, 144, 4)) + L(166, 128, 178, 132, 16, "#6b7a8c")
@lambda f: two("en_valley_04", f)
def _(s):
    return shadow(60) + legs(98, 158, 196, 22) + P("M52 112 H192 L212 134 V200 H52 Z", CR) + "".join(L(70, y, 178, y, 4, "#8a7f6a") for y in (166, 180)) + eyes(120, 142) + T(128, 100 if s else 108, "※", 74 if s else 40, RED if s else INK)
@lambda f: two("en_valley_05", f)
def _(s):
    return shadow(56) + "".join(G("rotate(%d 128 160)" % a, R(70, 74, 112, 130, CR, 4)) for a in ((-22, 0, 20) if s else (-8, 4, 0))) + R(84, 88, 88, 34, RED if s else "#c9bfa6") + T(128, 114, "7日", 26, W) + eyes(128, 146) + "".join(L(92, y, 164, y, 4, "#8a7f6a") for y in (172, 186))
@lambda f: two("en_valley_06", f)
def _(s):
    b = P("M50 196 Q48 120 90 104 H166 Q208 120 206 196 Z", "#5e6570") + C(128, 82, 26, "#7a828e") + eyes(128, 152, 44) + L(106, 176, 150, 176, 6)
    return shadow(88) + (rot(-9, b, x=206, y=196) if s else b) + R(44, 202, 168, 12, CR)
@lambda f: two("en_receiver_03", f)
def _(s):
    return shadow() + R(66, 30, 124, 186, "#7a2f36", 8) + R(80, 62, 96, 128, YEL if s else "#5d7480", 4) + T(128, 54, "電話", 18, W) + L(128, 62, 128, 190, 4) + P("M104 110 q24 -26 48 0", stroke_width=12) + eyes(128, 138, 30) + (P("M190 40 L236 70 V206 L190 206 Z", "#98414a") if s else "")
@lambda f: two("en_receiver_04", f)
def _(s):
    if s: return shadow() + E(128, 140, 92, 44, "none", stroke="#3a3f4c", stroke_width=18) + E(128, 140, 92, 44, "none", stroke="#8fd0b0", stroke_width=5) + eyes(128, 98)
    return shadow() + "".join(E(70 + i * 24, 140 + 14 * math.sin(i), 22, 36, "none", stroke="#3a3f4c", stroke_width=9) for i in range(6)) + eyes(128, 106)
@lambda f: two("en_receiver_05", f)
def _(s):
    g = P("M40 214 Q128 176 216 214 Z", "#6d5b4a")
    c = P("M128 204 q-26 -18 0 -36 q26 -18 0 -36 q-20 -14 0 -26", stroke_width=9)
    return shadow(80) + c + (P("M70 96 q58 -58 116 0 q8 24 -14 26 q-20 0 -22 -16 h-44 q-2 16 -22 16 q-22 -2 -14 -26", "#3a3543") if s else "") + g
@lambda f: two("en_receiver_06", f)
def _(s):
    gl = YEL if s else "#c9bfa6"
    return shadow(56) + C(52, 60, 15, gl) + C(204, 60, 15, gl) + (L(52, 60, 204, 60, 6, YEL) if s else P("M52 60 Q128 120 204 60")) + P("M92 212 V150 q-26 -18 -18 -34 q10 -10 26 12 V88 q12 -14 22 0 V80 q12 -14 22 0 V90 q12 -10 20 2 V104 q10 -6 16 4 V160 q0 32 -16 52 Z", W) + R(88, 196, 80, 24, "#46506a", 6)
@lambda f: two("en_ear_03", f)
def _(s):
    p = lambda x, r: G("translate(%d 160) rotate(%d)" % (x, r), P("M-26 40 V-10 Q-26 -44 0 -44 Q26 -44 26 -10 V40 Z", "#f0a45a"), E(0, 40, 26, 9, "#d9853f"), eyes(0, -6, 20, 6))
    return shadow() + (p(84, 90) + p(172, -90) if s else p(84, -10) + p(172, 12))
@lambda f: two("en_ear_04", f)
def _(s):
    r = 74 if s else 52
    return shadow(40) + L(128, 118, 128, 214, 7, GR) + "".join(L(128, 104, 128 + r * math.cos(a), 104 + r * math.sin(a), 4, GY) + C(128 + r * math.cos(a), 104 + r * math.sin(a), 9 if s else 6, W) for a in [i * math.pi / 7 for i in range(14)]) + C(128, 104, 28, W) + eyes(128, 102, 20, 6)
@lambda f: two("en_ear_05", f)
def _(s):
    cup = G("translate(%d 134) scale(%s)" % ((70, 1.5) if s else (176, 1)), P("M-22 -26 L-30 26 H30 L22 -26 Z", "#a9cfe0"), E(0, 26, 30, 9, "#cfe6f0"))
    return shadow() + legs(100, 160, 206, 14) + R(62, 44, 134, 166, "#d9cbb2", 4) + "".join(L(62, y, 196, y, 3, "#a8967a") for y in (84, 126, 168)) + "".join(L(x, y, x, y + 42, 3, "#a8967a") for x, y in ((106, 44), (150, 84), (106, 126), (150, 168))) + ear(150, 92, .9) + cup
@lambda f: two("en_ear_06", f)
def _(s):
    if s: return shadow(56) + P("M42 130 Q90 70 128 92 Q166 70 214 130 Q176 206 128 206 Q80 206 42 130 Z", "#c9525c") + E(128, 142, 52, 34, INK) + "".join(P("M%d 40 q-14 14 0 30" % x, stroke=W, stroke_width=6) for x in (96, 128, 160))
    return shadow(56) + legs(104, 152, 176, 40) + P("M42 134 Q90 88 128 108 Q166 88 214 134 Q176 184 128 184 Q80 184 42 134 Z", "#c9525c") + P("M46 134 Q128 156 210 134")
@lambda f: two("en_sleep_03", f)
def _(s):
    h = L(128, 60, 128, 14, 9, RED) + L(128, 60, 144, 22, 9, RED) if s else L(128, 60, 96, 34, 9, RED) + L(128, 60, 154, 36, 9, RED)
    return shadow(50) + L(112, 196, 108, 220, 7, "#d99a3e") + L(146, 196, 150, 220, 7, "#d99a3e") + h + C(128, 104, 42, CR) + "".join(C(128 + 32 * math.sin(i * math.pi / 6), 104 - 32 * math.cos(i * math.pi / 6), 2.5, INK) for i in range(12)) + P("M66 150 Q128 110 192 150 Q190 204 128 204 Q66 204 66 150 Z", W) + P("M170 100 l30 8 l-30 12 Z", "#e0a040") + eyes(134, 98, 26, 7)
@lambda f: two("en_sleep_04", f)
def _(s):
    return shadow() + legs(96, 160, 176, 40) + "".join(C(x, y, 30, W) for x, y in ((82, 130), (112, 108), (150, 108), (178, 132), (150, 156), (106, 156), (130, 132))) + E(62, 128, 20, 26, "#4a4252") + eyes(60, 124, 16, 6) + T(136, 150, "次" if s else "百", 58 if s else 36, RED if s else INK)
@lambda f: two("en_sleep_05", f)
def _(s):
    if s: return N(R(40, 196, 176, 30, INK, opacity=.4)) + P("M30 60 Q128 20 226 60 L210 160 Q128 128 46 160 Z", "#8d7cc0") + P("M30 60 Q128 20 226 60 L222 84 Q128 46 34 84 Z", W)
    return shadow(88) + R(40, 132, 176, 78, "#8d7cc0", 22) + R(40, 132, 176, 26, W, 13) + eyes(128, 178, 40) + P("M80 196 h96", stroke=PU)
@lambda f: two("en_sleep_06", f)
def _(s):
    k = 130 if s else 66
    return shadow(60) + "".join(P("M%d 214 Q%d %d %d %d" % (90 + i * 13, 90 + i * 13, 214 - k, 60 + i * 24, 214 - k - (10 if i % 2 else -6)), stroke_width=13) + P("M%d 214 Q%d %d %d %d" % (90 + i * 13, 90 + i * 13, 214 - k, 60 + i * 24, 214 - k - (10 if i % 2 else -6)), stroke="#6d4a34", stroke_width=6) for i in range(7)) + E(128, 214, 62, 14, "#8f9f6a")
@lambda f: two("en_mail_03", f)
def _(s):
    y = 158 if s else 128
    return shadow() + "".join(L(x, 170, x, 218, 13) for x in (92, 116, 160, 184)) + R(80, 118, 118, 66, "#a86a48", 24) + P("M196 130 q30 -14 22 -44", stroke_width=11) + C(76, 108, 34, "#a86a48") + P("M52 92 l-8 -40 l32 18 Z", "#8a5238") + eyes(74, 100, 22, 7) + mv(54, y, R(-34, -20, 74, 46, W, 4), P("M-34 -20 L3 8 L40 -20"), C(24, 14, 8, RED))
@lambda f: two("en_mail_04", f)
def _(s):
    return shadow(48) + rot(-8 if s else 4, R(66, 46, 124, 158, W, 4) + T(128, 82, "不在票", 28) + "".join(L(84, y, 172, y, 3, GY) for y in (100, 116)) + eyes(128, 138) + T(128, 184, "ご不在", 24) + (C(128, 176, 40, "none", stroke=RED, stroke_width=8) if s else "")) + L(108, 206, 104, 222, 9) + L(148, 206, 152, 222, 9)
@lambda f: two("en_mail_05", f)
def _(s):
    y = 0 if s else 36
    return shadow(80) + mv(0, y, P("M62 142 Q60 74 128 70 Q196 74 194 142 Z", "#3f5678"), R(56, 138, 144, 22, "#2c3e58", 6), P("M44 164 Q128 192 212 164 L196 186 Q128 206 60 186 Z", INK), C(128, 114, 15, YEL if s else "#b89a50")) + (N(C(128, 114, 32, YEL, opacity=.4)) if s else "") + "".join(G("rotate(%d %d 212)" % (r, x), R(x - 28, 198, 56, 30, W, 3)) for x, r in ((60, -9), (128, 5), (196, 10)))
@lambda f: two("en_mail_06", f)
def _(s):
    return shadow(80) + P("M34 206 Q40 130 84 112 Q100 66 140 84 Q190 84 194 134 Q228 150 222 206 Q128 226 34 206 Z", "#e6e2c8" if not s else "#fffbe0") + eyes(128, 146, 44) + P("M112 176 q16 10 32 0") + (P("M74 134 q8 -24 30 -28 M160 104 q18 6 20 24", stroke=YEL, stroke_width=9) if s else P("M80 140 q6 -16 22 -20", stroke=W, stroke_width=8))
@lambda f: two("en_sewn_03", f)
def _(s):
    d = "".join(C(84 + (j % 2) * 11 + i * 22, 78 + j * 17, 5, YEL if s else "#8d96a4") for i in range(5) for j in range(4))
    b = P("M62 160 Q62 40 128 38 Q194 40 194 160 Z", "#c2cad4") + d + R(56, 154, 144, 18, "#8d96a4", 6)
    return shadow() + legs(104, 152, 196, 24) + R(92, 168, 72, 36, "#6a5f7c", 8) + (rot(-24, b) if s else b) + ("" if s else eyes(128, 184, 30, 7))
@lambda f: two("en_sewn_04", f)
def _(s):
    n = lambda x, k, c: L(x, 92, x, 212, 5, "#7d8694") + C(x, 84, k, c)
    return shadow(66) + n(76, 18, "#5b84b8") + n(180, 18, GR) + n(128, 38 if s else 18, RED) + eyes(128, 82, 18, 5)
@lambda f: two("en_sewn_05", f)
def _(s):
    k = 60 if s else 8
    return shadow(90) + P("M24 208 Q128 190 232 208 L226 224 Q128 208 30 224 Z", "#5b7f9e") + P("M30 196 Q128 %d 226 196" % (196 - k * 2), stroke_width=14) + P("M30 196 Q128 %d 226 196" % (196 - k * 2), stroke=RED, stroke_width=7) + (eyes(128, 126) if s else "")
@lambda f: two("en_sewn_06", f)
def _(s):
    dash = dict(stroke_dasharray="12 9", stroke=RED if s else "#8a7f6a", stroke_width=6 if s else 4)
    return shadow(40) + legs(110, 146) + P("M88 96 H168 L180 200 H76 Z", "#e2cfa0") + C(128, 66, 28, "#e2cfa0") + (L(88, 106, 34, 70, 16, "#e2cfa0") + L(168, 106, 222, 70, 16, "#e2cfa0") if s else L(88, 106, 60, 160, 16, "#e2cfa0") + L(168, 106, 196, 160, 16, "#e2cfa0")) + P("M98 106 H158 L168 190 H88 Z", **dash) + eyes(128, 64, 22, 6)
@lambda f: two("en_desert_03", f)
def _(s):
    c = C(128, 78, 26, RED) + L(110, 60, 146, 96, 8, W) + L(146, 60, 110, 96, 8, W) if s else C(128, 78, 26, "#4f8fd0") + C(128, 78, 12, "none", stroke=W, stroke_width=6)
    return shadow() + legs(66, 190, 200, 22) + R(38, 104, 50, 104, "#cfd6da", 8) + R(168, 104, 50, 104, "#cfd6da", 8) + R(62, 46, 132, 64, "#6d7b86", 10) + c + (R(88, 134, 38, 50, RED, 4) + R(130, 134, 38, 50, RED, 4) if s else "")
@lambda f: two("en_desert_04", f)
def _(s):
    y = -46 if s else 0
    return N(E(128, 220, 80 if s else 60, 14, INK, opacity=.5 if s else .22)) + mv(0, y, R(52, 112, 152, 100, "#a06a3e", 10), P("M96 112 V92 Q96 82 106 82 H150 Q160 82 160 92 V112", stroke_width=10), R(52, 142, 152, 14, "#7a4c2a", 2), C(86, 180, 5, INK), eyes(128, 178, 40), P("M196 116 l22 14 l-12 26 Z", W))
@lambda f: two("en_desert_05", f)
def _(s):
    sh = lambda x, y, r: G("translate(%d %d) rotate(%d)" % (x, y, r), P("M-46 10 Q-40 -34 -12 -36 L6 -14 Q40 -10 52 10 V22 H-46 Z", "#5a3b34"), L(-46, 22, 52, 22, 8), P("M-8 -20 l16 -8 M2 -10 l14 -8", stroke=W))
    return shadow() + (sh(104, 184, 0) + sh(156, 146, 0) + T(66, 82, "♪", 60, RED) if s else sh(84, 188, -16) + sh(166, 160, 18))
@lambda f: two("en_desert_06", f)
def _(s):
    return shadow(56) + legs(108, 148, 196, 24) + P("M58 104 L150 58 V198 L58 156 Z", "#d6dbe0") + R(38, 108, 26, 44, "#6d7b86", 6) + eyes(110, 124, 26) + (T(200, 116, "次", 44, RED) + T(200, 166, "は", 44, RED) if s else "".join(P("M%d %d q12 26 0 52" % (166 + i * 16, 104 - i * 6), stroke_width=5) for i in range(2)))
@lambda f: two("en_inside_out_01", f)
def _(s):
    t = T(128, 158, "お帰りください" if s else "いらっしゃいませ", 21 if s else 18, W)
    return shadow(96) + "".join(L(x, 194, x, 210, 5) for x in range(36, 226, 16)) + P("M30 122 L226 122 L238 196 L18 196 Z", "#a03c3c" if s else "#5c7a50") + t + eyes(128, 178, 50, 6) + (P("M18 196 q-10 -40 18 -52", stroke_width=9) if s else "")
@lambda f: two("en_inside_out_02", f)
def _(s):
    win = "#2c2a3a" if s else YEL
    return shadow(92) + L(72, 196, 60, 222, 15) + L(184, 196, 196, 222, 15) + R(46, 98, 164, 104, CR, 4) + P("M26 104 L128 30 L230 104 Z", "#a8504a") + R(66, 118, 38, 34, win) + R(152, 118, 38, 34, win) + R(110, 134, 36, 68, "#7a5238") + C(138, 170, 4, YEL) + R(168, 44, 22, 36, "#8a6a5a")
@lambda f: two("en_inside_out_03", f)
def _(s):
    return shadow(56) + legs(104, 152, 186, 34) + R(40, 88, 176, 102, "#c69a62", 8) + R(54, 102, 148, 74, "#ecd9b0", 4) + T(92, 158 if s else 152, "山", 60 if s else 38, INK) + T(156, 152, "田", 38, INK) + eyes(128, 116, 60, 6)
@lambda f: two("en_inside_out_04", f)
def _(s):
    k = 9 if s else 0
    return shadow(48) + legs(104, 152, 186, 34) + R(82, 56, 92, 136, "#dfe3e6", 16) + C(128, 104, 30, "#8d96a4") + C(128, 104, 22 - k, RED if s else W) + L(104, 164, 152, 164, 5) + L(104, 174, 152, 174, 5) + eyes(128, 146, 34, 6) + (P("M60 78 q-18 22 0 48 M196 78 q18 22 0 48", stroke=RED, stroke_width=7) if s else "")
@lambda f: two("en_inside_out_05", f)
def _(s):
    fl = lambda x, y: C(x, y, 8, PK) + C(x, y, 3, YEL)
    return shadow(60) + (P("M78 210 V70 Q78 26 124 30 Q176 36 156 86 Q144 104 128 92", W) if s else P("M78 210 V48 H178 V210 Z", "#9fb89a")) + P("M78 210 V92 H178 V210 Q128 196 78 210 Z", "#9fb89a") + "".join(fl(x, y) for x, y in ((98, 116), (158, 116), (98, 186), (158, 186), (128, 112))) + eyes(128, 150, 36)
@lambda f: two("en_inside_out_06", f)
def _(s):
    return shadow(56) + R(66, 78, 124, 136, "#b08a4a", 16) + (C(128, 142, 56, "none", stroke=YEL, stroke_width=11) if s else "") + P("M128 104 a26 26 0 0 1 16 46 L156 194 H100 L112 150 A26 26 0 0 1 128 104 Z", INK) + E(128, 130, 17, 13, W) + C(128, 130, 7, "#4f7f63")
@lambda f: two("en_iron_01", f)
def _(s):
    st_ = "".join(C(200 + i * 14, 84 - i * 16, 12 - i, W) for i in range(3))
    f = "".join(P("M30 %d q-14 %d -26 0" % (y, d), stroke_width=4) for y, d in ((186, 8), (200, 10))) if s else ""
    return shadow(92) + st_ + P("M24 190 Q60 116 150 112 H206 V190 Z", BL if not s else "#e08a70") + R(18, 188, 194, 18, "#c9cfd6", 6) + P("M96 122 Q100 62 156 62 H204 V84 H160 Q128 84 128 116", INK) + eyes(118, 154, 34) + f
@lambda f: two("en_iron_02", f)
def _(s):
    arm = L(82, 112, 38, 74, 26, W) + L(174, 112, 220, 74, 26, W) if s else L(82, 112, 54, 176, 26, W) + L(174, 112, 202, 176, 26, W)
    return shadow(60) + arm + P("M80 84 L112 72 L128 92 L144 72 L176 84 V206 Q128 218 80 206 Z", W) + P("M112 72 L128 112 L144 72", "#dfe6ea") + "".join(C(128, y, 4, INK) for y in (128, 152, 176)) + (P("M20 66 l28 16 M208 82 l28 -16", stroke=RED, stroke_width=7) if s else "")
@lambda f: two("en_iron_03", f)
def _(s):
    b = P("M128 70 L40 132 H216 Z", "none", stroke_width=15) + P("M128 70 L40 132 H216 Z", "none", stroke="#c9a35f", stroke_width=7) + P("M128 72 V48 q0 -20 18 -20 q18 0 16 18", stroke_width=9) + P("M150 34 l28 6 l-26 10 Z", "#e0a040")
    return shadow(50) + (rot(160, b, x=128, y=110) + N(P("M128 196 L76 226 H180 Z", INK, opacity=.5)) if s else b + P("M70 132 l-20 34 M186 132 l20 34", stroke_width=6)) + eyes(128, 112, 26, 7)
@lambda f: two("en_iron_04", f)
def _(s):
    b = lambda x, shut: C(x, 140, 44, W) + C(x, 140, 34, "none", stroke=GY, stroke_width=4) + (L(x - 22, 140, x + 22, 140, 8) if shut else "".join(C(x + a, 140 + c, 6, INK) for a in (-9, 9) for c in (-9, 9)))
    return shadow() + legs(80, 176, 180, 40) + b(80, s) + b(176, False)
@lambda f: two("en_iron_05", f)
def _(s):
    sh = lambda x, y, c, up: mv(x, y, L(-30, -26, -52, -64 if up else 16, 18, c), L(30, -26, 52, -26 if up else 16, 18, c), P("M-34 -44 L-12 -52 L0 -38 L12 -52 L34 -44 V50 H-34 Z", c))
    return shadow() + sh(164, 126, "#d9e4ec", False) + sh(100, 156, "#bcd0e0", s) + eyes(100, 152, 24, 7)
@lambda f: two("en_iron_06", f)
def _(s):
    k = 1.0 if s else .62
    return G("translate(128 190) scale(%s %s)" % (k, k * .55), P("M-96 6 Q-106 -44 -52 -50 Q-20 -82 22 -54 Q84 -66 94 -14 Q112 34 50 44 Q0 74 -44 44 Q-92 48 -96 6 Z", "#8a5a6a")) + (eyes(128, 176, 40, 9) if s else P("M66 206 Q128 176 190 206", stroke=W, stroke_width=11))


# ---------------------------------------------------------------- 2つの場所
def ground(name, base, draw, seed, size=512):
    random.seed(seed)
    A[name] = '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d"><rect width="%d" height="%d" fill="%s"/><g stroke-linecap="round" stroke-linejoin="round">%s</g></svg>' % (size, size, size, size, size, size, base, draw())
def sp(n, f, m=56): return "".join(f(random.uniform(m, 512 - m), random.uniform(m, 512 - m)) for _ in range(n))
wr = lambda c, w=4: lambda x, y: P("M%.0f %.0f q22 -12 44 0 q18 8 34 -4" % (x - 30, y), stroke=c, stroke_width=w)
ground("ground_iron_1", "#eef0f2", lambda: sp(12, wr("#d5dbe2")) + sp(5, lambda x, y: C(round(x), round(y), 7, "#dfe4ea", stroke="#c6ced8", stroke_width=3)), 71)
ground("ground_iron_2", "#e6eaee", lambda: "".join(L(0, y, 512, y, 3, "#d5dbe2") for y in range(32, 512, 64)) + sp(6, wr("#cbd3dc", 5)), 72)
ground("ground_inside_1", "#c9b48f", lambda: "".join(R(x, y, 126, 62, "#c2ab84", 2, stroke="#ad9670", stroke_width=3) for y in range(0, 512, 64) for x in range(-(64 if (y // 64) % 2 else 0), 512, 128)), 73)
ground("ground_inside_2", "#7f8288", lambda: "".join(R(x, 248, 64, 14, "#e9e3d3", 2) for x in range(24, 512, 128)) + sp(8, lambda x, y: C(round(x), round(y), 4, "#73767c")), 74)
ground("ground_hole", "#d9d4c8", lambda: "", 75)
add("shirt_drift", shadow(108), P("M16 206 Q34 124 84 132 Q112 74 152 112 Q206 96 240 206 Z", "#f7f9fb"), P("M62 170 q20 -20 42 0 M130 140 q22 -16 44 4 M96 200 q24 -14 50 0", stroke="#b9c3ce"), P("M150 112 l10 34 l18 -26", stroke="#b9c3ce"), C(120, 176, 5, "#b9c3ce"))
add("ironing_board", shadow(92), L(84, 128, 172, 214, 9, "#8d96a4"), L(172, 128, 84, 214, 9, "#8d96a4"), P("M20 114 Q30 98 70 98 H224 Q236 98 236 114 Q236 128 224 128 H60 Q26 128 20 114 Z", "#9db8cf"), P("M150 98 q2 -34 40 -34 h14 v34 Z", BL))
add("giant_pocket", shadow(100), P("M34 70 H222 V160 Q222 214 128 226 Q34 214 34 160 Z", "#7d94b4"), P("M34 70 H222 V96 H34 Z", "#93a9c6"), P("M48 110 V160 Q52 202 128 210 Q204 202 208 160 V110", stroke=W, stroke_width=4, stroke_dasharray="12 10"), C(128, 84, 8, W))
add("clothes_rack", shadow(92), L(40, 40, 40, 216, 9, BR), L(216, 40, 216, 216, 9, BR), L(30, 44, 226, 44, 11, BR), *[mv(x, 0, P("M0 44 v14 M-26 74 L0 58 L26 74 V%d H-26 Z" % h, c)) for x, h, c in ((74, 160, W), (128, 176, "#dfe6ea"), (182, 150, W))])
add("street_kitchen", shadow(96), R(32, 116, 192, 96, "#d9d2c2", 6), R(32, 104, 192, 18, "#9a938a", 4), P("M70 104 V62 H138 V104 Z", "#8d96a4"), L(60, 72, 148, 72, 8), L(104, 62, 104, 14, 6), P("M104 14 l28 14 l-28 14 l-26 -14 Z", YEL), R(156, 78, 40, 26, "#5b7f96", 4), R(50, 134, 66, 60, "#c4bba8"), R(140, 134, 66, 60, "#c4bba8"))
add("indoor_lamp", shadow(44), L(128, 86, 128, 214, 11, "#5a6470"), P("M88 90 L104 36 H152 L168 90 Z", "#f0dca0"), E(128, 214, 34, 10, "#5a6470"), C(128, 96, 12, YEL))
add("wall_inside", shadow(96), R(26, 52, 204, 160, "#a9bda4", 2), *[C(x, y, 9, PK) + C(x, y, 3, YEL) for x in (58, 104, 150, 196) for y in (84, 126, 168)], R(26, 194, 204, 18, "#7a5a42", 2), R(100, 76, 56, 68, "#cfe0ea", 2), L(128, 76, 128, 144, 4), L(100, 110, 156, 110, 4))
add("front_door", shadow(66), R(66, 26, 124, 190, "#7a5238", 4), R(80, 40, 96, 162, "#a06a3e", 4), R(94, 56, 30, 54, "#c69a62"), R(132, 56, 30, 54, "#c69a62"), R(94, 126, 68, 58, "#c69a62"), C(166, 122, 6, YEL), R(196, 90, 26, 34, W, 3), T(209, 114, "家", 18))
add("last_point", shadow(40), P("M128 34 L150 100 L216 128 L150 156 L128 222 L106 156 L40 128 L106 100 Z", "#ffe7a8"), C(128, 128, 20, W))


# ---------------------------------------------------------------- 魚と採集物(名前と順番から、形と色を決める)
FC = {"parlor": "#c96a5e", "seabed": "#e0c07a", "ceiling": "#e9dcb8", "valley": "#c99b63", "receiver": "#5f9a7c", "ear": "#e0a798", "sleep": "#a99ad0", "mail": "#8fb0ca", "sewn": "#6f8fb8", "desert": "#d9a05a", "inside_out": "#a9bda4", "iron": "#cfdae4", "upstairs_sea": "#6fb0c4", "blank": "#d8d5cf"}
BODY = {"flat": "M40 128 Q92 60 170 92 Q206 112 214 128 Q206 144 170 164 Q92 196 40 128 Z", "slim": "M34 128 Q90 98 170 108 Q208 118 220 128 Q208 138 170 148 Q90 158 34 128 Z", "round": "M52 128 Q60 58 130 58 Q200 62 206 128 Q200 194 130 198 Q60 198 52 128 Z", "eel": "M24 150 Q60 90 104 128 Q150 170 196 116 Q214 98 232 112 Q226 140 200 150 Q150 200 100 156 Q60 122 40 168 Z"}
KIND = [("ウナギ", "eel"), ("アナゴ", "eel"), ("ウツボ", "eel"), ("ヒラメ", "flat"), ("カレイ", "flat"), ("エイ", "flat"), ("マンボウ", "round"), ("フグ", "round"), ("アンコウ", "round"), ("クジラ", "round"), ("ダイ", "round"), ("カニ", "round")]
MARK = {"ネクタイ": P("M112 98 h32 l-8 16 l12 48 l-20 20 l-20 -20 l12 -48 Z", RED), "靴下": P("M104 104 h30 v34 l24 14 v14 h-54 Z", W), "電球": C(60, 60, 18, YEL) + P("M78 72 L100 92"), "句点": C(128, 128, 16, "none", stroke_width=8), "切手": R(104, 104, 48, 46, W, 2, stroke_dasharray="6 5"), "ボタン": C(128, 128, 20, W) + C(121, 128, 3, INK) + C(135, 128, 3, INK), "ファスナー": L(84, 128, 176, 128, 6) + "".join(L(x, 118, x, 138, 5) for x in range(90, 176, 12)), "まくら": R(100, 104, 60, 44, W, 14), "定期券": R(98, 106, 62, 40, "#5b84b8", 4), "表札": R(98, 106, 62, 42, "#ecd9b0", 3), "階段": P("M96 150 v-14 h16 v-14 h16 v-14 h16 v-12 h16", stroke_width=7), "振り子": L(128, 84, 142, 146) + C(142, 152, 13, YEL), "回覧板": R(100, 98, 54, 56, CR, 3) + L(108, 114, 146, 114, 4) + L(108, 128, 146, 128, 4), "吊り広告": R(98, 100, 60, 46, CR, 2) + L(98, 116, 158, 116, 4)}
def fish_icon(f, i):
    c, n = FC[f["field"]], f["name"]
    if f["rarity"] == "幻" or n in ("三階", "魚"):   # 幻は、魚の形をした窓。中に別の景色がある
        return P(BODY["round" if i % 2 else "slim"], "#2f3d5c") + P("M%s 128 l-34 -30 v60 Z" % (56 if i % 2 else 44), "#2f3d5c") + "".join(C(84 + j * 22, 112 + (j * 37 + i * 11) % 34, 4, YEL) for j in range(5)) + P("M80 150 q24 -14 48 0 q24 12 46 -2", stroke=c, stroke_width=6) + C(182, 122, 7, W)
    k = next((b for a, b in KIND if a in n), ["flat", "slim", "slim"][i % 3])
    tail = "" if k == "eel" else P("M%d 128 L18 92 Q30 128 18 164 Z" % (52 if k != "round" else 60), c)
    fin = P("M110 %d q14 -30 42 -20 l-6 24 Z" % (82 if k == "round" else 104), c) if k != "eel" else ""
    m = next((v for a, v in MARK.items() if a in n), "".join(P("M%d 116 q9 12 0 24" % (92 + j * 22), stroke_width=4) for j in range(3)))
    ex = "".join(L(70 + j * 24, 190, 60 + j * 28, 222, 7) for j in range(5)) if "ガニ" in n else ""
    star = P("M206 44 l6 16 l16 6 l-16 6 l-6 16 l-6 -16 l-16 -6 l16 -6 Z", YEL) if f["rarity"] == "珍しい" else ""
    return tail + fin + ex + P(BODY[k], c) + m + (C(186 if k != "eel" else 214, 116, 9, W) + N(C(188 if k != "eel" else 216, 116, 4, INK))) + star
for i, f in enumerate(json.loads((ROOT / "data/fish.json").read_text())):
    add(f["id"], fish_icon(f, i))
GK = [("茶", "stem"), ("花", "flower"), ("つぼみ", "flower"), ("草", "grass"), ("苔", "moss"), ("ごけ", "moss"), ("毛", "grass"), ("葦", "grass"), ("つる", "vine"), ("芽", "grass"), ("茎", "grass"), ("葉", "leaf"), ("枝", "vine"), ("実", "berry"), ("石", "stone"), ("結晶", "stone"), ("氷", "stone"), ("霜柱", "stone"), ("琥珀", "stone"), ("真珠", "bead"), ("砂", "sand"), ("砂利", "sand"), ("泥", "sand"), ("貝", "shell"), ("殻", "shell"), ("サンゴ", "coral"), ("キノコ", "mush"), ("布", "cloth"), ("はぎれ", "cloth"), ("畳", "cloth"), ("表皮", "cloth"), ("綿", "puff"), ("泡", "puff"), ("胞子", "puff"), ("種", "puff"), ("しずく", "drop")]
def gather_icon(g, i):
    c, n = FC[g["field"]], g["name"]
    k = next((b for a, b in GK if n.endswith(a)), None) or next((b for a, b in GK if a in n), "jar")
    b = {"flower": lambda: L(128, 120, 128, 210, 8, GR) + "".join(C(128 + 34 * math.cos(a), 100 + 34 * math.sin(a), 22, c) for a in [j * math.tau / 5 for j in range(5)]) + C(128, 100, 16, YEL),
         "grass": lambda: "".join(P("M128 210 Q%d 130 %d %d" % (128 + d, 128 + d * 2, 66 + abs(d)), stroke=INK, stroke_width=15) + P("M128 210 Q%d 130 %d %d" % (128 + d, 128 + d * 2, 66 + abs(d)), stroke=c, stroke_width=7) for d in (-36, -16, 6, 28)),
         "moss": lambda: P("M44 200 Q40 140 90 146 Q104 104 148 130 Q206 118 214 200 Z", c) + "".join(C(74 + j * 28, 176 - (j % 2) * 18, 5, W) for j in range(5)),
         "vine": lambda: P("M60 210 Q50 130 120 130 Q190 130 170 80 Q150 40 200 40", stroke_width=15) + P("M60 210 Q50 130 120 130 Q190 130 170 80 Q150 40 200 40", stroke=c, stroke_width=7) + E(98, 116, 18, 10, GR) + E(180, 104, 18, 10, GR),
         "leaf": lambda: P("M128 40 Q212 100 128 214 Q44 100 128 40 Z", c) + L(128, 60, 128, 200, 5) + T(128, 146, str(i % 10), 40, W),
         "berry": lambda: P("M128 50 Q132 90 96 124 M128 50 Q128 90 166 120", stroke_width=6) + C(92, 156, 36, c) + C(168, 152, 36, c) + C(82, 146, 8, W) + C(158, 142, 8, W) + E(146, 50, 24, 11, GR),
         "stone": lambda: P("M70 190 L56 124 L104 58 L160 74 L204 140 L176 200 Z", c) + P("M104 58 L118 128 L56 124 M118 128 L176 200 M118 128 L160 74", stroke_width=4),
         "bead": lambda: C(128, 128, 60, c) + C(108, 106, 14, W),
         "sand": lambda: P("M36 196 Q128 76 220 196 Z", c) + "".join(C(84 + (j * 29) % 90, 150 + (j * 17) % 36, 4, W) for j in range(9)),
         "shell": lambda: P("M128 200 L48 130 Q60 60 128 56 Q196 60 208 130 Z", c) + "".join(L(128, 194, x, 72 + abs(x - 128) // 2, 4) for x in (76, 102, 128, 154, 180)),
         "coral": lambda: P("M128 210 V120 M128 160 Q80 150 78 90 M128 140 Q176 130 180 76 M100 140 V84 M156 126 V60", stroke_width=22) + P("M128 210 V120 M128 160 Q80 150 78 90 M128 140 Q176 130 180 76 M100 140 V84 M156 126 V60", stroke=c, stroke_width=12),
         "mush": lambda: R(108, 126, 40, 80, W, 12) + P("M50 134 Q60 56 128 56 Q196 56 206 134 Z", c) + C(100, 100, 10, W) + C(150, 92, 13, W),
         "cloth": lambda: P("M54 74 Q128 48 202 74 L190 190 Q128 168 66 190 Z", c) + P("M78 100 Q128 82 178 100 M80 130 Q128 112 176 130", stroke=W, stroke_width=4),
         "puff": lambda: "".join(C(x, y, 34, c) for x, y in ((92, 150), (128, 108), (166, 150), (128, 160))) + C(118, 128, 7, W),
         "drop": lambda: P("M128 44 Q198 140 184 170 Q172 212 128 212 Q84 212 72 170 Q58 140 128 44 Z", c) + P("M98 160 q4 26 26 28", stroke=W, stroke_width=7),
         "stem": lambda: "", "jar": lambda: R(74, 84, 108, 126, "#dbe8ee", 18) + R(82, 62, 92, 26, BR, 6) + P("M88 150 Q128 126 168 150 V196 H88 Z", c, opacity=.85)}[k]()
    star = P("M206 34 l6 16 l16 6 l-16 6 l-6 16 l-6 -16 l-16 -6 l16 -6 Z", YEL) if g["rarity"] != "普通" else ""
    return b + star
for i, g in enumerate(json.loads((ROOT / "data/gathering.json").read_text())):
    add(g["id"], gather_icon(g, i))


# ---------------------------------------------------------------- ペット
def pet(n, *s): add(n, shadow(48), *s)
kettle = P("M70 196 Q56 120 128 112 Q200 120 186 196 Z", "#c9cfd6") + P("M184 142 l34 -26 l8 14 l-32 40 Z", "#c9cfd6") + P("M84 118 Q128 52 172 118", stroke_width=10) + C(128, 108, 9, INK)
pet("pet_01", P("M128 196 Q70 240 30 206", stroke="#a8434b", stroke_width=6), kettle, eyes(120, 158), legs(104, 152, 194, 24))
pet("pet_02", R(48, 138, 160, 40, "#c69c6d", 6), R(48, 172, 160, 34, "#a87c50", 4), eyes(128, 190, 44), legs(80, 176, 204, 16))
pet("pet_03", P("M92 172 V104 q12 -16 24 0 V80 q12 -16 24 0 V86 q12 -14 22 2 V104 q12 -10 18 4 V160 Q178 188 150 190 H112 Q92 190 92 172 Z", "#c9525c"), L(104, 186, 92, 220, 13, "#c9525c"), L(128, 188, 128, 222, 13, "#c9525c"), L(152, 186, 164, 220, 13, "#c9525c"), eyes(134, 142))
pet("pet_04", *[C(x, y, 34, "#93a5bb") for x, y in ((86, 124), (124, 98), (168, 118), (128, 136))], eyes(126, 118), *[L(x, 172, x, 192, 5, BL) for x in (90, 126, 162)])
pet("pet_05", C(92, 76, 18, YEL), C(164, 76, 18, YEL), C(128, 136, 58, "#d9626a"), C(128, 136, 44, W), P("M104 132 q8 8 16 0 M136 132 q8 8 16 0", stroke_width=5), L(128, 146, 150, 156, 5), legs(100, 156, 190, 28), T(196, 78, "z", 36))
pet("pet_06", R(58, 62, 140, 132, "#b8863e", 6), R(76, 80, 104, 96, "#a9d0e4", 2), P("M76 176 L112 130 L140 160 L160 140 L180 176 Z", GR), C(156, 104, 11, YEL), legs(96, 160, 194, 26))


# ---------------------------------------------------------------- 頭30種類(かさの代わりに重ねる。首の付け根は 128,106)
def head(n, *s): add("head_%02d" % n, *s)
ST = L(128, 106, 128, 90, 7)
head(1, ST, P("M74 90 L98 28 H158 L182 90 Z", "#f6ead0"), L(78, 82, 178, 82, 4, "#d9c79a"))
head(2, ST, G("translate(26 -62) scale(.8)", kettle))
head(3, ST, *[C(x, y, 25, "#b9c4d2") for x, y in ((88, 72), (118, 50), (156, 56), (172, 76), (128, 78))])
head(4, ST, C(128, 58, 38, "#6fa6c4"), P("M106 40 q20 -10 26 6 q-6 16 -18 12 Z M134 66 q18 -10 22 4 q-8 14 -18 8 Z", GR), P("M98 24 Q74 58 100 92", stroke="#c9a35f", stroke_width=6))
head(5, ST, P("M84 90 V54 Q84 18 128 18 Q172 18 172 54 V90 Z", "#fff6e0", opacity=.6), *[L(x, 90, x, 34 - (4 if x == 128 else 0), 4) for x in (100, 114, 128, 142, 156)], L(80, 90, 176, 90, 8), L(104, 66, 152, 66, 5, BR), P("M120 64 q0 -14 14 -12 l10 6 l-10 8 Z", YEL))
head(6, ST, C(100, 26, 12, YEL), C(156, 26, 12, YEL), C(128, 60, 36, "#d9626a"), C(128, 60, 27, W), L(128, 60, 128, 42, 4), L(128, 60, 142, 66, 4))
head(7, ST, P("M88 38 Q78 92 128 94 Q178 92 168 38 Z", "#bfe0ee", opacity=.85), E(128, 40, 41, 9, "#8fc4dc"), P("M112 68 q14 -14 28 0 l12 -8 v18 l-12 -8 q-14 12 -28 -2 Z", "#e4763d"))
head(8, ST, R(84, 26, 88, 66, "#c9434a", 14), R(98, 46, 60, 10, INK, 3), T(128, 82, "〒", 24, W))
head(9, ST, P("M76 56 Q128 100 180 56", stroke="#c9a35f", stroke_width=8), L(128, 14, 128, 88, 7, "#c9a35f"), *[C(x, y, 9, YEL) for x, y in ((76, 48), (102, 64), (128, 34), (154, 64), (180, 48))])
head(10, ST, R(78, 34, 100, 42, "#46506a", 20), C(100, 55, 12, "#4fae9a"), C(128, 55, 12, "#6d6a58"), C(156, 55, 12, "#6d5054"))
head(11, ST, P("M66 78 Q72 22 128 20 Q184 22 190 78 Q174 66 160 78 Q144 66 128 78 Q112 66 96 78 Q82 66 66 78 Z", "#5b74a8"), L(128, 20, 128, 10, 5))
head(12, ST, P("M72 52 H184 Q178 92 128 92 Q78 92 72 52 Z", "#e6c0c8"), E(128, 52, 56, 13, "#a9d4ea"))
head(13, ST, P("M96 60 H160 L152 92 H104 Z", "#c0704a"), L(128, 60, 128, 34, 5, GR), *[C(128 + 13 * math.cos(a), 26 + 13 * math.sin(a), 9, PK) for a in [j * math.tau / 5 for j in range(5)]], C(128, 26, 7, YEL))
head(14, ST, R(94, 72, 68, 22, BR, 4), P("M128 74 Q120 50 96 44 L112 12 Q170 22 144 74 Z", "#d6b25e"), E(104, 28, 12, 18, "#8a6a2e"))
head(15, ST, C(128, 54, 40, "none", stroke_width=7), *[G("rotate(%d 128 54)" % a, E(128, 34, 12, 18, BL)) for a in (0, 120, 240)], C(128, 54, 8, INK))
head(16, ST, R(80, 20, 96, 74, "#b8863e", 4), R(92, 32, 72, 50, "#a9d0e4", 2), P("M92 82 L116 54 L140 82 Z", GR), C(148, 46, 7, YEL))
head(17, ST, P("M80 44 H176 Q172 90 128 92 Q84 90 80 44 Z", "#e9efe0"), E(128, 44, 48, 11, "#9fb86a"), P("M88 66 q40 14 80 0", stroke="#5b74a8", stroke_width=4))
head(18, L(128, 106, 128, 20, 8, BR), P("M128 44 q-28 0 -30 -18 M128 44 q28 0 30 -18 M128 62 q-22 0 -24 -14", stroke_width=7), P("M66 36 H126 M76 36 Q78 12 96 12 Q114 12 116 36 Z", "#46506a"))
head(19, ST, G("rotate(-20 128 56)", R(76, 40, 70, 32, "#6d5a3a", 4), R(142, 36, 34, 40, "#d6b25e", 4), E(178, 56, 7, 18, "#bfe6ff")))
head(20, ST, L(128, 96, 128, 14, 7), P("M84 18 l88 28 M172 18 l-88 28", stroke_width=15), P("M84 18 l88 28 M172 18 l-88 28", stroke=YEL, stroke_width=7), C(98, 70, 14, RED), C(158, 70, 14, "#6d3a40"))
head(21, ST, P("M128 40 Q100 22 70 34 V88 Q100 78 128 92 Q156 78 186 88 V34 Q156 22 128 40 Z", W), L(128, 40, 128, 92, 5), *[L(84, y, 114, y + 4, 3, "#8a7f6a") + L(142, y + 4, 172, y, 3, "#8a7f6a") for y in (50, 62, 74)])
head(22, ST, L(128, 92, 128, 62, 8, BR), P("M92 62 H164 L176 14 H80 Z", "#e0bf6a"), *[L(x, 58, 128 + (x - 128) * 1.3, 18, 3, "#a8853e") for x in (104, 116, 128, 140, 152)])
head(23, ST, P("M84 92 V52 Q70 46 76 30 Q84 18 128 18 Q172 18 180 30 Q186 46 172 52 V92 Z", "#c98a4a"), P("M94 84 V52 Q84 44 90 36 Q100 28 128 28 Q156 28 166 36 Q172 44 162 52 V84 Z", "#f6e4bc"))
head(24, ST, P("M104 92 L112 40 H144 L152 92 Z", W), P("M109 62 h38 l3 14 h-44 Z", RED), R(110, 22, 36, 20, YEL, 2), P("M104 22 L128 6 L152 22 Z", RED))
head(25, ST, P("M92 40 H140 Q160 40 160 62 V74 H142 V64 Q142 58 136 58 H92 Z", "#b9c3ce"), R(80, 32, 14, 34, "#8d96a4", 3), L(116, 40, 116, 22, 7), L(100, 20, 132, 20, 9), P("M151 80 q8 12 0 16 q-8 -4 0 -16", BL))
head(26, ST, R(98, 14, 60, 46, BR, 6), R(108, 24, 40, 10, "#e8cfa0"), R(108, 42, 40, 10, "#e8cfa0"), R(90, 60, 76, 14, "#d6b25e", 4), L(96, 74, 94, 94, 7), L(160, 74, 162, 94, 7))
head(27, ST, C(128, 54, 40, "#f4e6a8"), C(114, 44, 8, "#d9c47a"), C(140, 66, 11, "#d9c47a"), C(146, 38, 5, "#d9c47a"))
head(28, ST, R(86, 62, 36, 32, RED, 3), R(128, 62, 36, 32, "#5b84b8", 3), R(106, 26, 36, 32, YEL, 3))
head(29, ST, P("M84 92 L96 56 H160 L172 92 Z", "#34313f"), C(128, 74, 15, CR), *[C(128 + 9 * math.cos(a), 74 + 9 * math.sin(a), 2, INK) for a in [j * math.tau / 8 for j in range(8)]], P("M76 50 q52 -48 104 0 q2 14 -12 12 q-10 -2 -10 -12 h-60 q0 10 -10 12 q-14 2 -12 -12 Z", "#4a4556"))
head(30, P("M112 106 V92 H144 V106 Z", CR), P("M92 52 Q92 18 128 18 Q164 18 164 52 Q164 94 128 96 Q92 94 92 52 Z", "#f2d6bc"), P("M90 52 Q84 12 128 12 Q172 12 166 52 Q156 30 128 32 Q100 30 90 52 Z", "#5a463c"), C(114, 58, 4, INK), C(142, 58, 4, INK), P("M118 76 q10 6 20 0", stroke_width=4))


# ---------------------------------------------------------------- 道具
add("radio_piece", shadow(48), R(62, 112, 132, 96, "#a86a48", 14), C(104, 160, 30, CR), *[L(84, y, 124, y, 4) for y in (150, 160, 170)], C(166, 140, 9, YEL), C(166, 176, 9, W), L(170, 112, 206, 50, 5), P("M46 100 q-20 20 0 46 M30 88 q-30 32 0 70", stroke_width=5))
add("question_door", shadow(66), R(64, 22, 128, 194, "#4f6a8c", 60), R(80, 40, 96, 164, "#6f8fb8", 48), T(128, 142, "?", 90, W), C(164, 150, 7, YEL))
add("fishing_float", L(128, 20, 128, 80, 6), P("M96 128 Q96 80 128 80 Q160 80 160 128 Z", RED), P("M96 128 Q96 176 128 176 Q160 176 160 128 Z", W), L(128, 176, 128, 214, 5))
add("camera", shadow(56), R(48, 92, 160, 110, "#4a4556", 14), R(96, 72, 64, 26, "#4a4556", 6), C(128, 148, 40, GY), C(128, 148, 26, "#2f3d5c"), C(118, 138, 7, W), C(184, 112, 8, YEL))
add("hidden_wall", shadow(70), R(54, 44, 148, 170, "#8c7a6a", 3), *[L(54, y, 202, y, 4) for y in (86, 128, 170)], *[L(x, y, x, y + 42, 4) for x, y in ((104, 44), (156, 86), (104, 128), (156, 170))], P("M118 190 V148 Q118 134 130 134 Q142 134 142 148 V190 Z", INK))
add("workbench", shadow(92), R(36, 118, 184, 24, "#c69c6d", 4), L(56, 142, 52, 214, 13, BR), L(200, 142, 204, 214, 13, BR), P("M70 118 V84 H112 V118 Z", "#c9cfd6"), P("M150 118 q-8 -46 22 -48 q26 6 14 48 Z", "#c9525c"), L(122, 116, 144, 78, 6))


# ---------------------------------------------------------------- 写真に写る、普通の道具と人間
def person(n, top, bot, hair, arm=0, back=False):
    face = "" if back else C(118, 50, 3, INK) + C(138, 50, 3, INK) + P("M121 62 q7 5 14 0", stroke_width=3)
    hr = E(128, 48, 25, 27, hair) if back else P("M103 52 Q98 20 128 20 Q158 20 153 52 Q144 34 128 36 Q112 34 103 52 Z", hair)
    add(n, shadow(40), P("M108 150 L104 214 H122 L128 160 L134 214 H152 L148 150 Z", bot), P("M100 88 Q128 74 156 88 L160 156 H96 Z", top), P("M100 90 q-%d 24 -10 56 M156 90 q14 24 10 56" % (14 + arm), stroke_width=13), P("M100 90 q-%d 24 -10 56 M156 90 q14 24 10 56" % (14 + arm), stroke=top, stroke_width=7), E(128, 50, 23, 27, "#f2d6bc"), hr, face)
person("plain_person_1", "#f4ead0", "#4a4f6a", "#4a3a34")
person("plain_person_2", "#a9b8c8", "#6d5a54", "#3c3846", 6)
person("plain_person_3", "#6f7687", "#4a4a58", "#4a4048", 0, True)
person("plain_person_4", "#b98a6a", "#4a5a4a", "#6a4a34", 4)
add("plain_umbrella", shadow(46), P("M128 44 V196 q0 16 -14 16 q-12 0 -12 -12", stroke_width=7), P("M44 116 Q52 46 128 40 Q204 46 212 116 Q190 100 170 116 Q148 100 128 116 Q108 100 86 116 Q66 100 44 116 Z", "#5b74a8"))
add("plain_phone", shadow(62), P("M70 204 L84 140 H172 L186 204 Z", "#34313f"), P("M58 138 q-4 -40 70 -42 q74 2 70 42 l-30 4 q0 -22 -40 -22 q-40 0 -40 22 z", "#4a4656"), C(128, 174, 22, W), C(128, 174, 8, "#34313f"))
add("plain_chair", shadow(52), R(84, 40, 88, 84, BR, 8), R(98, 54, 60, 54, "#d6b893", 5), R(78, 128, 100, 20, BR, 5), L(86, 148, 82, 214, 9, BR), L(170, 148, 174, 214, 9, BR))
add("plain_clock", shadow(46), C(128, 130, 72, BR), C(128, 130, 58, W), L(128, 130, 128, 92, 6), L(128, 130, 156, 142, 6), *[C(128 + 48 * math.cos(a), 130 + 48 * math.sin(a), 3, INK) for a in [j * math.tau / 12 for j in range(12)]])
add("plain_tub", shadow(88), P("M36 116 H220 Q214 192 176 196 H80 Q42 192 36 116 Z", W), R(28, 104, 200, 16, W, 8), L(84, 196, 78, 212, 9), L(172, 196, 178, 212, 9), P("M196 104 V74 q0 -14 -18 -12", stroke_width=8))
add("plain_book", shadow(62), P("M128 100 Q92 78 48 92 V196 Q92 182 128 204 Q164 182 208 196 V92 Q164 78 128 100 Z", W), L(128, 100, 128, 204, 5), *[L(66, y, 112, y + 5, 3, "#8a7f6a") + L(144, y + 5, 190, y, 3, "#8a7f6a") for y in (116, 134, 152, 170)])
add("plain_letter", shadow(62), R(46, 104, 164, 104, W, 4), P("M46 106 L128 166 L210 106"), R(178, 114, 22, 26, "#d9626a", 1))
add("plain_shirt", shadow(54), P("M92 62 L44 92 L62 126 L84 114 V208 H172 V114 L194 126 L212 92 L164 62 Q128 88 92 62 Z", W), *[C(128, y, 4, INK) for y in (110, 136, 162, 188)])
add("plain_pillow", shadow(78), P("M44 132 Q50 108 128 112 Q206 108 212 132 Q222 170 206 200 Q128 212 50 200 Q34 170 44 132 Z", W), P("M70 146 q20 -8 40 0 M150 174 q18 8 36 0", stroke_width=4, stroke="#a9a3b0"))
add("plain_key", shadow(50), C(128, 72, 34, "#d6b25e"), C(128, 72, 16, W), R(120, 104, 16, 104, "#d6b25e", 3), R(136, 168, 26, 14, "#d6b25e", 2), R(136, 190, 20, 14, "#d6b25e", 2))
add("plain_iron", shadow(76), P("M40 204 Q56 136 136 132 H206 V204 Z", "#b9c3ce"), P("M96 132 Q100 94 140 92 H200 V132", stroke_width=13), R(40, 196, 170, 14, "#8d96a4", 3))
add("plain_lamp", shadow(46), P("M88 60 H168 L190 124 H66 Z", "#f0dca0"), L(128, 124, 128, 200, 9, BR), R(92, 198, 72, 14, BR, 5))
add("plain_box", shadow(70), R(56, 112, 144, 98, "#c69c6d", 4), P("M56 112 L74 86 H182 L200 112 Z", "#d8b88c"), L(128, 86, 128, 146, 12, "#e8d5a8"))
add("plain_cup", shadow(52), P("M80 116 H168 L156 204 H92 Z", W), P("M168 130 q36 0 30 30 q-6 22 -38 20", stroke_width=8), E(128, 116, 44, 10, BR))
add("plain_kettle", shadow(56), P("M72 200 Q60 118 128 114 Q196 118 184 200 Z", "#b9c3ce"), P("M184 150 l36 -26 v16 l-32 36", "#b9c3ce"), P("M86 120 Q90 60 128 60 Q166 60 170 120", stroke_width=9), C(128, 110, 8, BR))
add("plain_glove", shadow(40), P("M92 208 V128 q-22 -14 -26 -36 q12 -10 30 14 V62 q8 -14 18 0 V54 q10 -14 20 0 v8 q10 -12 20 0 v12 q10 -8 16 4 V150 L156 208 Z", "#a86a6a"), L(92, 186, 158, 186, 5))
add("plain_frame", shadow(60), R(60, 60, 136, 150, BR, 4), R(76, 76, 104, 118, "#dfe6e4", 2), P("M76 172 l32 -36 l24 24 l20 -16 l28 28 v22 H76 Z", "#8aa07a"))

if __name__ == "__main__":
    want = set(sys.argv[1:])
    for n, svg in A.items():
        if want and n not in want: continue
        size = 96 if n.startswith(("fish_", "gather_")) else 0
        cairosvg.svg2png(bytestring=svg.encode(), write_to=str(OUT / (n + ".png")), **({"output_width": size, "output_height": size} if size else {}))
    print(len(A))
