extends Node2D
## Процедурный «картонный» персонаж: тушь, бумага, грубая штриховка.
## Рисуется кодом и живёт в реальном времени: дышит, моргает, говорит, дёргается.

const CW := 512.0
const CH := 680.0
const INK := Color(0.07, 0.055, 0.045)
const PAPER := Color(0.58, 0.53, 0.40)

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
var hatch: Array = []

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
	expression = str(g.get("expression", "idle"))
	rng.seed = int(g.get("seed", 7))
	specks.clear()
	for i in range(150):
		specks.append([Vector2(rng.randf_range(10, CW - 10), rng.randf_range(10, CH - 10)),
			rng.randf_range(0.5, 2.4), rng.randf_range(0.015, 0.075)])
	beard_strands.clear()
	for i in range(60):
		beard_strands.append(Vector4(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.2, 0.55),
			rng.randf_range(-4, 4), rng.randf_range(8, 22)))
	hatch.clear()
	for i in range(34):
		hatch.append(Vector4(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.6, 0.9),
			rng.randf_range(6, 26), rng.randf_range(-0.5, 0.5)))
	blink_timer = 1.4 if frozen_eyes else rng.randf_range(2.0, 4.5)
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

	tremble = lerpf(tremble, fear if corrupt < 0.5 else 0.0, delta * 3.0)
	jitter = Vector2(
		sin(t * 37.0) * tremble * 1.4 + (sin(t * 91.0) * 0.7 if corrupt > 0.7 else 0.0),
		cos(t * 43.0) * tremble * 1.0
	)

	if blinking:
		blink_t += delta / 0.17
		blink_amount = 1.0 - sin(clampf(blink_t, 0.0, 1.0) * PI)
		if blink_t >= 1.0:
			blinking = false
			blink_amount = 1.0
			blink_timer = rng.randf_range(9.0, 17.0) if frozen_eyes else rng.randf_range(2.2, 5.4)
	else:
		blink_timer -= delta
		if blink_timer <= 0.0:
			blinking = true
			blink_t = 0.0
			if frozen_eyes and rng.randf() > 0.35:
				blink_amount = 1.0
				blinking = false
				blink_timer = rng.randf_range(9.0, 17.0)

	look_timer -= delta
	if look_timer <= 0.0:
		look_timer = rng.randf_range(0.7, 2.8)
		look_target = Vector2(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6))
		if expression == "scared":
			look_target = Vector2(rng.randf_range(-1, 1), -0.2)
	look_dir = look_dir.lerp(look_target, delta * 3.5)

	if speaking:
		mouth_talk_phase += delta * 9.0
		var amp := 0.55 + 0.45 * sin(mouth_talk_phase * 1.7)
		var chatter := absf(sin(mouth_talk_phase)) * (0.55 + 0.45 * sin(t * 23.0))
		mouth_open = lerpf(mouth_open, chatter * amp, delta * 16.0)
	else:
		mouth_open = lerpf(mouth_open, 0.0, delta * 10.0)
		mouth_talk_phase = 0.0

	twitch = maxf(0.0, sin(t * 1.7) - 0.965) * 16.0 if corrupt > 0.5 else 0.0
	expr_amount = maxf(0.0, expr_amount - delta * 0.5)
	shock = maxf(0.0, shock - delta * 0.6)
	queue_redraw()


# ================================================================== DRAW

func _draw() -> void:
	var cx := CW * 0.5
	var bob := sin(t * 2.1) * 2.2
	var off := Vector2(jitter.x, jitter.y + bob)

	var skin: Color = look.get("skin", Color(0.62, 0.53, 0.45))
	var hair: Color = look.get("hair", Color(0.13, 0.10, 0.08))
	var coat: Color = look.get("coat", Color(0.16, 0.17, 0.16))
	var eye_col: Color = look.get("eye", Color(0.30, 0.35, 0.28))
	var style: String = str(look.get("hair_style", "short"))
	var beard := bool(look.get("beard", false))
	var hood := bool(look.get("hood", false))
	var fw: float = 118.0 * float(look.get("face_width", 1.0))
	var hc := Vector2(cx, 296.0) + off
	var fh := 152.0

	# --- картонная подложка: тень + обрез ---
	_body_polygon(cx, off + Vector2(10, 14), 1.0, Color(0, 0, 0, 0.34), coat)
	_head_silhouette(hc + Vector2(10, 14), fw, fh, Color(0, 0, 0, 0.34), style)
	_body_polygon(cx, off, 1.04, PAPER, coat)
	_head_silhouette(hc, fw + 5, fh + 5, PAPER, style)

	# --- волосы сзади (только плечи/затылок, не подбородок) ---
	if style == "long":
		var hx := fw + 26
		var back := PackedVector2Array([
			hc + Vector2(-hx, -140), hc + Vector2(-hx - 16, 40),
			hc + Vector2(-hx - 4, 240), hc + Vector2(-hx + 34, 250),
			hc + Vector2(-fw * 0.55, 170), hc + Vector2(-fw * 0.55, -120),
		])
		_grad_fill(back, hc + Vector2(-fw, 60), 260.0, hair.darkened(0.05), hair.darkened(0.35))
		var back_r := PackedVector2Array()
		for p in back:
			back_r.append(Vector2(CW - p.x, p.y))
		_grad_fill(back_r, hc + Vector2(fw, 60), 260.0, hair.darkened(0.05), hair.darkened(0.35))
		draw_polyline(_closed(back), INK, 2.5)
		draw_polyline(_closed(back_r), INK, 2.5)

	# --- объём волос (под лицом) ---
	if not hood and style != "bald":
		_ell(hc + Vector2(0, -fh * 0.30), Vector2(fw + 13, fh * 0.82), hair.darkened(0.12))
		_ell(hc + Vector2(0, -fh * 0.52), Vector2(fw + 6, fh * 0.42), hair)

	# --- шея ---
	var neck := PackedVector2Array([
		hc + Vector2(-52, 112), hc + Vector2(-62, 202),
		hc + Vector2(62, 202), hc + Vector2(52, 112),
	])
	_grad_fill(neck, hc + Vector2(0, 190), 140.0, skin.darkened(0.12), skin.darkened(0.42))
	draw_polyline(_closed(neck), INK, 2.5)

	# --- тело ---
	_body_polygon(cx, off, 1.0, coat, coat)

	# --- уши ---
	_ell(hc + Vector2(-fw - 2, 18), Vector2(17, 30), skin.darkened(0.08))
	_ell(hc + Vector2(-fw - 3, 18), Vector2(8, 18), skin.darkened(0.3))
	_ell(hc + Vector2(fw + 2, 18), Vector2(17, 30), skin.darkened(0.08))
	_ell(hc + Vector2(fw + 3, 18), Vector2(8, 18), skin.darkened(0.3))

	# --- лицо ---
	var face := _head_polygon(hc, fw, fh)
	_grad_fill(face, hc + Vector2(-fw * 0.35, -fh * 0.25), 300.0, skin.lightened(0.12), skin.darkened(0.34))
	# тени скул и висков
	_ell(hc + Vector2(-fw * 0.62, 40), Vector2(30, 58), Color(0.18, 0.10, 0.07, 0.22))
	_ell(hc + Vector2(fw * 0.62, 40), Vector2(30, 58), Color(0.18, 0.10, 0.07, 0.22))
	_ell(hc + Vector2(0, -fh * 0.74), Vector2(fw * 0.9, 30), Color(0.2, 0.12, 0.08, 0.18))
	# надбровная тень
	_ell(hc + Vector2(0, -40), Vector2(fw * 0.78, 24), Color(0.12, 0.07, 0.05, 0.22))
	# тень под челюстью
	_ell(hc + Vector2(0, fh * 0.84), Vector2(fw * 0.6, 22), Color(0.15, 0.08, 0.06, 0.35))

	# штриховка (тушь)
	for h in hatch:
		var v4: Vector4 = h
		var px := fw * v4.x * 0.92
		var py := 30.0 + v4.y * 100.0
		if absf(px) < fw * 0.75:
			draw_line(hc + Vector2(px, py), hc + Vector2(px + v4.z, py + v4.w * 10.0), Color(INK.r, INK.g, INK.b, 0.28), 1.4)

	var eye_dx := fw * 0.45
	var eye_y := -12.0 + (-3.0 if expression == "scared" else 0.0)

	# брови
	var brow_y := eye_y - 30.0
	var lift := 7.0 * expr_amount if expression == "scared" else 0.0
	var ang := 0.22 if expression == "angry" else (-0.12 if expression == "scared" else 0.0)
	draw_line(hc + Vector2(-eye_dx - 34, brow_y + 5 - lift), hc + Vector2(-eye_dx + 30, brow_y - 3 + lift - ang * 26), hair, 8.0)
	draw_line(hc + Vector2(eye_dx - 32, brow_y - 3 + lift - ang * 26), hc + Vector2(eye_dx + 32, brow_y + 5 - lift), hair, 8.0)

	# глаза
	_draw_eye(hc + Vector2(-eye_dx, eye_y) + Vector2(twitch * 0.5, 0), 28.0, 15.5, eye_col, true)
	_draw_eye(hc + Vector2(eye_dx, eye_y), 28.0, 15.5, eye_col, false)

	# нос
	draw_line(hc + Vector2(-2, -2), hc + Vector2(-10, 44), skin.darkened(0.34), 3.0)
	draw_line(hc + Vector2(14, 40), hc + Vector2(2, 48), skin.darkened(0.22), 2.0)
	_ell(hc + Vector2(1, 50), Vector2(17, 10), skin.darkened(0.18))
	_ell(hc + Vector2(-8, 50), Vector2(4, 3), INK)
	_ell(hc + Vector2(9, 50), Vector2(4, 3), INK)

	# рот
	_draw_mouth(hc + Vector2(0, 94), skin)

	# борода
	if beard:
		var bpts := PackedVector2Array()
		for i in range(21):
			var a := PI * float(i) / 20.0
			bpts.append(hc + Vector2(cos(a) * fw * 0.93, 26 + sin(a) * 132))
		bpts.append(hc + Vector2(fw * 0.42, 16))
		bpts.append(hc + Vector2(-fw * 0.42, 16))
		_grad_fill(bpts, hc + Vector2(0, 120), 200.0, Color(0.44, 0.43, 0.40), Color(0.30, 0.29, 0.27))
		for st in beard_strands:
			var v4: Vector4 = st
			var px := fw * v4.x
			var py := 44.0 + v4.y * 110.0
			draw_line(hc + Vector2(px, py), hc + Vector2(px + v4.z, py + v4.w), Color(0.55, 0.54, 0.50, 0.75), 1.5)
		draw_polyline(_closed(bpts), INK, 2.0)

	# морщины
	if age > 0.35:
		for i in range(3):
			var y := -44.0 + i * 11.0
			draw_line(hc + Vector2(-fw * 0.86, y), hc + Vector2(-fw * 0.48, y - 5), skin.darkened(0.32), 1.8)
			draw_line(hc + Vector2(fw * 0.48, y - 5), hc + Vector2(fw * 0.86, y), skin.darkened(0.32), 1.8)

	# волосы спереди
	_draw_hair_front(hc, fw, fh, hair, style, hood)

	# контур лица и шов Нелюдя
	draw_polyline(_closed(face), INK, 2.6)
	if corrupt > 0.4:
		var seam := Color(0.30, 0.06, 0.06, 0.8)
		draw_line(hc + Vector2(-46, 128), hc + Vector2(-14, 137), seam, 2.5)
		draw_line(hc + Vector2(-14, 137), hc + Vector2(18, 126), seam, 2.0)
		draw_line(hc + Vector2(18, 126), hc + Vector2(46, 134), seam, 2.5)

	# бумага: зерно, сгибы, царапины
	for sp in specks:
		var p: Vector2 = sp[0]
		draw_circle(p, sp[1], Color(0.08, 0.05, 0.02, sp[2]))


func _body_polygon(cx: float, off: Vector2, inflate: float, fill: Color, coat: Color) -> void:
	var w := 208.0 * inflate
	var top := 476.0
	var pts := PackedVector2Array([
		Vector2(cx - 58 * inflate, top - 16) + off,
		Vector2(cx - 118 * inflate, top + 8) + off,
		Vector2(cx - 168 * inflate, top + 34) + off,
		Vector2(cx - w, top + 84) + off,
		Vector2(cx - w - 10, CH + 30) + off,
		Vector2(cx + w + 10, CH + 30) + off,
		Vector2(cx + w, top + 84) + off,
		Vector2(cx + 168 * inflate, top + 34) + off,
		Vector2(cx + 118 * inflate, top + 8) + off,
		Vector2(cx + 58 * inflate, top - 16) + off,
	])
	pts = _wobble(pts, 1.8)
	if fill == coat:
		_grad_fill(pts, Vector2(cx, top + 150), 420.0, coat.lightened(0.10), coat.darkened(0.32))
		draw_polyline(_closed(pts), INK, 2.6)
	else:
		_grad_fill(pts, Vector2(cx, top + 150), 420.0, fill, fill)
		# воротник
		var collar := PackedVector2Array([
			Vector2(cx - 64, top - 24) + off,
			Vector2(cx, top + 54) + off,
			Vector2(cx + 64, top - 24) + off,
			Vector2(cx + 26, top - 2) + off,
			Vector2(cx, top + 26) + off,
			Vector2(cx - 26, top - 2) + off,
		])
		_grad_fill(collar, Vector2(cx, top), 200.0, coat.darkened(0.3), coat.darkened(0.55))
		draw_polyline(_closed(collar), INK, 2.0)
		draw_line(Vector2(cx, top + 54) + off, Vector2(cx, CH) + off, coat.darkened(0.5), 2.5)
		for i in range(3):
			draw_circle(Vector2(cx + 36, top + 112 + i * 70) + off, 5.0, coat.lightened(0.22))
			draw_circle(Vector2(cx + 36, top + 112 + i * 70) + off, 5.0, INK, false, 1.5)
		for i in range(4):
			var sx := cx - 150 + i * 100
			draw_line(Vector2(sx, top + 150) + off, Vector2(sx + 22, CH) + off, coat.darkened(0.3), 2.0)


func _head_silhouette(hc: Vector2, fw: float, fh: float, fill: Color, style: String) -> void:
	if style == "long":
		_ell(Vector2(CW * 0.5, hc.y + 30), Vector2(fw + 32, fh + 38), fill)
	var face := _head_polygon(hc, fw, fh)
	_grad_fill(face, hc + Vector2(-fw * 0.2, -fh * 0.2), 260.0, fill, fill)


func _draw_hair_front(hc: Vector2, fw: float, fh: float, hair: Color, style: String, hood: bool) -> void:
	if hood:
		var hp := PackedVector2Array([
			hc + Vector2(-fw - 34, -fh * 0.55),
			hc + Vector2(-fw - 26, fh * 0.5),
			hc + Vector2(-fw * 0.55, fh * 0.34),
			hc + Vector2(0, -fh * 0.32),
			hc + Vector2(fw * 0.55, fh * 0.34),
			hc + Vector2(fw + 26, fh * 0.5),
			hc + Vector2(fw + 34, -fh * 0.55),
			hc + Vector2(0, -fh - 30),
		])
		_grad_fill(hp, hc + Vector2(0, -fh * 0.4), 320.0, hair.lightened(0.10), hair.darkened(0.42))
		draw_polyline(_closed(hp), INK, 2.5)
		return

	if style == "bald":
		_ell(hc + Vector2(-30, -fh * 0.8), Vector2(44, 24), Color(0.78, 0.72, 0.62, 0.2))
		return

	# Пряди, спадающие на лоб — простые четырёхугольники (всегда корректны)
	var locks := 7
	for i in range(locks):
		var k0 := float(i) / float(locks)
		var k1 := float(i + 1) / float(locks)
		var x0 := fw - k0 * 2.0 * fw
		var x1 := fw - k1 * 2.0 * fw
		var len0 := 20.0 + sin(i * 1.9 + 0.6) * 15.0 + (14.0 if i % 3 == 0 else 0.0)
		var len1 := 20.0 + sin((i + 1) * 1.9 + 0.6) * 15.0 + (14.0 if (i + 1) % 3 == 0 else 0.0)
		var quad := PackedVector2Array([
			hc + Vector2(x0, -fh * 0.62),
			hc + Vector2(x1, -fh * 0.62),
			hc + Vector2(x1, -fh * 0.34 + len1),
			hc + Vector2(x0, -fh * 0.34 + len0),
		])
		_grad_fill(quad, hc + Vector2(0, -fh * 0.6), 220.0, hair.lightened(0.05), hair.darkened(0.4))

	if style == "long":
		for side in [-1.0, 1.0]:
			var lock := PackedVector2Array([
				hc + Vector2(side * (fw + 4), -fh * 0.6),
				hc + Vector2(side * (fw + 34), -fh * 0.05),
				hc + Vector2(side * (fw + 26), fh * 0.9),
				hc + Vector2(side * (fw + 2), fh * 0.9),
			])
			_grad_fill(lock, hc + Vector2(side * fw, fh * 0.2), 260.0, hair.lightened(0.04), hair.darkened(0.42))
			draw_polyline(_closed(lock), INK, 2.0)
	else:
		# короткая стрижка: линия роста волос
		draw_polyline(PackedVector2Array([
			hc + Vector2(-fw - 2, -fh * 0.36),
			hc + Vector2(-fw * 0.5, -fh * 0.2),
			hc + Vector2(0, -fh * 0.26),
			hc + Vector2(fw * 0.5, -fh * 0.18),
			hc + Vector2(fw + 2, -fh * 0.34),
		]), INK, 1.8)


func _draw_eye(c: Vector2, rx: float, ry: float, iris_col: Color, left: bool) -> void:
	var open := clampf(blink_amount, 0.0, 1.0)
	var er := Vector2(rx, ry * maxf(open, 0.05))

	# глазница
	_ell(c, er + Vector2(9, 9), Color(0.05, 0.03, 0.03, 0.55))
	# белок (не белоснежный)
	_ell(c, er, Color(0.74, 0.71, 0.62) if corrupt < 0.6 else Color(0.88, 0.88, 0.86))
	# тень века сверху
	_ell(c + Vector2(0, -er.y * 0.75), Vector2(rx * 0.95, er.y * 0.55), Color(0.05, 0.03, 0.02, 0.35))

	# радужка
	var iris_r := Vector2(rx * 0.46, ry * 0.74 * maxf(open, 0.05))
	var ic := c + Vector2(look_dir.x * rx * 0.3, look_dir.y * ry * 0.24)
	_ell(ic, iris_r, iris_col)
	_ell(ic, iris_r * 0.72, iris_col.lightened(0.12))
	# зрачок
	var pr: float = lerpf(0.52, 0.95, corrupt)
	_ell(ic, iris_r * pr, Color(0.02, 0.015, 0.01))
	# блик
	if open > 0.3:
		draw_circle(ic + Vector2(-iris_r.x * 0.3, -iris_r.y * 0.35), maxf(1.2, rx * 0.07), Color(1, 1, 1, 0.55))

	# веки
	draw_line(Vector2(c.x - rx - 2, c.y - er.y * 0.35), Vector2(c.x + rx + 2, c.y - er.y * 0.35), INK, 2.6)
	if open < 0.98:
		draw_line(Vector2(c.x - rx, c.y + er.y * 0.9), Vector2(c.x + rx, c.y + er.y * 0.9), Color(INK.r, INK.g, INK.b, 0.8), 2.0)
	# мешки под глазами
	draw_line(Vector2(c.x - rx * 0.8, c.y + ry * 0.95), Vector2(c.x + rx * 0.8, c.y + ry * 1.05), Color(0.3, 0.16, 0.12, 0.45), 2.0)
	# прожилки
	if corrupt > 0.2:
		for i in range(3):
			var a := -0.7 + i * 0.5
			draw_line(c + Vector2(cos(a) * rx * 0.85, sin(a) * ry * 0.55), c + Vector2(cos(a) * rx * 0.2, sin(a) * ry * 0.1), Color(0.55, 0.08, 0.08, 0.55), 1.2)
	# ресницы
	if left and corrupt < 0.4:
		for i in range(3):
			draw_line(Vector2(c.x - rx + i * 9, c.y - ry * 0.9), Vector2(c.x - rx + i * 9 - 3, c.y - ry * 1.25), INK, 1.6)


func _draw_mouth(c: Vector2, skin: Color) -> void:
	var w := 52.0 * float(look.get("mouth_w", 1.0))
	var open := mouth_open
	var dark := Color(0.10, 0.035, 0.04)
	var lip := skin.darkened(0.3) if corrupt < 0.6 else Color(0.38, 0.12, 0.12)

	var mouth_h: float = 5.0 + open * 20.0
	_ell(c + Vector2(0, 2), Vector2(w + 5, 8 + open * 22), lip)
	_ell(c + Vector2(0, 2), Vector2(w, mouth_h), dark)

	if open > 0.05:
		var tooth_h := 7.0 + open * 7.0
		var tex := Color(0.78, 0.75, 0.64)
		for i in range(5):
			var tw := (w * 1.7) / 5.0
			var tx := c.x - w * 0.85 + i * tw + tw * 0.5
			draw_rect(Rect2(tx - tw * 0.38, c.y + 2 - 4 - open * 16, tw * 0.76, tooth_h), tex)
			draw_rect(Rect2(tx - tw * 0.38, c.y + 2 + open * 16 - tooth_h * 0.6, tw * 0.76, tooth_h * 0.65), tex)
		if corrupt > 0.45:
			for i in range(4):
				var tx2 := c.x - w * 0.6 + i * (w * 0.4)
				draw_line(Vector2(tx2 - 5, c.y + 2 - open * 15), Vector2(tx2, c.y + 2 - open * 15 + 13), Color(0.9, 0.88, 0.8), 3.0)
				draw_line(Vector2(tx2 + 5, c.y + 2 - open * 15), Vector2(tx2, c.y + 2 - open * 15 + 13), Color(0.9, 0.88, 0.8), 3.0)

	# уголки губ
	var smile := lerpf(0.0, 16.0, corrupt)
	draw_line(c + Vector2(-w, 4), c + Vector2(-w - 10, 4 - smile), INK, 2.2)
	draw_line(c + Vector2(w, 4), c + Vector2(w + 10, 4 - smile), INK, 2.2)
	draw_line(c + Vector2(-w - 2, 2), c + Vector2(w + 2, 2), lip.darkened(0.25), 1.6)


# ================================================================== helpers

func _ell(c: Vector2, r: Vector2, col: Color) -> void:
	if r.x <= 0.1 or r.y <= 0.1:
		return
	draw_set_transform(c, 0.0, r)
	draw_circle(Vector2.ZERO, 1.0, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _wobble(pts: PackedVector2Array, amp: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(pts.size()):
		var p := pts[i]
		var d := Vector2(sin(i * 2.7 + 1.3), cos(i * 1.9 + 0.7)) * amp
		out.append(p + Vector2(d.x * 0.7, d.y * 0.5))
	return out


func _grad_fill(pts: PackedVector2Array, center: Vector2, radius: float, lit: Color, dark: Color) -> void:
	var clean := PackedVector2Array()
	for p in pts:
		if clean.size() > 0 and clean[clean.size() - 1].distance_to(p) < 1.2:
			continue
		clean.append(p)
	if clean.size() > 2 and clean[0].distance_to(clean[clean.size() - 1]) < 1.2:
		clean.remove_at(clean.size() - 1)
	if clean.size() < 3:
		return
	if Geometry2D.triangulate_polygon(clean).is_empty():
		clean = Geometry2D.convex_hull(clean)
		if clean.size() > 2 and clean[0].distance_to(clean[clean.size() - 1]) < 1.2:
			clean.remove_at(clean.size() - 1)
		if clean.size() < 3:
			return
	var cols := PackedColorArray()
	for p in clean:
		var k: float = clampf(((p.x - center.x) * 0.6 + (p.y - center.y) * 0.8) / radius, -1.0, 1.0)
		cols.append(lit.lerp(dark, clampf(k * 0.5 + 0.5, 0.0, 1.0)))
	draw_polygon(clean, cols)


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array(pts)
	if pts.size() > 0:
		out.append(pts[0])
	return out


func _head_polygon(c: Vector2, w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 32
	for i in range(n):
		var a := TAU * float(i) / float(n) - PI * 0.5
		var x := cos(a) * w
		var y := sin(a) * h
		if y > 0.0:
			var k: float = y / h
			x *= lerpf(1.0, 0.62, k * k)
			y *= lerpf(1.0, 1.06, k)
		pts.append(c + Vector2(x, y))
	return _wobble(pts, 2.6)
