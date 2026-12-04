extends Control

var bg_rect: TextureRect
var title_label: Label
var flicker_overlay: ColorRect
var story_panel: PanelContainer
var settings_panel: PanelContainer
var time_acc: float = 0.0
var bone_font: Font
var ui_font: Font


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	bone_font = load("res://assets/fonts/BoneHorror.ttf")
	ui_font = load("res://assets/fonts/GrittyUI.ttf")
	_build_ui()
	AudioManager.play_music("res://assets/audio/music/lobby_theme.wav")


func _process(delta: float) -> void:
	time_acc += delta
	# Slow creepy breathing zoom on background
	if bg_rect:
		var s := 1.04 + 0.03 * sin(time_acc * 0.45)
		bg_rect.scale = Vector2(s, s)
		bg_rect.pivot_offset = bg_rect.size * 0.5

	# Subtle horror title tremble
	if title_label:
		title_label.position.x = 80.0 + sin(time_acc * 19.0) * 1.2
		title_label.position.y = 90.0 + cos(time_acc * 14.0) * 1.0

	# Occasional dark flicker
	if flicker_overlay:
		var f := sin(time_acc * 11.0) * sin(time_acc * 3.7)
		flicker_overlay.color.a = clamp(0.18 + (0.18 if f > 0.85 else 0.0), 0.0, 0.45)


func _build_ui() -> void:
	# Animated horror background
	bg_rect = TextureRect.new()
	bg_rect.texture = load("res://assets/art/lobby_bg.png")
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg_rect)

	# Flicker dark tint
	flicker_overlay = ColorRect.new()
	flicker_overlay.color = Color(0.04, 0.01, 0.01, 0.22)
	flicker_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	flicker_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flicker_overlay)

	# CRT horror shader overlay
	var crt := ColorRect.new()
	crt.set_anchors_preset(Control.PRESET_FULL_RECT)
	crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/crt_horror.gdshader")
	crt.material = mat
	add_child(crt)

	# Bone-style Horror Title
	title_label = Label.new()
	title_label.text = "ВПУСТИТЬ ИЛИ НЕТ"
	title_label.position = Vector2(80, 90)
	title_label.add_theme_font_override("font", bone_font)
	title_label.add_theme_font_size_override("font_size", 86)
	title_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74, 1.0))
	title_label.add_theme_color_override("font_shadow_color", Color(0.28, 0.02, 0.02, 0.95))
	title_label.add_theme_constant_override("shadow_offset_x", 6)
	title_label.add_theme_constant_override("shadow_offset_y", 6)
	add_child(title_label)

	var subtitle := Label.new()
	subtitle.text = "НЕ ВЕРЬ КАЖДОМУ, КТО СТУЧИТ В ТВОЮ ДВЕРЬ"
	subtitle.position = Vector2(86, 195)
	subtitle.add_theme_font_override("font", ui_font)
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", Color(0.75, 0.25, 0.22, 0.9))
	add_child(subtitle)

	# Main Menu Buttons
	var vbox := VBoxContainer.new()
	vbox.position = Vector2(86, 320)
	vbox.custom_minimum_size = Vector2(420, 360)
	vbox.add_theme_constant_override("separation", 18)
	add_child(vbox)

	_add_menu_button(vbox, "НОВАЯ ИГРА", _on_new_game)
	_add_menu_button(vbox, "ИСТОРИЯ ИГРЫ", _on_open_story)
	_add_menu_button(vbox, "НАСТРОЙКИ", _on_open_settings)
	_add_menu_button(vbox, "ВЫХОД", _on_quit)

	# Footer hint
	var footer := Label.new()
	footer.text = "WASD — ходьба  |  Мышь — обзор  |  E — взаимодействие  |  F — фонарик"
	footer.position = Vector2(86, 990)
	footer.add_theme_font_override("font", ui_font)
	footer.add_theme_font_size_override("font_size", 18)
	footer.add_theme_color_override("font_color", Color(0.65, 0.65, 0.6, 0.75))
	add_child(footer)

	_build_story_modal()
	_build_settings_modal()


func _add_menu_button(parent: Node, label_text: String, callback: Callable) -> void:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(400, 64)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_override("font", bone_font)
	btn.add_theme_font_size_override("font_size", 32)
	btn.add_theme_color_override("font_color", Color(0.85, 0.82, 0.75))
	btn.add_theme_color_override("font_hover_color", Color(0.95, 0.22, 0.18))

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.05, 0.78)
	style.border_width_left = 6
	style.border_color = Color(0.45, 0.08, 0.08, 0.9)
	style.content_margin_left = 24
	btn.add_theme_stylebox_override("normal", style)

	var hover := style.duplicate()
	hover.bg_color = Color(0.14, 0.04, 0.04, 0.92)
	hover.border_color = Color(0.9, 0.18, 0.15, 1.0)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)

	btn.pressed.connect(func():
		AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav")
		callback.call()
	)
	parent.add_child(btn)


func _build_story_modal() -> void:
	story_panel = _create_modal_panel("ИСТОРИЯ ИГРЫ")
	var vbox: VBoxContainer = story_panel.get_meta("content_box")

	var story := Label.new()
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size = Vector2(760, 320)
	story.add_theme_font_override("font", ui_font)
	story.add_theme_font_size_override("font_size", 22)
	story.add_theme_color_override("font_color", Color(0.85, 0.83, 0.78))
	story.text = (
		"После загадочного отключения электричества город погрузился во тьму.\n\n"
		+ "По экстренным каналам телевидения передают одно и то же предупреждение: "
		+ "по ночам в квартиры стучатся «Нелюди» — существа, принявшие облик обычных соседей и прохожих.\n\n"
		+ "Ваша задача — пережить 3 ночи в своём доме:\n"
		+ "1. Смотрите телевизор в гостиной, чтобы узнать новые признаки Нелюдей.\n"
		+ "2. Подходите к входной двери, задавайте вопросы гостям и решайте — ВПУСТИТЬ или НЕТ.\n"
		+ "3. Проверяйте комнаты в 3D: осматривайте тех, кого впустили. Если среди них окажется Нелюдь — выгоните его, иначе вы не доживёте до рассвета."
	)
	vbox.add_child(story)

	var close_btn := Button.new()
	close_btn.text = "ЗАКРЫТЬ"
	close_btn.custom_minimum_size = Vector2(220, 52)
	close_btn.add_theme_font_override("font", bone_font)
	close_btn.add_theme_font_size_override("font_size", 24)
	close_btn.pressed.connect(func():
		AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav")
		story_panel.visible = false
	)
	vbox.add_child(close_btn)
	story_panel.visible = false
	add_child(story_panel)


func _build_settings_modal() -> void:
	settings_panel = _create_modal_panel("НАСТРОЙКИ")
	var vbox: VBoxContainer = settings_panel.get_meta("content_box")

	_add_slider(vbox, "Громкость музыки", GameState.music_volume, func(v):
		GameState.music_volume = v
		GameState.apply_settings()
	)
	_add_slider(vbox, "Громкость звуков (SFX)", GameState.sfx_volume, func(v):
		GameState.sfx_volume = v
		GameState.apply_settings()
	)
	_add_slider(vbox, "Громкость озвучки голосов", GameState.voice_volume, func(v):
		GameState.voice_volume = v
		GameState.apply_settings()
	)
	_add_slider(vbox, "Чувствительность мыши", GameState.mouse_sensitivity * 200.0, func(v):
		GameState.mouse_sensitivity = clamp(v / 200.0, 0.0008, 0.008)
	)

	var fs_check := CheckButton.new()
	fs_check.text = "Полноэкранный режим"
	fs_check.button_pressed = GameState.fullscreen
	fs_check.add_theme_font_override("font", ui_font)
	fs_check.add_theme_font_size_override("font_size", 22)
	fs_check.toggled.connect(func(on):
		GameState.fullscreen = on
		GameState.apply_settings()
	)
	vbox.add_child(fs_check)

	var save_btn := Button.new()
	save_btn.text = "СОХРАНИТЬ И ЗАКРЫТЬ"
	save_btn.custom_minimum_size = Vector2(300, 52)
	save_btn.add_theme_font_override("font", bone_font)
	save_btn.add_theme_font_size_override("font_size", 24)
	save_btn.pressed.connect(func():
		AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav")
		GameState.save_settings()
		settings_panel.visible = false
	)
	vbox.add_child(save_btn)
	settings_panel.visible = false
	add_child(settings_panel)


func _create_modal_panel(title_text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -430
	panel.offset_top = -280
	panel.offset_right = 430
	panel.offset_bottom = 280

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.04, 0.95)
	style.border_width_left = 4
	style.border_width_right = 4
	style.border_width_top = 4
	style.border_width_bottom = 4
	style.border_color = Color(0.55, 0.1, 0.1, 0.95)
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 28
	style.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)

	var lbl := Label.new()
	lbl.text = title_text
	lbl.add_theme_font_override("font", bone_font)
	lbl.add_theme_font_size_override("font_size", 38)
	lbl.add_theme_color_override("font_color", Color(0.9, 0.22, 0.18))
	vbox.add_child(lbl)

	panel.set_meta("content_box", vbox)
	return panel


func _add_slider(parent: Node, label_text: String, init_val: float, on_change: Callable) -> void:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 20)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(360, 0)
	lbl.add_theme_font_override("font", ui_font)
	lbl.add_theme_font_size_override("font_size", 20)
	hbox.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.02
	slider.value = clamp(init_val, 0.0, 1.0)
	slider.custom_minimum_size = Vector2(340, 28)
	slider.value_changed.connect(on_change)
	hbox.add_child(slider)
	parent.add_child(hbox)


func _on_new_game() -> void:
	GameState.reset_game()
	get_tree().change_scene_to_file("res://scenes/House3D.tscn")


func _on_open_story() -> void:
	settings_panel.visible = false
	story_panel.visible = true


func _on_open_settings() -> void:
	story_panel.visible = false
	settings_panel.visible = true


func _on_quit() -> void:
	get_tree().quit()
