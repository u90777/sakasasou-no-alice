#!/usr/bin/env python3
"""入れ替える技の絵(kit_*.png)と、置く物の絵を描く。使い方: python3 tools/art/gen_kit.py → repaint.py kit_ → shrink.py kit_"""
import math, os, sys
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_icons import P, S, INK, CREAM, GOLD, RED, GREEN, star
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "flat")
WOOD, SKY, VIO, DARK = "#b5774a", "#7fb8e0", "#8f78c8", "#3a3048"
BACK = {1: "#7a3b45", 2: "#3f4a86", 3: "#2f6b62", 4: "#7a5a2c"}


def seat(p, x, y, k=1.0, tilt=0.0, c=WOOD):
    def r(a):
        q = []
        for u, v in a:
            q.append((x + (u * math.cos(tilt) - v * math.sin(tilt)) * k, y + (u * math.sin(tilt) + v * math.cos(tilt)) * k))
        return q
    p.line(r([(-15, 4), (-19, 30)]), c, 5); p.line(r([(15, 4), (19, 30)]), c, 5)
    p.poly(r([(-16, -32), (16, -32), (16, -4), (-16, -4)]), c)
    p.poly(r([(-21, -3), (21, -3), (21, 7), (-21, 7)]), GOLD)


def chair(p):
    p.line([(12, 70), (30, 60)], CREAM, 5); p.line([(10, 50), (24, 44)], CREAM, 5)
    seat(p, 58, 46, 1.0, 0.6)

def opener(p):
    p.oval(33, 63, 20, 20, SKY); p.oval(33, 63, 9, 9, BACK[1], 3)
    p.poly([(44, 44), (76, 12), (86, 22), (54, 54)], SKY)
    p.poly(star(74, 66, 15, 8, .7), GOLD)

def stamp(p):
    p.oval(48, 20, 13, 13, RED); p.poly([(41, 30), (55, 30), (60, 52), (36, 52)], RED)
    p.rect(22, 50, 74, 64, WOOD, 3); p.line([(20, 80), (76, 80)], RED, 6)

def rapid(p):
    for i, y in enumerate((20, 40, 60, 80)):
        x = 10 + (i % 2) * 12
        p.line([(x, y), (x + 36, y)], CREAM, 5); p.poly([(x + 40, y - 9), (x + 62, y), (x + 40, y + 9)], GOLD, 3)

def vacuum(p):
    p.arc(48, 48, 34, 20, 300, SKY, 7); p.arc(48, 48, 20, 200, 480, CREAM, 6); p.oval(48, 48, 7, 7, GOLD)
    for a in (30, 150, 270):
        x, y = 48 + 40 * math.cos(math.radians(a)), 48 + 40 * math.sin(math.radians(a)); p.oval(x, y, 5, 5, RED, 3)

def clap(p):
    p.poly([(54, 6), (24, 50), (44, 50), (34, 90), (72, 40), (52, 40), (66, 6)], GOLD)
    p.line([(8, 30), (18, 36)], CREAM, 5); p.line([(80, 60), (90, 66)], CREAM, 5)

def trap(p):
    p.oval(48, 62, 38, 20, GOLD); p.oval(48, 62, 29, 13, DARK, 3)
    p.line([(48, 10), (48, 46)], CREAM, 7); p.poly([(34, 36), (62, 36), (48, 56)], CREAM)

def umbrella(p):
    p.line([(48, 40), (48, 78), (52, 84), (60, 82)], WOOD, 5)
    p.poly([(10, 50)] + [(48 + 38 * math.cos(math.radians(a)), 50 - 36 * math.sin(math.radians(a))) for a in range(170, 0, -10)] + [(86, 50), (73, 43), (60, 51), (48, 43), (36, 51), (23, 43)], SKY)
    p.line([(8, 14), (20, 22)], RED, 5); p.line([(88, 14), (76, 22)], RED, 5)

def pendulum(p):
    p.line([(24, 10), (70, 62)], CREAM, 5); p.oval(70, 64, 17, 17, GOLD); p.arc(24, 10, 66, 82, 60, CREAM, 4); p.oval(24, 10, 5, 5, RED)

def slide(p):
    p.poly([(8, 66), (60, 26), (88, 40), (40, 84)], SKY); p.line([(24, 66), (60, 38)], CREAM, 4, 0); p.line([(40, 72), (72, 46)], CREAM, 4, 0)
    p.line([(10, 32), (32, 18)], CREAM, 5)

def coat(p, x=48, y=48):
    p.line([(x, y + 4), (x, y + 42)], WOOD, 5)
    p.poly([(x - 14, y - 20), (x + 14, y - 20), (x + 30, y + 6), (x + 21, y + 14), (x + 24, y + 34), (x - 24, y + 34), (x - 21, y + 14), (x - 30, y + 6)], "#33528f")
    p.line([(x, y - 14), (x, y + 32)], GOLD, 3, 1); p.poly([(x - 14, y - 22), (x + 14, y - 22), (x + 8, y - 42), (x - 8, y - 42)], GOLD)

def decoy(p): coat(p)

def swap(p):
    p.arc(48, 48, 28, 200, 340, SKY, 8); p.poly([(66, 34), (90, 34), (78, 54)], SKY)
    p.arc(48, 48, 28, 20, 160, RED, 8); p.poly([(6, 62), (30, 62), (18, 42)], RED)

def light(p):
    p.poly([(30, 14), (66, 14), (80, 50), (16, 50)], GOLD); p.line([(48, 52), (48, 74)], CREAM, 6); p.rect(32, 74, 64, 82, WOOD, 3)
    for a in ((14, 62, 6, 74), (82, 62, 90, 74)): p.line([a[:2], a[2:]], CREAM, 5)

def stool(p):
    seat(p, 44, 50, 1.15); p.line([(76, 14), (76, 38)], GREEN, 8); p.line([(64, 26), (88, 26)], GREEN, 8)

def warm(p):
    p.poly([(20, 42), (68, 42), (62, 82), (26, 82)], CREAM); p.arc(68, 58, 11, -80, 90, CREAM, 6)
    for x in (32, 46, 60): p.line([(x, 34), (x + 4, 26), (x - 2, 18), (x + 3, 10)], RED, 4)

def abacus(p):
    p.rect(12, 16, 84, 80, WOOD, 5); p.rect(20, 24, 76, 72, DARK, 3, 2)
    for i, x in enumerate((30, 48, 66)):
        p.line([(x, 26), (x, 70)], CREAM, 3, 0)
        for j in range(3): p.oval(x, 34 + j * 12 + (i % 2) * 8, 8, 5, GOLD if j else RED, 2)

SLOT = dict(chair=1, opener=1, stamp=1, rapid=1, vacuum=2, clap=2, trap=2, umbrella=2, pendulum=3, slide=3, decoy=3, swap=3, light=4, stool=4, warm=4, abacus=4)

def ui_kit(p):   # メニューと、型の切り替え
    p.rect(10, 12, 50, 52, "#7a3b45", 8); p.rect(44, 42, 86, 84, "#2f6b62", 8)
    p.poly(star(30, 32, 12, 4, .4), GOLD, 2); p.poly(star(65, 63, 13, 4, .4), CREAM, 2)
    p.poly([(64, 14), (84, 24), (64, 34)], CREAM, 3); p.poly([(32, 62), (12, 72), (32, 82)], CREAM, 3)

if __name__ == "__main__":
    for n, s in SLOT.items():
        big = Image.new("RGBA", (128 * 4, 128 * 4), (0, 0, 0, 0)); d = ImageDraw.Draw(big)
        d.rounded_rectangle((8, 8, 504, 504), 80, fill="#e0b45c"); d.rounded_rectangle((28, 28, 484, 484), 64, fill=BACK[s])
        p = P(); globals()[n](p); im = p.im.resize((400, 400), Image.LANCZOS); big.alpha_composite(im, (56, 56))
        big.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, "kit_%s.png" % n))
    for n, f in dict(kit_decoy_body=lambda p: coat(p, 48, 50), kit_stool_body=lambda p: seat(p, 48, 50, 1.2, 0, "#8fae78"), kit_cap_body=lambda p: (p.poly(star(48, 48, 34, 12, .82), GOLD), p.oval(48, 48, 18, 18, RED))).items():
        p = P(); f(p); p.im.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, n + ".png"))
    p = P(); ui_kit(p); p.im.resize((96, 96), Image.LANCZOS).save(os.path.join(OUT, "ui_kit.png"))
