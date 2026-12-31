"""絵を256色にして、ファイルを軽くする(見た目はほぼ同じ)。最後に1度動かす。要: pip install imagequant
使い方: python3 tools/art/shrink.py [名前の始まり…]"""
import multiprocessing as mp, pathlib, sys
import imagequant
from PIL import Image
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/placeholder"
SKIP = ("ground_", "scenery_noise", "uf_")      # 模様の計算に使う物と、なめらかな枠は、そのまま

def one(p):
    im = Image.open(p)
    if im.mode == "P": return
    q = imagequant.quantize_pil_image(im.convert("RGBA"), dithering_level=.8, max_colors=256); q.save(p, optimize=True)

if __name__ == "__main__":
    want = tuple(sys.argv[1:]) or ("",)
    with mp.Pool() as pool: pool.map(one, [p for p in sorted(OUT.glob("*.png")) if p.name.startswith(want) and not p.name.startswith(SKIP)], 8)
