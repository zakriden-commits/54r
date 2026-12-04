extends Node3D

var player: CharacterBody3D
var hud_layer: CanvasLayer
var objective_label: Label
var prompt_label: Label
var night_label: Label

# Overlays
var tv_overlay: Control
var door_overlay: Control
var inspect_overlay: Control
var ending_overlay: Control
var pause_overlay: Control

var bone_font: Font
var ui_font: Font

# Room guest 3D nodes
var guest_3d_nodes: Dictionary = {}  # room_name -> Node3D
var room_positions: Dictionary = {
	"Гостиная": Vector3(4.5, 0.0, -3.5),
	"Кухня": Vector3(-4.5, 0.0, -3.5),
	"Спальня": Vector3(4.5, 0.0, 3.5)
}


func _ready() -> void:
	bone_font = load("res://assets/fonts/BoneHorror.ttf")
	ui_font = load("res://assets/fonts/GrittyUI.ttf")

	_build_environment()
	_build_house_geometry()
	_build_furniture()
	_spawn_player()
	_build_hud()

	GameState.state_changed.connect(_on_game_state_changed)
	AudioManager.play_music("res://assets/audio/music/house_ambient.wav")
	_on_game_state_changed()


func _process(_delta: float) -> void:
	if player and prompt_label:
		if player.controls_locked:
			prompt_label.text = ""
		else:
			prompt_label.text = player.current_prompt


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if tv_overlay.visible or door_overlay.visible or inspect_overlay.visible or ending_overlay.visible:
			return
		pause_overlay.visible = not pause_overlay.visible
		player.set_locked(pause_overlay.visible)


func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.015, 0.015, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.14, 0.14, 0.16)
	e.ambient_light_energy = 0.55
	e.fog_enabled = true
	e.fog_light_color = Color(0.03, 0.03, 0.04)
	e.fog_density = 0.045
	env.environment = e
	add_child(env)


func _make_mat(tex_path: String, uv_scale: Vector3 = Vector3(1, 1, 1), rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if ResourceLoader.exists(tex_path):
		m.albedo_texture = load(tex_path)
	var base := tex_path.get_basename()
	if ResourceLoader.exists(base + "_normal.png"):
		m.normal_enabled = true
		m.normal_texture = load(base + "_normal.png")
	if ResourceLoader.exists(base + "_roughness.png"):
		m.roughness_texture = load(base + "_roughness.png")
	m.uv1_scale = uv_scale
	m.roughness = rough
	return m


func _add_box(pos: Vector3, sz: Vector3, mat: Material, interact_id: String = "", prompt: String = "") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = sz
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)

	if interact_id != "":
		body.set_meta("interact_id", interact_id)
		body.set_meta("interact_prompt", prompt)

	add_child(body)
	return body


func _build_house_geometry() -> void:
	var wall_mat := _make_mat("res://assets/textures/wall_plaster.png", Vector3(4, 2, 1), 0.9)
	var floor_mat := _make_mat("res://assets/textures/floor_wood.png", Vector3(5, 5, 1), 0.78)
	var kitchen_mat := _make_mat("res://assets/textures/kitchen_tile.png", Vector3(3, 3, 1), 0.7)
	var ceil_mat := _make_mat("res://assets/textures/ceiling_plaster.png", Vector3(4, 4, 1), 0.95)

	# Main floor (14m x 12m)
	_add_box(Vector3(0, -0.1, 0), Vector3(14, 0.2, 12), floor_mat)
	# Kitchen floor overlay
	_add_box(Vector3(-4.5, 0.01, -3.5), Vector3(4.8, 0.04, 4.8), kitchen_mat)
	# Ceiling
	_add_box(Vector3(0, 3.3, 0), Vector3(14, 0.2, 12), ceil_mat)

	# Outer walls
	_add_box(Vector3(0, 1.6, -6.0), Vector3(14, 3.2, 0.25), wall_mat)  # North
	_add_box(Vector3(0, 1.6, 6.0), Vector3(14, 3.2, 0.25), wall_mat)   # South (Front Door wall)
	_add_box(Vector3(-7.0, 1.6, 0), Vector3(0.25, 3.2, 12), wall_mat)  # West
	_add_box(Vector3(7.0, 1.6, 0), Vector3(0.25, 3.2, 12), wall_mat)   # East

	# Interior room dividers with wide doorways (no clipping!)
	# Living Room (North-East) divider
	_add_box(Vector3(1.8, 1.6, -4.5), Vector3(0.2, 3.2, 3.0), wall_mat)
	# Kitchen (North-West) divider
	_add_box(Vector3(-1.8, 1.6, -4.5), Vector3(0.2, 3.2, 3.0), wall_mat)
	# Bedroom (South-East) divider
	_add_box(Vector3(1.8, 1.6, 3.8), Vector3(0.2, 3.2, 4.2), wall_mat)

	# Room lights (dim, eerie horror atmosphere)
	_add_room_light(Vector3(0, 2.9, 3.0), Color(0.95, 0.78, 0.55), 1.4)    # Hallway
	_add_room_light(Vector3(4.5, 2.9, -3.2), Color(0.65, 0.78, 0.95), 1.6) # Living Room (TV glow)
	_add_room_light(Vector3(-4.5, 2.9, -3.2), Color(0.85, 0.9, 0.75), 1.3) # Kitchen
	_add_room_light(Vector3(4.5, 2.9, 3.2), Color(0.9, 0.55, 0.45), 1.2)   # Bedroom


func _add_room_light(pos: Vector3, col: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = 8.5
	l.shadow_enabled = true
	add_child(l)


func _build_furniture() -> void:
	var door_mat := _make_mat("res://assets/textures/door_wood.png", Vector3(1, 1, 1), 0.7)
	var dark_wood := StandardMaterial3D.new()
	dark_wood.albedo_color = Color(0.18, 0.12, 0.09)
	dark_wood.roughness = 0.8

	var fabric := StandardMaterial3D.new()
	fabric.albedo_color = Color(0.22, 0.14, 0.14)
	fabric.roughness = 0.95

	var tv_screen := StandardMaterial3D.new()
	tv_screen.albedo_color = Color(0.15, 0.25, 0.3)
	tv_screen.emission_enabled = true
	tv_screen.emission = Color(0.35, 0.55, 0.65)
	tv_screen.emission_energy_multiplier = 1.6

	# 1. FRONT DOOR (Hallway South)
	_add_box(Vector3(0, 1.15, 5.82), Vector3(1.15, 2.3, 0.12), door_mat, "front_door", "[E] Подойти к входной двери (Глазок)")

	# 2. TELEVISION + STAND (Living Room)
	_add_box(Vector3(5.8, 0.4, -3.0), Vector3(0.7, 0.8, 1.6), dark_wood)
	_add_box(Vector3(5.8, 1.15, -3.0), Vector3(0.45, 0.7, 0.95), dark_wood, "tv", "[E] Смотреть телевизор (Экстренный выпуск)")
	_add_box(Vector3(5.55, 1.15, -3.0), Vector3(0.05, 0.52, 0.76), tv_screen, "tv", "[E] Смотреть телевизор (Экстренный выпуск)")

	# Sofa (Living Room)
	_add_box(Vector3(3.2, 0.35, -4.8), Vector3(2.2, 0.7, 0.9), fabric)
	_add_box(Vector3(3.2, 0.85, -5.15), Vector3(2.2, 0.7, 0.25), fabric)

	# 3. KITCHEN TABLE & COUNTER (Kitchen)
	_add_box(Vector3(-4.5, 0.45, -3.2), Vector3(1.6, 0.9, 1.0), dark_wood)
	_add_box(Vector3(-6.4, 0.48, -3.5), Vector3(0.8, 0.96, 3.6), dark_wood)

	# 4. BED (Bedroom - interact to finish night!)
	_add_box(Vector3(5.4, 0.35, 4.2), Vector3(2.0, 0.65, 1.4), fabric, "bed", "[E] Лечь спать (Завершить ночь)")
	_add_box(Vector3(6.3, 0.7, 4.2), Vector3(0.2, 1.0, 1.4), dark_wood)


func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(load("res://scripts/Player3D.gd"))
	player.position = Vector3(0, 0.1, 2.0)
	add_child(player)
	player.interact_requested.connect(_on_interact)


func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	# Subtle CRT overlay on 3D view
	var crt := ColorRect.new()
	crt.set_anchors_preset(Control.PRESET_FULL_RECT)
	crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/crt_horror.gdshader")
	mat.set_shader_parameter("scanline_strength", 0.10)
	mat.set_shader_parameter("vignette_strength", 0.55)
	crt.material = mat
	hud_layer.add_child(crt)

	# Crosshair
	var cross := ColorRect.new()
	cross.size = Vector2(6, 6)
	cross.color = Color(0.9, 0.88, 0.82, 0.8)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.offset_left = -3
	cross.offset_top = -3
	cross.offset_right = 3
	cross.offset_bottom = 3
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(cross)

	# Night & Objective HUD
	night_label = Label.new()
	night_label.position = Vector2(36, 28)
	night_label.add_theme_font_override("font", bone_font)
	night_label.add_theme_font_size_override("font_size", 32)
	night_label.add_theme_color_override("font_color", Color(0.88, 0.22, 0.18))
	hud_layer.add_child(night_label)

	objective_label = Label.new()
	objective_label.position = Vector2(36, 74)
	objective_label.add_theme_font_override("font", ui_font)
	objective_label.add_theme_font_size_override("font_size", 22)
	objective_label.add_theme_color_override("font_color", Color(0.9, 0.88, 0.82))
	hud_layer.add_child(objective_label)

	# Interaction prompt
	prompt_label = Label.new()
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.offset_left = -400
	prompt_label.offset_right = 400
	prompt_label.offset_top = -120
	prompt_label.offset_bottom = -60
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_override("font", ui_font)
	prompt_label.add_theme_font_size_override("font_size", 26)
	prompt_label.add_theme_color_override("font_color", Color(0.96, 0.92, 0.78))
	hud_layer.add_child(prompt_label)

	# Overlay containers
	tv_overlay = Control.new()
	tv_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	tv_overlay.visible = false
	hud_layer.add_child(tv_overlay)

	door_overlay = Control.new()
	door_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	door_overlay.visible = false
	hud_layer.add_child(door_overlay)

	inspect_overlay = Control.new()
	inspect_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	inspect_overlay.visible = false
	hud_layer.add_child(inspect_overlay)

	ending_overlay = Control.new()
	ending_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	ending_overlay.visible = false
	hud_layer.add_child(ending_overlay)

	_build_pause_overlay()


func _build_pause_overlay() -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.color = Color(0.02, 0.02, 0.02, 0.85)
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.visible = false
	hud_layer.add_child(pause_overlay)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.offset_left = -200
	vbox.offset_right = 200
	vbox.offset_top = -120
	vbox.offset_bottom = 120
	vbox.add_theme_constant_override("separation", 18)
	pause_overlay.add_child(vbox)

	var lbl := Label.new()
	lbl.text = "ПАУЗА"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", bone_font)
	lbl.add_theme_font_size_override("font_size", 48)
	vbox.add_child(lbl)

	var resume := Button.new()
	resume.text = "ПРОДОЛЖИТЬ"
	resume.custom_minimum_size = Vector2(360, 56)
	resume.add_theme_font_override("font", bone_font)
	resume.add_theme_font_size_override("font_size", 26)
	resume.pressed.connect(func():
		pause_overlay.visible = false
		player.set_locked(false)
	)
	vbox.add_child(resume)

	var menu_btn := Button.new()
	menu_btn.text = "ВЫЙТИ В ЛОББИ"
	menu_btn.custom_minimum_size = Vector2(360, 56)
	menu_btn.add_theme_font_override("font", bone_font)
	menu_btn.add_theme_font_size_override("font_size", 26)
	menu_btn.pressed.connect(func():
		AudioManager.stop_voice()
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	vbox.add_child(menu_btn)


func _on_game_state_changed() -> void:
	night_label.text = "НОЧЬ %d / %d" % [GameState.current_night, GameState.max_nights]
	_refresh_room_guests()

	match GameState.phase:
		GameState.Phase.TV_NEWS:
			objective_label.text = "Цель: Включите телевизор в гостиной (экстренный выпуск)."
		GameState.Phase.DOOR_KNOCK:
			objective_label.text = "Цель: Кто-то стучится в входную дверь! Подойдите к двери."
			AudioManager.play_sfx("res://assets/audio/sfx/door_knock.wav")
		GameState.Phase.ROOM_CHECK:
			objective_label.text = "Цель: Проверьте впущенных гостей в комнатах, затем ложитесь спать в спальне."
		GameState.Phase.ENDING_WIN:
			_show_ending(true)
		GameState.Phase.ENDING_LOSE:
			_show_ending(false)


func _refresh_room_guests() -> void:
	for k in guest_3d_nodes.keys():
		if is_instance_valid(guest_3d_nodes[k]):
			guest_3d_nodes[k].queue_free()
	guest_3d_nodes.clear()

	for room_name in GameState.room_assignments.keys():
		var g_idx: int = GameState.room_assignments[room_name]
		var g: Dictionary = GameState.guests[g_idx]
		var pos: Vector3 = room_positions.get(room_name, Vector3(4.5, 0.0, -3.5))

		var body := StaticBody3D.new()
		body.position = pos + Vector3(0, 1.0, 0)
		body.set_meta("interact_id", "room_guest:" + room_name)
		body.set_meta("interact_prompt", "[E] Осмотреть гостя: %s (%s)" % [g["name"], room_name])

		# Creepy 2D cardboard-cutout billboard standing in the 3D room!
		var spr := Sprite3D.new()
		spr.texture = load(g["portrait"])
		spr.pixel_size = 0.0018
		spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		spr.shaded = true
		body.add_child(spr)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.9, 1.9, 0.5)
		col.shape = shape
		body.add_child(col)

		add_child(body)
		guest_3d_nodes[room_name] = body


func _on_interact(target_id: String) -> void:
	AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav")
	if target_id == "tv":
		_open_tv_broadcast()
	elif target_id == "front_door":
		if GameState.phase == GameState.Phase.DOOR_KNOCK and GameState.active_door_guest_index != -1:
			_open_door_dialog(GameState.active_door_guest_index)
		else:
			objective_label.text = "За дверью сейчас никого нет. Сначала посмотрите телевизор или проверьте комнаты."
	elif target_id == "bed":
		if GameState.phase == GameState.Phase.ROOM_CHECK:
			GameState.finish_night()
		else:
			objective_label.text = "Ещё рано спать — проверьте телевизор и входную дверь!"
	elif target_id.begins_with("room_guest:"):
		var room_name := target_id.replace("room_guest:", "")
		_open_room_inspection(room_name)


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()


func _open_tv_broadcast() -> void:
	_clear_children(tv_overlay)
	player.set_locked(true)
	tv_overlay.visible = true

	var data: Dictionary = GameState.tv_broadcasts[GameState.current_night]
	AudioManager.play_sfx("res://assets/audio/sfx/tv_static.wav")
	AudioManager.play_voice(data["voice"])

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.03, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	tv_overlay.add_child(bg)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_CENTER)
	hbox.offset_left = -780
	hbox.offset_right = 780
	hbox.offset_top = -360
	hbox.offset_bottom = 360
	hbox.add_theme_constant_override("separation", 40)
	tv_overlay.add_child(hbox)

	var host_img := TextureRect.new()
	host_img.texture = load("res://assets/art/tv_host.png")
	host_img.custom_minimum_size = Vector2(620, 620)
	host_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	host_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hbox.add_child(host_img)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(820, 620)
	vbox.add_theme_constant_override("separation", 24)
	hbox.add_child(vbox)

	var title := Label.new()
	title.text = data["title"]
	title.add_theme_font_override("font", bone_font)
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.92, 0.22, 0.18))
	vbox.add_child(title)

	var body := Label.new()
	body.text = data["text"]
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_override("font", ui_font)
	body.add_theme_font_size_override("font_size", 24)
	body.add_theme_color_override("font_color", Color(0.88, 0.9, 0.85))
	vbox.add_child(body)

	var close_btn := Button.new()
	close_btn.text = "ВЫКЛЮЧИТЬ ТЕЛЕВИЗОР"
	close_btn.custom_minimum_size = Vector2(360, 60)
	close_btn.add_theme_font_override("font", bone_font)
	close_btn.add_theme_font_size_override("font_size", 26)
	close_btn.pressed.connect(func():
		AudioManager.stop_voice()
		tv_overlay.visible = false
		player.set_locked(false)
		if GameState.phase == GameState.Phase.TV_NEWS:
			var nxt := GameState.get_next_undecided_guest_for_night()
			if nxt != -1:
				GameState.active_door_guest_index = nxt
				GameState.phase = GameState.Phase.DOOR_KNOCK
			else:
				GameState.phase = GameState.Phase.ROOM_CHECK
			GameState.emit_signal("state_changed")
	)
	vbox.add_child(close_btn)


func _open_door_dialog(guest_idx: int) -> void:
	_clear_children(door_overlay)
	player.set_locked(true)
	door_overlay.visible = true

	var g: Dictionary = GameState.guests[guest_idx]
	AudioManager.play_voice(g["intro_voice"])

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.015, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	door_overlay.add_child(bg)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_CENTER)
	hbox.offset_left = -820
	hbox.offset_right = 820
	hbox.offset_top = -380
	hbox.offset_bottom = 380
	hbox.add_theme_constant_override("separation", 40)
	door_overlay.add_child(hbox)

	# Gritty 2D Portrait
	var portrait := TextureRect.new()
	portrait.texture = load(g["portrait"])
	portrait.custom_minimum_size = Vector2(620, 680)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hbox.add_child(portrait)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(880, 680)
	vbox.add_theme_constant_override("separation", 18)
	hbox.add_child(vbox)

	var name_lbl := Label.new()
	name_lbl.text = "ЗА ДВЕРЬЮ: " + g["name"].to_upper()
	name_lbl.add_theme_font_override("font", bone_font)
	name_lbl.add_theme_font_size_override("font_size", 42)
	name_lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.78))
	vbox.add_child(name_lbl)

	var speech_lbl := Label.new()
	speech_lbl.text = "«" + g["intro_text"] + "»"
	speech_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech_lbl.custom_minimum_size = Vector2(860, 160)
	speech_lbl.add_theme_font_override("font", ui_font)
	speech_lbl.add_theme_font_size_override("font_size", 24)
	speech_lbl.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88))
	vbox.add_child(speech_lbl)

	var q_title := Label.new()
	q_title.text = "ЗАДАТЬ ВОПРОС:"
	q_title.add_theme_font_override("font", bone_font)
	q_title.add_theme_font_size_override("font_size", 24)
	q_title.add_theme_color_override("font_color", Color(0.75, 0.25, 0.22))
	vbox.add_child(q_title)

	for q_item in g["questions"]:
		var q_btn := Button.new()
		q_btn.text = "• " + q_item["q"]
		q_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		q_btn.custom_minimum_size = Vector2(840, 50)
		q_btn.add_theme_font_override("font", ui_font)
		q_btn.add_theme_font_size_override("font_size", 20)
		q_btn.pressed.connect(func():
			AudioManager.play_voice(g["answer_voice"])
			speech_lbl.text = "«" + q_item["a"] + "»"
		)
		vbox.add_child(q_btn)

	# Decision buttons: ВПУСТИТЬ / НЕ ВПУСКАТЬ
	var dec_box := HBoxContainer.new()
	dec_box.add_theme_constant_override("separation", 30)
	vbox.add_child(dec_box)

	var admit_btn := Button.new()
	admit_btn.text = "ВПУСТИТЬ В ДОМ"
	admit_btn.custom_minimum_size = Vector2(360, 68)
	admit_btn.add_theme_font_override("font", bone_font)
	admit_btn.add_theme_font_size_override("font_size", 28)
	admit_btn.add_theme_color_override("font_color", Color(0.65, 0.95, 0.65))
	admit_btn.pressed.connect(func():
		AudioManager.stop_voice()
		door_overlay.visible = false
		player.set_locked(false)
		GameState.admit_guest(guest_idx)
	)
	dec_box.add_child(admit_btn)

	var reject_btn := Button.new()
	reject_btn.text = "НЕ ВПУСКАТЬ"
	reject_btn.custom_minimum_size = Vector2(360, 68)
	reject_btn.add_theme_font_override("font", bone_font)
	reject_btn.add_theme_font_size_override("font_size", 28)
	reject_btn.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
	reject_btn.pressed.connect(func():
		AudioManager.stop_voice()
		door_overlay.visible = false
		player.set_locked(false)
		GameState.reject_guest(guest_idx)
	)
	dec_box.add_child(reject_btn)


func _open_room_inspection(room_name: String) -> void:
	if not GameState.room_assignments.has(room_name):
		return
	var g_idx: int = GameState.room_assignments[room_name]
	var g: Dictionary = GameState.guests[g_idx]

	_clear_children(inspect_overlay)
	player.set_locked(true)
	inspect_overlay.visible = true

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.025, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	inspect_overlay.add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.offset_left = -450
	vbox.offset_right = 450
	vbox.offset_top = -240
	vbox.offset_bottom = 240
	vbox.add_theme_constant_override("separation", 24)
	inspect_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "ОСМОТР: %s (%s)" % [g["name"].to_upper(), room_name]
	title.add_theme_font_override("font", bone_font)
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(0.92, 0.85, 0.75))
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = g["room_inspection"]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_override("font", ui_font)
	desc.add_theme_font_size_override("font_size", 24)
	vbox.add_child(desc)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 24)
	vbox.add_child(hbox)

	var keep_btn := Button.new()
	keep_btn.text = "ОСТАВИТЬ В ДОМЕ"
	keep_btn.custom_minimum_size = Vector2(360, 60)
	keep_btn.add_theme_font_override("font", bone_font)
	keep_btn.add_theme_font_size_override("font_size", 24)
	keep_btn.pressed.connect(func():
		inspect_overlay.visible = false
		player.set_locked(false)
	)
	hbox.add_child(keep_btn)

	var kick_btn := Button.new()
	kick_btn.text = "ВЫГНАТЬ ЗА ДВЕРЬ"
	kick_btn.custom_minimum_size = Vector2(360, 60)
	kick_btn.add_theme_font_override("font", bone_font)
	kick_btn.add_theme_font_size_override("font_size", 24)
	kick_btn.add_theme_color_override("font_color", Color(0.95, 0.25, 0.2))
	kick_btn.pressed.connect(func():
		AudioManager.play_sfx("res://assets/audio/sfx/horror_sting.wav")
		inspect_overlay.visible = false
		player.set_locked(false)
		GameState.kick_guest_from_room(room_name)
	)
	hbox.add_child(kick_btn)


func _show_ending(won: bool) -> void:
	_clear_children(ending_overlay)
	player.set_locked(true)
	ending_overlay.visible = true

	if not won:
		AudioManager.play_sfx("res://assets/audio/sfx/horror_sting.wav")

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.03, 0.98) if won else Color(0.14, 0.01, 0.01, 0.98)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ending_overlay.add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.offset_left = -480
	vbox.offset_right = 480
	vbox.offset_top = -200
	vbox.offset_bottom = 200
	vbox.add_theme_constant_override("separation", 28)
	ending_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "ВЫ ПЕРЕЖИЛИ КАРАНТИН" if won else "ВЫ ВПУСТИЛИ НЕЛЮДЯ..."
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", bone_font)
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color(0.75, 0.95, 0.72) if won else Color(0.95, 0.15, 0.15))
	vbox.add_child(title)

	var desc := Label.new()
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_override("font", ui_font)
	desc.add_theme_font_size_override("font_size", 24)
	desc.text = (
		"Наступил рассвет. В вашем доме остались только настоящие люди. Вы смогли отличить правду от лжи."
		if won
		else "Ночью дверь вашей спальни тихо скрипнула. Существо, которому вы поверили, не моргало в темноте..."
	)
	vbox.add_child(desc)

	var back_btn := Button.new()
	back_btn.text = "ВЕРНУТЬСЯ В ГЛАВНОЕ МЕНЮ"
	back_btn.custom_minimum_size = Vector2(420, 64)
	back_btn.add_theme_font_override("font", bone_font)
	back_btn.add_theme_font_size_override("font_size", 26)
	back_btn.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	vbox.add_child(back_btn)
