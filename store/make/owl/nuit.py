import sys, numpy as np
from PIL import Image, ImageFilter
def night(src, dst):
    im = Image.open(src).convert('RGBA')
    a = np.asarray(im).astype(np.float32)/255
    rgb, al = a[...,:3], a[...,3:]
    lin = np.where(rgb<=0.04045, rgb/12.92, ((rgb+0.055)/1.055)**2.4)
    lum = (lin*[0.2126,0.7152,0.0722]).sum(-1,keepdims=True)
    gray = np.repeat(lum,3,-1)
    desat = gray + (lin-gray)*0.55
    shadow = np.array([0.020,0.028,0.070]); light = np.array([0.62,0.68,0.86])
    t = np.clip(lum*1.15,0,1)**0.85
    tone = shadow*(1-t) + light*t
    out = desat*0.45 + tone*0.55*(0.35+lum)
    out *= 0.7
    H,W = al.shape[:2]
    mask = Image.fromarray((al[...,0]*255).astype(np.uint8))
    inner = np.asarray(mask.filter(ImageFilter.MinFilter(9))).astype(np.float32)/255
    edge = np.clip(al[...,0]-inner,0,1)
    yy,xx = np.mgrid[0:H,0:W]
    side = np.clip(((xx/W)-0.35)*1.4 + (0.55-(yy/H))*1.2,0,1)
    rim = (edge*side)[...,None]
    moon = np.array([0.55,0.68,1.0])
    out = out*(1-rim*0.55) + moon*rim*0.55
    srgb = np.where(out<=0.0031308, out*12.92, 1.055*np.clip(out,0,None)**(1/2.4)-0.055)
    res = np.concatenate([np.clip(srgb,0,1), al], -1)
    Image.fromarray((res*255).astype(np.uint8)).save(dst)
for n in sys.argv[2:]:
    night(f"{sys.argv[1]}/{n}.png", f"{sys.argv[1]}/{n}-nuit.png")
