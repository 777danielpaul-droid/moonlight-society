import sys
from PIL import Image, ImageDraw
# usage: probe_compose.py dir car_id
d, cid = sys.argv[1], sys.argv[2]
def grid(img, flip_x):
    dr = ImageDraw.Draw(img)
    w, h = img.size
    cx, cy = w/2, h/2
    ppm = 240.0
    for i in range(-5, 6):
        x = i*0.25
        px = cx + (x*ppm)*(1 if not flip_x else -1)
        col = (255, 255, 0) if i % 4 == 0 else (255, 120, 0)
        dr.line([(px, 0), (px, h)], fill=col if i % 2 == 0 else (0, 200, 255), width=1)
        if i % 2 == 0: dr.text((px+2, 2), "%.2f" % x, fill=(255, 255, 255))
    for j in range(-6, 7):
        y = 0.8 + j*0.25
        py = cy - (y-0.8)*ppm
        if 0 <= py <= h:
            dr.line([(0, py), (w, py)], fill=(255, 255, 0) if j % 2 == 0 else (0, 200, 255), width=1)
            if j % 2 == 0: dr.text((2, py+2), "y%.2f" % y, fill=(255, 255, 255))
    return img
# Front-Kamera schaut nach +z: Welt +x erscheint links; Heck-Kamera schaut nach -z: Welt +x rechts
f = grid(Image.open(f"{d}/{cid}_front.png").convert("RGB"), True)
r = grid(Image.open(f"{d}/{cid}_rear.png").convert("RGB"), False)
out = Image.new("RGB", (1280, 1440))
out.paste(f, (0, 0)); out.paste(r, (0, 720))
out = out.resize((960, 1080))
out.save(f"{d}/{cid}_probe.png")
