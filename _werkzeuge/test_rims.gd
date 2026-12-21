extends Node
## Testet das Felgen-Design: pro Auto ein Kontaktblatt aller Felgen-Stile am linken Vorderrad
## -> _werkzeuge/preview_rims/car_<id>.png.   CARS=a,b STYLES=x,y optional.
##   godot --path . res://_werkzeuge/test_rims.tscn --resolution 900x560

const TILE := Vector2i(450, 280)


func _ready() -> void:
	await get_tree().process_frame
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.5, 0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	get_tree().root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -50, 0)
	sun.light_energy = 1.3
	get_tree().root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 42.0
	get_tree().root.add_child(cam)
	cam.current = true

	var cars: Array = ["ferrari_f8_lbwk", "bmw_m4_redeyes", "lamborghini_aventador", "aston_martin_valhalla", "peugeot_106_rallye"]
	if OS.get_environment("CARS") != "":
		cars = OS.get_environment("CARS").split(",")
	var styles: Array = GameState.RIM_STYLE_OPTIONS.keys()
	if OS.get_environment("STYLES") != "":
		styles = OS.get_environment("STYLES").split(",")
	await get_tree().process_frame
	for car_id in cars:
		var vb := CarVisualBuilder.new()
		get_tree().root.add_child(vb)
		var cfg := {"paint": "arctic_pearl", "rim_color": "gold", "spoiler": "none", "bodykit": "street_clean", "underglow": "off", "rim_style": "stock"}
		vb.build_car(str(car_id), cfg, str(car_id) == "aston_martin_valhalla")
		await get_tree().process_frame
		var cols := 3
		var rows := int(ceil(float(styles.size()) / cols))
		var sheet := Image.create_empty(TILE.x * cols, TILE.y * rows, false, Image.FORMAT_RGBA8)
		for si in range(styles.size()):
			cfg["rim_style"] = str(styles[si])
			vb.build_car(str(car_id), cfg, str(car_id) == "aston_martin_valhalla")
			for k in range(3):
				await get_tree().process_frame
			var sp: Node3D = vb.wheel_spinners[0] if vb.wheel_spinners.size() > 0 else null
			var wp := sp.global_position if sp else Vector3(-0.9, 0.35, -1.3)
			cam.global_position = wp + Vector3(-1.9, 0.35, -1.1)
			cam.look_at(wp, Vector3.UP)
			for k in range(3):
				await get_tree().process_frame
			var img := get_tree().root.get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(TILE.x, TILE.y, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, TILE), Vector2i((si % cols) * TILE.x, (si / cols) * TILE.y))
			print(car_id, " ", styles[si], " fits=", vb._wheel_fits.size(), " mounts=", vb._rim_mounts.size(), " built=", vb._built_rim_style)
		var out := ProjectSettings.globalize_path("res://_werkzeuge/preview_rims/car_%s.png" % car_id)
		sheet.save_png(out)
		print("OK ", out)
		vb.queue_free()
		await get_tree().process_frame
	get_tree().quit()
