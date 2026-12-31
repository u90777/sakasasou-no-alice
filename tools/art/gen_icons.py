"""画面のボタンの絵(assets/placeholder/ui_*.png)を描く。使い方: python3 tools/art/gen_icons.py"""
import math
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "placeholder")
S = 5  # 大きく描いてから縮める
INK, CREAM, GOLD, BLUE, RED, GREEN = "#1d1a26", "#fbf4e2", "#efc461", "#6f96d6", "#d9626a", "#7fbf8a"


class P:
    def __init__(self):
        self.im = Image.new("RGBA", (96 * S, 96 * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def pts(self, a):
        return [(x * S, y * S) for x, y in a]

    def poly(self, a, c, w=4):
        q = self.pts(a)
        self.d.line(q + [q[0], q[1]], fill=INK, width=int(w * 2 * S), joint="curve")
        self.d.polygon(q, fill=c)

    def line(self, a, c=CREAM, w=6, o=3.5):
        q = self.pts(a)
        for col, ww in ((INK, w + o * 2), (c, w)):
            self.d.line(q, fill=col, width=int(ww * S), joint="curve")
            for x, y in (q[0], q[-1]):
                r = ww * S / 2
                self.d.ellipse((x - r, y - r, x + r, y + r), fill=col)

    def oval(self, x, y, rx, ry, c, o=4):
        self.d.ellipse(((x - rx - o) * S, (y - ry - o) * S, (x + rx + o) * S, (y + ry + o) * S), fill=INK)
        if c:
            self.d.ellipse(((x - rx) * S, (y - ry) * S, (x + rx) * S, (y + ry) * S), fill=c)

    def rect(self, x0, y0, x1, y1, c, r=6, o=4):
        self.d.rounded_rectangle(((x0 - o) * S, (y0 - o) * S, (x1 + o) * S, (y1 + o) * S), (r + o) * S, fill=INK)
        self.d.rounded_rectangle((x0 * S, y0 * S, x1 * S, y1 * S), r * S, fill=c)

    def arc(self, x, y, r, a, b, c=CREAM, w=6, o=3.5):
        self.line([(x + r * math.cos(math.radians(t)), y + r * math.sin(math.radians(t))) for t in [a + (b - a) * i / 40 for i in range(41)]], c, w, o)


def star(cx, cy, r, n=5, k=0.45, turn=-90):
    return [(cx + (r if i % 2 == 0 else r * k) * math.cos(math.radians(turn + 180 / n * i)), cy + (r if i % 2 == 0 else r * k) * math.sin(math.radians(turn + 180 / n * i))) for i in range(n * 2)]


def sword(p):
    p.poly([(80, 12), (84, 16), (82, 30), (42, 66), (31, 55), (67, 14)], CREAM)
    p.line([(26, 48), (50, 72)], GOLD, 8)
    p.line([(33, 63), (18, 78)], "#a8734a", 9)
    p.oval(16, 80, 5, 5, GOLD, 3)


def roll(p):
    for y, x in ((30, 14), (50, 8), (70, 18)):
        p.line([(x, y), (x + 22, y)], BLUE, 5)
    p.poly([(44, 18), (84, 48), (44, 78), (52, 48)], CREAM)


def ult(p):
    p.poly([(48, 6), (72, 34), (57, 34), (57, 46), (39, 46), (39, 34), (24, 34)], GOLD)
    p.poly([(48, 90), (72, 62), (57, 62), (57, 50), (39, 50), (39, 62), (24, 62)], CREAM)


def bag(p):
    p.arc(48, 30, 15, 180, 360, GOLD, 6)
    p.poly([(22, 32), (74, 32), (84, 82), (12, 82)], "#c98b56")
    p.rect(36, 46, 60, 60, GOLD, 4, 3)


def warp(p):
    p.rect(26, 12, 70, 86, GOLD, 4)
    p.d.rectangle((33 * S, 19 * S, 63 * S, 86 * S), fill="#3a2f58")
    p.poly([(33, 19), (52, 27), (52, 88), (33, 84)], CREAM, 3)
    p.oval(46, 57, 2.5, 2.5, GOLD, 2)


def bed(p):
    p.line([(12, 26), (12, 80)], "#a8734a", 8)
    p.line([(86, 46), (86, 80)], "#a8734a", 8)
    p.rect(14, 54, 84, 68, BLUE, 4)
    p.oval(28, 46, 11, 7, CREAM)


def menu(p):
    for x in (28, 68):
        for y in (28, 68):
            p.rect(x - 13, y - 13, x + 13, y + 13, GOLD if (x, y) == (28, 28) else CREAM, 5)


def quest(p):
    p.poly([(22, 14), (74, 14), (74, 84), (22, 84)], CREAM)
    for y in (32, 48, 64):
        p.d.line(p.pts([(42, y), (66, y)]), fill=INK, width=5 * S)
        p.oval(32, y, 2.5, 2.5, RED, 1)


def gmap(p):
    p.poly([(12, 24), (36, 14), (60, 24), (84, 14), (84, 72), (60, 82), (36, 72), (12, 82)], CREAM)
    p.d.line(p.pts([(36, 14), (36, 72)]), fill="#b8ad93", width=3 * S)
    p.d.line(p.pts([(60, 24), (60, 82)]), fill="#b8ad93", width=3 * S)
    p.d.line(p.pts([(22, 66), (34, 52), (48, 58), (62, 40)]), fill=BLUE, width=5 * S)
    p.oval(66, 36, 6, 6, RED, 3)


def tree(p):
    p.line([(48, 88), (48, 46)], "#a8734a", 8)
    for a, b in (((48, 62), (26, 44)), ((48, 62), (70, 44))):
        p.line([a, b], "#a8734a", 5)
    for x, y, c in ((48, 24, GOLD), (24, 40, GREEN), (72, 40, GREEN)):
        p.oval(x, y, 11, 11, c)


def party(p):
    for x, c in ((30, BLUE), (66, RED)):
        p.poly([(x - 18, 84), (x - 12, 50), (x + 12, 50), (x + 18, 84)], c)
        p.oval(x, 34, 13, 13, CREAM)


def tool(p):
    p.poly([(38, 14), (58, 14), (58, 32), (76, 76), (70, 86), (26, 86), (20, 76), (38, 32)], CREAM)
    p.d.polygon(p.pts([(31, 54), (65, 54), (74, 77), (69, 84), (27, 84), (22, 77)]), fill=GREEN)
    p.rect(35, 10, 61, 17, GOLD, 3, 3)


def emote(p):
    p.oval(48, 50, 34, 34, GOLD)
    for x in (36, 60):
        p.oval(x, 42, 3.5, 5, INK, 0)
    p.d.arc((30 * S, 38 * S, 66 * S, 72 * S), 20, 160, fill=INK, width=5 * S)


def book(p):
    p.poly([(48, 24), (84, 16), (84, 74), (48, 82), (12, 74), (12, 16)], CREAM)
    p.d.line(p.pts([(48, 24), (48, 82)]), fill=INK, width=4 * S)
    for i in range(3):
        p.d.line(p.pts([(20, 32 + i * 12), (40, 36 + i * 12)]), fill="#a59a82", width=4 * S)
    p.poly([(60, 20), (72, 17), (72, 46), (66, 40), (60, 48)], RED, 2)


def craft(p):
    p.line([(26, 80), (62, 40)], "#a8734a", 9)
    p.poly([(42, 26), (58, 12), (86, 40), (70, 54)], "#c9ccd6")


def pet(p):
    p.oval(48, 62, 19, 16, CREAM)
    for x, y in ((22, 42), (38, 26), (58, 26), (74, 42)):
        p.oval(x, y, 7, 9, CREAM)


def wear(p):
    p.poly([(34, 16), (62, 16), (88, 34), (78, 50), (68, 44), (68, 84), (28, 84), (28, 44), (18, 50), (8, 34)], BLUE)
    p.d.arc((36 * S, 2 * S, 60 * S, 28 * S), 10, 170, fill=INK, width=4 * S)


def collect(p):
    p.poly([(14, 40), (82, 40), (82, 82), (14, 82)], "#c98b56")
    p.poly([(10, 26), (86, 26), (86, 42), (10, 42)], GOLD)
    p.rect(42, 40, 54, 54, CREAM, 3, 3)


def record(p):
    p.oval(48, 48, 34, 34, CREAM)
    p.line([(48, 26), (48, 50), (64, 58)], RED, 6, 0)


def depth(p):
    p.poly([(12, 18), (32, 18), (32, 38), (52, 38), (52, 58), (72, 58), (72, 78), (86, 78), (86, 86), (12, 86)], CREAM)
    p.poly([(66, 14), (82, 14), (82, 32), (90, 32), (74, 50), (58, 32), (66, 32)], GOLD, 3)


def job(p):
    p.poly([(28, 18), (68, 18), (64, 62), (32, 62)], "#4c4363")
    p.d.rectangle((31 * S, 48 * S, 65 * S, 57 * S), fill=RED)
    p.oval(48, 68, 36, 8, "#4c4363")


def boss(p):
    p.poly([(12, 76), (10, 28), (30, 48), (48, 18), (66, 48), (86, 28), (84, 76)], GOLD)
    p.oval(48, 62, 5, 5, RED, 2)


def key(p):
    p.line([(44, 48), (84, 48), (84, 62)], GOLD, 8)
    p.line([(70, 48), (70, 60)], GOLD, 8)
    p.oval(28, 48, 18, 18, GOLD)
    p.oval(28, 48, 6, 6, None, 1)


def guild(p):
    p.line([(20, 10), (20, 88)], "#a8734a", 7)
    p.poly([(24, 14), (82, 14), (68, 34), (82, 54), (24, 54)], RED)


def ach(p):
    p.poly([(34, 52), (24, 88), (40, 80), (48, 90), (56, 80), (72, 88), (62, 52)], RED)
    p.oval(48, 38, 25, 25, GOLD)
    p.d.polygon(p.pts(star(48, 38, 16)), fill=CREAM)


def prob(p):
    p.rect(18, 18, 78, 78, CREAM, 12)
    for x, y in ((34, 34), (62, 34), (48, 48), (34, 62), (62, 62)):
        p.oval(x, y, 4.5, 4.5, RED if (x, y) == (48, 48) else INK, 0)


def settings(p):
    a = []
    for i in range(8):
        for t, r in ((-15, 38), (15, 38), (18, 28), (27, 28)):
            q = math.radians(45 * i + t)
            a.append((48 + r * math.cos(q), 48 + r * math.sin(q)))
    p.poly(a, CREAM)
    p.oval(48, 48, 9, 9, "#4c4363", 4)


def leave(p):
    p.rect(14, 14, 56, 82, "#c98b56", 4)
    p.line([(44, 48), (78, 48)], CREAM, 9)
    p.poly([(70, 30), (90, 48), (70, 66)], CREAM)


def talk(p):
    p.poly([(12, 18), (84, 18), (84, 62), (46, 62), (28, 82), (30, 62), (12, 62)], CREAM)
    for x in (30, 48, 66):
        p.oval(x, 40, 4.5, 4.5, INK, 0)


def look(p):
    p.oval(40, 40, 24, 24, CREAM)
    p.line([(60, 60), (82, 82)], GOLD, 10)


def best(p):
    p.poly([(48, 8), (84, 46), (62, 46), (62, 86), (34, 86), (34, 46), (12, 46)], GREEN)


def flower(p):
    p.line([(46, 6), (48, 40)], GREEN, 6)
    p.poly([(48, 38), (68, 50), (78, 76), (60, 70), (48, 90), (36, 70), (18, 76), (28, 50)], CREAM)
    p.oval(48, 60, 5, 5, GOLD, 0)


def button(p):
    p.oval(48, 48, 36, 36, RED)
    p.oval(48, 48, 25, 25, "#b8434b", 2)
    for x, y in ((40, 40), (56, 40), (40, 56), (56, 56)):
        p.oval(x, y, 4, 4, INK, 0)


def power(p):
    for i, (h, c) in enumerate(((26, BLUE), (42, GREEN), (62, GOLD))):
        p.rect(14 + i * 25, 82 - h, 32 + i * 25, 82, c, 3)


def pillar(p):
    p.rect(34, 10, 62, 84, "#c99b66", 3)
    for y, w in ((24, 14), (38, 9), (52, 16), (66, 11)):
        p.line([(36, y), (36 + w, y)], INK, 3, 0)
    p.line([(76, 78), (76, 22)], GOLD, 5)
    p.poly([(76, 12), (86, 28), (66, 28)], GOLD, 3)


def menu10(p):
    p.poly([(12, 40), (84, 40), (92, 62), (4, 62)], CREAM)
    p.poly([(36, 40), (60, 40), (63, 62), (33, 62)], "#d9883a", 2)
    p.poly([(60, 40), (84, 40), (92, 62), (63, 62)], "#3d5290", 2)
    p.line([(16, 64), (16, 86)], CREAM, 5)
    p.line([(80, 64), (80, 86)], CREAM, 5)
    p.oval(48, 28, 15, 6, CREAM)


def rep(p):
    p.oval(32, 34, 13, 13, CREAM)
    p.oval(64, 34, 13, 13, GOLD)
    p.poly([(12, 80), (18, 56), (46, 56), (50, 80)], CREAM)
    p.poly([(46, 80), (50, 56), (78, 56), (84, 80)], GOLD)


def dig(p):
    p.poly([(10, 24), (36, 14), (60, 24), (86, 14), (86, 72), (60, 82), (36, 72), (10, 82)], "#e8d3a2")
    p.line([(56, 38), (72, 54)], RED, 6, 2)
    p.line([(72, 38), (56, 54)], RED, 6, 2)
    p.line([(22, 62), (34, 50), (46, 56)], INK, 3, 0)


def garden(p):
    p.rect(12, 58, 84, 82, "#8a5a3a", 5)
    for x in (30, 66):
        p.line([(x, 58), (x, 34)], GREEN, 5)
        p.poly([(x, 38), (x - 15, 30), (x - 9, 16), (x, 26)], GREEN, 3)
        p.poly([(x, 38), (x + 15, 30), (x + 9, 16), (x, 26)], GREEN, 3)


def letter(p):
    p.rect(12, 26, 84, 74, CREAM, 4)
    p.line([(14, 30), (48, 54), (82, 30)], INK, 4, 0)
    p.oval(48, 54, 7, 7, RED, 2)


def sight(p):
    p.poly([(14, 80), (40, 34), (54, 54), (64, 42), (86, 80)], GREEN)
    p.line([(40, 36), (40, 12)], CREAM, 4, 3)
    p.poly([(42, 12), (66, 20), (42, 28)], RED, 3)
    p.oval(74, 22, 8, 8, GOLD, 3)


ALL = dict(sight=sight, button=button, power=power, pillar=pillar, menu10=menu10, rep=rep, dig=dig, garden=garden, letter=letter, flower=flower, attack=sword, roll=roll, ult=ult, bag=bag, warp=warp, bed=bed, menu=menu, quest=quest, map=gmap, tree=tree, party=party, tool=tool, emote=emote, book=book,
           craft=craft, pet=pet, wear=wear, collect=collect, record=record, depth=depth, job=job, boss=boss, key=key, guild=guild, ach=ach, prob=prob, settings=settings, leave=leave, talk=talk, look=look, best=best)

if __name__ == "__main__":
    for name, f in ALL.items():
        p = P()
        f(p)
        p.im.resize((96, 96), Image.LANCZOS).save(os.path.join(OUT, "ui_%s.png" % name), optimize=True)
    print(len(ALL), "個")
