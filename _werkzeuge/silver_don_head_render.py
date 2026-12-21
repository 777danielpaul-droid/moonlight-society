#!/usr/bin/env python3
"""Kleiner Software-Renderer fuer den Kopf von silver_don.glb (Vorher/Nachher-Vergleich, ohne GPU/Fenster).

  python3 _werkzeuge/silver_don_head_render.py <glb> <ausgabe.png>   -> Reihe: Front, 35 Grad, 75 Grad
"""
import io
import json
import struct
import sys

import numpy as np
from PIL import Image

W = H = 560
YMIN, YMAX = 1.57, 1.83
CX = 0.0
HALF_W = (YMAX - YMIN) / 2.0


def parse(path):
    with open(path, "rb") as f:
        f.read(12)
        l, _ = struct.unpack("<II", f.read(8))
        j = json.loads(f.read(l))
        bl, _ = struct.unpack("<II", f.read(8))
        b = f.read(bl)
    return j, b


def acc(j, b, ai):
    a = j["accessors"][ai]
    bv = j["bufferViews"][a["bufferView"]]
    comp = {5126: np.float32, 5123: np.uint16, 5125: np.uint32}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(b, dtype=comp, count=a["count"] * n, offset=off).reshape(a["count"], n)


def sample(tex, u, v):
    h, w, _ = tex.shape
    x = np.clip(u * w - 0.5, 0, w - 1.001)
    y = np.clip(v * h - 0.5, 0, h - 1.001)
    x0 = x.astype(int)
    y0 = y.astype(int)
    fx = (x - x0)[..., None]
    fy = (y - y0)[..., None]
    c00 = tex[y0, x0]
    c10 = tex[y0, x0 + 1]
    c01 = tex[y0 + 1, x0]
    c11 = tex[y0 + 1, x0 + 1]
    return (c00 * (1 - fx) * (1 - fy) + c10 * fx * (1 - fy) + c01 * (1 - fx) * fy + c11 * fx * fy)


def render(path, yaw_deg):
    j, b = parse(path)
    prim = j["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    pos = acc(j, b, at["POSITION"]).astype(np.float64)
    nrm = acc(j, b, at["NORMAL"]).astype(np.float64)
    uv = acc(j, b, at["TEXCOORD_0"]).astype(np.float64)
    idx = acc(j, b, prim["indices"]).reshape(-1, 3).astype(np.int64)
    bv = j["bufferViews"][j["images"][0]["bufferView"]]
    off = bv.get("byteOffset", 0)
    tex = np.asarray(Image.open(io.BytesIO(b[off:off + bv["byteLength"]])).convert("RGB")).astype(np.float64)

    a = np.radians(yaw_deg)
    R = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    p = pos @ R.T
    n = nrm @ R.T
    keep = (pos[idx][:, :, 1] > 1.55).all(axis=1)
    tris = idx[keep]
    img = np.full((H, W, 3), 245.0)
    zbuf = np.full((H, W), -1e9)
    light = np.array([0.35, 0.5, 0.8])
    light /= np.linalg.norm(light)
    sx = lambda x: (x - CX + HALF_W) / (2 * HALF_W) * W
    sy = lambda y: (YMAX - y) / (YMAX - YMIN) * H
    for t in tris:
        P = p[t]
        fnv = np.cross(P[1] - P[0], P[2] - P[0])
        if fnv[2] <= 0:
            continue
        X = sx(P[:, 0])
        Y = sy(P[:, 1])
        x0, x1 = int(max(0, np.floor(X.min()))), int(min(W - 1, np.ceil(X.max())))
        y0, y1 = int(max(0, np.floor(Y.min()))), int(min(H - 1, np.ceil(Y.max())))
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        den = (Y[1] - Y[2]) * (X[0] - X[2]) + (X[2] - X[1]) * (Y[0] - Y[2])
        if abs(den) < 1e-9:
            continue
        l0 = ((Y[1] - Y[2]) * (gx - X[2]) + (X[2] - X[1]) * (gy - Y[2])) / den
        l1 = ((Y[2] - Y[0]) * (gx - X[2]) + (X[0] - X[2]) * (gy - Y[2])) / den
        l2 = 1 - l0 - l1
        m = (l0 >= 0) & (l1 >= 0) & (l2 >= 0)
        if not m.any():
            continue
        z = l0 * P[0, 2] + l1 * P[1, 2] + l2 * P[2, 2]
        zb = zbuf[y0:y1 + 1, x0:x1 + 1]
        m &= z > zb
        if not m.any():
            continue
        u = l0 * uv[t[0], 0] + l1 * uv[t[1], 0] + l2 * uv[t[2], 0]
        v = l0 * uv[t[0], 1] + l1 * uv[t[1], 1] + l2 * uv[t[2], 1]
        col = sample(tex, u, v)
        nn = l0[..., None] * n[t[0]] + l1[..., None] * n[t[1]] + l2[..., None] * n[t[2]]
        nn /= np.maximum(np.linalg.norm(nn, axis=2, keepdims=True), 1e-9)
        shade = 0.62 + 0.55 * np.clip((nn * light).sum(axis=2), 0, 1)
        col = np.clip(col * shade[..., None], 0, 255)
        sub = img[y0:y1 + 1, x0:x1 + 1]
        sub[m] = col[m]
        zb[m] = z[m]
    return Image.fromarray(img.astype(np.uint8))


def main():
    path, out = sys.argv[1], sys.argv[2]
    views = [render(path, a) for a in (0, 35, 75)]
    sheet = Image.new("RGB", (W * 3, H), (245, 245, 245))
    for i, v in enumerate(views):
        sheet.paste(v, (i * W, 0))
    sheet.save(out)
    print("gespeichert:", out)


if __name__ == "__main__":
    main()
