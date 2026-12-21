extends Node
## Sichtpruefung der Emoji-Sprechblasen: rendert NPCs mit Blasen und speichert einen Screenshot.
## Aufruf (mit Fenster, nicht headless):
##   EMOTE_OUT=/tmp/emote_check.png godot --path . res://_werkzeuge/emote_check.tscn --resolution 1280x720

var _frames := 0
var _out := "/tmp/emote_check.png"


func _ready() -> void:
	if OS.get_environment("EMOTE_OUT") != "":
		_out = OS.get_environment("EMOTE_OUT")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.2, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.9, 0.9, 1.0)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	add_child(ground)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.9, 6.2)
	cam.rotation_degrees = Vector3(-6, 0, 0)
	cam.fov = 55
	add_child(cam)
	var cases := [
		["tarik_mechanic", "🤬💢", _tint(true)],
		["hanna_local", "😊", _tint(false)],
		["kenji_racer", "👋", _tint(false)],
		["svenja_regular", "🙄", Color(1, 1, 1, 0.96)],
		["heinrich_local", "👍", _tint(false)],
		["nadia_architect", "😡", _tint(true)],
	]
	var defs := NPCDatabase.get_all_citizens()
	var x := -4.4
	for c in cases:
		var def := {}
		for d in defs:
			if str(d["id"]) == c[0]:
				def = d
		var act := LivingNPCActor.new()
		add_child(act)
		act.setup(def, Vector3(x, 0, 0), false, "Test")
		act.emote(str(c[1]), 30.0, c[2])
		x += 1.76


func _tint(angry: bool) -> Color:
	return Color(1.0, 0.72, 0.72, 0.97) if angry else Color(0.82, 1.0, 0.86, 0.97)


func _process(_dt: float) -> void:
	_frames += 1
	if _frames == 50:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_out)
		print("Screenshot: ", _out, " ", img.get_size())
		get_tree().quit(0)
