class_name VrmRig
extends RefCounted
## GEMEINSAME VRM-LOGIK: prozedurale Posen fuer geriggte VRM/VRoid-Figuren (Skelett J_Bip_*).
##
## Wird benutzt von LivingNPCActor (Kinder, Ivy, ...) und JaceNPC. Die Datei hat keine
## mitgelieferten Animationen, deshalb werden Posen per Code als ABSOLUTE Drehungen
## (Modellraum, Blick +Z, Seitenachse X) pro Knochen vorgegeben und weich ineinander
## ueberblendet. Neue Posen: in _pose_totals() einen weiteren Fall ergaenzen.
##
## Vorzeichen (Rechte-Hand-Regel um X): negativer Winkel = Glied schwingt nach VORN,
## positiver Winkel = nach HINTEN.

const HIPS := "J_Bip_C_Hips"
const SPINE := "J_Bip_C_Spine"
const HEAD := "J_Bip_C_Head"
const L_UPPER_LEG := "J_Bip_L_UpperLeg"
const L_LOWER_LEG := "J_Bip_L_LowerLeg"
const R_UPPER_LEG := "J_Bip_R_UpperLeg"
const R_LOWER_LEG := "J_Bip_R_LowerLeg"
const L_UPPER_ARM := "J_Bip_L_UpperArm"
const L_LOWER_ARM := "J_Bip_L_LowerArm"
const R_UPPER_ARM := "J_Bip_R_UpperArm"
const R_LOWER_ARM := "J_Bip_R_LowerArm"

const DRIVEN: Array[String] = [
	HIPS, SPINE, HEAD,
	L_UPPER_LEG, L_LOWER_LEG, R_UPPER_LEG, R_LOWER_LEG,
	L_UPPER_ARM, L_LOWER_ARM, R_UPPER_ARM, R_LOWER_ARM,
]

const POSE_IDLE := &"idle"
const POSE_WALK := &"walk"
const POSE_DRIVE := &"drive"   # sitzend, Haende am Lenkrad
const POSE_LEAN := &"lean"     # angelehnt, Arme verschraenkt
const POSE_TALK := &"talk"     # stehend, gestikulierend
const POSE_SIT := &"sit"       # sitzend als Beifahrer, Haende im Schoss
const POSE_FALL := &"fall"     # in der Luft: Arme hochgerissen, Beine strampeln (angefahren, wird weggeschleudert)
const POSE_DOWN := &"down"     # am Boden liegend, Glieder locker (nach dem Sturz)

var skels: Array[Skeleton3D] = []
var blend_speed: float = 10.0

var _bone_idx: Dictionary = {}   # Skeleton-ID -> {Name: Knochenindex}
var _arm_down: Dictionary = {}   # Skeleton-ID -> {Name: Quaternion} (T-Pose -> Arm haengt)
var _cur: Dictionary = {}        # Skeleton-ID -> {Name: Quaternion} aktuelle absolute Drehung


func is_ready() -> bool:
	return not skels.is_empty()


## Findet alle VRM-Skelette unter "root" und bereitet sie vor.
func setup(root: Node) -> void:
	skels.clear()
	_bone_idx.clear()
	_arm_down.clear()
	_cur.clear()
	for n in root.find_children("*", "Skeleton3D", true, false):
		var sk := n as Skeleton3D
		if sk == null or sk.find_bone(HIPS) < 0:
			continue
		skels.append(sk)
		var id := sk.get_instance_id()
		var idx := {}
		for bn in DRIVEN:
			idx[bn] = sk.find_bone(bn)
		_bone_idx[id] = idx
		# Arme aus der T-Pose nach unten fuehren (Richtung Oberarm -> Unterarm im Modellraum).
		var downs := {}
		for pair in [[L_UPPER_ARM, L_LOWER_ARM], [R_UPPER_ARM, R_LOWER_ARM]]:
			var bi: int = idx[pair[0]]
			var ci: int = idx[pair[1]]
			if bi < 0 or ci < 0:
				continue
			var dir := (sk.get_bone_global_rest(ci).origin - sk.get_bone_global_rest(bi).origin).normalized()
			if dir.length_squared() < 0.5:
				continue
			var target := Vector3(signf(dir.x) * 0.16, -1.0, 0.0).normalized()
			downs[pair[0]] = Quaternion(dir, target)
		_arm_down[id] = downs
		var cur := {}
		for bn in DRIVEN:
			cur[bn] = Quaternion.IDENTITY
		for pair2 in [[L_UPPER_ARM, L_LOWER_ARM], [R_UPPER_ARM, R_LOWER_ARM]]:
			var dq: Quaternion = downs.get(pair2[0], Quaternion.IDENTITY)
			cur[pair2[0]] = dq
			cur[pair2[1]] = dq
		_cur[id] = cur


## Einmal pro Frame aufrufen. "pose" ist eine der POSE_*-Konstanten, "t" die laufende Zeit (s).
func update(pose: StringName, t: float, dt: float) -> void:
	if skels.is_empty():
		return
	var k := clampf(1.0 - exp(-blend_speed * dt), 0.0, 1.0)
	for sk in skels:
		var id := sk.get_instance_id()
		var want := _pose_totals(id, pose, t)
		var cur: Dictionary = _cur[id]
		var idx: Dictionary = _bone_idx[id]
		var tot := {}   # Knochenindex -> absolute Drehung (ueberblendet)
		for bn in DRIVEN:
			var q: Quaternion = (cur[bn] as Quaternion).slerp(want[bn] as Quaternion, k).normalized()
			cur[bn] = q
			if int(idx[bn]) >= 0:
				tot[int(idx[bn])] = q
		for bn in DRIVEN:
			var bi: int = idx[bn]
			if bi < 0:
				continue
			var parent_eff := _effective(sk, sk.get_bone_parent(bi), tot)
			rotate_bone(sk, bi, parent_eff.inverse() * (tot[bi] as Quaternion))


## Dreht einen Knochen relativ zum (Eltern-)Zustand um "delta" gegenueber der Ruhepose.
func rotate_bone(sk: Skeleton3D, bone: int, delta: Quaternion) -> void:
	if bone < 0:
		return
	var parent := sk.get_bone_parent(bone)
	var p_basis := Basis.IDENTITY
	if parent >= 0:
		p_basis = sk.get_bone_global_rest(parent).basis.orthonormalized()
	var qp := p_basis.get_rotation_quaternion()
	var qr := sk.get_bone_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, qp.inverse() * delta * qp * qr)


func _effective(sk: Skeleton3D, bone: int, tot: Dictionary) -> Quaternion:
	var b := bone
	while b >= 0:
		if tot.has(b):
			return tot[b] as Quaternion
		b = sk.get_bone_parent(b)
	return Quaternion.IDENTITY


func _pose_totals(id: int, pose: StringName, t: float) -> Dictionary:
	var downs: Dictionary = _arm_down.get(id, {})
	var dl: Quaternion = downs.get(L_UPPER_ARM, Quaternion.IDENTITY)
	var dr: Quaternion = downs.get(R_UPPER_ARM, Quaternion.IDENTITY)
	var S := Vector3.RIGHT
	var U := Vector3.UP
	var breathe := sin(t * 1.6) * 0.03
	var q := {}
	for bn in DRIVEN:
		q[bn] = Quaternion.IDENTITY
	# Basis = Stehen: Arme haengen, leichtes Atmen.
	q[L_UPPER_ARM] = Quaternion(S, breathe) * dl
	q[L_LOWER_ARM] = Quaternion(S, breathe) * dl
	q[R_UPPER_ARM] = Quaternion(S, -breathe) * dr
	q[R_LOWER_ARM] = Quaternion(S, -breathe) * dr

	match pose:
		POSE_WALK:
			var th := t * 6.5
			var s := sin(th)
			var c := cos(th)
			q[L_UPPER_LEG] = Quaternion(S, -s * 0.50)
			q[R_UPPER_LEG] = Quaternion(S, s * 0.50)
			q[L_LOWER_LEG] = Quaternion(S, -s * 0.50 + maxf(0.0, c) * 0.65)
			q[R_LOWER_LEG] = Quaternion(S, s * 0.50 + maxf(0.0, -c) * 0.65)
			q[L_UPPER_ARM] = Quaternion(S, s * 0.40) * dl
			q[L_LOWER_ARM] = Quaternion(S, s * 0.40 - 0.25) * dl
			q[R_UPPER_ARM] = Quaternion(S, -s * 0.40) * dr
			q[R_LOWER_ARM] = Quaternion(S, -s * 0.40 - 0.25) * dr
			q[SPINE] = Quaternion(U, s * 0.06)
			q[HEAD] = Quaternion(U, s * 0.02)
		POSE_DRIVE:
			q[SPINE] = Quaternion(S, -0.08)
			q[HEAD] = Quaternion(S, -0.03)
			q[L_UPPER_LEG] = Quaternion(S, -1.45)
			q[R_UPPER_LEG] = Quaternion(S, -1.45)
			# Unterschenkel schraeg nach vorn (Fuesse auf den Pedalen), damit die Stiefel nicht durch den Boden ragen.
			q[L_LOWER_LEG] = Quaternion(S, -0.95)
			q[R_LOWER_LEG] = Quaternion(S, -0.95)
			q[L_UPPER_ARM] = Quaternion(S, -0.80) * dl
			q[L_LOWER_ARM] = Quaternion(S, -1.75) * dl
			q[R_UPPER_ARM] = Quaternion(S, -0.80) * dr
			q[R_LOWER_ARM] = Quaternion(S, -1.75) * dr
		POSE_SIT:
			q[SPINE] = Quaternion(S, -0.05)
			q[L_UPPER_LEG] = Quaternion(S, -1.45)
			q[R_UPPER_LEG] = Quaternion(S, -1.45)
			q[L_LOWER_LEG] = Quaternion(S, -0.95)
			q[R_LOWER_LEG] = Quaternion(S, -0.95)
			q[L_UPPER_ARM] = Quaternion(S, -0.30) * dl
			q[L_LOWER_ARM] = Quaternion(S, -1.35) * dl
			q[R_UPPER_ARM] = Quaternion(S, -0.30) * dr
			q[R_LOWER_ARM] = Quaternion(S, -1.35) * dr
		POSE_FALL:
			var fl1 := sin(t * 17.0)
			var fl2 := sin(t * 15.0 + 1.3)
			q[SPINE] = Quaternion(S, 0.22)
			q[HEAD] = Quaternion(S, 0.28) * Quaternion(U, sin(t * 9.0) * 0.12)
			q[L_UPPER_LEG] = Quaternion(S, -0.85 + fl1 * 0.30)
			q[R_UPPER_LEG] = Quaternion(S, -0.25 + fl2 * 0.30)
			q[L_LOWER_LEG] = Quaternion(S, 0.80 + fl2 * 0.25)
			q[R_LOWER_LEG] = Quaternion(S, 0.55 + fl1 * 0.25)
			q[L_UPPER_ARM] = Quaternion(S, -2.35 + fl1 * 0.35) * dl
			q[L_LOWER_ARM] = Quaternion(S, -0.55 + fl2 * 0.30) * dl
			q[R_UPPER_ARM] = Quaternion(S, -1.90 + fl2 * 0.35) * dr
			q[R_LOWER_ARM] = Quaternion(S, -0.35 + fl1 * 0.30) * dr
		POSE_DOWN:
			var br2 := sin(t * 1.1) * 0.02
			q[SPINE] = Quaternion(S, 0.04)
			q[HEAD] = Quaternion(U, 0.35) * Quaternion(S, 0.06)
			q[L_UPPER_LEG] = Quaternion(S, -0.30 + br2)
			q[R_UPPER_LEG] = Quaternion(S, 0.14)
			q[L_LOWER_LEG] = Quaternion(S, 0.22)
			q[R_LOWER_LEG] = Quaternion(S, 0.10)
			q[L_UPPER_ARM] = Quaternion(S, -0.55) * dl
			q[L_LOWER_ARM] = Quaternion(S, -0.30) * dl
			q[R_UPPER_ARM] = Quaternion(S, 0.35) * dr
			q[R_LOWER_ARM] = Quaternion(S, 0.15) * dr
		POSE_LEAN:
			q[SPINE] = Quaternion(S, -0.10)
			q[HEAD] = Quaternion(S, 0.05) * Quaternion(U, sin(t * 0.5) * 0.12)
			q[L_UPPER_LEG] = Quaternion(S, -0.22)
			q[L_LOWER_LEG] = Quaternion(S, 0.03)
			q[R_UPPER_LEG] = Quaternion(S, 0.06)
			q[R_LOWER_LEG] = Quaternion(S, 0.11)
			q[L_UPPER_ARM] = Quaternion(U, -0.35) * Quaternion(S, -0.45) * dl
			q[L_LOWER_ARM] = Quaternion(U, -0.95) * Quaternion(S, -1.95) * dl
			q[R_UPPER_ARM] = Quaternion(U, 0.35) * Quaternion(S, -0.45) * dr
			q[R_LOWER_ARM] = Quaternion(U, 0.95) * Quaternion(S, -2.10) * dr
		POSE_TALK:
			var g1 := sin(t * 2.3)
			var g2 := sin(t * 3.1 + 1.0)
			q[SPINE] = Quaternion(U, sin(t * 0.9) * 0.08)
			q[HEAD] = Quaternion(U, sin(t * 1.3) * 0.14) * Quaternion(S, sin(t * 2.6) * 0.05)
			q[L_UPPER_LEG] = Quaternion(S, -0.10)
			q[L_LOWER_LEG] = Quaternion(S, 0.02)
			q[R_UPPER_LEG] = Quaternion(S, 0.04)
			q[R_LOWER_LEG] = Quaternion(S, 0.08)
			q[L_UPPER_ARM] = Quaternion(S, 0.08) * dl
			q[L_LOWER_ARM] = Quaternion(S, -0.15) * dl
			q[R_UPPER_ARM] = Quaternion(S, -0.55 + g1 * 0.20) * dr
			q[R_LOWER_ARM] = Quaternion(S, -1.85 + g2 * 0.30) * dr
		_:
			pass
	return q
