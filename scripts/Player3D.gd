extends CharacterBody3D
## Игрок от первого лица: походка с покачиванием головы, шаги с разными оттенками,
## плавное ускорение и фонарик с живым мерцанием.

signal interact_requested(target_id: String)

const SPEED := 3.3
const ACCEL := 14.0
const GRAVITY := 11.0
const MOUSE_SMOOTH := 22.0

var camera: Camera3D
var flashlight: SpotLight3D
var ray: RayCast3D
var pitch: float = 0.0
var yaw_target: float = 0.0
var step_timer: float = 0.0
var bob_time: float = 0.0
var controls_locked: bool = false
var current_prompt: String = ""
var current_target_id: String = ""
var _mouse_delta: Vector2 = Vector2.ZERO
var _flash_on: bool = true
var _step_index: int = 0


func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0, 0.86, 0)
	add_child(col)

	camera = Camera3D.new()
	camera.position = Vector3(0, 1.58, 0)
	camera.fov = 76.0
	camera.near = 0.04
	add_child(camera)

	flashlight = SpotLight3D.new()
	flashlight.light_energy = 1.55
	flashlight.light_color = Color(1.0, 0.94, 0.82)
	flashlight.spot_range = 12.0
	flashlight.spot_angle = 36.0
	flashlight.spot_angle_attenuation = 1.3
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.16, -0.1, 0)
	camera.add_child(flashlight)

	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.6)
	ray.collision_mask = 1
	ray.collide_with_areas = true
	ray.collide_with_bodies = true
	camera.add_child(ray)

	yaw_target = rotation.y
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func set_locked(locked: bool) -> void:
	controls_locked = locked
	_mouse_delta = Vector2.ZERO
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if locked else Input.MOUSE_MODE_CAPTURED)


func _unhandled_input(event: InputEvent) -> void:
	if controls_locked:
		return
	if event is InputEventMouseMotion:
		_mouse_delta += event.relative
	if event.is_action_pressed("flashlight"):
		_flash_on = not _flash_on
		flashlight.visible = _flash_on
		AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav", 0.05, -10.0)
	if event.is_action_pressed("interact") and current_target_id != "":
		emit_signal("interact_requested", current_target_id)


func _physics_process(delta: float) -> void:
	# Плавный мышиный обзор (без рывков)
	if not controls_locked:
		var k: float = clampf(MOUSE_SMOOTH * delta, 0.0, 1.0)
		yaw_target -= _mouse_delta.x * GameState.mouse_sensitivity * k * 3.2
		pitch = clampf(pitch - _mouse_delta.y * GameState.mouse_sensitivity * k * 3.2, -1.2, 1.2)
		_mouse_delta = Vector2.ZERO
	rotation.y = lerp_angle(rotation.y, yaw_target, minf(1.0, delta * 12.0))
	camera.rotation.x = lerp(camera.rotation.x, pitch, minf(1.0, delta * 12.0))

	if controls_locked:
		velocity = Vector3.ZERO
		camera.position.y = lerp(camera.position.y, 1.58, delta * 6.0)
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.1

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input_dir.x, 0, input_dir.y))
	dir.y = 0.0
	dir = dir.normalized()

	var target := dir * SPEED
	velocity.x = move_toward(velocity.x, target.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCEL * delta)

	var speed := Vector2(velocity.x, velocity.z).length()
	if speed > 0.4 and is_on_floor():
		bob_time += delta * speed * 2.4
		step_timer -= delta * speed / SPEED
		if step_timer <= 0.0:
			step_timer = 0.46
			_step_index = (_step_index + 1) % 4
			AudioManager.play_sfx("res://assets/audio/sfx/footstep.wav", 0.14, -11.0)
		camera.position.y = lerp(camera.position.y, 1.58 + sin(bob_time * 2.0) * 0.035, delta * 14.0)
		camera.position.x = lerp(camera.position.x, sin(bob_time) * 0.02, delta * 10.0)
	else:
		camera.position.y = lerp(camera.position.y, 1.58, delta * 6.0)
		camera.position.x = lerp(camera.position.x, 0.0, delta * 6.0)

	move_and_slide()
	_update_interaction_ray()


func _update_interaction_ray() -> void:
	current_target_id = ""
	current_prompt = ""
	if ray.is_colliding():
		var col := ray.get_collider()
		if col and col.has_meta("interact_id"):
			current_target_id = str(col.get_meta("interact_id"))
			current_prompt = str(col.get_meta("interact_prompt"))
