"""段階9の仮の絵を作る。使い方: pip install cairosvg && python3 tools/art/gen_stage9.py [名前…]
台所と、余白の普通の物は、おかしな所を作らない。"""
import pathlib, sys
_a8 = (pathlib.Path(__file__).parent / "gen_stage8.py").read_text(encoding="utf-8").split("# ---------------------------------------------------------------- 珍しい敵")[0]
exec(_a8)
# 家の絵を作る部分だけを借りる。窓は、壁の板に替える
_t = (pathlib.Path(__file__).parent / "gen_towns.py").read_text(encoding="utf-8")
_keep = dict(A)
_lines = [l for l in _t.splitlines() if l.startswith(("def house", "house(", "win ="))]
_src = "\n".join(_lines).replace('add("house_" + f,', 'add("house_" + f + "_wall",')
_src = "\n".join(l if not l.startswith("win =") else 'win = lambda x, y, w=30, h=34: R(x, y, w, h, "#d9cdb4", 1) + "".join(L(x + 3, y + k, x + w - 3, y + k, 2) for k in range(9, h, 9))' for l in _src.splitlines())
exec(_src)
A["house_desert_wall"] = A["house_desert_wall"].replace("#ffe9a8", "#7f9ca3")
WD, WD2 = "#c99b66", "#a87a4a"

# ---------------- 余白の、普通の物
add("right_cup", shadow(46, 206), P("M80 92 H164 L156 200 Q122 210 88 200 Z", W), E(122, 92, 42, 12, "#eef2f4"), E(122, 95, 33, 8, "#a9cfe0", stroke_width=3), P("M162 112 q34 2 30 34 q-4 26 -36 26", stroke_width=11), P("M162 112 q34 2 30 34 q-4 26 -36 26", stroke=W, stroke_width=4))
add("right_chair", shadow(62, 224), R(80, 26, 96, 100, WD, 6), R(94, 40, 68, 20, W, 2, stroke_width=4), R(94, 72, 68, 20, W, 2, stroke_width=4), L(82, 120, 82, 222, 13, WD2), L(174, 120, 174, 222, 13, WD2), P("M66 128 H190 L198 152 H58 Z", WD), L(66, 152, 66, 228, 13, WD2), L(190, 152, 190, 228, 13, WD2))
add("right_umbrella", shadow(58, 222), P("M56 108 Q62 40 128 34 Q194 40 200 108 Z", "#4f6a8c"), P("M56 108 q18 -14 36 0 q18 -14 36 0 q18 -14 36 0 q18 -14 36 0", stroke_width=6), P("M92 108 Q96 58 128 34 M164 108 Q160 58 128 34 M128 34 V104", stroke_width=3), L(128, 22, 128, 36, 7), L(128, 104, 128, 200, 9, WD2), P("M128 200 q0 20 -16 20 q-14 0 -14 -14", stroke_width=9))
add("right_pencil", E(128, 196, 88, 10, INK, opacity=.2, stroke_width=0), G("rotate(-14 128 170)", R(56, 158, 118, 24, "#4f7a5a", 1), L(58, 170, 172, 170, 3), P("M174 158 L212 170 L174 182 Z", "#f0d8b0"), P("M200 166 L212 170 L200 174 Z", INK), R(40, 158, 18, 24, "#dfe6ec", 2)))
add("right_door", shadow(60, 232), R(66, 20, 124, 212, WD2, 2), R(78, 32, 100, 200, WD, 2), R(92, 48, 72, 66, "#d8ae78", 2, stroke_width=4), R(92, 134, 72, 80, "#d8ae78", 2, stroke_width=4), C(162, 128, 7, GO), R(56, 228, 144, 12, "#b9b3a6", 2))

# ---------------- 台所
add("kitchen_table", shadow(104, 226), L(40, 134, 40, 224, 15, WD2), L(216, 134, 216, 224, 15, WD2), P("M44 92 H212 L240 142 H16 Z", WD), *[G("translate(%d 0)" % x, E(0, 118, 27, 9, W), E(0, 112, 15, 8, "#6f8fb8"), E(0, 108, 11, 4, W, stroke_width=3), L(30, 108, 38, 128, 3), L(35, 108, 43, 128, 3)) for x in (74, 164)])
add("kitchen_stove", shadow(84, 228), R(48, 128, 160, 98, "#e9e6dd", 4), R(44, 114, 168, 20, "#b9c3ce", 3), R(66, 152, 124, 60, "#6d7078", 4), *[C(x, 142, 6, DK, stroke_width=3) for x in (72, 96, 160, 184)], P("M84 72 H172 V112 H84 Z", "#d08a4a"), R(74, 82, 12, 10, DK, 3), R(170, 82, 12, 10, DK, 3), E(128, 72, 46, 9, "#e2a56a"), C(128, 60, 6, DK), P("M108 46 q-8 -10 0 -18 q8 -8 0 -16 M146 46 q-8 -10 0 -18 q8 -8 0 -16", stroke="#c9cfd6", stroke_width=5))
add("kitchen_sink", shadow(96, 228), R(28, 110, 200, 118, "#d8c6a2", 3), R(24, 98, 208, 20, "#e4e8ec", 3), R(42, 134, 82, 84, "#e6d8b8", 2, stroke_width=4), R(132, 134, 82, 84, "#e6d8b8", 2, stroke_width=4), C(114, 176, 5, GO, stroke_width=3), C(142, 176, 5, GO, stroke_width=3), E(128, 106, 64, 8, "#a9b4bf"), P("M128 98 V62 Q128 44 146 44 Q162 44 162 62", stroke_width=13), P("M128 98 V62 Q128 44 146 44 Q162 44 162 62", stroke="#c9d3dc", stroke_width=6), P("M162 76 q-6 10 0 14 q6 -4 0 -14 Z", "#a9cfe0", stroke_width=3))
add("kitchen_window", R(34, 40, 188, 168, W, 3), R(48, 54, 160, 140, "#f0b27a", 1), N(R(50, 56, 156, 60, "#8f93b8", 0, opacity=.55), C(168, 134, 17, "#ffe2a8")), P("M50 192 V160 H92 V146 H126 V164 H168 V152 H206 V192 Z", "#5c5a72", stroke_width=3), R(102, 154, 11, 11, "#ffe9a8", 0, stroke_width=2), L(128, 54, 128, 194, 7, W), L(48, 124, 208, 124, 7, W), R(26, 204, 204, 14, WD2, 2))
add("kitchen_fridge", shadow(62, 232), R(68, 18, 120, 212, "#dfe8e4", 10), L(68, 88, 188, 88, 5), R(80, 56, 9, 26, "#8d96a4", 3, stroke_width=3), R(80, 100, 9, 44, "#8d96a4", 3, stroke_width=3), R(130, 112, 36, 28, "#fbf7ea", 1, stroke_width=3), C(148, 112, 4, RED, stroke_width=2))
add("kitchen_phone", shadow(56, 228), R(74, 146, 108, 80, WD2, 3), R(66, 136, 124, 14, WD, 2), R(88, 164, 80, 40, WD, 2, stroke_width=4), P("M84 134 L98 100 H158 L172 134 Z", DK), C(128, 117, 13, W, stroke_width=4), P("M72 96 q-8 -30 56 -30 q64 0 56 30 l-26 3 q0 -14 -30 -14 q-30 0 -30 14 Z", DK), P("M174 128 q26 6 18 30 q-8 20 6 34", stroke_width=5))
add("kitchen_socket", R(74, 66, 108, 124, W, 10), *[R(x, y, 9, 24, INK, 2, stroke_width=0) for x in (106, 141) for y in (90, 138)])
add("leaf_one", E(128, 214, 60, 8, INK, opacity=.2, stroke_width=0), L(76, 214, 180, 214, 5, WD2), P("M126 214 Q118 170 132 128", stroke_width=8), P("M126 214 Q118 170 132 128", stroke="#6f9b55", stroke_width=4), P("M130 134 Q84 104 128 40 Q180 96 130 134 Z", "#8fbf6a"), P("M130 128 L130 66 M130 104 l18 -14 M130 104 l-14 -12", stroke_width=3))

# ---------------- 眠っている階段
def stairs(s):
    st = "".join(R(44 + i * 20, 186 - i * 28, 168 - i * 40 + i * 20, 32, "#c9b0d8" if i % 2 else "#b79fca", 3) for i in range(5))
    if s:
        return shadow(104) + G("rotate(-5 128 128)", st) + P("M92 74 h-14 M164 74 h14", stroke_width=0) + moon_eyes(128, 96, 46, 15) + P("M104 132 q24 26 48 0 Z", "#7a3b46") + P("M52 40 l-14 -16 M128 26 v-20 M204 40 l14 -16", stroke=YEL, stroke_width=8) + P("M28 214 q40 -40 80 -8 q-6 22 -80 16 Z", "#6f8fb8")
    return shadow(104) + st + P("M26 150 Q70 120 128 140 Q190 118 232 152 L238 216 Q200 226 128 218 Q60 228 20 214 Z", "#6f8fb8") + P("M28 166 Q80 140 128 158 Q186 138 232 168", stroke=W, stroke_width=8) + "".join(C(x, y, 7, "#8fb0d4", stroke_width=3) for x, y in ((62, 190), (108, 196), (154, 192), (200, 196))) + P("M96 92 q10 9 20 0 M140 92 q10 9 20 0", stroke_width=5) + T(196, 62, "z", 40) + T(222, 36, "z", 26)
add("big_stairs", stairs(False)); add("big_stairs_awake", stairs(True))
add("stair_step", shadow(80), R(34, 128, 188, 56, "#b79fca", 4), R(34, 118, 188, 20, "#d8c6e4", 4), R(50, 148, 156, 22, "#a088b4", 2, stroke_width=3))
add("landmark_slope", shadow(96), P("M28 212 L214 60 V212 Z", "#c9a878"), P("M28 212 L214 60", stroke=W, stroke_width=9), L(28, 176, 214, 26, 8, BR), *[L(x, 212 - (x - 28) * .817, x, 176 - (x - 28) * .806, 6, BR) for x in (60, 110, 160, 208)])
add("en_special_03", G("", P("M60 150 Q58 92 128 88 Q198 92 196 150 Q194 196 128 200 Q62 196 60 150 Z", "#fbfaf6"), P("M86 196 l-6 20 M170 196 l6 20"), C(106, 138, 10, W), C(150, 138, 10, W), P("M112 166 h32"), P("M74 88 q10 -30 54 -30 q44 0 54 30", stroke_dasharray="14 10")))

# ---------------- 会、祭り、履歴書
add("guild_flag", shadow(50, 232), L(84, 22, 84, 230, 12, WD2), C(84, 20, 10, GO), P("M90 36 H206 V132 L148 118 L90 132 Z", "#fbf7ea"))
add("fest_board", shadow(56, 230), L(76, 60, 76, 228, 11, WD2), L(180, 60, 180, 228, 11, WD2), R(50, 56, 156, 96, "#fbf7ea", 3), T(128, 126, "祭", 66, RED), P("M36 58 L128 16 L220 58 Z", "#a8434b"))
add("fest_lantern", P("M108 26 h40 M108 214 h40", stroke_width=16), P("M128 34 Q214 44 214 120 Q214 196 128 206 Q42 196 42 120 Q42 44 128 34 Z", W), P("M56 84 Q128 98 200 84 M44 120 H212 M56 158 Q128 146 200 158", stroke_width=5), P("M128 214 v26", stroke_width=7))
def stall(t, c, *s): return shadow(98, 236) + L(44, 80, 44, 232, 11, WD2) + L(212, 80, 212, 232, 11, WD2) + R(34, 150, 188, 78, WD, 3) + "".join(P("M%d 46 h42 v44 q-21 18 -42 0 Z" % (22 + i * 42), c if i % 2 == 0 else W) for i in range(5)) + R(68, 172, 120, 38, "#fbf7ea", 2) + T(128, 200, t, 26) + "".join(s)
add("fest_stall_1", stall("なにか焼", RED, *[L(78 + i * 34, 104, 78 + i * 34, 150, 5, WD2) + C(78 + i * 34, 118, 12, c) for i, c in enumerate(("#c98a4a", "#8fbf6a", "#f2b8c6", "#c98a4a"))]))
add("fest_stall_2", stall("提 灯", "#d6b25e", *[C(80 + i * 48, 124, 17, c) + L(80 + i * 48, 98, 80 + i * 48, 108, 4) for i, c in enumerate((RED, W, "#f5d68a"))]))
add("fest_stall_3", shadow(98, 236), R(40, 140, 176, 92, WD, 3), P("M40 140 H216 L200 112 H56 Z", W), *[P("M%d 146 h34 v34 h-34 Z" % (48 + i * 42), RED if i % 2 == 0 else W, stroke_width=4) for i in range(4)], E(128, 66, 44, 46, "#a8434b"), E(128, 66, 32, 34, "#f4ead2"), L(196, 34, 158, 58, 8, WD2), L(62, 34, 98, 58, 8, WD2))

# ---------------- 会の印
def crest(n, *s): add("crest_" + n, *s)
K = dict(stroke_width=9)
crest("a", C(128, 128, 62, W), C(128, 128, 22, INK))
crest("b", P("M128 50 L206 190 H50 Z", W))
crest("c", *[C(x, y, 30, W) for x, y in ((92, 92), (164, 92), (128, 160))])
crest("d", R(66, 66, 124, 124, W, 6), L(66, 66, 190, 190, 10))
def num(t, s=96): return T(128, 128 + s * .36, t, s, W, 220)
CR9 = {
 "01": (R(60, 78, 136, 110, W, 8), T(128, 150, "出勤", 46)), "02": (R(56, 150, 144, 34, W, 4), R(76, 110, 104, 34, W, 4), R(96, 70, 64, 34, W, 4)),
 "03": (C(128, 112, 46, YEL), P("M96 150 L84 208 L108 194 L122 212 L128 158 Z", RED), P("M160 150 L172 208 L148 194 L134 212 L128 158 Z", RED)),
 "04": (P("M86 60 q34 -8 32 50 q-4 34 -28 32 q-26 -4 -20 -44 Z", W), P("M150 110 q34 -8 32 50 q-4 34 -28 32 q-26 -4 -20 -44 Z", W)),
 "05": (L(180, 40, 180, 216, 12, W), P("M60 170 q30 -20 60 0 M50 130 q30 -20 60 0 M60 90 q30 -20 60 0", stroke=W, stroke_width=11)),
 "06": (R(66, 44, 124, 168, W, 2),), "07": (P("M128 48 Q196 70 190 150 Q180 208 128 208 Q76 208 66 150 Q60 70 128 48 Z", W), P("M66 132 l22 -16 l20 18 l22 -18 l20 18 l20 -16 l20 14")),
 "08": (*[P("M%d 70 Q%d 88 %d 142 Q%d 180 %d 180 Q%d 180 %d 142 Q%d 88 %d 70 Z" % (x, x + 40, x + 36, x + 28, x, x - 28, x - 36, x - 40, x), W) for x in (92, 164)],),
 "09": (P("M64 60 H192 V128 Q188 188 128 212 Q68 188 64 128 Z", W),), "10": (R(50, 60, 156, 140, W, 4), T(128, 154, "百", 88)),
 "11": (P("M48 128 Q100 66 166 128 L208 92 V164 L166 128 Q100 190 48 128 Z", W), C(88, 120, 7, INK)), "12": (P("M128 200 V112", stroke_width=12), P("M128 128 Q70 120 66 62 Q124 62 128 128 Z", W), P("M128 118 Q186 110 190 56 Q134 56 128 118 Z", W)),
 "13": (C(100, 128, 40, "none", stroke=W, stroke_width=16), L(140, 128, 208, 128, 14, W), L(190, 128, 190, 158, 12, W)), "14": (R(70, 46, 116, 164, W, 3), *[L(88, y, 168, y, 7) for y in (80, 108, 136, 164)]),
 "15": (C(128, 88, 34, "none", stroke=W, stroke_width=16), L(128, 122, 128, 208, 14, W), L(128, 176, 156, 176, 12, W), L(60, 60, 196, 196, 11, RED)), "16": (*[C(x, y, 28, W) for x, y in ((86, 100), (128, 76), (170, 100))], P("M70 190 Q128 110 186 190 Z", W)),
 "17": (*[L(60 + i * 18, 80 + i * 40, 196 - i * 18, 80 + i * 40, 14, W) for i in range(3)],), "18": (*[L(50 + i * 13, 54 + i * 30, 206 - i * 13, 54 + i * 30, 12, W) for i in range(6)],),
 "19": (P("M52 190 V160 H92 V130 H132 V100 H172 V70 H208 V190 Z", W), P("M66 90 q14 12 28 0", stroke=W, stroke_width=9)), "20": (C(128, 128, 70, W), L(128, 128, 128, 82, 11), L(128, 128, 162, 146, 11)),
 "21": (P("M48 120 q-10 -56 80 -56 q90 0 80 56 l-42 6 q0 -26 -38 -26 q-38 0 -38 26 Z", W), P("M84 190 h88", stroke=W, stroke_width=14)), "22": (*[P("M%d 208 V120 M%d 208 l-14 0" % (x, x), stroke=W, stroke_width=18) + C(x, 84, 24, W) for x in (92, 164)],),
 "23": (P("M186 100 A64 64 0 1 0 192 140", stroke=W, stroke_width=16), P("M196 62 V108 H150 Z", W)), "24": (*[C(x, 100 + (i % 2) * 22, 20, W) + P("M%d 196 q22 -90 44 0 Z" % (x - 22), W) for i, x in enumerate((70, 108, 148, 186))],),
}
for k, v in CR9.items(): crest(k, *v)

# ---------------- 床
def ground(name, base, draw, seed, size=512):
    A[name] = '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d"><rect width="%d" height="%d" fill="%s"/><g stroke-linecap="round" stroke-linejoin="round" fill="none">%s</g></svg>' % (size, size, size, size, size, size, base, draw())
ground("ground_blank_1", "#f7f6f2", lambda: "", 9)
ground("ground_kitchen", "#d9b382", lambda: "".join(L(0, y, 512, y, 3, "#b98f60") for y in range(0, 513, 64)) + "".join(L(x, y, x, y + 64, 3, "#b98f60") for y in range(0, 512, 64) for x in ((y // 64 * 150 + 60) % 512, (y // 64 * 150 + 316) % 512)) + "".join(P("M%d %d q40 -6 80 0" % (x % 420 + 10, y), stroke="#c9a06e", stroke_width=2) for x, y in zip(range(0, 6000, 173), list(range(20, 512, 32)) * 2)), 10)

if __name__ == "__main__":
    want = set(sys.argv[1:]); n9 = 0
    for n, svg in A.items():
        if n in _keep or (want and n not in want): continue
        cairosvg.svg2png(bytestring=svg.encode(), write_to=str(OUT / (n + ".png"))); n9 += 1
    print(n9)
