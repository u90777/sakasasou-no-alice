"""段階10と11の仮の絵を作る。使い方: pip install cairosvg && python3 tools/art/gen_stage10.py [名前…]"""
import pathlib, sys
_a9 = (pathlib.Path(__file__).parent / "gen_stage9.py").read_text(encoding="utf-8").split("if __name__ ==")[0]
exec(_a9)
_keep10 = dict(A)

# ---------------- ボタン12種類。色、形、穴の数を変えて、色だけに頼らず見分けられるようにする
def btn(n, col, body, holes, extra=""):
    pos = {1: [(128, 128)], 2: [(108, 128), (148, 128)], 3: [(128, 106), (108, 142), (148, 142)], 4: [(108, 108), (148, 108), (108, 148), (148, 148)]}[holes]
    add("button_%02d" % n, E(128, 216, 70, 9, INK, opacity=.2, stroke_width=0), body, extra, *[C(x, y, 10, INK) for x, y in pos])
ring = lambda col, c2: C(128, 122, 82, col) + C(128, 122, 60, "none", stroke=c2, stroke_width=7)
btn(1, RED, ring("#c8505a", "#8c2f38"), 4, P("M70 76 L104 92 M186 76 L152 92", stroke_width=10))
btn(2, W, C(128, 122, 82, "#fbf7ea") + E(128, 124, 62, 38, "#dfe6ec") + C(128, 124, 30, "#6f8aa8"), 2)
btn(3, "#8fc4e8", ring("#8fc4e8", "#4f7fa8"), 4, P("M126 40 L112 82 L140 104 L120 150 L136 206", stroke_width=8))
btn(4, "#e8a24a", P("M128 34 L210 82 L210 166 L128 212 L46 166 L46 82 Z", "#e8a24a") + C(128, 124, 54, "none", stroke="#a86a24", stroke_width=7), 2, P("M196 40 l18 -14 M214 62 l22 -8", stroke_width=7))
btn(5, "#d9a93a", C(128, 122, 86, "#d9a93a") + P("M84 122 q44 -46 88 0 q-44 46 -88 0 Z", "#7a3b46"), 2)
btn(6, "#8fd6a8", ring("#8fd6a8", "#4f8f68"), 2, P("M128 60 V84 M128 60 l-12 14 M128 60 l12 14", stroke_width=8))
btn(7, "#8a6fa8", R(44, 40, 168, 164, "#8a6fa8", 34) + R(66, 62, 124, 120, "none", 22, stroke="#5a4478", stroke_width=8), 4)
btn(8, "#b9c3ce", ring("#b9c3ce", "#7a8894"), 3, R(94, 172, 68, 22, "#f0d8b0", 9, stroke_width=5))
btn(9, "#c98a4a", ring("#c98a4a", "#8a5a2a"), 2, P("M92 200 v28 h-18 M164 200 v28 h18", stroke_width=10))
btn(10, "#f2b8c6", C(128, 122, 74, "#f2b8c6") + P("M56 100 L22 76 L26 164 L58 142 Z M200 100 L234 76 L230 164 L198 142 Z", "#fbf7ea") + P("M86 86 Q128 122 170 160 M100 72 Q150 110 180 134", stroke="#d9626a", stroke_width=8), 1)
btn(11, "#6f8fd0", ring("#6f8fd0", "#41599a"), 2, P("M52 160 q-34 12 -30 44 M204 160 q34 12 30 44 M22 204 l-8 12 M22 204 l10 12 M234 204 l8 12 M234 204 l-10 12", stroke_width=9))
btn(12, "#a9b87a", C(106, 134, 66, "#7f8f54") + C(144, 112, 72, "#a9b87a") + C(144, 112, 52, "none", stroke="#6d7a45", stroke_width=6), 3)
add("button_hole", E(128, 128, 78, 34, "#574c66"), P("M50 128 H206", stroke_width=9), *[L(58 + i * 20, 106 - (8 if 0 < i < 7 else 0), 58 + i * 20, 90 - (8 if 0 < i < 7 else 0), 6, "#cfc7bb") + L(58 + i * 20, 150 + (8 if 0 < i < 7 else 0), 58 + i * 20, 166 + (8 if 0 < i < 7 else 0), 6, "#cfc7bb") for i in range(8)])

# ---------------- 街の物
add("arena_pillar", shadow(52, 238), R(92, 12, 72, 222, "#c99b66", 5), R(80, 220, 96, 18, "#a87a4a", 3), P("M112 14 V218 M144 14 V218", stroke="#a87a4a", stroke_width=4), *[L(92, y, 92 + w, y, 6) for y, w in ((44, 34), (66, 22), (84, 40), (104, 26), (128, 36), (150, 20), (172, 44), (196, 28))], P("M172 60 h26 l-10 -9 M198 60 l-10 9", stroke=RED, stroke_width=7), P("M108 12 q20 -14 40 0", stroke_width=5))
add("council_table", shadow(104, 226), L(48, 140, 48, 224, 13, BR), L(208, 140, 208, 224, 13, BR), P("M34 100 H222 L240 150 H16 Z", "#fbf7ea"), P("M97 100 L90 150 M159 100 L166 150", stroke_width=4), P("M98 102 H158 L165 149 H91 Z", "#d9883a", stroke_width=3), P("M110 102 l-4 46 M128 102 v46 M146 102 l4 46 M95 118 h66 M93 134 h70", stroke=W, stroke_width=4), P("M160 102 H220 L237 149 H167 Z", "#2f3f73", stroke_width=3), *[C(x, y, 3, "#ffe7a8", stroke_width=0) for x, y in ((180, 116), (200, 134), (212, 114), (190, 142))], *[E(x, 96, 20, 7, W) for x in (66, 128, 190)], P("M60 84 q6 -12 0 -22 M122 84 q6 -12 0 -22 M184 84 q6 -12 0 -22", stroke="#cfc7bb", stroke_width=5))
add("ware_0", E(128, 176, 92, 34, "#dfe6ec"), E(128, 164, 92, 34, W), E(128, 162, 58, 20, "#eef2f4", stroke_width=4))
add("ware_1", G("rotate(24 128 128)", R(104, 26, 14, 200, "#a8434b", 5), R(138, 26, 14, 200, "#a8434b", 5), R(104, 50, 14, 14, GO, 0, stroke_width=3), R(138, 50, 14, 14, GO, 0, stroke_width=3)))
add("ware_2", shadow(80, 214), P("M52 104 H204 V170 Q204 206 128 206 Q52 206 52 170 Z", "#6d7078"), E(128, 104, 76, 20, "#3a3346"), R(22, 116, 32, 16, DK, 5), R(202, 116, 32, 16, DK, 5), E(128, 104, 54, 11, "#241f30", stroke_width=0))

# ---------------- 暮らし
FC = dict(parlor="#8fae72", seabed="#d9c69a", ceiling="#efe9dc", valley="#c9a878", receiver="#4f7f63", ear="#e0a798", sleep="#b8a7d6", mail="#93b0c4", sewn="#5f86c0", desert="#e2b85e", inside_out="#8d8798", iron="#eef2f4")
for i, (f, c) in enumerate(FC.items()):
    mark = [L(128, 116, 128, 168, 6), C(128, 142, 12, INK), P("M104 132 l24 26 l24 -26", stroke_width=7), P("M104 132 h48 M104 150 h30", stroke_width=6), P("M106 154 q22 -34 44 0", stroke_width=8), P("M114 160 q-10 -40 16 -40 q22 4 8 26", stroke_width=6), T(128, 162, "z", 44), P("M102 126 h52 v34 h-52 Z M102 126 l26 20 l26 -20", stroke_width=5), P("M98 142 h60", stroke_width=6, stroke_dasharray="9 8"), R(108, 124, 40, 32, "none", 5, stroke_width=6), P("M108 122 h40 v40 h-40 Z M128 122 v40 M108 142 h40", stroke_width=5), P("M100 158 L128 122 L156 158 Z", stroke_width=6)][i]
    add("seed_" + f, P("M66 78 H190 L182 218 H74 Z", W), P("M66 78 L128 104 L190 78 L182 60 H74 Z", c), R(82, 108, 92, 68, c, 6, stroke_width=4), mark, *[E(x, 200, 6, 9, "#7a5a3a", stroke_width=3) for x in (106, 128, 150)])
add("treasure_map", P("M36 62 L92 44 L164 66 L222 46 V190 L164 210 L92 188 L36 208 Z", "#e8d3a2"), P("M92 44 V188 M164 66 V210", stroke="#b98a5e", stroke_width=5), P("M58 170 q20 -40 50 -26 q34 14 40 -30", stroke_width=6, stroke_dasharray="12 10"), P("M172 88 l26 26 M198 88 l-26 26", stroke=RED, stroke_width=12), R(58, 78, 20, 30, "#8fae72", 2, stroke_width=4))
add("dig_spot", E(128, 184, 84, 30, "#7a5a3a"), E(128, 180, 56, 17, "#4a3626"), P("M92 128 l72 60 M164 128 l-72 60", stroke=RED, stroke_width=16), P("M200 52 L150 128", stroke_width=20), P("M200 52 L150 128", stroke=BR, stroke_width=10), P("M132 118 l28 20 q-16 34 -44 30 q-2 -30 16 -50 Z", "#b9c3ce"))
add("home_letter", R(46, 74, 164, 112, "#fbf7ea", 4), P("M46 78 L128 142 L210 78", stroke_width=6), C(128, 140, 14, RED, stroke_width=4))
TR = [
 (E(128, 150, 88, 36, "#6d7078"), E(128, 146, 66, 24, "#1d1a26"), E(128, 154, 34, 10, "#e8c373", stroke_width=3)),
 (P("M44 66 L212 58 V196 L44 204 Z", "#e8d3a2"), P("M60 120 q30 -30 66 -6 q34 22 70 -8 V188 L60 194 Z", "#6fa6c4"), P("M150 200 q-6 18 4 26 q12 -6 -4 -26 Z", "#6fa6c4", stroke_width=4)),
 (P("M80 96 Q82 190 128 194 Q174 190 176 96 L196 74 H60 Z", GO), C(128, 208, 14, DK), P("M128 74 V34 M112 34 h32", stroke_width=9)),
 (P("M56 60 H200 V200 H56 Z", "#8c5a4a"), R(74, 60, 126, 128, W, 2), L(92, 122, 180, 122, 7), P("M56 60 V200", stroke_width=12)),
 (P("M34 110 a34 34 0 0 1 34 -34 h120 a34 34 0 0 1 0 68 h-120 a34 34 0 0 1 -34 -34 Z", "none", stroke=INK, stroke_width=26), P("M34 110 a34 34 0 0 1 34 -34 h120 a34 34 0 0 1 0 68 h-120 a34 34 0 0 1 -34 -34 Z", "none", stroke=GO, stroke_width=13), P("M108 58 l20 -30 l20 30 l-20 20 Z", "#8fc4e8")),
 (P("M60 190 Q40 90 128 60 Q216 90 196 190 Q128 220 60 190 Z", "#e0a798"), P("M128 66 V200 M96 78 L84 194 M160 78 L172 194", stroke_width=5), P("M108 196 q20 -26 40 0", stroke_width=6)),
 (P("M46 176 Q44 112 116 102 Q206 96 212 160 Q212 200 128 202 Q50 202 46 176 Z", "#b9876a"), P("M90 82 q-8 -14 4 -26 M128 78 q-8 -14 4 -26 M166 82 q-8 -14 4 -26", stroke="#d9626a", stroke_width=7)),
 (R(52, 86, 152, 112, "#d9b382", 3), R(84, 118, 88, 44, W, 2), L(98, 132, 158, 132, 5), L(98, 146, 140, 146, 5), P("M52 86 H204", stroke_width=9), L(128, 86, 128, 110, 14, "#b98a5e")),
 (P("M48 48 H208 V208 H48 Z M98 98 V158 H158 V98 Z", "#fbf7ea", fill_rule="evenodd"), *[P("M%d %d h34 v34 h-34 Z" % q, RED, stroke_width=4) for q in ((50, 50), (172, 50), (50, 172), (172, 172))]),
 (R(48, 44, 160, 172, W, 2), R(62, 58, 132, 112, "#93b0c4", 1), P("M104 78 V150 M104 116 H152 V150 M152 116 V96", stroke_width=9), *[L(70 + i * 16, 184, 70 + i * 16, 200, 5) for i in range(7)]),
 (P("M128 34 Q214 40 214 128 Q210 214 128 218 Q46 214 42 128 Q44 40 128 34 Z", GO), C(128, 104, 26, INK), P("M116 118 h24 l12 60 h-48 Z", INK), C(128, 104, 9, "#ffe7a8", stroke_width=0)),
 (R(40, 60, 176, 136, "#a87a4a", 4), R(56, 76, 144, 104, W, 2), P("M76 128 q14 -22 28 0 q14 22 28 0 q14 -22 28 0 q8 12 18 6", stroke_width=6), C(80, 94, 5, RED, stroke_width=2), C(176, 94, 5, RED, stroke_width=2), L(100, 162, 156, 162, 4))]
for i, s in enumerate(TR):
    add("treasure_%02d" % (i + 1), shadow(74, 226), *s)
# 6つの集まりの飾り
add("decor_01", shadow(60, 226), P("M60 190 Q60 104 128 100 Q196 104 196 190 Z", GO), R(48, 188, 160, 20, BR, 4), C(128, 92, 12, DK), P("M96 66 q-10 -14 2 -28 M160 66 q10 -14 -2 -28", stroke_width=6))
add("decor_02", shadow(70, 232), *[R(64 + i * 6, 30 + i * 50, 128, 46, WD if i % 2 else WD2, 3) + C(128 + i * 6, 53 + i * 50, 7, GO, stroke_width=4) for i in range(4)])
add("decor_03", shadow(70, 230), R(58, 50, 140, 164, "#6f8aa8", 4), P("M58 82 H198", stroke_width=6), T(128, 72, "↓↑", 24, W), L(128, 82, 128, 214, 5), P("M94 140 l12 16 l12 -16 M138 156 l12 -16 l12 16", stroke=YEL, stroke_width=7))
add("decor_04", shadow(80, 226), R(38, 96, 180, 116, "#8fc4e8", 5, opacity=.95), P("M38 122 q22 -16 45 0 q22 16 45 0 q22 -16 45 0 q22 16 45 0", stroke=W, stroke_width=7), P("M98 166 q26 -26 56 0 l20 -14 v28 l-20 -14 q-30 26 -56 0 Z", "#e8a24a"), P("M52 96 V60 H204 V96", stroke_width=7))
add("decor_05", shadow(56, 230), R(120, 150, 16, 78, BR, 3), P("M96 160 Q58 120 76 74 Q96 34 140 40 Q190 50 182 104 Q176 130 156 140 Q146 172 118 172 Q102 172 96 160 Z", "#e0a798"), P("M108 130 q-12 -50 28 -54 q30 2 18 34 q-10 8 -22 8", stroke_width=6))
add("decor_06", shadow(64, 232), P("M96 40 H160 L176 90 Q152 116 160 150 L184 206 H72 L96 150 Q104 116 80 90 Z", "#b8a7d6"), L(128, 206, 128, 232, 10, BR), P("M98 120 h60 M92 170 h74", stroke=W, stroke_width=5, stroke_dasharray="10 9"), C(128, 30, 10, GO))

# ---------------- 会の印(実績25〜38)
S = lambda *a: a
CR10 = {
 "25": (R(58, 64, 140, 128, W, 8), T(128, 158, "一", 84), P("M196 70 A84 84 0 0 1 206 170", stroke=W, stroke_width=11)),
 "26": (C(128, 128, 76, W), *[C(128 + x * 26, 128 + y * 26, 9, INK) for x, y in ((-1, -1), (1, -1), (-1, 1), (1, 1), (0, -1.6), (0, 1.6))]),
 "27": (R(58, 46, 140, 168, W, 3), *[C(92, 80 + i * 24, 7, RED, stroke_width=3) + L(110, 80 + i * 24, 178, 80 + i * 24, 7) for i in range(5)]),
 "28": (R(98, 40, 60, 176, W, 3), *[L(98, y, 98 + w, y, 8) for y, w in ((70, 40), (104, 24), (136, 46), (170, 30))], P("M180 72 V200 M180 72 l-14 18 M180 72 l14 18", stroke=YEL, stroke_width=12)),
 "29": (P("M40 100 H216 L232 156 H24 Z", W), L(56, 156, 56, 210, 14, W), L(200, 156, 200, 210, 14, W), P("M96 128 l22 20 l44 -42", stroke=RED, stroke_width=13)),
 "30": (*[C(128 + 62 * __import__("math").cos(i * 1.0472), 128 + 62 * __import__("math").sin(i * 1.0472), 25, W) for i in range(6)], C(128, 128, 22, YEL)),
 "31": (R(40, 140, 176, 60, W, 6), P("M80 140 V92 M128 140 V70 M176 140 V92", stroke=W, stroke_width=13), *[P("M%d %d q-26 -6 -26 -34 q26 0 26 34 q0 -34 26 -34 q0 28 -26 34 Z" % (x, y), YEL, stroke_width=5) for x, y in ((80, 98), (128, 76), (176, 98))]),
 "32": (E(128, 180, 84, 30, W), E(128, 176, 52, 15, INK), P("M184 44 L132 158", stroke=W, stroke_width=14), P("M112 146 l38 18 q-20 34 -46 22 Z", W)),
 "33": (*[P("M%d %d v-62 l34 -8 v62" % (x, y), stroke=W, stroke_width=10) + E(x - 11, y, 15, 11, W) + E(x + 23, y - 8, 15, 11, W) for x, y in ((72, 116), (156, 116), (72, 206), (156, 206))],),
 "34": (C(98, 128, 48, "none", stroke=W, stroke_width=17), C(158, 128, 48, "none", stroke=W, stroke_width=17)),
 "35": (R(54, 44, 148, 170, W, 4), *[L(54, 44 + i * 42, 202, 44 + i * 42, 8) + C(128, 66 + i * 42, 7, INK) for i in range(4)]),
 "36": (E(128, 112, 58, 76, W), E(128, 112, 40, 58, "#8fc4e8", stroke_width=5), P("M128 188 V214 M92 214 h72", stroke=W, stroke_width=13), P("M108 96 l22 -26", stroke=W, stroke_width=9)),
 "37": (R(50, 52, 156, 152, W, 4), T(128, 160, "三十", 60)),
 "38": (P("M40 178 V96 M40 150 H216 V178 M216 150 q0 -34 -40 -34 H104 V150", stroke=W, stroke_width=15), C(72, 124, 17, W), T(172, 96, "z", 52, W), T(206, 64, "z", 34, W)),
}
for n, s in CR10.items(): crest(n, *s)

if __name__ == "__main__":
    want = set(sys.argv[1:]); k = 0
    for n, svg in A.items():
        if n in _keep10 or (want and n not in want): continue
        cairosvg.svg2png(bytestring=svg.encode(), write_to=str(OUT / (n + ".png"))); k += 1
    print(k)
