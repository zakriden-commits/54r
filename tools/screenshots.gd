extends Node
## Делает скриншоты игры (меню, дом, диалог, телевизор, осмотр, лица гостей),
## чтобы можно было проверить внешний вид без ручного запуска.

const OUT := "res://shots/"

var house: Node
var menu: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	await get_tree().process_frame
	menu = load("res://scenes/MainMenu.tscn").instantiate()
	add_child(menu)
	await get_tree().create_timer(1.2).timeout
	await _shot("01_menu.png")
	menu.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	house = load("res://scenes/House3D.tscn").instantiate()
	add_child(house)
	await get_tree().create_timer(1.2).timeout
	await _shot("02_hallway.png")

	# Диагностика: крупные плоские меши (что лежит на полу)
	var dbg := PackedStringArray()
	for mi in house.find_children("*", "MeshInstance3D", true, false):
		var nn := mi as MeshInstance3D
		if nn == null or nn.mesh == null:
			continue
		var aabb: AABB = nn.global_transform * nn.get_aabb()
		if aabb.size.x * aabb.size.z > 4.0 and aabb.get_center().y < 1.5:
			var mat := nn.material_override as StandardMaterial3D
			var extra := ""
			if mat != null:
				extra = " albedo=%s rough=%.2f emis=%.2f" % [str(mat.albedo_color), mat.roughness, mat.emission_energy_multiplier]
			dbg.append("%s %s %s" % [nn.name, str(aabb), extra])
	var df := FileAccess.open("res://shots/debug_meshes.txt", FileAccess.WRITE)
	if df != null:
		df.store_string("\n".join(dbg))
		df.close()

	_move_player(Vector3(-2.3, 0.15, 1.5), 128.0, -5.0)
	await get_tree().create_timer(0.8).timeout
	await _shot("03_living_room.png")

	_move_player(Vector3(-4.4, 0.15, 1.9), 246.0, -4.0)
	await get_tree().create_timer(0.8).timeout
	await _shot("03b_tv_corner.png")

	_move_player(Vector3(-2.0, 0.15, -2.3), 92.0, -6.0)
	await get_tree().create_timer(0.8).timeout
	await _shot("04_kitchen.png")

	# Тест освещения кухни: яркая лампа у пола + дамп всех источников
	var lights_dump := PackedStringArray()
	for ln in house.find_children("*", "OmniLight3D", true, false):
		var ol := ln as OmniLight3D
		if ol != null:
			lights_dump.append("LIGHT %s pos=%s energy=%.2f range=%.1f shadow=%s" % [ol.name, str(ol.position), ol.light_energy, ol.omni_range, str(ol.shadow_enabled)])
	var lf := FileAccess.open("res://shots/debug_lights.txt", FileAccess.WRITE)
	if lf != null:
		lf.store_string("\n".join(lights_dump))
		lf.close()
	# Дамп ВСЕХ крупных мешей + тест: скрыть их все
	var kdump := PackedStringArray()
	var hidden: Array = []
	for mi in house.find_children("*", "MeshInstance3D", true, false):
		var nn2 := mi as MeshInstance3D
		if nn2 == null or nn2.mesh == null:
			continue
		var ab: AABB = nn2.global_transform * nn2.get_aabb()
		if ab.size.x * ab.size.z > 5.0:
			var mat2 := nn2.material_override as StandardMaterial3D
			var info := "-"
			if mat2 != null:
				info = "albedo=%s rough=%.2f metal=%.2f tex=%s" % [str(mat2.albedo_color), mat2.roughness, mat2.metallic, str(mat2.albedo_texture)]
			kdump.append("%s %s %s parent=%s" % [nn2.name, str(ab), info, nn2.get_parent().name])
			hidden.append(nn2)
	var kf := FileAccess.open("res://shots/debug_kitchen_meshes.txt", FileAccess.WRITE)
	if kf != null:
		kf.store_string("\n".join(kdump))
		kf.close()
	for h in hidden:
		(h as MeshInstance3D).visible = false
	await get_tree().create_timer(0.4).timeout
	await _shot("04c_kitchen_nobigmeshes.png")
	for h in hidden:
		(h as MeshInstance3D).visible = true

	# Диагностика SSAO
	for we in house.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env != null:
			env.ssao_enabled = false
			await get_tree().create_timer(0.4).timeout
			await _shot("04d_kitchen_nossao.png")
			env.ssao_enabled = true

	var test_light := OmniLight3D.new()
	test_light.position = Vector3(-4.4, 1.1, -3.0)
	test_light.light_energy = 6.0
	test_light.omni_range = 9.0
	test_light.shadow_enabled = false
	house.add_child(test_light)
	await get_tree().create_timer(0.5).timeout
	await _shot("04b_kitchen_test_light.png")
	test_light.queue_free()

	_move_player(Vector3(2.0, 0.15, -3.3), 268.0, -6.0)
	await get_tree().create_timer(0.8).timeout
	await _shot("05_bedroom.png")

	# Телевизор
	house.player.set_locked(true)
	house._open_tv()
	await get_tree().create_timer(2.6).timeout
	await _shot("06_tv.png")
	house._close_tv()
	await get_tree().create_timer(0.6).timeout

	# Дверь
	_move_player(Vector3(0, 0.15, 4.2), 180.0, -2.0)
	await get_tree().create_timer(0.4).timeout
	house._open_door()
	await get_tree().create_timer(2.8).timeout
	await _shot("07_door_human.png")
	house._inspect_door("eyes")
	await get_tree().create_timer(1.0).timeout
	await _shot("08_door_eyes.png")
	house._decide_door(true)
	await get_tree().create_timer(1.5).timeout

	# Гость в комнате
	if GameState.room_assignments.has("Гостиная"):
		_move_player(Vector3(-3.2, 0.15, 2.6), 155.0, -4.0)
		await get_tree().create_timer(0.4).timeout
		house._open_room_inspection("Гостиная")
		await get_tree().create_timer(1.0).timeout
		await _shot("09_room_guest.png")
		house.inspect_overlay.visible = false
		house.player.set_locked(false)
		await get_tree().create_timer(0.3).timeout

	# Дверь с Нелюдем (Виктор)
	GameState.current_night = 2
	GameState.phase = GameState.Phase.DOOR_KNOCK
	GameState.active_door_guest_index = 2
	house._knocked_guest = 2
	house._open_door()
	await get_tree().create_timer(2.4).timeout
	await _shot("09b_door_monster.png")
	house._inspect_door("eyes")
	await get_tree().create_timer(0.9).timeout
	await _shot("09c_door_monster_eyes.png")
	house.dialog_token += 1
	house.door_rig = null
	house.door_overlay.visible = false
	house.player.set_locked(false)
	GameState.current_night = 1
	GameState.phase = GameState.Phase.ROOM_CHECK
	await get_tree().create_timer(0.4).timeout

	# Крупные портреты: человек и Нелюдь
	var rig_script = load("res://scripts/PortraitRig.gd")
	for gi in [0, 2, 3]:
		var overlay := ColorRect.new()
		overlay.color = Color(0.03, 0.03, 0.035, 1.0)
		overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		house.hud_layer.add_child(overlay)
		var rig = rig_script.new()
		rig.setup(GameState.guests[gi])
		rig.position = Vector2(704, 200)
		rig.scale = Vector2(1.0, 1.0)
		overlay.add_child(rig)
		var nm := Label.new()
		nm.text = str(GameState.guests[gi]["name"])
		nm.position = Vector2(60, 60)
		nm.add_theme_font_override("font", house.bone_font)
		nm.add_theme_font_size_override("font_size", 54)
		nm.add_theme_color_override("font_color", Color(0.85, 0.25, 0.2))
		overlay.add_child(nm)
		await get_tree().create_timer(0.7).timeout
		await _shot("10_face_%d.png" % gi)
		overlay.queue_free()
		await get_tree().process_frame

	print("SHOTS: done")
	get_tree().quit()


func _move_player(pos: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	if house == null or house.player == null:
		return
	house.player.position = pos
	house.player.rotation.y = deg_to_rad(yaw_deg)
	house.player.yaw_target = house.player.rotation.y
	house.player.pitch = deg_to_rad(pitch_deg)
	house.player.camera.rotation.x = house.player.pitch


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		print("SHOT FAILED: ", name)
		return
	if img.get_width() > 1280:
		img.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	img.save_png(OUT + name)
	print("SHOT: ", name, " ", img.get_width(), "x", img.get_height())
