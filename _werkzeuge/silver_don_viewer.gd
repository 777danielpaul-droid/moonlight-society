extends Node3D
## Kleiner 3D-Viewer für assets/models/special/silver_don.glb
## Start: godot --path . res://_werkzeuge/silver_don_viewer.tscn
## Steuerung: Maus ziehen = drehen, Mausrad = zoomen, Leertaste = Auto-Rotation, Esc = schließen

var pivot: Node3D
var camera: Camera3D
var auto_rotate := true
var dragging := false
var last_mouse := Vector2.ZERO
var cam_dist := 3.7
var cam_height := 1.0
var target_height := 0.92


func _ready() -> void:
	get_window().title = "Silver Don – 3D Vorschau"
	get_window().size = Vector2i(900, 950)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.10, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.80, 0.90)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-25, 35, 0)
	key.light_energy = 1.6
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_energy = 0.55
	add_child(fill)

	pivot = Node3D.new()
	add_child(pivot)
	var ps := load("res://assets/models/special/silver_don.glb") as PackedScene
	var inst := ps.instantiate()
	pivot.add_child(inst)
	for ap in inst.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).play("Idle")

	camera = Camera3D.new()
	camera.fov = 30.0
	camera.current = true
	add_child(camera)
	_update_camera()

	var label := Label.new()
	label.text = "Silberner Don   |   Ziehen = drehen   |   Mausrad = zoomen   |   Leertaste = Auto-Rotation"
	label.position = Vector2(16, 14)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	add_child(label)


func _update_camera() -> void:
	camera.position = Vector3(0, cam_height, cam_dist)
	camera.look_at(Vector3(0, target_height, 0), Vector3.UP)


func _process(delta: float) -> void:
	if auto_rotate and not dragging:
		pivot.rotate_y(delta * 0.45)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			dragging = mb.pressed
			last_mouse = mb.position
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			cam_dist = clampf(cam_dist - 0.15, 1.2, 6.0)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			cam_dist = clampf(cam_dist + 0.15, 1.2, 6.0)
			_update_camera()
	elif event is InputEventMouseMotion and dragging:
		var mm := event as InputEventMouseMotion
		pivot.rotate_y(mm.relative.x * 0.01)
		cam_height = clampf(cam_height - mm.relative.y * 0.004, 0.4, 1.9)
		_update_camera()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		auto_rotate = not auto_rotate
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().quit()
