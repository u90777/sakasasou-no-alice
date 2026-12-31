# アイコンの明るい所をにじませる
from PIL import Image, ImageFilter, ImageChops, ImageEnhance
import numpy as np
def post(im):   # 明るい所のにじみ
    im=im.convert('RGB'); w=im.width; a=np.asarray(im).astype(float)/255
    k=np.clip((a[...,0]-.62)/.38,0,1)[...,None]*np.clip((a[...,0]-a[...,2])*3.2,0,1)[...,None]
    src=Image.fromarray((a*k*255).astype('uint8')); g=np.zeros_like(a)
    for r,s in((.02,.22),(.06,.30),(.15,.42)): g+=np.asarray(src.filter(ImageFilter.GaussianBlur(w*r))).astype(float)/255*s
    g*=np.array([1,.72,.45]); return Image.fromarray((np.clip(1-(1-a)*(1-np.clip(g,0,1)),0,1)*255).astype('uint8'))


if __name__ == "__main__":
    import sys
    post(Image.open(sys.argv[1])).save(sys.argv[2])
