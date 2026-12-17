class_name SkidmarkManager
extends Node3D
## Dynamic tire skidmark trail renderer on wet asphalt.
## Leaves persistent dark rubber streaks behind both rear tires during drifting,
## hard launches, and handbrake turns using a lightweight ring buffer of quads.

const MAX_SEGMENTS := 520

var target_car: CarController

var _mesh_instance: MeshInstance3D
var _imm_mesh: ImmediateMesh
var _segments: Array[Dictionary] = [] # [{a0, a1, b0, b1, alpha}]
var _last_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _has_last: Array[bool] = [false, false]


func _ready() -> void:
	_imm_mesh = ImmediateMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "SkidmarkMesh"
	_mesh_instance.mesh = _imm_mesh
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.02, 0.02, 0.03, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	_mesh_instance.material_override = mat
	add_child(_mesh_instance)


func clear_marks() -> void:
	_segments.clear()
	_has_last = [false, false]
	_imm_mesh.clear_surfaces()


func _physics_process(_delta: float) -> void:
	if not target_car:
		return

	var contacts := target_car.get_rear_wheel_contacts()
	var right_vec := target_car.global_transform.basis.x
	var should_mark := target_car.speed_kmh > 18.0 and (target_car.slip_intensity > 0.22 or target_car.handbrake_active)
	var dirty := false

	for i in range(mini(2, contacts.size())):
		var c: Dictionary = contacts[i]
		if bool(c["grounded"]) and should_mark:
			var pos: Vector3 = c["position"] + Vector3(0.0, 0.055, 0.0)
			if _has_last[i]:
				var dist := _last_pos[i].distance_to(pos)
				if dist > 0.45 and dist < 6.0:
					var half_w := right_vec * 0.17
					var alpha := clampf(float(c["slip"]) * 0.85, 0.25, 0.82)
					_segments.append({
						"a0": _last_pos[i] - half_w,
						"a1": _last_pos[i] + half_w,
						"b0": pos - half_w,
						"b1": pos + half_w,
						"alpha": alpha,
					})
					if _segments.size() > MAX_SEGMENTS:
						_segments.pop_front()
					_last_pos[i] = pos
					dirty = true
				elif dist >= 6.0:
					_last_pos[i] = pos
			else:
				_last_pos[i] = pos
				_has_last[i] = true
		else:
			_has_last[i] = false

	if dirty:
		_rebuild_mesh()


func _rebuild_mesh() -> void:
	_imm_mesh.clear_surfaces()
	if _segments.is_empty():
		return
	_imm_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var total := float(_segments.size())
	for idx in range(_segments.size()):
		var s: Dictionary = _segments[idx]
		var age_fade := clampf(float(idx) / maxf(1.0, total * 0.25), 0.0, 1.0)
		var col := Color(0.02, 0.02, 0.03, float(s["alpha"]) * age_fade)
		var a0: Vector3 = s["a0"]
		var a1: Vector3 = s["a1"]
		var b0: Vector3 = s["b0"]
		var b1: Vector3 = s["b1"]

		_imm_mesh.surface_set_color(col)
		_imm_mesh.surface_add_vertex(a0)
		_imm_mesh.surface_set_color(col)
		_imm_mesh.surface_add_vertex(a1)
		_imm_mesh.surface_set_color(col)
		_imm_mesh.surface_add_vertex(b1)

		_imm_mesh.surface_set_color(col)
		_imm_mesh.surface_add_vertex(a0)
		_imm_mesh.surface_set_color(col)
		_imm_mesh.surface_add_vertex(b1)
		_imm_mesh.surface_set_color(col)
		_imm_mesh.surface_add_vertex(b0)
	_imm_mesh.surface_end()
