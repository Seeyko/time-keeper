import sys, numpy as np
from PIL import Image, ImageFilter
from collections import deque
src, outdir = sys.argv[1], sys.argv[2]
im = Image.open(src).convert('RGB')
a = np.asarray(im).astype(np.int32)
H, W = a.shape[:2]
def flood(seeds, ref, tol):
    d = np.sqrt(((a - np.array(ref))**2).sum(-1))
    ok = d < tol
    seen = np.zeros((H, W), bool)
    q = deque()
    for s in seeds:
        if ok[s]: seen[s] = True; q.append(s)
    while q:
        y, x = q.popleft()
        for dy, dx in ((1,0),(-1,0),(0,1),(0,-1)):
            ny, nx = y+dy, x+dx
            if 0 <= ny < H and 0 <= nx < W and not seen[ny, nx] and ok[ny, nx]:
                seen[ny, nx] = True; q.append((ny, nx))
    return seen
border = [(0, x) for x in range(W)] + [(H-1, x) for x in range(W)] + [(y, 0) for y in range(H)] + [(y, W-1) for y in range(H)]
bg = flood(border, (247, 235, 220), 34)
alpha = Image.fromarray(((~bg) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1.2))
owl = im.copy(); owl.putalpha(alpha)
owl.save(f'{outdir}/owl-alpha.png')
dial = flood([(691, 512), (640, 440), (640, 590), (740, 470), (740, 560), (600, 512)], (240, 225, 200), 40)
np.save(f'{outdir}/dial.npy', dial)
print('bg', bg.mean(), 'dial px', dial.sum())
