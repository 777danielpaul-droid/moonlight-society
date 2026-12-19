import json, sys
from PIL import Image, ImageDraw

src = sys.argv[1]
dst = sys.argv[2]
x0, x1 = float(sys.argv[3]), float(sys.argv[4])
z0, z1 = float(sys.argv[5]), float(sys.argv[6])
scale = float(sys.argv[7]) if len(sys.argv) > 7 else 1.0  # Pixel pro Meter
details = (len(sys.argv) > 8 and sys.argv[8] == "detail")

d = json.load(open(src))
W = int((x1 - x0) * scale)
H = int((z1 - z0) * scale)
img = Image.new("RGB", (W, H), (14, 18, 30))
dr = ImageDraw.Draw(img)

def px(x, z):
    return ((x - x0) * scale, (z - z0) * scale)

step = 100 if scale < 1.5 else 50
for gx in range(int(x0 // step) * step, int(x1) + 1, step):
    dr.line([px(gx, z0), px(gx, z1)], fill=(28, 34, 52), width=1)
    dr.text(((gx - x0) * scale + 3, 2), f"x={gx}", fill=(90, 100, 130))
for gz in range(int(z0 // step) * step, int(z1) + 1, step):
    dr.line([px(x0, gz), px(x1, gz)], fill=(28, 34, 52), width=1)
    dr.text((4, (gz - z0) * scale + 2), f"z={gz}", fill=(90, 100, 130))

if details:
    for c in d.get("circles", []):
        cx, cz, r = c
        dr.ellipse([px(cx - r, cz - r), px(cx + r, cz + r)], outline=(70, 110, 80), width=1)
    for b in d.get("buildings", []):
        cx, cz, hx, hz, name = b
        dr.rectangle([px(cx - hx, cz - hz), px(cx + hx, cz + hz)], outline=(200, 120, 50), width=1)
        dr.text(px(cx + hx + 2, cz - 4), name[:18], fill=(200, 140, 80))

for s in d["segments"]:
    ax, az, bx, bz, w, major = s
    col = (90, 120, 190) if w >= 20 else ((70, 100, 160) if major else (55, 75, 120))
    dr.line([px(ax, az), px(bx, bz)], fill=col, width=max(2, int(w * scale)))
for p in d["plazas"]:
    cx, cz, r = p
    dr.ellipse([px(cx - r, cz - r), px(cx + r, cz + r)], outline=(220, 180, 80), width=2)
for m in d.get("misc", []):
    mx, mz, name = m
    x, y = px(mx, mz)
    dr.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(60, 220, 160))
    dr.text((x + 6, y - 5), name[:24], fill=(60, 220, 160))

img.save(dst)
print("saved", dst, W, H)
