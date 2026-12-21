#!/usr/bin/env python3
"""Silver Don: Gesicht neu texturieren.

Das Meshy-Modell hat die ganze Kopf-Textur in einem nur ~205 px hohen Streifen (4096x2048 Atlas): das Gesicht ist darum
verwaschen und zackig. Dieses Skript
  1. sichert das Original (_werkzeuge/_backup/silver_don_original.glb, es wird IMMER davon ausgegangen -> wiederholbar),
  2. projiziert das Referenzbild (T-Pose, aus dem das Modell erzeugt wurde) frontal auf alle nach vorn zeigenden
     Kopf-Dreiecke, mit einer eigenen, hoch aufgeloesten Textur-Kachel unter dem alten Atlas,
  3. glaettet die Normalen am Kopf (weniger Facetten),
  4. schreibt assets/models/special/silver_don.glb neu (Skelett, Gewichte, Animation bleiben unveraendert).

Aufruf:  python3 _werkzeuge/silver_don_face_fix.py
"""
import io
import json
import os
import shutil
import struct
import sys

import numpy as np
from PIL import Image, ImageFilter

SRC = "assets/models/special/silver_don.glb"
BAK = "_werkzeuge/_backup/silver_don_original.glb"
REF = "_werkzeuge/_ref_tmp/ref_tpose.png"

# Abbildung Modell (Meter) -> Referenzbild (Pixel), aus dem Silhouetten-Vergleich bestimmt
REF_S = 691.1        # Pixel pro Meter (Hoehe)
REF_CX = 615.5       # Bildmitte (Modell x = 0)
REF_TOP = 7.0        # Bildzeile der Kopfspitze (Modell y = 1.8)
CROP = (540, 0, 690, 150)   # x0, y0, x1, y1 im Referenzbild (Kopf + etwas Rand)
TILE = 1536          # Kantenlaenge der neuen Gesichts-Kachel im Atlas
PAD = 8              # Randpuffer gegen Mip-Map-Ausbluten
ORIG_W, ORIG_H = 4096, 2048


def parse_glb(path):
    with open(path, "rb") as f:
        f.read(12)
        l, _ = struct.unpack("<II", f.read(8))
        j = json.loads(f.read(l))
        bl, _ = struct.unpack("<II", f.read(8))
        binb = f.read(bl)
    return j, binb


def read_acc(j, binb, ai):
    a = j["accessors"][ai]
    bv = j["bufferViews"][a["bufferView"]]
    comp = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(binb, dtype=comp, count=a["count"] * n, offset=off).reshape(a["count"], n)


def view_bytes(j, binb, vi):
    bv = j["bufferViews"][vi]
    off = bv.get("byteOffset", 0)
    return binb[off:off + bv["byteLength"]]


def white_background_fill(img):
    """Weissen Hintergrund (vom Rand aus erreichbar) durch die naechsten Bildfarben ersetzen, damit Haare/Bart
    am Rand der Projektion nicht weiss ausfransen."""
    a = np.asarray(img).astype(np.float32)
    h, w, _ = a.shape
    white = a.min(axis=2) >= 238
    bg = np.zeros((h, w), bool)
    bg[0, :] |= white[0, :]
    bg[-1, :] |= white[-1, :]
    bg[:, 0] |= white[:, 0]
    bg[:, -1] |= white[:, -1]
    for _ in range(h + w):                      # Flutung von den Raendern
        grow = bg.copy()
        grow[1:, :] |= bg[:-1, :]
        grow[:-1, :] |= bg[1:, :]
        grow[:, 1:] |= bg[:, :-1]
        grow[:, :-1] |= bg[:, 1:]
        grow &= white
        if (grow == bg).all():
            break
        bg = grow
    valid = ~bg
    out = a.copy()
    for _ in range(80):                         # Farben von innen nach aussen ziehen
        if valid.all():
            break
        acc = np.zeros_like(out)
        cnt = np.zeros((h, w), np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            v = np.roll(valid, (dy, dx), axis=(0, 1))
            o = np.roll(out, (dy, dx), axis=(0, 1))
            acc += o * v[..., None]
            cnt += v
        fill = (~valid) & (cnt > 0)
        out[fill] = acc[fill] / cnt[fill][:, None]
        valid |= fill
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)), bg


def main():
    os.makedirs(os.path.dirname(BAK), exist_ok=True)
    if not os.path.exists(BAK):
        shutil.copy(SRC, BAK)
        print("Original gesichert:", BAK)
    j, binb = parse_glb(BAK)
    prim = j["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    pos = read_acc(j, binb, at["POSITION"]).astype(np.float32)
    nrm = read_acc(j, binb, at["NORMAL"]).astype(np.float32)
    uv = read_acc(j, binb, at["TEXCOORD_0"]).astype(np.float32)
    jt = read_acc(j, binb, at["JOINTS_0"]).astype(np.uint16)
    wt = read_acc(j, binb, at["WEIGHTS_0"]).astype(np.float32)
    idx = read_acc(j, binb, prim["indices"]).reshape(-1).astype(np.uint32)
    n_old = len(pos)

    skin = j["skins"][0]
    jnames = [j["nodes"][i]["name"] for i in skin["joints"]]
    hi = jnames.index("Head")
    w_head = np.where(jt == hi, wt, 0.0).sum(axis=1)
    head = w_head > 0.5

    tris = idx.reshape(-1, 3).astype(np.int64)
    p0, p1, p2 = pos[tris[:, 0]], pos[tris[:, 1]], pos[tris[:, 2]]
    fn = np.cross(p1 - p0, p2 - p0)                      # Laenge = 2 * Flaeche
    fl = np.linalg.norm(fn, axis=1)
    fnu = fn / np.maximum(fl, 1e-12)[:, None]
    agree = (fnu * nrm[tris[:, 0]]).sum(axis=1)
    if (agree > 0).mean() < 0.5:
        print("Windungsrichtung umgekehrt erkannt -> Flaechennormalen gedreht")
        fn, fnu = -fn, -fnu
    tri_head = head[tris].all(axis=1)
    sel = tri_head & (fnu[:, 2] > 0.2)
    print("Kopf-Dreiecke: %d, davon nach vorn: %d" % (tri_head.sum(), sel.sum()))

    # --- neue Vertices fuer die ausgewaehlten Dreiecke (eigene UVs, Nahtknoten werden verdoppelt) ---
    orig_ids = np.unique(tris[sel])
    remap = -np.ones(n_old, np.int64)
    remap[orig_ids] = n_old + np.arange(len(orig_ids))
    tris2 = tris.copy()
    tris2[sel] = remap[tris[sel]]
    pos2 = np.concatenate([pos, pos[orig_ids]])
    nrm2 = np.concatenate([nrm, nrm[orig_ids]])
    jt2 = np.concatenate([jt, jt[orig_ids]])
    wt2 = np.concatenate([wt, wt[orig_ids]])
    head2 = np.concatenate([head, head[orig_ids]])

    # --- Atlas: alter Atlas oben, neue Gesichts-Kachel darunter ---
    old_img = Image.open(io.BytesIO(view_bytes(j, binb, j["images"][0]["bufferView"]))).convert("RGB")
    assert old_img.size == (ORIG_W, ORIG_H), old_img.size
    atlas_h = ORIG_H + TILE + 2 * PAD
    ref = Image.open(REF).convert("RGB")
    face = ref.crop(CROP)
    face, bg = white_background_fill(face)
    face_up = face.resize((TILE, TILE), Image.LANCZOS)
    face_up = face_up.filter(ImageFilter.UnsharpMask(radius=3, percent=140, threshold=1))
    tile = np.pad(np.asarray(face_up), ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge")
    atlas = Image.new("RGB", (ORIG_W, atlas_h), (0, 0, 0))
    atlas.paste(old_img, (0, 0))
    atlas.paste(Image.fromarray(tile), (0, ORIG_H))
    tx, ty = PAD, ORIG_H + PAD

    uv2 = np.concatenate([uv, np.zeros((len(orig_ids), 2), np.float32)])
    uv2[:n_old, 1] *= ORIG_H / atlas_h
    px = REF_CX + pos2[n_old:, 0] * REF_S
    py = REF_TOP + (1.8 - pos2[n_old:, 1]) * REF_S
    cu = np.clip((px - CROP[0]) / (CROP[2] - CROP[0]), 0.002, 0.998)
    cv = np.clip((py - CROP[1]) / (CROP[3] - CROP[1]), 0.002, 0.998)
    uv2[n_old:, 0] = (tx + cu * TILE) / ORIG_W
    uv2[n_old:, 1] = (ty + cv * TILE) / atlas_h

    # --- Normalen am Kopf glaetten (Positionen verschweissen) ---
    t_head2 = head2[tris2].all(axis=1)
    key = np.round(pos2 * 1e4).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    acc = np.zeros((inv.max() + 1, 3), np.float64)
    a2 = pos2[tris2[:, 0]]
    b2 = pos2[tris2[:, 1]]
    c2 = pos2[tris2[:, 2]]
    fn2 = np.cross(b2 - a2, c2 - a2) * (1.0 if (agree > 0).mean() >= 0.5 else -1.0)
    for k in range(3):
        np.add.at(acc, inv[tris2[t_head2, k]], fn2[t_head2])
    sm = acc[inv]
    ln = np.linalg.norm(sm, axis=1)
    use = head2 & (ln > 1e-9)
    nrm2[use] = (sm[use] / ln[use][:, None]).astype(np.float32)

    # --- GLB neu schreiben ---
    out_views = []
    out_bin = bytearray()

    def put(data, target=None):
        while len(out_bin) % 4:
            out_bin.append(0)
        v = {"buffer": 0, "byteOffset": len(out_bin), "byteLength": len(data)}
        if target:
            v["target"] = target
        out_bin.extend(data)
        out_views.append(v)
        return len(out_views) - 1

    replaced = {at["POSITION"], at["NORMAL"], at["TEXCOORD_0"], at["JOINTS_0"], at["WEIGHTS_0"], prim["indices"]}
    copied = {}
    for ai, a in enumerate(j["accessors"]):
        if ai in replaced:
            continue
        vi = a["bufferView"]
        if vi not in copied:
            ob = j["bufferViews"][vi]
            copied[vi] = put(view_bytes(j, binb, vi), ob.get("target"))
            if "byteStride" in ob:
                out_views[copied[vi]]["byteStride"] = ob["byteStride"]
        a["bufferView"] = copied[vi]

    def rep(ai, arr, comp):
        a = j["accessors"][ai]
        a["bufferView"] = put(np.ascontiguousarray(arr).tobytes(), 34962)
        a["byteOffset"] = 0
        a["count"] = int(len(arr))
        a["componentType"] = comp
        a.pop("sparse", None)

    rep(at["POSITION"], pos2.astype(np.float32), 5126)
    rep(at["NORMAL"], nrm2.astype(np.float32), 5126)
    rep(at["TEXCOORD_0"], uv2.astype(np.float32), 5126)
    rep(at["JOINTS_0"], jt2.astype(np.uint16), 5123)
    rep(at["WEIGHTS_0"], wt2.astype(np.float32), 5126)
    ia = j["accessors"][prim["indices"]]
    ia["bufferView"] = put(tris2.reshape(-1).astype(np.uint32).tobytes(), 34963)
    ia["byteOffset"] = 0
    ia["count"] = int(tris2.size)
    ia["componentType"] = 5125

    buf = io.BytesIO()
    atlas.save(buf, "PNG", optimize=True)
    j["images"][0]["bufferView"] = put(buf.getvalue())
    j["images"][0]["mimeType"] = "image/png"

    j["bufferViews"] = out_views
    j["buffers"] = [{"byteLength": len(out_bin)}]
    jb = json.dumps(j, separators=(",", ":")).encode("utf-8")
    jb += b" " * ((4 - len(jb) % 4) % 4)
    out_bin.extend(b"\0" * ((4 - len(out_bin) % 4) % 4))
    total = 12 + 8 + len(jb) + 8 + len(out_bin)
    with open(SRC, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A))
        f.write(jb)
        f.write(struct.pack("<II", len(out_bin), 0x004E4942))
        f.write(out_bin)
    print("geschrieben: %s (%.1f MB), Vertices %d -> %d, Atlas %dx%d" % (SRC, total / 1048576, n_old, len(pos2), ORIG_W, atlas_h))


if __name__ == "__main__":
    main()
