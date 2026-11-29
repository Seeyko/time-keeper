import sys, numpy as np
from PIL import Image, ImageFilter
d = sys.argv[1]; out = sys.argv[2]
owl = Image.open(f'{d}/owl-alpha.png').convert('RGBA')
dial = np.load(f'{d}/dial.npy')
exec(open('store/make/owl/nuit.py').read().split('for n in')[0])
night(f'{d}/owl-alpha.png', f'{d}/owl-nuit.png')
n = np.asarray(Image.open(f'{d}/owl-nuit.png')).astype(np.float32)/255
H, W = n.shape[:2]
yy, xx = np.mgrid[0:H, 0:W]
r = np.sqrt(((xx-W/2)/W)**2 + ((yy-H*0.42)/H)**2)
ground = np.array([0x05,0x07,0x0D])/255; top = np.array([0x16,0x1C,0x2E])/255
bg = ground + (top-ground)*np.clip(1-r*1.8,0,1)[...,None]
lume = np.array([0xA6,0xF2,0xC8])/255
dm = Image.fromarray((dial*255).astype(np.uint8))
glow = np.asarray(dm.filter(ImageFilter.GaussianBlur(28))).astype(np.float32)/255
core = np.asarray(dm.filter(ImageFilter.GaussianBlur(1.5))).astype(np.float32)/255
rgb = bg*(1-n[...,3:]) + n[...,:3]*n[...,3:]
rgb = rgb + lume*glow[...,None]*0.35
src = np.asarray(Image.open(f'{d}/src.png').convert('RGB')).astype(np.float32)/255
lum = (src*[0.2126,0.7152,0.0722]).sum(-1, keepdims=True)
dialc = lume*(0.55+0.45*lum)
rgb = rgb*(1-core[...,None]) + dialc*core[...,None]
Image.fromarray((np.clip(rgb,0,1)*255).astype(np.uint8)).save(f'{out}/icon-dark.png')
a = np.asarray(owl).astype(np.float32)/255
g = (a[...,:3]*[0.2126,0.7152,0.0722]).sum(-1)
g = np.clip((g-0.08)/0.9, 0, 1)
g = np.maximum(g, core*1.0)
t = g*a[...,3]
Image.fromarray((t*255).astype(np.uint8)).convert('RGB').save(f'{out}/icon-tinted.png')
