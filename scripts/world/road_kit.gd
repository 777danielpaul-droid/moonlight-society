class_name RoadKit
extends RefCounted
## Geometrie-Werkzeugkasten fuer das Autobahn-/Strassennetz (Moonlight Society).
## Alles arbeitet auf dichten Polylinien (PackedVector3Array, Y = Hoehe), damit
## Fahrbahnen, Rampen, Leitplanken und Markierungen exakt zusammenpassen.

const UP := Vector3.UP


## Sammelt Dreiecke fuer ein Mesh und (optional) fuer eine Kollisionsform.
class Layer:
	var st := SurfaceTool.new()
	var faces := PackedVector3Array()
	var collide := false
	var tri_count := 0

	func _init(with_collision: bool = false) -> void:
		collide = with_collision
		st.begin(Mesh.PRIMITIVE_TRIANGLES)


# ---------------------------------------------------------------------------
# Polylinien
# ---------------------------------------------------------------------------
static func length_of(p: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, p.size()):
		l += p[i - 1].distance_to(p[i])
	return l


static func cumulative(p: PackedVector3Array) -> PackedFloat32Array:
	var c := PackedFloat32Array()
	c.resize(p.size())
	var acc := 0.0
	for i in range(p.size()):
		if i > 0:
			acc += p[i - 1].distance_to(p[i])
		c[i] = acc
	return c


static func point_at(p: PackedVector3Array, cum: PackedFloat32Array, d: float) -> Vector3:
	var last := p.size() - 1
	if d <= 0.0:
		return p[0]
	if d >= cum[last]:
		return p[last]
	var lo := 0
	var hi := last
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg := cum[hi] - cum[lo]
	var t := (d - cum[lo]) / seg if seg > 0.0001 else 0.0
	return p[lo].lerp(p[hi], t)


static func tangent_at(p: PackedVector3Array, cum: PackedFloat32Array, d: float) -> Vector3:
	var a := point_at(p, cum, d - 2.0)
	var b := point_at(p, cum, d + 2.0)
	var t := b - a
	t.y = 0.0
	if t.length_squared() < 0.000001:
		return Vector3.FORWARD
	return t.normalized()


static func tangent_h(p: PackedVector3Array, i: int) -> Vector3:
	var a := p[maxi(0, i - 1)]
	var b := p[mini(p.size() - 1, i + 1)]
	var t := b - a
	t.y = 0.0
	if t.length_squared() < 0.000001:
		return Vector3.FORWARD
	return t.normalized()


static func right_h(p: PackedVector3Array, i: int) -> Vector3:
	return tangent_h(p, i).cross(UP).normalized()


static func resample(p: PackedVector3Array, step: float) -> PackedVector3Array:
	var cum := cumulative(p)
	var total := cum[cum.size() - 1]
	var n := maxi(1, int(round(total / step)))
	var out := PackedVector3Array()
	for i in range(n + 1):
		out.append(point_at(p, cum, total * float(i) / float(n)))
	return out


static func slice(p: PackedVector3Array, cum: PackedFloat32Array, d0: float, d1: float, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := maxi(1, int(ceil(absf(d1 - d0) / step)))
	for i in range(n + 1):
		out.append(point_at(p, cum, lerpf(d0, d1, float(i) / float(n))))
	return out


static func reversed_poly(p: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(p.size() - 1, -1, -1):
		out.append(p[i])
	return out


## Seitlich versetzte Kopie (positiv = rechts in Fahrtrichtung).
static func offset(p: PackedVector3Array, off: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(p.size())
	for i in range(p.size()):
		out[i] = p[i] + right_h(p, i) * off
	return out


static func offset_var(p: PackedVector3Array, offs: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(p.size())
	for i in range(p.size()):
		out[i] = p[i] + right_h(p, i) * offs[i]
	return out


## Naechster Index zu einem Punkt (nur XZ).
static func nearest_index(p: PackedVector3Array, q: Vector3) -> int:
	var best := 0
	var best_d := 1e20
	for i in range(p.size()):
		var dx := p[i].x - q.x
		var dz := p[i].z - q.z
		var d := dx * dx + dz * dz
		if d < best_d:
			best_d = d
			best = i
	return best


static func with_y(p: PackedVector3Array, y: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(p.size())
	for i in range(p.size()):
		out[i] = Vector3(p[i].x, y, p[i].z)
	return out


## Kleinster Kurvenradius (XZ) ueber die Polylinie; liefert [radius, index].
static func min_radius(p: PackedVector3Array, stride: int = 3) -> Array:
	var best := 1e9
	var at := 0
	for i in range(stride, p.size() - stride, 1):
		var a := Vector2(p[i - stride].x, p[i - stride].z)
		var b := Vector2(p[i].x, p[i].z)
		var c := Vector2(p[i + stride].x, p[i + stride].z)
		var ab := a.distance_to(b)
		var bc := b.distance_to(c)
		var ca := c.distance_to(a)
		var area2 := absf((b - a).cross(c - a))
		if area2 < 0.0001:
			continue
		var r := (ab * bc * ca) / (2.0 * area2)
		if r < best:
			best = r
			at = i
	return [best, at]


# ---------------------------------------------------------------------------
# Kurven
# ---------------------------------------------------------------------------
static func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float, alpha: float) -> Vector3:
	var t0 := 0.0
	var t1 := t0 + maxf(0.0001, pow(p0.distance_to(p1), alpha))
	var t2 := t1 + maxf(0.0001, pow(p1.distance_to(p2), alpha))
	var t3 := t2 + maxf(0.0001, pow(p2.distance_to(p3), alpha))
	var tt := lerpf(t1, t2, t)
	var a1 := p0.lerp(p1, (tt - t0) / (t1 - t0))
	var a2 := p1.lerp(p2, (tt - t1) / (t2 - t1))
	var a3 := p2.lerp(p3, (tt - t2) / (t3 - t2))
	var b1 := a1.lerp(a2, (tt - t0) / (t2 - t0))
	var b2 := a2.lerp(a3, (tt - t1) / (t3 - t1))
	return b1.lerp(b2, (tt - t1) / (t2 - t1))


## Zentripetaler Catmull-Rom-Spline durch Kontrollpunkte (sehr gleichmaessige Kruemmung).
static func catmull(ctrl: Array, step: float, alpha: float = 0.5) -> PackedVector3Array:
	var pts: Array[Vector3] = []
	for c in ctrl:
		pts.append(c as Vector3)
	var n := pts.size()
	var ext: Array[Vector3] = [pts[0] * 2.0 - pts[1]]
	ext.append_array(pts)
	ext.append(pts[n - 1] * 2.0 - pts[n - 2])
	var raw := PackedVector3Array()
	for i in range(1, ext.size() - 2):
		var seg_len := ext[i].distance_to(ext[i + 1])
		var m := maxi(6, int(ceil(seg_len / 4.0)))
		for k in range(m):
			raw.append(_cr(ext[i - 1], ext[i], ext[i + 1], ext[i + 2], float(k) / float(m), alpha))
	raw.append(pts[n - 1])
	return resample(raw, step)


## Kubische Hermite-Kurve p0 -> p1 mit Richtungen (Betrag = Tangentenlaenge).
static func hermite(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, step: float) -> PackedVector3Array:
	var chord := p0.distance_to(p1)
	var n := maxi(8, int(ceil(chord * 1.15 / step)))
	var out := PackedVector3Array()
	for i in range(n + 1):
		var t := float(i) / float(n)
		var t2 := t * t
		var t3 := t2 * t
		var h00 := 2.0 * t3 - 3.0 * t2 + 1.0
		var h10 := t3 - 2.0 * t2 + t
		var h01 := -2.0 * t3 + 3.0 * t2
		var h11 := t3 - t2
		out.append(p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11)
	return resample(out, step)


static func smooth01(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------------------
# Flaechen
# ---------------------------------------------------------------------------
static func _emit(layer: Layer, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	layer.st.set_normal(n)
	layer.st.set_uv(ua)
	layer.st.add_vertex(a)
	layer.st.set_normal(n)
	layer.st.set_uv(ub)
	layer.st.add_vertex(b)
	layer.st.set_normal(n)
	layer.st.set_uv(uc)
	layer.st.add_vertex(c)
	layer.tri_count += 1
	if layer.collide:
		layer.faces.append(a)
		layer.faces.append(b)
		layer.faces.append(c)


## Dreieck so ausrichten, dass es von der Seite der Normalen aus im Uhrzeigersinn
## (= Godot-Vorderseite) erscheint.
static func tri_facing(layer: Layer, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: Vector2 = Vector2.ZERO, ub: Vector2 = Vector2.ZERO, uc: Vector2 = Vector2.ZERO) -> void:
	var cr := (b - a).cross(c - a)
	if cr.length_squared() < 0.0000001:
		return
	if cr.dot(n) > 0.0:
		_emit(layer, a, c, b, n, ua, uc, ub)
	else:
		_emit(layer, a, b, c, n, ua, ub, uc)


## Band zwischen linker (L) und rechter (R) Kante. UV.x = 0..1 quer, UV.y = Laenge * v_per_m.
static func strip(layer: Layer, L: PackedVector3Array, R: PackedVector3Array, y_off: float = 0.0, v_per_m: float = 0.074074) -> void:
	var n := mini(L.size(), R.size())
	var v := 0.0
	var pl := Vector3.ZERO
	var pr := Vector3.ZERO
	var up := Vector3(0.0, y_off, 0.0)
	for i in range(n):
		var l := L[i] + up
		var r := R[i] + up
		if i > 0:
			var seg := ((l + r) * 0.5).distance_to((pl + pr) * 0.5)
			var nv := v + seg * v_per_m
			_emit(layer, pl, r, pr, UP, Vector2(0.0, v), Vector2(1.0, nv), Vector2(1.0, v))
			_emit(layer, pl, l, r, UP, Vector2(0.0, v), Vector2(0.0, nv), Vector2(1.0, nv))
			v = nv
		pl = l
		pr = r


## Gleichbreites Band um eine Mittellinie (zentriert bei lateral=off).
static func ribbon(layer: Layer, center: PackedVector3Array, off: float, width: float, y_off: float = 0.0, v_per_m: float = 0.074074) -> void:
	strip(layer, offset(center, off - width * 0.5), offset(center, off + width * 0.5), y_off, v_per_m)


## Gestrichelte oder durchgehende Linie (Strassenmarkierung) laengs einer Mittellinie.
static func paint_line(layer: Layer, center: PackedVector3Array, cum: PackedFloat32Array, off: float, width: float, d0: float, d1: float, dash: float, gap: float, y_off: float = 0.012) -> void:
	if d1 <= d0:
		return
	if gap <= 0.0:
		var seg := slice(center, cum, d0, d1, 3.0)
		strip(layer, offset(seg, off - width * 0.5), offset(seg, off + width * 0.5), y_off, 0.2)
		return
	var d := d0
	while d < d1 - 0.2:
		var e := minf(d1, d + dash)
		var seg2 := slice(center, cum, d, e, 2.0)
		strip(layer, offset(seg2, off - width * 0.5), offset(seg2, off + width * 0.5), y_off, 0.2)
		d += dash + gap


## Extrudiert ein Profil (lateral rechts / Hoehe, von links unten ueber die Oberseite
## nach rechts unten) entlang einer Polylinie - fuer Leitplanken, Betonwaende, Bruestungen.
static func extrude(layer: Layer, p: PackedVector3Array, prof: PackedVector2Array, base_y: float = 0.0, uv_scale: float = 0.3) -> void:
	var n := p.size()
	if n < 2:
		return
	var rows: Array[PackedVector3Array] = []
	var rights: Array[Vector3] = []
	for i in range(n):
		var r := right_h(p, i)
		rights.append(r)
		var row := PackedVector3Array()
		for q in prof:
			row.append(p[i] + r * q.x + Vector3(0.0, base_y + q.y, 0.0))
		rows.append(row)
	var dist := 0.0
	for i in range(1, n):
		var seg_len := p[i - 1].distance_to(p[i])
		var u0 := dist * uv_scale
		var u1 := (dist + seg_len) * uv_scale
		dist += seg_len
		for k in range(prof.size() - 1):
			var e := prof[k + 1] - prof[k]
			var outward := (rights[i] * (-e.y) + UP * e.x)
			if outward.length_squared() < 0.000001:
				continue
			outward = outward.normalized()
			var a: Vector3 = rows[i - 1][k]
			var b: Vector3 = rows[i - 1][k + 1]
			var c: Vector3 = rows[i][k + 1]
			var d: Vector3 = rows[i][k]
			var v0 := float(k) * uv_scale
			var v1 := float(k + 1) * uv_scale
			tri_facing(layer, a, b, c, outward, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1))
			tri_facing(layer, a, c, d, outward, Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0))


## Kommt (x,z) einer Polylinie naeher als `r`? (grobe Pruefung auf Stuetzpunkte)
static func near_polyline(p: PackedVector3Array, q: Vector2, r: float) -> bool:
	var r2 := r * r
	for i in range(p.size()):
		var dx := p[i].x - q.x
		var dz := p[i].z - q.y
		if dx * dx + dz * dz < r2:
			return true
	return false
