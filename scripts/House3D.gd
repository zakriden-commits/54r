extends Node3D
## Дом + весь игровой цикл ночи.
## Логика: ТВ -> стук в дверь -> допрос и осмотр -> решение -> проверка гостя в комнате -> сон.

const RIG_SCRIPT := preload("res://scripts/PortraitRig.gd")

var player: CharacterBody3D
var hud_layer: CanvasLayer
var night_label: Label
var objective_label: Label
var hint_label: Label
var prompt_label: Label
var subtitle_box: PanelContainer
var subtitle_name: Label
var subtitle_text: Label
var notes_panel: PanelContainer
var notes_text: Label
var toast_label: Label

var tv_overlay: Control
var door_overlay: Control
var inspect_overlay: Control
var result_overlay: Control
var ending_overlay: Control
var pause_overlay: Control

var bone_font: Font
var ui_font: Font

var door_rig: Node2D
var tv_rig: Node2D
var inspect_rig: Node2D
var tv_subtitle: Label
var tv_title: Label
var door_speech: Label
var door_name: Label
var inspect_desc: Label
var inspect_title: Label

var dialog_token: int = 0
var active_inspect_guest: int = -1
var inspect_room: String = ""
var _kick_btn: Button
var _kick_hint: Label
var clues: Dictionary = {}  # guest_id -> {"eyes": bool, "breath": bool}

var guest_3d_nodes: Dictionary = {}
var room_positions: Dictionary = {
	"Гостиная": Vector3(-2.7, 0.0, 4.3),
	"Кухня": Vector3(-2.35, 0.0, -3.1),
	"Спальня": Vector3(5.2, 0.0, -3.0)
}
var room_names_ru := {
	"Гостиная": "ГОСТИНАЯ",
	"Кухня": "КУХНЯ",
	"Спальня": "СПАЛЬНЯ"
}

var _ambient_t: float = 6.0
var _hb_t: float = 0.0
var _lamp_lights: Array[OmniLight3D] = []
var _lamp_base: Array[float] = []
var _tv_light: OmniLight3D
var _time: float = 0.0
var _tv_opened_for_night: int = -1
var _knocked_guest: int = -1
var _music_night: int = -1


func _ready() -> void:
	bone_font = load("res://assets/fonts/BoneHorror.ttf")
	ui_font = load("res://assets/fonts/GrittyUI.ttf")

	_build_environment()
	_build_house()
	_build_furniture()
	_build_rooms_decor()
	_spawn_player()
	_build_hud()

	GameState.state_changed.connect(_on_state_changed)
	GameState.night_resolved.connect(_on_night_resolved)
	_sync_music()
	_refresh_room_guests()
	_on_state_changed()


# ==================================================================
#  ОКРУЖЕНИЕ
# ==================================================================

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.008, 0.009, 0.013)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.16, 0.17, 0.22)
	e.ambient_light_energy = 0.33
	e.fog_enabled = true
	e.fog_light_color = Color(0.02, 0.022, 0.03)
	e.fog_density = 0.018
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_bloom = 0.15
	e.glow_hdr_threshold = 0.9
	e.ssao_enabled = true
	e.ssao_radius = 1.4
	e.ssao_intensity = 1.6
	e.ssil_enabled = false
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 0.88
	we.environment = e
	add_child(we)

	# Холодный лунный свет с улицы (сквозь окна справа)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.45, 0.58, 0.85)
	moon.light_energy = 0.55
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-38, -125, 0)
	add_child(moon)


func _mat(tex_path: String, uv: Vector3 = Vector3(1, 1, 1), rough: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(tex_path):
		m.albedo_texture = load(tex_path)
	var base := tex_path.get_basename()
	if ResourceLoader.exists(base + "_normal.png"):
		m.normal_enabled = true
		m.normal_texture = load(base + "_normal.png")
		m.normal_scale = 0.3
	if ResourceLoader.exists(base + "_roughness.png"):
		m.roughness_texture = load(base + "_roughness.png")
	m.uv1_scale = uv
	m.roughness = rough
	return m


func _flat(col: Color, rough: float = 0.9, emit: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if col.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = energy
	return m


func _box(pos: Vector3, sz: Vector3, mat: Material, interact_id: String = "", prompt: String = "", rot_y: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	body.add_child(cs)

	if interact_id != "":
		body.set_meta("interact_id", interact_id)
		body.set_meta("interact_prompt", prompt)
	add_child(body)
	return body


func _decor(pos: Vector3, sz: Vector3, mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	add_child(mi)
	return mi


func _cyl(pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


# ==================================================================
#  МОДЕЛИ .GLB (CC0, Quaternius) — реальная мебель вместо коробок
# ==================================================================

var _model_cache: Dictionary = {}

const EXTERNAL_SLOTS := [
	Vector3(-2.4, 0, 5.35), Vector3(-2.9, 0, 1.15), Vector3(-1.95, 0, 1.75),
	Vector3(-6.15, 0, -0.55), Vector3(-2.6, 0, -4.9), Vector3(3.1, 0, -1.15),
	Vector3(2.1, 0, 0.95), Vector3(6.2, 0, 4.9), Vector3(-0.35, 0, 3.55),
	Vector3(-3.9, 0, 0.95), Vector3(5.9, 0, -1.0), Vector3(4.4, 0, 5.3),
]


func _collect_aabb(node: Node, xf: Transform3D, acc: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var box: AABB = (node as MeshInstance3D).get_aabb()
		var t: Transform3D = xf * (node as Node3D).transform
		if acc.is_empty():
			acc.append(t * box)
		else:
			acc[0] = (acc[0] as AABB).merge(t * box)
	for c in node.get_children():
		var cxf := xf
		if c is Node3D:
			cxf = xf * (c as Node3D).transform
		_collect_aabb(c, cxf, acc)


func _local_aabb(node: Node) -> AABB:
	var acc: Array = []
	_collect_aabb(node, Transform3D.IDENTITY, acc)
	if acc.is_empty():
		return AABB()
	return acc[0]


## Ставит готовую сцену на пол: центрирует по XZ, низ AABB прижат к полу,
## при fit_h > 0 модель равномерно масштабируется до нужной высоты.
func _place_glb_node(inst: Node3D, pos: Vector3, rot_deg: float = 0.0,
		fit_h: float = 0.0, collide: bool = true, lift: float = 0.0,
		mul: float = 1.0) -> Node3D:
	var box := _local_aabb(inst)
	if box.size.length() < 0.0001:
		inst.queue_free()
		return null
	var s := mul
	if fit_h > 0.01 and box.size.y > 0.001:
		s = fit_h / box.size.y
	var outer := Node3D.new()
	outer.position = pos
	outer.rotation.y = deg_to_rad(rot_deg)
	var inner := Node3D.new()
	inner.scale = Vector3(s, s, s)
	inner.position = Vector3(-box.get_center().x * s, lift - box.position.y * s, -box.get_center().z * s)
	inner.add_child(inst)
	outer.add_child(inner)
	add_child(outer)

	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(maxf(box.size.x * s * 0.92, 0.1),
				maxf(box.size.y * s, 0.1), maxf(box.size.z * s * 0.92, 0.1))
		cs.shape = bs
		cs.position = Vector3(0, bs.size.y * 0.5 + lift, 0)
		body.add_child(cs)
		outer.add_child(body)
	return outer


func _model_scene(name: String) -> PackedScene:
	if _model_cache.has(name):
		return _model_cache[name] as PackedScene
	var p := "res://assets/models/%s.glb" % name
	var sc: PackedScene = null
	if ResourceLoader.exists(p):
		sc = load(p) as PackedScene
	_model_cache[name] = sc
	return sc


## Мебель из встроенного набора. pos — центр по XZ и уровень пола.
func _prop(name: String, pos: Vector3, rot_deg: float = 0.0, fit_h: float = 0.0,
		collide: bool = true, lift: float = 0.0, mul: float = 1.0) -> Node3D:
	var sc := _model_scene(name)
	if sc == null:
		return null
	var inst := sc.instantiate() as Node3D
	if inst == null:
		return null
	return _place_glb_node(inst, pos, rot_deg, fit_h, collide, lift, mul)


## Невидимый коллайдер-«зона взаимодействия» (кровать, телевизор и т.п.).
func _zone(pos: Vector3, sz: Vector3, interact_id: String, prompt: String,
		rot_y: float = 0.0) -> StaticBody3D:
	var body := _box(pos, sz, _flat(Color(0.1, 0.1, 0.1)), interact_id, prompt, rot_y)
	for c in body.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false
	return body


# ==================================================================
#  ВНЕШНИЕ МОДЕЛИ: папка models/ рядом с .exe или user://models
# ==================================================================

func _load_glb_file(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) == OK:
		var scn := doc.generate_scene(st)
		if scn != null:
			_autoplay_animations(scn)
			return scn
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps != null:
			return ps.instantiate() as Node3D
	return null


## Если в модели есть анимация (например, персонаж с ходьбой) — запускаем первый клип.
func _autoplay_animations(scn: Node) -> void:
	for n in scn.find_children("*", "AnimationPlayer", true, false):
		var ap := n as AnimationPlayer
		if ap == null:
			continue
		var names := ap.get_animation_list()
		if names.is_empty():
			continue
		var anim := ap.get_animation(names[0])
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		ap.play(names[0])
		return


func _external_dirs() -> Array:
	var out: Array = []
	var exe_dir := OS.get_executable_path().get_base_dir().path_join("models")
	if DirAccess.dir_exists_absolute(exe_dir):
		out.append(exe_dir)
	var res_dir := ProjectSettings.globalize_path("res://models")
	if DirAccess.dir_exists_absolute(res_dir):
		out.append(res_dir)
	if DirAccess.dir_exists_absolute("user://models"):
		out.append("user://models")
	return out


func _load_external_models() -> void:
	var slot := 0
	var loaded := 0
	for dir: String in _external_dirs():
		var files := DirAccess.get_files_at(dir)
		var cfg := ConfigFile.new()
		cfg.load(String(dir).path_join("models.cfg"))
		for f: String in files:
			var low := f.to_lower()
			if not (low.ends_with(".glb") or low.ends_with(".gltf")):
				continue
			var inst := _load_glb_file(dir.path_join(f))
			if inst == null:
				continue
			var sec := f.get_basename()
			var pos: Vector3 = EXTERNAL_SLOTS[slot % EXTERNAL_SLOTS.size()]
			var rot := 0.0
			var col := true
			# Высокая узкая модель — это персонаж, а не мебель: ставим в рост.
			var bb := _local_aabb(inst)
			var fit := 0.9
			if bb.size.y > maxf(bb.size.x, bb.size.z) * 1.4 and bb.size.y > 0.4:
				fit = 1.78
			if cfg.has_section(sec):
				var pv = cfg.get_value(sec, "pos", pos)
				if pv is Vector3:
					pos = pv
				rot = float(cfg.get_value(sec, "rot", 0.0))
				fit = float(cfg.get_value(sec, "height", 0.9))
				col = bool(cfg.get_value(sec, "collide", true))
			else:
				slot += 1
			if _place_glb_node(inst, pos, rot, fit, col) != null:
				loaded += 1
				print("[models] loaded %s -> %s" % [f, str(pos)])
	if loaded > 0:
		_toast("Внешние модели: %d шт. расставлены" % loaded, 4.0)


# ==================================================================
#  ГЕОМЕТРИЯ КВАРТИРЫ
# ==================================================================

func _build_house() -> void:
	var wall := _mat("res://assets/textures/wallpaper.png", Vector3(3, 2, 1), 0.96)
	var floor_mat := _mat("res://assets/textures/floor_wood.png", Vector3(4, 4, 1), 0.72)
	var ceil_mat := _mat("res://assets/textures/ceiling_plaster.png", Vector3(4, 4, 1), 0.97)
	var trim := _flat(Color(0.16, 0.12, 0.09), 0.65)
	var plinth := _flat(Color(0.2, 0.15, 0.11), 0.7)

	# Пол и потолок
	_box(Vector3(0, -0.1, 0), Vector3(14, 0.2, 12), floor_mat)
	_box(Vector3(0, 3.05, 0), Vector3(14, 0.2, 12), ceil_mat)

	# Внешние стены: юг с проёмом под входную дверь
	_box(Vector3(-3.85, 1.5, 5.95), Vector3(6.3, 3.0, 0.18), wall)
	_box(Vector3(3.85, 1.5, 5.95), Vector3(6.3, 3.0, 0.18), wall)
	_box(Vector3(0, 2.62, 5.95), Vector3(1.5, 0.76, 0.18), wall)
	_box(Vector3(0, 1.5, -5.95), Vector3(14, 3.0, 0.18), wall)
	_box(Vector3(-6.95, 1.5, 0), Vector3(0.18, 3.0, 12), wall)
	_box(Vector3(6.95, 1.5, 0), Vector3(0.18, 3.0, 12), wall)

	# Внутренняя стена x = -1.2 (коридор | западные комнаты)
	_box(Vector3(-1.2, 1.5, -4.5), Vector3(0.16, 3.0, 3.0), wall)
	_box(Vector3(-1.2, 1.5, 0.0), Vector3(0.16, 3.0, 3.6), wall)
	_box(Vector3(-1.2, 1.5, 4.5), Vector3(0.16, 3.0, 3.0), wall)
	# Внутренняя стена x = 1.2 (коридор | восточные комнаты)
	_box(Vector3(1.2, 1.5, -5.0), Vector3(0.16, 3.0, 2.0), wall)
	_box(Vector3(1.2, 1.5, -0.2), Vector3(0.16, 3.0, 5.2), wall)
	_box(Vector3(1.2, 1.5, 4.8), Vector3(0.16, 3.0, 2.4), wall)
	# Стена z = 0.4 запад (гостиная | кухня)
	_box(Vector3(-6.1, 1.5, 0.4), Vector3(1.8, 3.0, 0.16), wall)
	_box(Vector3(-2.6, 1.5, 0.4), Vector3(2.8, 3.0, 0.16), wall)
	# Стена z = 0.4 восток (спальня | детская)
	_box(Vector3(2.9, 1.5, 0.4), Vector3(3.4, 3.0, 0.16), wall)
	_box(Vector3(6.4, 1.5, 0.4), Vector3(1.2, 3.0, 0.16), wall)

	# Дверные проёмы: наличники
	_door_frame(Vector3(-1.2, 0, 2.4), Vector2(1.2, 2.2), true)   # гостиная
	_door_frame(Vector3(-1.2, 0, -2.4), Vector2(1.2, 2.2), true)  # кухня
	_door_frame(Vector3(1.2, 0, -3.4), Vector2(1.2, 2.2), true)   # спальня
	_door_frame(Vector3(1.2, 0, 3.0), Vector2(1.2, 2.2), true)    # детская
	_door_frame(Vector3(-4.6, 0, 0.4), Vector2(1.2, 2.2), false)  # кухня-гостиная
	_door_frame(Vector3(5.2, 0, 0.4), Vector2(1.2, 2.2), false)   # спальня-детская

	# Плинтусы по периметру и внутренним стенам
	for z in [-5.84, 5.84]:
		_decor(Vector3(0, 0.09, z), Vector3(13.7, 0.18, 0.05), plinth)
	for x in [-6.84, 6.84]:
		_decor(Vector3(x, 0.09, 0), Vector3(0.05, 0.18, 11.7), plinth)
	# Карниз под потолком
	for z in [-5.85, 5.85]:
		_decor(Vector3(0, 2.88, z), Vector3(13.7, 0.12, 0.08), trim)
	for x in [-6.85, 6.85]:
		_decor(Vector3(x, 2.88, 0), Vector3(0.08, 0.12, 11.7), trim)

	# Молдинг-панель (chair rail) — стены не выглядят голыми
	var rail := _flat(Color(0.19, 0.14, 0.10), 0.62)
	for z in [-5.9, 5.9]:
		_decor(Vector3(0, 1.02, z), Vector3(13.6, 0.1, 0.05), rail)
	for x in [-6.9, 6.9]:
		_decor(Vector3(x, 1.02, 0), Vector3(0.05, 0.1, 11.6), rail)
	for x in [-1.29, 1.29]:
		_decor(Vector3(x, 1.02, -1.2), Vector3(0.05, 0.1, 9.0), rail)
		_decor(Vector3(x, 1.02, 4.8), Vector3(0.05, 0.1, 2.2), rail)
	for z in [0.49, 0.31]:
		_decor(Vector3(-4.6, 1.02, z), Vector3(4.6, 0.1, 0.05), rail)
		_decor(Vector3(4.2, 1.02, z), Vector3(5.6, 0.1, 0.05), rail)

	# Лампы
	_add_lamp(Vector3(0, 2.82, 3.0), Color(1.0, 0.86, 0.68), 1.7, 7.0, true)     # коридор
	_add_lamp(Vector3(-4.2, 2.82, 3.6), Color(1.0, 0.82, 0.6), 1.9, 9.0, true)  # гостиная
	_add_lamp(Vector3(-4.4, 2.82, -2.6), Color(1.0, 0.95, 0.85), 2.3, 10.0, false) # кухня
	_add_lamp(Vector3(4.6, 2.82, -3.4), Color(1.0, 0.76, 0.58), 1.5, 8.0, false)  # спальня
	_add_lamp(Vector3(4.0, 2.82, 3.6), Color(0.66, 0.62, 0.9), 0.9, 6.0, false)  # детская


func _door_frame(pos: Vector3, size: Vector2, vertical: bool) -> void:
	var wood := _mat("res://assets/textures/door_wood.png", Vector3(1, 1, 1), 0.7)
	var half := size.x * 0.5
	if vertical:
		_decor(pos + Vector3(0, size.y * 0.5, half + 0.06), Vector3(0.26, size.y, 0.14), wood)
		_decor(pos + Vector3(0, size.y * 0.5, -half - 0.06), Vector3(0.26, size.y, 0.14), wood)
		_decor(pos + Vector3(0, size.y + 0.07, 0), Vector3(0.26, 0.16, size.x + 0.26), wood)
	else:
		_decor(pos + Vector3(half + 0.06, size.y * 0.5, 0), Vector3(0.14, size.y, 0.26), wood)
		_decor(pos + Vector3(-half - 0.06, size.y * 0.5, 0), Vector3(0.14, size.y, 0.26), wood)
		_decor(pos + Vector3(0, size.y + 0.07, 0), Vector3(size.x + 0.26, 0.16, 0.26), wood)


func _add_lamp(pos: Vector3, col: Color, energy: float, light_range: float, with_shadow: bool) -> void:
	var cord := _flat(Color(0.06, 0.06, 0.06), 0.9)
	var shade := _flat(col.darkened(0.55), 0.8)
	var bulb := _flat(col, 0.2, col, 3.2)
	_decor(pos + Vector3(0, 0.22, 0), Vector3(0.03, 0.45, 0.03), cord)
	_decor(pos, Vector3(0.34, 0.14, 0.34), shade)
	_decor(pos - Vector3(0, 0.08, 0), Vector3(0.16, 0.1, 0.16), bulb)

	var l := OmniLight3D.new()
	l.position = pos - Vector3(0, 0.16, 0)
	l.light_color = col
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.0
	l.shadow_enabled = with_shadow
	l.light_specular = 0.4
	add_child(l)
	_lamp_lights.append(l)
	_lamp_base.append(energy)


# ==================================================================
#  МЕБЕЛЬ
# ==================================================================

func _build_furniture() -> void:
	var door_mat := _mat("res://assets/textures/door_wood.png", Vector3(1, 1, 1), 0.62)
	var dark := _flat(Color(0.17, 0.12, 0.08), 0.72)
	var wood := _flat(Color(0.30, 0.21, 0.14), 0.78)
	var light := _flat(Color(0.42, 0.32, 0.22), 0.8)
	var metal := _flat(Color(0.52, 0.53, 0.54), 0.32)
	var brass := _flat(Color(0.72, 0.55, 0.25), 0.28)
	var glass := _flat(Color(0.05, 0.09, 0.14), 0.08, Color(0.07, 0.13, 0.24), 0.55)
	var rug := _mat("res://assets/textures/carpet.png", Vector3(1, 1, 1), 0.99)

	# --- ВХОДНАЯ ДВЕРЬ ---
	_box(Vector3(0, 1.12, 5.86), Vector3(1.24, 2.24, 0.1), door_mat, "front_door", "[E] Посмотреть в глазок")
	_decor(Vector3(0, 1.55, 5.79), Vector3(0.055, 0.055, 0.03), brass)   # глазок
	_decor(Vector3(0.42, 1.08, 5.78), Vector3(0.07, 0.07, 0.07), brass)  # ручка
	_decor(Vector3(0.42, 1.08, 5.7), Vector3(0.05, 0.05, 0.14), brass)
	var door_panel := _flat(Color(0.16, 0.10, 0.07), 0.7)
	for dz in [0.42, 1.62]:
		for dx in [-0.3, 0.3]:
			_decor(Vector3(dx, dz, 5.8), Vector3(0.44, 0.86, 0.03), door_panel)
	_decor(Vector3(-0.4, 1.65, 5.78), Vector3(0.16, 0.05, 0.05), metal)

	# --- КОРИДОР ---
	_decor(Vector3(0, 0.012, 2.6), Vector3(1.05, 0.024, 5.4), rug)
	_decor(Vector3(1.02, 1.75, 4.4), Vector3(0.06, 0.1, 1.5), dark)
	for i in range(4):
		_decor(Vector3(0.98, 1.62, 3.8 + i * 0.42), Vector3(0.09, 0.24, 0.05), metal)
	# Обувная тумба (модель) + пара тапочек
	_prop("Kitchen_2Drawers", Vector3(-0.86, 0, 5.42), 180, 0.52, true)
	# Зеркало в коридоре
	_decor(Vector3(1.13, 1.6, 2.0), Vector3(0.04, 1.0, 0.7), glass)
	_decor(Vector3(1.14, 1.6, 2.0), Vector3(0.05, 1.1, 0.8), dark)
	# Часы
	var clock := _flat(Color(0.85, 0.82, 0.72), 0.6)
	_cyl(Vector3(-1.09, 1.85, 1.0), 0.19, 0.05, dark)
	var clock_face := _cyl(Vector3(-1.12, 1.85, 1.0), 0.16, 0.03, clock)
	clock_face.rotation.z = PI * 0.5
	_decor(Vector3(-1.1, 1.45, 4.2), Vector3(0.05, 0.4, 0.3), wood)
	_prop("Houseplant_3", Vector3(0.95, 0, 0.85), 0, 0.62, false)

	# --- ГОСТИНАЯ ---
	_prop("Couch_Large1", Vector3(-4.6, 0, 5.05), 180, 0.0, true)
	_prop("Table_RoundSmall", Vector3(-4.6, 0, 3.55), 0, 0.0, true)
	_prop("Plate_1", Vector3(-4.75, 0, 3.4), 0, 0.0, false, 0.578)
	_prop("Plate_1", Vector3(-4.45, 0, 3.68), 20, 0.0, false, 0.578)
	# Ковёр
	_decor(Vector3(-4.4, 0.012, 3.7), Vector3(2.9, 0.024, 2.6), rug)
	# Телевизор на тумбе у восточной стены
	_prop("Drawer_3", Vector3(-1.75, 0, 3.4), 90, 0.6, true)
	_box(Vector3(-1.75, 1.0, 3.4), Vector3(0.74, 0.76, 1.0), _flat(Color(0.12, 0.12, 0.13), 0.6), "tv", "[E] Включить телевизор")
	_decor(Vector3(-2.14, 1.0, 3.4), Vector3(0.04, 0.6, 0.84), glass)
	var screen_glow := _flat(Color(0.24, 0.4, 0.46), 0.2, Color(0.32, 0.56, 0.66), 1.15)
	_decor(Vector3(-2.17, 1.0, 3.4), Vector3(0.015, 0.54, 0.78), screen_glow)
	_decor(Vector3(-1.75, 1.6, 3.0), Vector3(0.03, 0.5, 0.03), metal, 0.4)
	_decor(Vector3(-1.75, 1.6, 3.8), Vector3(0.03, 0.5, 0.03), metal, -0.4)

	_tv_light = OmniLight3D.new()
	_tv_light.position = Vector3(-2.5, 1.05, 3.4)
	_tv_light.light_color = Color(0.42, 0.7, 0.85)
	_tv_light.light_energy = 1.4
	_tv_light.omni_range = 4.5
	_tv_light.shadow_enabled = false
	add_child(_tv_light)

	# Книжный шкаф у западной стены
	_prop("Bookshelf", Vector3(-6.6, 0, 2.4), 90, 0.0, true)
	# Кресло
	_prop("Chair_2", Vector3(-6.15, 0, 4.95), 100, 0.0, true)
	# Торшер
	_prop("Light_Floor1", Vector3(-6.55, 0, 4.15), 0, 1.62, false)
	_cyl(Vector3(-6.55, 1.66, 4.15), 0.2, 0.05, metal)
	var fl := OmniLight3D.new()
	fl.position = Vector3(-6.55, 1.58, 4.15)
	fl.light_color = Color(1.0, 0.76, 0.48)
	fl.light_energy = 1.2
	fl.omni_range = 5.0
	fl.shadow_enabled = false
	add_child(fl)
	_prop("Houseplant_1", Vector3(-2.05, 0, 5.35), 0, 0.95, false)
	_prop("Houseplant_3", Vector3(-6.25, 0, 0.95), 0, 0.8, false)
	_prop("Trashcan_Small1", Vector3(-1.72, 0, 2.35), 0, 0.36, false)
	_prop("Drawer_1", Vector3(-2.95, 0, 0.82), 0, 0.62, true)

	# --- КУХНЯ ---
	# Плитка на полу кухни (отдельная плоскость поверх паркета)
	var tile_floor := _mat("res://assets/textures/kitchen_tile.png", Vector3(1.6, 1.8, 1), 0.72)
	tile_floor.albedo_color = Color(0.66, 0.63, 0.58)
	_decor(Vector3(-4.1, 0.006, -2.78), Vector3(5.7, 0.008, 6.2), tile_floor)
	_prop("Table_RoundLarge", Vector3(-4.4, 0, -2.6), 0, 0.0, true)
	for p: Vector3 in [Vector3(-5.0, 0, -1.8), Vector3(-3.8, 0, -1.8), Vector3(-5.0, 0, -3.4), Vector3(-3.8, 0, -3.4)]:
		_prop("Stool", p, 0, 0.47, true)
	_prop("Plate_1", Vector3(-5.05, 0, -2.35), 0, 0.0, false, 0.565)
	_prop("Plate_1", Vector3(-3.85, 0, -2.9), 30, 0.0, false, 0.565)
	# Подсветка рабочей зоны
	var counter_light := OmniLight3D.new()
	counter_light.position = Vector3(-5.95, 1.62, -3.1)
	counter_light.light_color = Color(1.0, 0.9, 0.72)
	counter_light.light_energy = 0.85
	counter_light.omni_range = 3.6
	counter_light.shadow_enabled = false
	add_child(counter_light)
	# Кухонный гарнитур вдоль западной стены
	var run_names := ["Kitchen_Cabinet1", "Kitchen_Oven", "Kitchen_Sink", "Kitchen_2Drawers",
			"Kitchen_Cabinet1", "Kitchen_2Drawers", "Kitchen_Cabinet1"]
	var cz := -4.55
	for i in range(run_names.size()):
		_prop(run_names[i], Vector3(-6.5, 0, cz), 90, 0.0, true)
		cz += 0.52
	# Шкафчики сверху
	for i in range(3):
		_prop("Kitchen_Cabinet1", Vector3(-6.58, 0, -4.0 + i * 0.55), 90, 0.62, false, 1.42)
	# Чайник на плите-секции
	_cyl(Vector3(-6.45, 0.88, -2.05), 0.12, 0.19, metal)
	# Холодильник
	_prop("Kitchen_Fridge", Vector3(-6.45, 0, -5.35), 90, 1.95, true)
	# Домашнее растение у окна
	_prop("Houseplant_3", Vector3(-2.1, 0, -5.35), 0, 0.78, false)
	_prop("Trashcan_Small1", Vector3(-2.2, 0, -2.05), 0, 0.36, false)
	# Занавеска над окном на кухне (север)
	_decor(Vector3(-4.6, 2.28, -5.82), Vector3(2.4, 1.15, 0.03), _flat(Color(0.5, 0.44, 0.34), 0.95))

	# --- СПАЛЬНЯ ---
	_prop("Bed_Single", Vector3(5.2, 0, -4.65), 0, 0.0, true)
	_zone(Vector3(5.2, 0.42, -4.65), Vector3(1.0, 0.84, 1.95), "bed", "[E] Лечь спать (закончить ночь)")
	# Тумбочка + лампа
	_prop("NightStand_1", Vector3(3.95, 0, -5.5), 0, 0.0, true)
	_prop("Light_Desk", Vector3(3.95, 0, -5.5), 180, 0.33, false, 0.412)
	var nl := OmniLight3D.new()
	nl.position = Vector3(3.95, 0.68, -5.5)
	nl.light_color = Color(1.0, 0.68, 0.4)
	nl.light_energy = 1.1
	nl.omni_range = 4.0
	add_child(nl)
	# Шкаф
	_prop("Shelf_Large", Vector3(1.68, 0, -2.4), 90, 0.0, true)
	var wardrobe_fill := OmniLight3D.new()
	wardrobe_fill.position = Vector3(2.6, 1.9, -2.4)
	wardrobe_fill.light_color = Color(1.0, 0.82, 0.6)
	wardrobe_fill.light_energy = 0.55
	wardrobe_fill.omni_range = 3.2
	wardrobe_fill.shadow_enabled = false
	add_child(wardrobe_fill)
	# Зеркало
	_decor(Vector3(6.86, 1.6, -1.9), Vector3(0.04, 1.3, 0.85), glass)
	_decor(Vector3(6.87, 1.6, -1.9), Vector3(0.05, 1.45, 1.0), dark)
	# Окно (восток)
	_decor(Vector3(6.85, 1.75, -4.3), Vector3(0.04, 1.4, 1.7), glass)
	_decor(Vector3(6.83, 1.75, -4.3), Vector3(0.06, 1.5, 0.07), dark)
	_decor(Vector3(6.83, 1.75, -4.3), Vector3(0.06, 0.07, 1.8), dark)
	_decor(Vector3(6.7, 2.35, -4.3), Vector3(0.12, 0.06, 1.9), dark)
	_decor(Vector3(6.74, 1.9, -3.58), Vector3(0.06, 1.2, 0.34), _flat(Color(0.3, 0.26, 0.22), 0.97))
	_decor(Vector3(6.74, 1.9, -5.02), Vector3(0.06, 1.2, 0.34), _flat(Color(0.3, 0.26, 0.22), 0.97))
	_prop("Houseplant_1", Vector3(2.1, 0, -5.35), 0, 0.8, false)
	# Холодный свет из окна
	var moon_spill := OmniLight3D.new()
	moon_spill.position = Vector3(6.2, 1.7, -4.3)
	moon_spill.light_color = Color(0.5, 0.62, 0.95)
	moon_spill.light_energy = 1.2
	moon_spill.omni_range = 6.0
	add_child(moon_spill)

	# --- ДЕТСКАЯ ---
	# Кроватка
	_box(Vector3(2.4, 0.45, 2.3), Vector3(1.1, 0.12, 1.6), light)
	for dx in [-0.55, 0.55]:
		for dz in [-0.8, 0.8]:
			_decor(Vector3(2.4 + dx, 0.55, 2.3 + dz), Vector3(0.07, 1.0, 0.07), wood)
	for i in range(6):
		_decor(Vector3(2.4 - 0.5 + i * 0.2, 0.8, 1.52), Vector3(0.04, 0.7, 0.04), wood)
		_decor(Vector3(2.4 - 0.5 + i * 0.2, 0.8, 3.08), Vector3(0.04, 0.7, 0.04), wood)
	_decor(Vector3(2.4, 0.55, 2.3), Vector3(0.95, 0.1, 1.4), _flat(Color(0.55, 0.52, 0.48), 0.98))
	# Кресло-качалка
	_prop("Chair_1", Vector3(5.6, 0, 2.25), 180, 0.0, true)
	# Ящик с игрушками
	_prop("Drawer_1", Vector3(4.6, 0, 5.3), 180, 0.55, true)
	_prop("Chair_3", Vector3(3.5, 0, 3.5), 215, 0.0, true)
	for i in range(3):
		_decor(Vector3(4.3 + i * 0.3, 0.58, 5.3), Vector3(0.18, 0.18, 0.18), _flat(Color(0.55, 0.3 + i * 0.1, 0.25), 0.9))
	# Ковёр
	_prop("Carpet_1", Vector3(4.4, 0.005, 3.8), 0, 0.0, false, 0.0, 2.0)
	# Детские рисунки на стене (жуть)
	var paper := _flat(Color(0.82, 0.8, 0.7), 0.9)
	for i in range(4):
		var py := 1.2 + (i % 2) * 0.55
		var pz := 3.2 + i * 0.62
		_decor(Vector3(6.86, py, pz), Vector3(0.02, 0.42, 0.32), paper)

	# --- МЕЛОЧИ: фотографии в рамках ---
	for p in [Vector3(-6.84, 1.9, 0.9), Vector3(-6.84, 1.5, 1.2), Vector3(1.14, 1.75, 5.0)]:
		_decor(p, Vector3(0.03, 0.4, 0.32), dark)
		_decor(p + Vector3(0.02, 0, 0), Vector3(0.02, 0.31, 0.24), _flat(Color(0.34, 0.28, 0.2), 0.9))
		_decor(p + Vector3(0.035, 0.02, 0), Vector3(0.01, 0.12, 0.1), _flat(Color(0.18, 0.14, 0.1), 0.9))

	# Отдельная дверь в ванную для вида (в коридоре, север)
	_box(Vector3(0, 1.1, -5.8), Vector3(1.0, 2.2, 0.08), door_mat)

	_load_external_models()


func _build_rooms_decor() -> void:
	# Пятна и трещины на стенах — дом не должен выглядеть "сухим"
	var stain := _flat(Color(0.09, 0.07, 0.05, 0.55), 0.99)
	var crack := _flat(Color(0.06, 0.05, 0.05), 0.99)
	_decor(Vector3(-4.2, 2.3, 5.86), Vector3(1.4, 0.8, 0.02), stain)
	_decor(Vector3(5.6, 2.35, 5.86), Vector3(1.1, 0.7, 0.02), stain)
	_decor(Vector3(1.14, 1.2, 1.0), Vector3(0.02, 0.9, 0.04), crack)
	_decor(Vector3(1.12, 1.35, -1.4), Vector3(0.02, 0.7, 0.03), crack)
	_decor(Vector3(-6.86, 1.5, -2.0), Vector3(0.02, 1.0, 0.05), crack)


# ==================================================================
#  ИГРОК
# ==================================================================

func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(load("res://scripts/Player3D.gd"))
	player.position = Vector3(0, 0.15, 4.4)
	player.rotation.y = PI
	add_child(player)
	player.interact_requested.connect(_on_interact)


# ==================================================================
#  HUD
# ==================================================================

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	# CRT-эффект поверх всего
	var crt := ColorRect.new()
	crt.set_anchors_preset(Control.PRESET_FULL_RECT)
	crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/crt_horror.gdshader")
	mat.set_shader_parameter("scanline_strength", 0.055)
	mat.set_shader_parameter("vignette_strength", 0.5)
	mat.set_shader_parameter("grain_strength", 0.045)
	crt.material = mat
	hud_layer.add_child(crt)

	var cross := ColorRect.new()
	cross.color = Color(0.92, 0.9, 0.84, 0.7)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.offset_left = -2
	cross.offset_top = -2
	cross.offset_right = 2
	cross.offset_bottom = 2
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(cross)

	night_label = Label.new()
	night_label.position = Vector2(34, 24)
	night_label.add_theme_font_override("font", bone_font)
	night_label.add_theme_font_size_override("font_size", 34)
	night_label.add_theme_color_override("font_color", Color(0.86, 0.18, 0.15))
	hud_layer.add_child(night_label)

	objective_label = Label.new()
	objective_label.position = Vector2(34, 68)
	objective_label.size = Vector2(760, 60)
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_override("font", ui_font)
	objective_label.add_theme_font_size_override("font_size", 23)
	objective_label.add_theme_color_override("font_color", Color(0.96, 0.93, 0.84))
	hud_layer.add_child(objective_label)

	hint_label = Label.new()
	hint_label.position = Vector2(34, 128)
	hint_label.size = Vector2(900, 30)
	hint_label.add_theme_font_override("font", ui_font)
	hint_label.add_theme_font_size_override("font_size", 15)
	hint_label.add_theme_color_override("font_color", Color(0.62, 0.62, 0.58, 0.85))
	hud_layer.add_child(hint_label)

	prompt_label = Label.new()
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.offset_left = -480
	prompt_label.offset_right = 480
	prompt_label.offset_top = -170
	prompt_label.offset_bottom = -120
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_override("font", ui_font)
	prompt_label.add_theme_font_size_override("font_size", 24)
	prompt_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78))
	hud_layer.add_child(prompt_label)

	# Субтитры
	subtitle_box = PanelContainer.new()
	subtitle_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle_box.offset_left = -560
	subtitle_box.offset_right = 560
	subtitle_box.offset_top = -260
	subtitle_box.offset_bottom = -100
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.025, 0.02, 0.82)
	sb.border_width_left = 3
	sb.border_color = Color(0.72, 0.14, 0.12)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	subtitle_box.add_theme_stylebox_override("panel", sb)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	subtitle_box.add_child(sv)
	subtitle_name = Label.new()
	subtitle_name.add_theme_font_override("font", bone_font)
	subtitle_name.add_theme_font_size_override("font_size", 22)
	subtitle_name.add_theme_color_override("font_color", Color(0.85, 0.24, 0.2))
	sv.add_child(subtitle_name)
	subtitle_text = Label.new()
	subtitle_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_text.add_theme_font_override("font", ui_font)
	subtitle_text.add_theme_font_size_override("font_size", 22)
	subtitle_text.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88))
	sv.add_child(subtitle_text)
	subtitle_box.visible = false
	subtitle_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(subtitle_box)

	# Панель улик
	notes_panel = PanelContainer.new()
	notes_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	notes_panel.offset_left = -470
	notes_panel.offset_top = 88
	notes_panel.offset_right = -24
	notes_panel.offset_bottom = 330
	var np := StyleBoxFlat.new()
	np.bg_color = Color(0.04, 0.035, 0.03, 0.9)
	np.border_width_left = 4
	np.border_color = Color(0.7, 0.16, 0.13)
	np.content_margin_left = 18
	np.content_margin_top = 14
	np.content_margin_right = 18
	np.content_margin_bottom = 14
	notes_panel.add_theme_stylebox_override("panel", np)
	notes_text = Label.new()
	notes_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes_text.add_theme_font_override("font", ui_font)
	notes_text.add_theme_font_size_override("font_size", 17)
	notes_text.add_theme_color_override("font_color", Color(0.9, 0.88, 0.8))
	notes_panel.add_child(notes_text)
	notes_panel.visible = false
	hud_layer.add_child(notes_panel)

	toast_label = Label.new()
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -500
	toast_label.offset_right = 500
	toast_label.offset_top = 172
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_override("font", ui_font)
	toast_label.add_theme_font_size_override("font_size", 21)
	toast_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	toast_label.visible = false
	hud_layer.add_child(toast_label)

	for n in ["tv_overlay", "door_overlay", "inspect_overlay", "result_overlay", "ending_overlay"]:
		var c := Control.new()
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.visible = false
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		hud_layer.add_child(c)
		match n:
			"tv_overlay": tv_overlay = c
			"door_overlay": door_overlay = c
			"inspect_overlay": inspect_overlay = c
			"result_overlay": result_overlay = c
			"ending_overlay": ending_overlay = c

	_build_pause_overlay()
	_update_notes()


func _panel_bg(parent: Control, col: Color = Color(0.015, 0.013, 0.012, 1.0)) -> void:
	var bg := ColorRect.new()
	bg.color = col
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)


func _make_label(txt: String, font: Font, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _make_button(txt: String, size: Vector2, font_size: int = 19, color: Color = Color(0.95, 0.93, 0.86)) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = size
	b.add_theme_font_override("font", ui_font)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", Color(1, 0.9, 0.6))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.05, 0.95)
	sb.border_width_left = 3
	sb.border_color = Color(0.42, 0.38, 0.32)
	sb.content_margin_left = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	b.add_theme_stylebox_override("normal", sb)
	var sh := sb.duplicate()
	sh.bg_color = Color(0.14, 0.11, 0.08, 0.98)
	sh.border_color = Color(0.8, 0.28, 0.2)
	b.add_theme_stylebox_override("hover", sh)
	var sp := sb.duplicate()
	sp.bg_color = Color(0.2, 0.15, 0.1, 1.0)
	sp.border_color = Color(0.9, 0.4, 0.25)
	b.add_theme_stylebox_override("pressed", sp)
	return b


func _build_pause_overlay() -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.color = Color(0.01, 0.01, 0.01, 0.88)
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.visible = false
	hud_layer.add_child(pause_overlay)

	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -230
	v.offset_right = 230
	v.offset_top = -190
	v.offset_bottom = 190
	v.add_theme_constant_override("separation", 14)
	pause_overlay.add_child(v)

	var t := _make_label("ПАУЗА", bone_font, 46, Color(0.9, 0.85, 0.78))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)

	var resume := _make_button("ПРОДОЛЖИТЬ", Vector2(440, 54), 22)
	resume.alignment = HORIZONTAL_ALIGNMENT_CENTER
	resume.pressed.connect(func():
		pause_overlay.visible = false
		player.set_locked(false))
	v.add_child(resume)

	var sleep_btn := _make_button("ЗАКОНЧИТЬ НОЧЬ (лечь спать)", Vector2(440, 54), 20)
	sleep_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	sleep_btn.pressed.connect(func():
		pause_overlay.visible = false
		player.set_locked(false)
		if GameState.phase == GameState.Phase.ROOM_CHECK:
			_finish_night()
		else:
			_toast("Ещё рано спать: сначала телевизор и гости у двери."))
	v.add_child(sleep_btn)

	var notes_btn := _make_button("ПАМЯТКА ПРИЗНАКОВ", Vector2(440, 54), 20)
	notes_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	notes_btn.pressed.connect(func():
		notes_panel.visible = not notes_panel.visible
		_update_notes())
	v.add_child(notes_btn)

	var menu_btn := _make_button("ВЫЙТИ В ЛОББИ", Vector2(440, 54), 22)
	menu_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_btn.pressed.connect(func():
		AudioManager.stop_voice()
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn"))
	v.add_child(menu_btn)


# ==================================================================
#  ЦИКЛ
# ==================================================================

func _process(delta: float) -> void:
	_time += delta
	if player and prompt_label:
		prompt_label.text = "" if player.controls_locked else player.current_prompt

	# Лёгкое мерцание ламп — дом живой
	for i in range(_lamp_lights.size()):
		var l := _lamp_lights[i]
		var base: float = _lamp_base[i] if i < _lamp_base.size() else 1.5
		var dip := maxf(0.0, sin(_time * (6.0 + i * 0.9) + i * 2.1) - 0.94) * 9.0
		l.light_energy = base * (1.0 + 0.035 * sin(_time * (1.3 + i * 0.3) + i) - 0.35 * dip)

	# Экран телевизора дышит
	if _tv_light:
		_tv_light.light_energy = 1.1 + 0.5 * absf(sin(_time * 3.1)) + 0.25 * sin(_time * 17.0)

	# Случайные звуки дома
	_ambient_t -= delta
	if _ambient_t <= 0.0:
		_ambient_t = randf_range(9.0, 22.0)
		var spots := [Vector3(-4.4, 2.2, 3.5), Vector3(-5.0, 1.5, -2.0), Vector3(4.8, 1.5, -3.5), Vector3(0, 2.0, 4.0)]
		AudioManager.play_sfx_at("res://assets/audio/sfx/creak.wav", spots[randi() % spots.size()], -7.0)

	# Сердцебиение во время осмотра Нелюдя
	if inspect_overlay.visible and active_inspect_guest >= 0:
		var g: Dictionary = GameState.guests[active_inspect_guest]
		if not g["is_human"]:
			_hb_t -= delta
			if _hb_t <= 0.0:
				_hb_t = 1.25
				AudioManager.play_sfx("res://assets/audio/sfx/heartbeat.wav", 0.04, -6.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			if not _modal_open():
				notes_panel.visible = not notes_panel.visible
				_update_notes()
				AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav", 0.03, -6.0)
		elif event.keycode == KEY_ESCAPE:
			if _modal_open():
				return
			pause_overlay.visible = not pause_overlay.visible
			player.set_locked(pause_overlay.visible)
			if not pause_overlay.visible:
				_update_notes()


func _modal_open() -> bool:
	return tv_overlay.visible or door_overlay.visible or inspect_overlay.visible or result_overlay.visible or ending_overlay.visible


func _night_music() -> String:
	match int(GameState.current_night):
		2:
			return "res://assets/audio/music/house_night2.wav"
		3:
			return "res://assets/audio/music/house_night3.wav"
		_:
			return "res://assets/audio/music/house_ambient.wav"


func _sync_music() -> void:
	if _music_night == int(GameState.current_night):
		return
	_music_night = int(GameState.current_night)
	AudioManager.play_music(_night_music(), 1.6)


func _on_state_changed() -> void:
	_sync_music()
	night_label.text = "НОЧЬ %d / %d" % [int(GameState.current_night), int(GameState.MAX_NIGHTS)]
	_update_notes()
	_refresh_room_guests()

	match GameState.phase:
		GameState.Phase.TV_NEWS:
			_knocked_guest = -1
			objective_label.text = "ЗАДАЧА: включите телевизор в гостиной. Он передаёт признаки Нелюдей."
			hint_label.text = "Гостиная — слева от коридора.  [E] — взаимодействие   [TAB] — памятка   [F] — фонарик"
			if _tv_opened_for_night != GameState.current_night:
				_toast("В доме тихо. Слышно только телевизор в гостиной.")
		GameState.Phase.DOOR_KNOCK:
			objective_label.text = "ЗАДАЧА: кто-то стучится. Подойдите к входной двери и посмотрите в глазок."
			hint_label.text = "Дверь — в конце коридора. Спросите гостя и осмотрите его, прежде чем решать."
			if _knocked_guest != GameState.active_door_guest_index:
				_knocked_guest = GameState.active_door_guest_index
				AudioManager.play_sfx_at("res://assets/audio/sfx/door_knock.wav", Vector3(0, 1.5, 5.6), 2.0)
				_toast("СТУК В ДВЕРЬ...")
		GameState.Phase.ROOM_CHECK:
			objective_label.text = "ЗАДАЧА: проверьте тех, кого вы впустили (осмотрите в комнатах), затем лягте спать."
			hint_label.text = "Гостиная, кухня, спальня.  [TAB] — памятка.  [ESC] — закончить ночь."
		GameState.Phase.NIGHT_RESULT:
			objective_label.text = "Ночь закончена."
		GameState.Phase.ENDING_WIN:
			objective_label.text = ""
			_show_ending(true)
		GameState.Phase.ENDING_LOSE:
			objective_label.text = ""
			_show_ending(false)


func _on_night_resolved(result: Dictionary) -> void:
	_show_result(result)


func _update_notes() -> void:
	if notes_text == null:
		return
	var txt := "ПРИЗНАКИ НЕЛЮДЕЙ\n"
	for n in range(1, int(GameState.current_night) + 1):
		if GameState.tv_broadcasts.has(n):
			for s in GameState.tv_broadcasts[n]["signs"]:
				txt += "• " + str(s) + "\n"
	var found := ""
	for gid in clues.keys():
		var c: Dictionary = clues[gid]
		var gname := ""
		for g in GameState.guests:
			if g["id"] == gid:
				gname = g["name"]
		if c.get("eyes", false):
			found += "• " + gname + ": глаза — " + ("живые" if c.get("human", false) else "не моргает") + "\n"
		if c.get("breath", false):
			found += "• " + gname + ": дыхание — " + ("пар и дрожь" if c.get("human", false) else "пара нет") + "\n"
	if found != "":
		txt += "\nЧТО ВЫ УВИДЕЛИ\n" + found
	txt += "\n[TAB] — скрыть"
	notes_text.text = txt


func _toast(text: String, secs: float = 3.5) -> void:
	toast_label.text = text
	toast_label.visible = true
	toast_label.modulate = Color(1, 1, 1, 1)
	var tw := create_tween()
	tw.tween_interval(secs)
	tw.tween_property(toast_label, "modulate:a", 0.0, 0.8)
	tw.tween_callback(func(): toast_label.visible = false)


# ==================================================================
#  ГОСТИ В 3D
# ==================================================================

func _refresh_room_guests() -> void:
	for k in guest_3d_nodes.keys():
		if is_instance_valid(guest_3d_nodes[k]):
			guest_3d_nodes[k].queue_free()
	guest_3d_nodes.clear()

	for room_name in GameState.room_assignments.keys():
		var idx: int = GameState.room_assignments[room_name]
		var g: Dictionary = GameState.guests[idx]
		var pos: Vector3 = room_positions.get(room_name, Vector3(0, 0, 0))

		var body := StaticBody3D.new()
		body.position = pos
		body.set_meta("interact_id", "room_guest:" + str(room_name))
		body.set_meta("interact_prompt", "[E] Осмотреть: %s (%s)" % [g["name"], room_name])
		add_child(body)

		# Живой анимированный персонаж через SubViewport (не фотография!)
		var vp := SubViewport.new()
		vp.size = Vector2i(512, 680)
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.disable_3d = true
		body.add_child(vp)
		var rig: Node2D = RIG_SCRIPT.new()
		rig.setup(g)
		vp.add_child(rig)

		var spr := Sprite3D.new()
		spr.texture = vp.get_texture()
		spr.pixel_size = 0.0031
		spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		spr.shaded = false
		spr.transparent = true
		spr.double_sided = true
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		spr.position = Vector3(0, 1.05, 0)
		spr.modulate = Color(0.92, 0.92, 0.95)
		body.add_child(spr)

		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.0, 2.1, 0.5)
		cs.shape = bs
		cs.position = Vector3(0, 1.05, 0)
		body.add_child(cs)

		# Мягкая тень под гостем
		var shadow := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.1, 1.1)
		shadow.mesh = q
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0, 0, 0, 0.45)
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		shadow.material_override = sm
		shadow.rotation.x = -PI * 0.5
		shadow.position = Vector3(0, 0.02, 0)
		body.add_child(shadow)

		guest_3d_nodes[room_name] = body


# ==================================================================
#  ВЗАИМОДЕЙСТВИЕ
# ==================================================================

func _on_interact(target_id: String) -> void:
	AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav", 0.04, -8.0)
	if target_id == "tv":
		_open_tv()
	elif target_id == "front_door":
		if GameState.phase == GameState.Phase.DOOR_KNOCK and GameState.active_door_guest_index >= 0:
			_open_door()
		elif GameState.phase == GameState.Phase.TV_NEWS:
			_toast("Сначала посмотрите телевизор: без признаков вы не отличите Нелюдя.")
		else:
			_toast("За дверью тихо. Пока никого нет.")
	elif target_id == "bed":
		if GameState.phase == GameState.Phase.ROOM_CHECK:
			_finish_night()
		elif GameState.phase == GameState.Phase.TV_NEWS:
			_toast("Ещё рано. Сначала включите телевизор в гостиной.")
		else:
			_toast("Сначала разберитесь с тем, кто стучится в дверь.")
	elif target_id.begins_with("room_guest:"):
		var room := target_id.replace("room_guest:", "")
		_open_room_inspection(room)


# ==================================================================
#  ТЕЛЕВИЗОР
# ==================================================================

func _open_tv() -> void:
	_tv_opened_for_night = GameState.current_night
	_clear(tv_overlay)
	player.set_locked(true)
	tv_overlay.visible = true
	var data: Dictionary = GameState.tv_broadcasts[GameState.current_night]

	_panel_bg(tv_overlay, Color(0.015, 0.02, 0.02, 1.0))
	AudioManager.play_sfx("res://assets/audio/sfx/tv_static.wav", 0.02, -4.0)

	# Полосы помех
	for i in range(14):
		var bar := ColorRect.new()
		bar.color = Color(0.8, 0.9, 0.95, 0.025)
		bar.position = Vector2(0, randf_range(0, 720))
		bar.size = Vector2(1280, randf_range(2, 9))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv_overlay.add_child(bar)

	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -800
	box.offset_right = 800
	box.offset_top = -350
	box.offset_bottom = 350
	box.add_theme_constant_override("separation", 34)
	tv_overlay.add_child(box)

	# Ведущий — анимированный, не фото
	var holder := _make_rig_holder(Vector2(430, 640))
	box.add_child(holder)
	tv_rig = RIG_SCRIPT.new()
	tv_rig.scale = Vector2(0.84, 0.84)
	holder.add_child(tv_rig)
	tv_rig.setup({
		"id": "host",
		"name": "Ведущий",
		"corrupt": 0.18,
		"fear": 0.15,
		"seed": 5,
		"age_look": 0.5,
		"expression": "idle",
		"look": {
			"skin": Color(0.7, 0.62, 0.55),
			"hair": Color(0.16, 0.15, 0.14),
			"coat": Color(0.14, 0.15, 0.17),
			"eye": Color(0.4, 0.45, 0.42),
			"hair_style": "short",
			"face_width": 1.0
		}
	})

	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(1050, 640)
	v.add_theme_constant_override("separation", 16)
	box.add_child(v)

	var tag := _make_label("ЭКСТРЕННЫЙ ВЫПУСК  •  КАНАЛ 3", ui_font, 17, Color(0.8, 0.8, 0.75))
	v.add_child(tag)

	tv_title = _make_label(data["title"], bone_font, 38, Color(0.88, 0.18, 0.14))
	v.add_child(tv_title)

	tv_subtitle = _make_label("", ui_font, 24, Color(0.9, 0.9, 0.85))
	tv_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv_subtitle.custom_minimum_size = Vector2(1030, 180)
	v.add_child(tv_subtitle)

	var signs := _make_label("ЗАПИШИТЕ ПРИЗНАКИ:", bone_font, 24, Color(0.9, 0.8, 0.55))
	v.add_child(signs)

	for s in data["signs"]:
		var sl := _make_label("• " + str(s), ui_font, 21, Color(0.85, 0.9, 0.85))
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sl.custom_minimum_size = Vector2(1030, 30)
		v.add_child(sl)

	var close := _make_button("ВЫКЛЮЧИТЬ ТЕЛЕВИЗОР", Vector2(400, 58), 24)
	close.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.pressed.connect(func(): _close_tv())
	v.add_child(close)

	# Речь ведущего с правильной синхронизацией
	var token := dialog_token
	tv_rig.set_speaking(true)
	_type(tv_subtitle, data["line1"], 42.0)
	await AudioManager.speak(data["voice"], 6.0)
	if token != dialog_token or not is_instance_valid(tv_subtitle):
		return
	tv_rig.set_speaking(true)
	_type(tv_subtitle, data["line2"], 42.0)
	await AudioManager.speak("", 3.0)
	if token != dialog_token or not is_instance_valid(tv_rig):
		return
	tv_rig.set_speaking(false)
	GameState.mark_tv_seen()


func _close_tv() -> void:
	dialog_token += 1
	AudioManager.stop_voice()
	AudioManager.play_sfx("res://assets/audio/sfx/tv_static.wav", 0.02, -8.0)
	if tv_rig and is_instance_valid(tv_rig):
		tv_rig.set_speaking(false)
	tv_rig = null
	tv_overlay.visible = false
	player.set_locked(false)
	if GameState.phase == GameState.Phase.TV_NEWS:
		GameState.start_next_guest()


# ==================================================================
#  ДВЕРЬ
# ==================================================================

func _make_rig_holder(size: Vector2) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = size
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new()
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.045, 0.04, 1.0)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.35, 0.3, 0.24)
	bg.add_theme_stylebox_override("panel", sb)
	holder.add_child(bg)
	return holder


func _open_door() -> void:
	_clear(door_overlay)
	dialog_token += 1
	var token := dialog_token
	var g: Dictionary = GameState.door_guest()
	if g.is_empty():
		return
	player.set_locked(true)
	door_overlay.visible = true
	_panel_bg(door_overlay, Color(0.012, 0.01, 0.01, 1.0))

	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -820
	box.offset_right = 820
	box.offset_top = -370
	box.offset_bottom = 370
	box.add_theme_constant_override("separation", 30)
	door_overlay.add_child(box)

	# Портрет гостя (анимированный)
	var holder := _make_rig_holder(Vector2(470, 700))
	box.add_child(holder)
	door_rig = RIG_SCRIPT.new()
	door_rig.setup(g)
	door_rig.scale = Vector2(1.0, 1.0)
	door_rig.position = Vector2(0, 0)
	holder.add_child(door_rig)

	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(1140, 700)
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)

	var small := _make_label("ВЫ СМОТРИТЕ В ГЛАЗОК", ui_font, 15, Color(0.7, 0.68, 0.62))
	v.add_child(small)

	door_name = _make_label("ЗА ДВЕРЬЮ: " + str(g["name"]).to_upper(), bone_font, 36, Color(0.9, 0.86, 0.76))
	v.add_child(door_name)

	door_speech = _make_label("", ui_font, 22, Color(0.95, 0.93, 0.88))
	door_speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	door_speech.custom_minimum_size = Vector2(1120, 168)
	door_speech.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(door_speech)

	var insp_lbl := _make_label("ОСМОТР (это ваши доказательства):", ui_font, 16, Color(0.75, 0.72, 0.62))
	v.add_child(insp_lbl)

	var insp := HBoxContainer.new()
	insp.add_theme_constant_override("separation", 12)
	v.add_child(insp)
	var eyes_btn := _make_button("ОСМОТРЕТЬ ГЛАЗА", Vector2(360, 46), 18)
	eyes_btn.pressed.connect(func(): _inspect_door("eyes"))
	insp.add_child(eyes_btn)
	var breath_btn := _make_button("ПОСЛУШАТЬ ДЫХАНИЕ", Vector2(360, 46), 18)
	breath_btn.pressed.connect(func(): _inspect_door("breath"))
	insp.add_child(breath_btn)

	var q_lbl := _make_label("СПРОСИТЬ:", ui_font, 16, Color(0.75, 0.72, 0.62))
	v.add_child(q_lbl)

	var questions: Array = g.get("questions", [])
	for qi in range(questions.size()):
		var q: Dictionary = questions[qi]
		var qb := _make_button("%d. %s" % [qi + 1, str(q["q"])], Vector2(1120, 46), 18, Color(0.9, 0.9, 0.85))
		qb.pressed.connect(func(): _ask_question(qi))
		v.add_child(qb)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	v.add_child(spacer)

	var dec := HBoxContainer.new()
	dec.add_theme_constant_override("separation", 18)
	v.add_child(dec)

	var admit := _make_button("ВПУСТИТЬ В ДОМ", Vector2(520, 62), 25, Color(0.72, 0.95, 0.7))
	admit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	admit.pressed.connect(func(): _decide_door(true))
	dec.add_child(admit)

	var reject := _make_button("НЕ ВПУСКАТЬ", Vector2(520, 62), 25, Color(0.98, 0.35, 0.28))
	reject.alignment = HORIZONTAL_ALIGNMENT_CENTER
	reject.pressed.connect(func(): _decide_door(false))
	dec.add_child(reject)

	# Приветствие — голос и субтитры вместе
	door_rig.set_speaking(true)
	_type(door_speech, "«" + str(g["intro_text"]) + "»", 45.0)
	await AudioManager.speak(g["intro_voice"], 5.0)
	if token != dialog_token or not is_instance_valid(door_rig):
		return
	door_rig.set_speaking(false)


func _ask_question(qi: int) -> void:
	var g: Dictionary = GameState.door_guest()
	if g.is_empty() or door_rig == null or not is_instance_valid(door_rig):
		return
	var q: Dictionary = g["questions"][qi]
	dialog_token += 1
	var token := dialog_token

	# Вопрос игрока (голос), затем ответ гостя — строго по очереди
	door_rig.set_speaking(false)
	_type(door_speech, "ВЫ: «" + str(q["q"]) + "»", 55.0)
	await AudioManager.speak(q.get("player_voice", ""), 1.4)
	if token != dialog_token or not is_instance_valid(door_rig):
		return

	door_rig.set_speaking(true)
	_type(door_speech, str(g["name"]) + ": «" + str(q["a"]) + "»", 45.0)
	await AudioManager.speak(q.get("voice", ""), 3.0)
	if token != dialog_token or not is_instance_valid(door_rig):
		return
	door_rig.set_speaking(false)


func _inspect_door(kind: String) -> void:
	var g: Dictionary = GameState.door_guest()
	if g.is_empty() or door_rig == null or not is_instance_valid(door_rig):
		return
	var is_human: bool = g["is_human"]
	var text := ""
	if kind == "eyes":
		text = g["eyes_tell"]
		_zoom_rig(door_rig, 2.05, Vector2(256, 284))
	else:
		text = g["breath_tell"]
		_zoom_rig(door_rig, 1.35, Vector2(256, 400))

	dialog_token += 1
	var token := dialog_token
	_type(door_speech, "[ОСМОТР] " + str(text), 55.0)

	if not is_human:
		AudioManager.play_sfx("res://assets/audio/sfx/horror_sting.wav", 0.02, -10.0)
		if door_rig:
			door_rig.react("scared")
		await get_tree().create_timer(0.7).timeout
		if token != dialog_token:
			return
		AudioManager.play_sfx("res://assets/audio/sfx/heartbeat.wav", 0.03, -8.0)
	else:
		AudioManager.play_sfx("res://assets/audio/sfx/breath.wav", 0.05, -12.0)

	# Записываем улику
	var gid: String = g["id"]
	if not clues.has(gid):
		clues[gid] = {"human": is_human}
	clues[gid][kind] = true
	_update_notes()


func _zoom_rig(rig: Node2D, s: float, focus: Vector2) -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(rig, "scale", Vector2(s, s), 0.45).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(rig, "position", (Vector2(235, 350) - focus * s), 0.45).set_trans(Tween.TRANS_CUBIC)


func _decide_door(admit: bool) -> void:
	var idx := GameState.active_door_guest_index
	if idx < 0:
		return
	var g: Dictionary = GameState.guests[idx]
	dialog_token += 1
	AudioManager.stop_voice()
	door_rig = null
	door_overlay.visible = false
	player.set_locked(false)

	if admit:
		AudioManager.play_sfx("res://assets/audio/sfx/door_open.wav", 0.03, -2.0)
		GameState.admit_guest(idx)
		_toast("%s вошёл в дом. Он будет ждать в комнате: %s." % [g["name"], g["room"]], 5.0)
		if not g["is_human"]:
			AudioManager.play_sfx("res://assets/audio/sfx/heartbeat.wav", 0.02, -12.0)
	else:
		AudioManager.play_sfx("res://assets/audio/sfx/door_slam.wav", 0.02, -1.0)
		GameState.reject_guest(idx)
		_toast("Вы захлопнули дверь. За ней стало очень тихо.", 4.0)

	_after_door_decision()


func _after_door_decision() -> void:
	await get_tree().create_timer(2.0).timeout
	if not is_inside_tree():
		return
	GameState.start_next_guest()


# ==================================================================
#  КОМНАТА
# ==================================================================

func _has_clue(gid: String) -> bool:
	if not clues.has(gid):
		return false
	var c: Dictionary = clues[gid]
	return bool(c.get("eyes", false)) or bool(c.get("breath", false))


func _open_room_inspection(room_name: String) -> void:
	if not GameState.room_assignments.has(room_name):
		return
	var idx: int = GameState.room_assignments[room_name]
	var g: Dictionary = GameState.guests[idx]
	active_inspect_guest = idx
	inspect_room = room_name
	dialog_token += 1
	var token := dialog_token

	_clear(inspect_overlay)
	player.set_locked(true)
	inspect_overlay.visible = true
	_panel_bg(inspect_overlay, Color(0.012, 0.012, 0.014, 1.0))

	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -780
	box.offset_right = 780
	box.offset_top = -350
	box.offset_bottom = 350
	box.add_theme_constant_override("separation", 28)
	inspect_overlay.add_child(box)

	var holder := _make_rig_holder(Vector2(420, 630))
	box.add_child(holder)
	inspect_rig = RIG_SCRIPT.new()
	inspect_rig.setup(g)
	inspect_rig.scale = Vector2(0.82, 0.82)
	holder.add_child(inspect_rig)

	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(1080, 630)
	v.add_theme_constant_override("separation", 12)
	box.add_child(v)

	inspect_title = _make_label("ОСМОТР: %s  (%s)" % [str(g["name"]).to_upper(), room_name], bone_font, 32, Color(0.9, 0.85, 0.75))
	v.add_child(inspect_title)

	inspect_desc = _make_label(str(g["room_inspection"]), ui_font, 22, Color(0.95, 0.93, 0.88))
	inspect_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspect_desc.custom_minimum_size = Vector2(1060, 130)
	v.add_child(inspect_desc)

	var insp := HBoxContainer.new()
	insp.add_theme_constant_override("separation", 12)
	v.add_child(insp)
	var eye_btn := _make_button("ЗАГЛЯНУТЬ В ГЛАЗА", Vector2(510, 48), 18)
	eye_btn.pressed.connect(func():
		inspect_desc.text = "[ГЛАЗА] " + str(g["eyes_tell"])
		_zoom_rig(inspect_rig, 1.9, Vector2(256, 284))
		if not g["is_human"]:
			AudioManager.play_sfx("res://assets/audio/sfx/horror_sting.wav", 0.02, -8.0)
			inspect_rig.react("scared")
		else:
			AudioManager.play_sfx("res://assets/audio/sfx/breath.wav", 0.05, -14.0)
		var gid: String = g["id"]
		if not clues.has(gid):
			clues[gid] = {"human": g["is_human"]}
		clues[gid]["eyes"] = true
		_update_notes()
		if _kick_btn and is_instance_valid(_kick_btn):
			_kick_btn.disabled = false
			_kick_hint.text = "Доказательство записано. Теперь вы можете выгнать его — если решитесь."
		AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav", 0.04, -12.0))
	insp.add_child(eye_btn)

	var br_btn := _make_button("ПРОВЕРИТЬ ДЫХАНИЕ", Vector2(510, 48), 18)
	br_btn.pressed.connect(func():
		inspect_desc.text = "[ДЫХАНИЕ] " + str(g["breath_tell"])
		_zoom_rig(inspect_rig, 1.25, Vector2(256, 400))
		if g["is_human"]:
			AudioManager.play_sfx("res://assets/audio/sfx/breath.wav", 0.05, -12.0)
		var gid: String = g["id"]
		if not clues.has(gid):
			clues[gid] = {"human": g["is_human"]}
		clues[gid]["breath"] = true
		_update_notes()
		if _kick_btn and is_instance_valid(_kick_btn):
			_kick_btn.disabled = false
			_kick_hint.text = "Доказательство записано. Теперь вы можете выгнать его — если решитесь."
		AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav", 0.04, -12.0))
	insp.add_child(br_btn)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	v.add_child(spacer)

	var note := _make_label("Если это Нелюдь — оно не должно дожить до утра. Если человек — выгонять его в ночь значит убить.", ui_font, 17, Color(0.8, 0.75, 0.6))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(1060, 50)
	v.add_child(note)

	_kick_hint = _make_label("", ui_font, 16, Color(0.95, 0.62, 0.4))
	_kick_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kick_hint.custom_minimum_size = Vector2(1060, 26)
	v.add_child(_kick_hint)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 18)
	v.add_child(btns)

	var keep := _make_button("ОСТАВИТЬ В ДОМЕ", Vector2(520, 62), 23, Color(0.75, 0.95, 0.72))
	keep.alignment = HORIZONTAL_ALIGNMENT_CENTER
	keep.pressed.connect(func():
		dialog_token += 1
		inspect_rig = null
		active_inspect_guest = -1
		inspect_overlay.visible = false
		player.set_locked(false))
	btns.add_child(keep)

	var kick := _make_button("ВЫГНАТЬ ЗА ДВЕРЬ", Vector2(520, 62), 23, Color(0.98, 0.35, 0.28))
	kick.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kick_btn = kick
	kick.disabled = not _has_clue(str(g["id"]))
	if kick.disabled:
		_kick_hint.text = "Чтобы выгнать гостя, нужны доказательства: осмотрите ему глаза или послушайте дыхание."
	kick.pressed.connect(func():
		dialog_token += 1
		GameState.kick_guest_from_room(room_name)
		AudioManager.play_sfx("res://assets/audio/sfx/door_slam.wav", 0.02, -3.0)
		if g["is_human"]:
			_toast("Вы выгнали человека в ночь. На улице минус...", 5.0)
		else:
			_toast("Нелюдь ушёл. Слишком легко.", 4.0)
		inspect_rig = null
		active_inspect_guest = -1
		inspect_overlay.visible = false
		player.set_locked(false))
	btns.add_child(kick)

	await get_tree().create_timer(0.05).timeout
	if token != dialog_token or not is_instance_valid(inspect_rig):
		return


# ==================================================================
#  НОЧЬ / КОНЦОВКИ
# ==================================================================

func _finish_night() -> void:
	AudioManager.stop_voice()
	player.set_locked(true)
	GameState.finish_night()


func _show_result(result: Dictionary) -> void:
	_clear(result_overlay)
	player.set_locked(true)
	result_overlay.visible = true
	_panel_bg(result_overlay, Color(0.015, 0.016, 0.014, 1.0))

	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -520
	v.offset_right = 520
	v.offset_top = -240
	v.offset_bottom = 240
	v.add_theme_constant_override("separation", 20)
	result_overlay.add_child(v)

	var t := _make_label(str(result.get("title", "")), bone_font, 50, Color(0.85, 0.2, 0.16))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)

	var d := _make_label(str(result.get("text", "")), ui_font, 24, Color(0.9, 0.88, 0.82))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(1040, 120)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(d)

	var stat := _make_label("В доме людей: %d   •   Впущено всего: %d   •   Погибло людей: %d" % [
		GameState.humans_inside().size(), GameState.total_admitted, GameState.dead_humans
	], ui_font, 19, Color(0.72, 0.7, 0.62))
	stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(stat)

	var next := _make_button("СЛЕДУЮЩАЯ НОЧЬ", Vector2(480, 64), 26)
	next.alignment = HORIZONTAL_ALIGNMENT_CENTER
	next.pressed.connect(func():
		result_overlay.visible = false
		player.set_locked(false)
		GameState.go_to_next_night())
	v.add_child(next)

	AudioManager.play_sfx("res://assets/audio/sfx/tv_static.wav", 0.02, -18.0)


func _show_ending(win: bool) -> void:
	_clear(ending_overlay)
	player.set_locked(true)
	ending_overlay.visible = true
	AudioManager.play_music("res://assets/audio/music/ending_theme.wav", 2.0)
	var result := GameState.last_result
	_panel_bg(ending_overlay, Color(0.03, 0.035, 0.03, 1.0) if win else Color(0.12, 0.008, 0.008, 1.0))

	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -520
	v.offset_right = 520
	v.offset_top = -210
	v.offset_bottom = 210
	v.add_theme_constant_override("separation", 22)
	ending_overlay.add_child(v)

	var t := _make_label("ВЫ ПЕРЕЖИЛИ КАРАНТИН" if win else str(result.get("title", "КОНЕЦ")), bone_font, 54, Color(0.78, 0.95, 0.74) if win else Color(0.96, 0.16, 0.14))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)

	var d := _make_label(str(result.get("text", "")), ui_font, 23, Color(0.9, 0.88, 0.82))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(1040, 160)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(d)

	var stat := _make_label("Ночь: %d / %d   •   Впущено: %d   •   Погибло людей: %d" % [
		int(GameState.current_night), int(GameState.MAX_NIGHTS), int(GameState.total_admitted), int(GameState.dead_humans)
	], ui_font, 19, Color(0.72, 0.7, 0.62))
	stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(stat)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 20)
	v.add_child(btns)

	var retry := _make_button("ПОПРОБОВАТЬ СНОВА", Vector2(470, 62), 24)
	retry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	retry.pressed.connect(func():
		AudioManager.stop_voice()
		GameState.reset_game()
		get_tree().change_scene_to_file("res://scenes/House3D.tscn"))
	btns.add_child(retry)

	var back := _make_button("В ГЛАВНОЕ МЕНЮ", Vector2(470, 62), 24)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.pressed.connect(func():
		AudioManager.stop_voice()
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn"))
	btns.add_child(back)


# ==================================================================
#  УТИЛИТЫ
# ==================================================================

func _clear(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _type(label: Label, text: String, cps: float) -> void:
	if label == null or not is_instance_valid(label):
		return
	label.text = text
	label.visible_ratio = 0.0
	var dur := maxf(0.25, float(text.length()) / maxf(cps, 1.0))
	var tw := create_tween()
	tw.tween_property(label, "visible_ratio", 1.0, dur)
