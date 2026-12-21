extends Node
## Rendert die vier neuen Autos (Newcars 2): 3/4 vorn, 3/4 hinten, Seite mit Felgenstil.
##   godot --path . res://_werkzeuge/test_cars2.tscn --resolution 800x500   (CARS=a,b RIM=bmw_cscsl)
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
	cam.fov = 40.0
	get_tree().root.add_child(cam)
	cam.current = true
	var cars: Array = ["subaru_wrx_sti", "huracan_falcon", "brabus_g700", "urus_absolut"]
	if OS.get_environment("CARS") != "":
		cars = OS.get_environment("CARS").split(",")
	var rim := OS.get_environment("RIM") if OS.get_environment("RIM") != "" else "stock"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_werkzeuge/preview_cars2"))
	await get_tree().process_frame
	for car_id in cars:
		var vb := CarVisualBuilder.new()
		get_tree().root.add_child(vb)
		var cfg := {"paint": "cyber_pink", "rim_color": "gold", "spoiler": "none", "bodykit": "street_clean", "underglow": "off", "rim_style": rim}
		var t0 := Time.get_ticks_msec()
		vb.build_car(str(car_id), cfg, true)
		print(car_id, " build ms=", Time.get_ticks_msec() - t0, " wheels=", vb.wheel_pivots.size(), " fits=", vb._wheel_fits.size(), " mounts=", vb._rim_mounts.size())
		vb.chassis_root.position.y = 0.0
		var views := [Vector3(-4.6, 1.5, -5.2), Vector3(4.6, 1.7, 5.4), Vector3(-6.5, 0.8, 0.0)]
		var sheet := Image.create_empty(900, 280, false, Image.FORMAT_RGBA8)
		for k in range(3):
			cam.global_position = views[k]
			cam.look_at(Vector3(0, 0.7, 0), Vector3.UP)
			for f in range(4):
				await get_tree().process_frame
			var img := get_tree().root.get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(300, 280, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(0, 0, 300, 280), Vector2i(k * 300, 0))
		sheet.save_png(ProjectSettings.globalize_path("res://_werkzeuge/preview_cars2/game_%s.png" % car_id))
		vb.queue_free()
	get_tree().quit()
