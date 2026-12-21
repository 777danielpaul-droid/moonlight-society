extends SceneTree
## Kostenanalyse: schaltet Features/Knotengruppen einzeln ab und misst die Frametime.
## Aufruf: godot --path . -s _werkzeuge/bench_toggles.gd --resolution 1600x900

const WARM := 70
const SAMPLE := 150

var _main: Node
var _env: Environment
var _variants: Array[Dictionary] = []
var _vi := -1
var _frame := 0
var _acc := 0.0
var _n := 0
var _prims := 0.0
var _draws := 0.0
var _boot := 0
var _hidden: Array[Node] = []
var _env_backup := {}
var _cast_backup := {}
var _sun_orig := {}


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _lights(skip_dir := true) -> Array:
	var out := []
	for l in _main.find_children("*", "Light3D", true, false):
		if skip_dir and l is DirectionalLight3D:
			continue
		out.append(l)
	return out


func _setup_variants() -> void:
	var ec := _main.get_node("EnvironmentController")
	ec.dynamic_time_enabled = false
	ec.dynamic_weather_enabled = false
	ec.set_time_of_day(float(OS.get_environment("BENCH_HOUR") if OS.get_environment("BENCH_HOUR") != "" else "22"))
	print("TOG === Stunde ", ec.time_of_day, " Wetter ", ec.current_weather)
	var we := _main.find_children("*", "WorldEnvironment", true, false)
	_env = (we[0] as WorldEnvironment).environment if we.size() > 0 else null
	for p in ["ssao_enabled", "ssil_enabled", "ssr_enabled", "volumetric_fog_enabled", "glow_enabled", "fog_enabled"]:
		_env_backup[p] = _env.get(p)
	var city := _main.get_node("CityBuilder")
	var mms := city.find_children("*", "MultiMeshInstance3D", true, false)
	var meshes := _plain_meshes(city)
	var dyn := _main.get_node("TrafficManager").find_children("*", "GeometryInstance3D", true, false) + _main.get_node("WorldDirector").find_children("*", "GeometryInstance3D", true, false)
	_variants = [
		{"name": "Basis"},
		{"name": "SSAO aus", "env": {"ssao_enabled": false}},
		{"name": "SSIL aus", "env": {"ssil_enabled": false}},
		{"name": "SSR aus", "env": {"ssr_enabled": false}},
		{"name": "Volumetric Fog aus", "env": {"volumetric_fog_enabled": false}},
		{"name": "Glow aus", "env": {"glow_enabled": false}},
		{"name": "TAA aus", "taa": false},
		{"name": "Sonnenschatten komplett aus", "sun_shadow": false},
		{"name": "Schatten: City-MultiMeshes aus", "cast_off": mms},
		{"name": "Schatten: City-MeshInstances aus", "cast_off": meshes},
		{"name": "Schatten: Verkehr+NPCs aus", "cast_off": dyn},
		{"name": "Schatten: 2 Splits", "splits": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS},
		{"name": "Schatten: Distanz 130", "dist": 130.0},
		{"name": "Basis (Wiederholung)"},
	]


func _plain_meshes(n: Node) -> Array:
	var out := []
	for m in n.find_children("*", "MeshInstance3D", true, false):
		out.append(m)
	return out


func _apply(v: Dictionary) -> void:
	for p in _env_backup:
		_env.set(p, _env_backup[p])
	for n in _hidden:
		if is_instance_valid(n):
			n.set("visible", true)
	_hidden.clear()
	root.get_viewport().use_taa = true
	for n in _cast_backup:
		if is_instance_valid(n):
			(n as GeometryInstance3D).cast_shadow = _cast_backup[n]
	_cast_backup.clear()
	for d in _main.find_children("*", "DirectionalLight3D", true, false):
		var dl := d as DirectionalLight3D
		if _sun_orig.has(dl):
			dl.directional_shadow_mode = _sun_orig[dl][0]
			dl.directional_shadow_max_distance = _sun_orig[dl][1]
		else:
			_sun_orig[dl] = [dl.directional_shadow_mode, dl.directional_shadow_max_distance]
	if v.has("cast_off"):
		for n in v["cast_off"]:
			if not is_instance_valid(n):
				continue
			_cast_backup[n] = (n as GeometryInstance3D).cast_shadow
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if v.has("splits") or v.has("dist"):
		for d in _main.find_children("*", "DirectionalLight3D", true, false):
			if v.has("splits"):
				(d as DirectionalLight3D).directional_shadow_mode = v["splits"]
			if v.has("dist"):
				(d as DirectionalLight3D).directional_shadow_max_distance = v["dist"]
	for d in _main.find_children("*", "DirectionalLight3D", true, false):
		(d as DirectionalLight3D).shadow_enabled = true
	if v.has("env"):
		for p in v["env"]:
			_env.set(p, v["env"][p])
	if v.has("taa"):
		root.get_viewport().use_taa = v["taa"]
	if v.has("hide"):
		for n in v["hide"]:
			n.set("visible", false)
			_hidden.append(n)
	if v.has("sun_shadow"):
		for d in _main.find_children("*", "DirectionalLight3D", true, false):
			(d as DirectionalLight3D).shadow_enabled = v["sun_shadow"]


func _process(delta: float) -> bool:
	_boot += 1
	if _boot < 240:
		return false
	if _vi == -1:
		_setup_variants()
		_vi = 0
		_apply(_variants[0])
		_frame = 0
		return false
	_frame += 1
	if _frame > WARM:
		_acc += delta
		_n += 1
		_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if _frame >= WARM + SAMPLE:
		var avg := _acc / _n
		print("TOG %-30s avg_ms=%6.2f fps=%5.1f draws=%5.0f prims=%8.0f" % [_variants[_vi]["name"], avg * 1000.0, 1.0 / avg, _draws / _n, _prims / _n])
		_vi += 1
		if _vi >= _variants.size():
			quit()
			return true
		_apply(_variants[_vi])
		_frame = 0
		_acc = 0.0
		_n = 0
		_prims = 0.0
		_draws = 0.0
	return false
