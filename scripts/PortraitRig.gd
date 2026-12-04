extends Node2D
## Полностью процедурный "картонный" персонаж: рисуется кодом и анимируется в реальном времени.
## Никаких фотографий: у гостя настоящие глаза, веки, брови и челюсть, которые двигаются.

const CW := 512.0
const CH := 680.0

var guest: Dictionary = {}
var look: Dictionary = {}

var t: float = 0.0
var speaking: bool = false
var mouth_open: float = 0.0
var blink_amount: float = 1.0
var blink_timer: float = 3.0
var blinking: bool = false
var blink_t: float = 0.0
var look_dir: Vector2 = Vector2.ZERO
var look_target: Vector2 = Vector2.ZERO
var look_timer: float = 1.5
var jitter: Vector2 = Vector2.ZERO
var twitch: float = 0.0
var tremble: float = 0.0
var shock: float = 0.0
var breath: float = 0.0
var expression: String = "idle"
var expr_amount: float = 0.0
var mouth_talk_phase: float = 0.0

var rng := RandomNumberGenerator.new()
var specks: Array = []
var beard_strands: Array = []

var corrupt: float = 0.0
var age: float = 0.0
var fear: float = 0.0
var frozen_eyes: bool = false


func setup(g: Dictionary) -> void:
	guest = g
	look = g.get("look", {})
	corrupt = clampf(float(g.get("corrupt", 0.0)), 0.0, 1.0)
	age = float(g.get("age_look", 0.0))
	fear = float(g.get("fear", 0.0))
	frozen_eyes = corrupt > 0.55
	rng.seed = int(g.get("seed", 7))
	specks.clear()
	for i in range(90):
		specks.append([Vector2(rng.randf_range(20, CW - 20), rng.randf_range(30, CH - 20)),
			rng.randf_range(0.6, 2.2), rng.randf_range(0.02, 0.09)])
	beard_strands.clear()
	for i in range(46):
		beard_strands.append(Vector4(rng.randf_range(-0.85, 0.85), rng.randf_range(60, 180),
			rng.randf_range(-3, 3), rng.randf_range(6, 16)))
	blink_timer = 1.5 if frozen_eyes else rng.randf_range(2.0, 4.5)
	expression = str(g.get("expression", "idle"))
	set_process(true)
	queue_redraw()


func set_speaking(v: bool) -> void:
	speaking = v
	if not v:
		mouth_open = 0.0


func react(kind: String) -> void:
	expression = kind
	expr_amount = 1.0
	shock = 1.0


func _process(delta: float) -> void:
	t += delta
	breath = sin(t * 2.1) * 0.5 + 0.5

	# --- дыхание и мелкая дрожь (человек дрожит, Нелюдь стоит как манекен) ---
	tremble = lerpf(tremble, fear if corrupt < 0.5 else 0.0, delta * 3.0)
	jitter = Vector2(
		sin(t * 37.0) * tremble * 1.6 + (sin(t * 91.0) * 0.8 if corrupt > 0.7 else 0.0),
		cos(t * 43.0) * tremble * 1.1
	)

	# --- моргание ---
	if blinking:
		blink_t += delta / 0.17
		blink_amount = 1.0 - sin(clampf(blink_t, 0.0, 1.0) * PI)
		if blink_t >= 1.0:
			blinking = false
			blink_amount = 1.0
			if frozen_eyes:
				blink_timer = rng.randf_range(9.0, 17.0)
			else:
				blink_timer = rng.randf_range(2.2, 5.4)
	else:
		blink_timer -= delta
		if blink_timer <= 0.0:
			blinking = true
			blink_t = 0.0
			if frozen_eyes and rng.randf() > 0.35:
				blink_amount = 1.0
				blinking = false
				blink_timer = rng.randf_range(9.0, 17.0)

	# --- взгляд бегает ---
	look_timer -= delta
	if look_timer <= 0.0:
		look_timer = rng.randf_range(0.7, 2.6)
		look_target = Vector2(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6))
		if expression == "scared":
			look_target = Vector2(rng.randf_range(-1, 1), -0.2)
	look_dir = look_dir.lerp(look_target, delta * 3.5)

	# --- речь: двигается челюсть и язык ---
	if speaking:
		mouth_talk_phase += delta * 9.0
		var amp := 0.55 + 0.45 * sin(mouth_talk_phase * 1.7)
		var chatter := absf(sin(mouth_talk_phase)) * (0.55 + 0.45 * sin(t * 23.0))
		mouth_open = lerpf(mouth_open, chatter * amp, delta * 16.0)
	else:
		mouth_open = lerpf(mouth_open, 0.0, delta * 10.0)
		mouth_talk_phase = 0.0

	# --- жуткий тик Нелюдя ---
	if corrupt > 0.5:
		twitch = maxf(0.0, sin(t * 1.7) - 0.965) * 18.0
	else:
		twitch = 0.0
	expr_amount = maxf(0.0, expr_amount - delta * 0.5)
	shock = maxf(0.0, shock - delta * 0.6)

	queue_redraw()


func _draw() -> void:
	var cx := CW * 0.5
	var bob := sin(t * 2.1) * 2.0
	var base := Vector2(jitter.x, jitter.y + bob)

	var skin: Color = look.get("skin", Color(0.76, 0.62, 0.52))
	var hair: Color = look.get("hair", Color(0.1, 0.08, 0.07))
	var coat: Color = look.get("coat", Color(0.18, 0.2, 0.22))
	var eye_col: Color = look.get("eye", Color(0.3, 0.42, 0.36))
	var skirt: String = str(look.get("hair_style", "short"))
	var beard := bool(look.get("beard", false))
	var hood := bool(look.get("hood", false))

	var edge := Color(0.86, 0.82, 0.68)

	# Дрожащий силуэт-подложка (эффект картонного выреза)
	_draw_body(cx, base + Vector2(9, 13), Vector2.ONE, Color(0, 0, 0, 0.34), coat, skin, hood)
	# Картонный край
	_draw_body(cx, base, Vector2(1.028, 1.014), edge, coat.lightened(0.12), skin.lightened(0.1), hood)
	# Сам персонаж
	_draw_body(cx, base, Vector2.ONE, Color(0, 0, 0, 0), coat, skin, hood)
	_draw_head(cx, base, skin, hair, eye_col, skirt, beard, hood)


# ------------------------------------------------------------------ тело

func _draw_body(cx: float, off: Vector2, sc: Vector2, edge_col: Color, coat: Color, skin: Color, hood: bool) -> void:
	var shoulder_y := 470.0
	var w := 190.0 * sc.x
	var pts := PackedVector2Array([
		Vector2(cx - 60 * sc.x, shoulder_y - 20 * sc.y),
		Vector2(cx - w, shoulder_y + 90 * sc.y),
		Vector2(cx - w - 26 * sc.x, CH + 20),
		Vector2(cx + w + 26 * sc.x, CH + 20),
		Vector2(cx + w, shoulder_y + 90 * sc.y),
		Vector2(cx + 60 * sc.x, shoulder_y - 20 * sc.y),
	])
	for i in range(pts.size()):
		pts[i] += off
	draw_colored_polygon(pts, edge_col if edge_col.a > 0.0 else coat)

	if edge_col.a == 0.0:
		# воротник, лацканы, пуговицы — объём одежды
		var collar := PackedVector2Array([
			Vector2(cx - 62, shoulder_y - 26) + off,
			Vector2(cx, shoulder_y + 52) + off,
			Vector2(cx + 62, shoulder_y - 26) + off,
			Vector2(cx + 26, shoulder_y - 6) + off,
			Vector2(cx, shoulder_y + 22) + off,
			Vector2(cx - 26, shoulder_y - 6) + off,
		])
		draw_colored_polygon(collar, coat.darkened(0.35))
		draw_line(Vector2(cx, shoulder_y + 52) + off, Vector2(cx, CH) + off, coat.darkened(0.45), 3.0)
		for i in range(3):
			draw_circle(Vector2(cx + 34, shoulder_y + 110 + i * 62) + off, 5.0, coat.lightened(0.25))
		# складки ткани
		for i in range(4):
			var sx := cx - 150 + i * 100
			draw_line(Vector2(sx, shoulder_y + 150) + off, Vector2(sx + 26, CH) + off, coat.darkened(0.28), 2.0)


# ------------------------------------------------------------------ голова

func _draw_head(cx: float, off: Vector2, skin: Color, hair: Color, eye_col: Color, style: String, beard: bool, hood: bool) -> void:
	var hc := Vector2(cx, 300.0) + off
	var fw: float = 152.0 * float(look.get("face_width", 1.0))
	var fh := 178.0

	# шея
	_ell(hc + Vector2(0, 168), Vector2(52, 62), skin.darkened(0.22))

	# волосы сзади
	if style == "long":
		_ell(hc + Vector2(0, 90), Vector2(fw + 34, fh + 120), hair)
	if hood:
		_ell(hc + Vector2(0, 6), Vector2(fw + 52, fh + 54), Color(0.13, 0.14, 0.16))
		_ell(hc + Vector2(0, 10), Vector2(fw + 34, fh + 30), Color(0.2, 0.21, 0.24))

	# уши
	_ell(hc + Vector2(-fw - 4, 12), Vector2(20, 34), skin.darkened(0.1))
	_ell(hc + Vector2(fw + 4, 12), Vector2(20, 34), skin.darkened(0.1))

	# лицо
	var face_pts := _head_polygon(hc, fw, fh)
	draw_colored_polygon(face_pts, skin)
	# тень скул
	_ell(hc + Vector2(-fw * 0.55, 40), Vector2(40, 62), skin.darkened(0.14))
	_ell(hc + Vector2(fw * 0.55, 40), Vector2(40, 62), skin.darkened(0.14))

	# морщины (старик)
	if age > 0.35:
		for i in range(3):
			var y := -46.0 + i * 13.0
			draw_line(hc + Vector2(-fw * 0.88, y), hc + Vector2(-fw * 0.5, y - 6), skin.darkened(0.3), 2.0)
			draw_line(hc + Vector2(fw * 0.5, y - 6), hc + Vector2(fw * 0.88, y), skin.darkened(0.3), 2.0)
		draw_line(hc + Vector2(-22, 96), hc + Vector2(-34, 118), skin.darkened(0.32), 2.5)
		draw_line(hc + Vector2(22, 96), hc + Vector2(34, 118), skin.darkened(0.32), 2.5)

	var eye_y := -16.0
	if expression == "scared":
		eye_y -= 4.0
	var eye_dx := fw * 0.44

	# брови
	var brow_y := eye_y - 34.0
	var brow_lift := 8.0 * expr_amount if expression == "scared" else 0.0
	var brow_ang := 0.28 if expression == "angry" else (-0.14 if expression == "scared" else 0.0)
	draw_line(hc + Vector2(-eye_dx - 40, brow_y + 6 - brow_lift), hc + Vector2(-eye_dx + 38, brow_y - 4 + brow_lift - brow_ang * 30), hair.darkened(0.05), 9.0)
	draw_line(hc + Vector2(eye_dx - 38, brow_y - 4 + brow_lift - brow_ang * 30), hc + Vector2(eye_dx + 40, brow_y + 6 - brow_lift), hair.darkened(0.05), 9.0)

	# глаза
	_draw_eye(hc + Vector2(-eye_dx, eye_y), 48.0, 27.0, eye_col, true)
	_draw_eye(hc + Vector2(eye_dx, eye_y), 48.0, 27.0, eye_col, false)

	# нос
	draw_line(hc + Vector2(0, -4), hc + Vector2(-9, 54), skin.darkened(0.3), 3.0)
	draw_line(hc + Vector2(0, -4), hc + Vector2(6, 52), skin.darkened(0.18), 2.0)
	_ell(hc + Vector2(0, 58), Vector2(19, 12), skin.darkened(0.2))
	draw_circle(hc + Vector2(-7, 58), 3.4, skin.darkened(0.55))
	draw_circle(hc + Vector2(7, 58), 3.4, skin.darkened(0.55))

	# рот
	_draw_mouth(hc + Vector2(0, 104), skin)

	# борода
	if beard:
		var bpts := PackedVector2Array()
		for i in range(19):
			var a := PI * float(i) / 18.0
			bpts.append(hc + Vector2(cos(a) * (fw * 0.94), 40 + sin(a) * 150))
		bpts.append(hc + Vector2(fw * 0.5, 30))
		bpts.append(hc + Vector2(-fw * 0.5, 30))
		draw_colored_polygon(bpts, Color(0.44, 0.43, 0.4))
		for st in beard_strands:
			var v4: Vector4 = st
			var px := fw * v4.x
			var py := v4.y
			draw_line(hc + Vector2(px, py), hc + Vector2(px + v4.z, py + v4.w), Color(0.62, 0.61, 0.57, 0.8), 1.6)

	# волосы спереди
	if style == "long" or style == "short":
		var hp := PackedVector2Array()
		hp.append(hc + Vector2(-fw - 10, -20))
		hp.append(hc + Vector2(-fw - 6, -fh * 0.72))
		hp.append(hc + Vector2(-fw * 0.45, -fh - 22))
		hp.append(hc + Vector2(fw * 0.35, -fh - 16))
		hp.append(hc + Vector2(fw + 4, -fh * 0.62))
		hp.append(hc + Vector2(fw + 8, -14))
		hp.append(hc + Vector2(fw * 0.55, -fh * 0.42))
		hp.append(hc + Vector2(fw * 0.1, -fh * 0.66))
		hp.append(hc + Vector2(-fw * 0.35, -fh * 0.48))
		hp.append(hc + Vector2(-fw * 0.6, -fh * 0.72))
		draw_colored_polygon(hp, hair)
		for i in range(9):
			var x0 := -fw + i * (fw * 2.0 / 9.0)
			draw_line(hc + Vector2(x0, -fh * 0.55), hc + Vector2(x0 + 20, -fh * 0.1), hair.lightened(0.15), 2.0)
	elif style == "bald":
		_ell(hc + Vector2(-40, -fh * 0.75), Vector2(56, 34), skin.lightened(0.18))

	# шов на шее у Нелюдя — жуткая деталь
	if corrupt > 0.4:
		var seam := Color(0.35, 0.08, 0.08, 0.75)
		draw_line(hc + Vector2(-52, 150), hc + Vector2(-18, 158), seam, 3.0)
		draw_line(hc + Vector2(-18, 158), hc + Vector2(14, 148), seam, 2.0)
		draw_line(hc + Vector2(14, 148), hc + Vector2(50, 156), seam, 3.0)

	# зернистость картона
	for s in specks:
		var p: Vector2 = s[0]
		if p.y < 430:
			draw_circle(p + Vector2(jitter.x, 0), s[1], Color(0.1, 0.06, 0.02, s[2]))


func _draw_eye(c: Vector2, rx: float, ry: float, iris_col: Color, left: bool) -> void:
	var open := clampf(blink_amount, 0.0, 1.0)
	var pupil_boost := 1.0 + corrupt * 0.55
	var eye_r := Vector2(rx, ry * maxf(open, 0.06))

	# глазница
	_ell(c, eye_r + Vector2(5, 4), Color(0.16, 0.1, 0.09, 0.55))
	# белок
	_ell(c, eye_r, Color(0.94, 0.92, 0.87) if corrupt < 0.6 else Color(0.98, 0.97, 1.0))
	# радужка
	var iris_r := Vector2(rx * 0.5, ry * 0.82 * maxf(open, 0.06))
	var ic := c + Vector2(look_dir.x * rx * 0.32, look_dir.y * ry * 0.28)
	_ell(ic, iris_r, iris_col)
	# зрачок — у Нелюдя почти во весь глаз
	var pr := iris_r * lerpf(0.55, 0.92, corrupt)
	_ell(ic, pr, Color(0.03, 0.02, 0.02))
	# блик
	if open > 0.3:
		draw_circle(ic + Vector2(-iris_r.x * 0.34, -iris_r.y * 0.34), maxf(1.5, rx * 0.07), Color(1, 1, 1, 0.8))
	# веко
	if open < 0.98:
		var lidy: float = c.y - ry + eye_r.y * 2.0
		draw_line(Vector2(c.x - rx, lidy), Vector2(c.x + rx, lidy), Color(0.4, 0.24, 0.2), 2.5)
	# красные прожилки — признак недосыпа/Нелюдя
	if corrupt > 0.25:
		for i in range(3):
			var a := -0.6 + i * 0.55
			draw_line(c + Vector2(cos(a) * rx * 0.9, sin(a) * ry * 0.6), c + Vector2(cos(a) * rx * 0.2, sin(a) * ry * 0.15), Color(0.75, 0.1, 0.1, 0.6), 1.2)
	# жуткий тик: глаз дёргается
	if twitch > 0.0:
		draw_circle(c + Vector2(twitch * 0.4, -2), 2.0, Color(0, 0, 0, 0.5))


func _draw_mouth(c: Vector2, skin: Color) -> void:
	var w := 62.0 * float(look.get("mouth_w", 1.0))
	var open := mouth_open
	var dark := Color(0.14, 0.04, 0.05)
	var lip := skin.darkened(0.28) if corrupt < 0.6 else Color(0.42, 0.12, 0.12)

	# губы
	_ell(c + Vector2(0, 4), Vector2(w + 6, 12 + open * 26), lip)
	_ell(c + Vector2(0, 4), Vector2(w, 6 + open * 26), dark)
	# зубы
	if open > 0.06:
		var tooth_h := 10.0 + open * 8.0
		var tex := Color(0.9, 0.88, 0.78)
		for i in range(6):
			var tw := (w * 1.7) / 6.0
			var tx := c.x - w * 0.85 + i * tw + tw * 0.5
			draw_rect(Rect2(tx - tw * 0.4, c.y + 4 - 6 - open * 20, tw * 0.8, tooth_h), tex)
			draw_rect(Rect2(tx - tw * 0.4, c.y + 4 + open * 20 - tooth_h * 0.6, tw * 0.8, tooth_h * 0.7), tex)
		# слишком много зубов / острые — Нелюдь
		if corrupt > 0.45:
			for i in range(5):
				var tx2 := c.x - w * 0.7 + i * (w * 0.35)
				var tri := PackedVector2Array([
					Vector2(tx2 - 6, c.y + 4 - open * 18),
					Vector2(tx2 + 6, c.y + 4 - open * 18),
					Vector2(tx2, c.y + 4 - open * 18 + 16),
				])
				draw_colored_polygon(tri, Color(0.95, 0.93, 0.86))
	# уголки губ ползут вверх — неестественная улыбка
	if corrupt > 0.3:
		var smile := lerpf(0.0, 20.0, corrupt)
		draw_line(c + Vector2(-w, 6), c + Vector2(-w - 14, 6 - smile), lip, 3.0)
		draw_line(c + Vector2(w, 6), c + Vector2(w + 14, 6 - smile), lip, 3.0)


# ------------------------------------------------------------------ хелперы

func _ell(c: Vector2, r: Vector2, col: Color) -> void:
	if r.x <= 0.1 or r.y <= 0.1:
		return
	draw_set_transform(c, 0.0, r)
	draw_circle(Vector2.ZERO, 1.0, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _head_polygon(c: Vector2, w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 30
	for i in range(n):
		var a := TAU * float(i) / float(n) - PI * 0.5
		var x := cos(a) * w
		var y := sin(a) * h
		if y > 0.0:
			var k: float = y / h
			x *= lerpf(1.0, 0.66, k * k)
			y *= lerpf(1.0, 1.08, k)
		pts.append(c + Vector2(x, y))
	return pts
