extends CharacterBody3D

signal interact_requested(target_id: String)

const SPEED: float = 3.8
const GRAVITY: float = 9.8

var camera: Camera3D
var flashlight: SpotLight3D
var ray: RayCast3D
var pitch: float = 0.0
var step_timer: float = 0.0
var controls_locked: bool = false
var current_prompt: String = ""
var current_target_id: String = ""


func _ready() -> void:
	# Collision capsule
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0, 0.88, 0)
	add_child(col)

	# First-person camera
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.55, 0)
	camera.fov = 72.0
	add_child(camera)

	# Flashlight
	flashlight = SpotLight3D.new()
	flashlight.light_energy = 2.6
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.spot_range = 14.0
	flashlight.spot_angle = 36.0
	flashlight.shadow_enabled = true
	camera.add_child(flashlight)

	# Interaction raycast
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.8)
	ray.collision_mask = 1
	ray.collide_with_areas = true
	ray.collide_with_bodies = true
	camera.add_child(ray)

	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func set_locked(locked: bool) -> void:
	controls_locked = locked
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if locked else Input.MOUSE_MODE_CAPTURED)


func _unhandled_input(event: InputEvent) -> void:
	if controls_locked:
		return

	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * GameState.mouse_sensitivity)
		pitch = clamp(pitch - event.relative.y * GameState.mouse_sensitivity, -1.25, 1.25)
		camera.rotation.x = pitch

	if event.is_action_pressed("flashlight"):
		flashlight.visible = not flashlight.visible
		AudioManager.play_sfx("res://assets/audio/sfx/ui_click.wav")

	if event.is_action_pressed("interact") and current_target_id != "":
		emit_signal("interact_requested", current_target_id)


func _physics_process(delta: float) -> void:
	if controls_locked:
		velocity = Vector3.ZERO
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	if dir != Vector3.ZERO:
		velocity.x = dir.x * SPEED
		velocity.z = dir.z * SPEED
		step_timer -= delta
		if step_timer <= 0.0:
			step_timer = 0.48
			AudioManager.play_sfx("res://assets/audio/sfx/footstep.wav")
	else:
		velocity.x = move_toward(velocity.x, 0.0, SPEED)
		velocity.z = move_toward(velocity.z, 0.0, SPEED)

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
