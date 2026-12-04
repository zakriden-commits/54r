extends Node
## Автотест: прогоняет все игровые оверлеи в headless-режиме,
## чтобы поймать ошибки скриптов без ручного запуска.

var house: Node
var t: int = 0
var step: int = 0


func _ready() -> void:
	print("SELFTEST: boot")
	var packed: PackedScene = load("res://scenes/House3D.tscn")
	house = packed.instantiate()
	add_child(house)
	print("SELFTEST: house ready")
	for mi in house.find_children("*", "MeshInstance3D", true, false):
		var nn := mi as MeshInstance3D
		if nn == null or nn.mesh == null:
			continue
		var a: AABB = nn.global_transform * nn.get_aabb()
		if a.size.y < 0.5 and a.size.x * a.size.z > 6.0 and a.get_center().y < 1.2:
			print("BIGFLAT ", nn.name, " aabb=", a)


func _process(_delta: float) -> void:
	t += 1

	match step:
		0:
			if t > 10:
				print("SELFTEST: open TV")
				house._open_tv()
				step = 1
		1:
			if t > 50:
				print("SELFTEST: close TV")
				house._close_tv()
				step = 2
		2:
			if t > 70:
				print("SELFTEST: phase=", GameState.phase, " guest=", GameState.active_door_guest_index)
				house._open_door()
				step = 3
		3:
			if t > 100:
				print("SELFTEST: ask q1")
				house._ask_question(0)
				step = 4
		4:
			if t > 130:
				print("SELFTEST: inspect eyes")
				house._inspect_door("eyes")
				step = 5
		5:
			if t > 150:
				print("SELFTEST: inspect breath")
				house._inspect_door("breath")
				step = 6
		6:
			if t > 175:
				print("SELFTEST: admit guest")
				house._decide_door(true)
				step = 7
		7:
			if t > 320:
				print("SELFTEST: phase after door=", GameState.phase, " rooms=", GameState.room_assignments)
				if GameState.room_assignments.has("Гостиная"):
					house._open_room_inspection("Гостиная")
				step = 8
		8:
			if t > 350:
				print("SELFTEST: room inspect done, leave in house")
				house.inspect_overlay.visible = false
				house.player.set_locked(false)
				step = 9
		9:
			if t > 370:
				print("SELFTEST: finish night")
				house._finish_night()
				step = 10
		10:
			if t > 400:
				print("SELFTEST: result overlay visible=", house.result_overlay.visible, " phase=", GameState.phase)
				house.result_overlay.visible = false
				house.player.set_locked(false)
				GameState.go_to_next_night()
				step = 11
		11:
			if t > 430:
				print("SELFTEST: night 2 phase=", GameState.phase)
				house._open_tv()
				step = 12
		12:
			if t > 460:
				house._close_tv()
				step = 13
		13:
			if t > 490:
				house._open_door()
				step = 14
		14:
			if t > 520:
				print("SELFTEST: reject night2 guest")
				house._decide_door(false)
				step = 15
		15:
			if t > 650:
				print("SELFTEST: ending win")
				GameState.last_result = {"title": "TEST", "text": "test text"}
				house._show_ending(true)
				step = 16
		16:
			if t > 690:
				GameState.last_result = {"title": "TEST2", "text": "test text 2"}
				house._show_ending(false)
				step = 17
		17:
			if t > 710:
				var inst = house._load_glb_file("res://assets/models/Chair_1.glb")
				print("SELFTEST: runtime glb loaded=", inst != null)
				if inst != null:
					inst.free()
				step = 18
		18:
			if t > 745:
				print("SELFTEST: OK")
				get_tree().quit()

	if t > 900:
		print("SELFTEST: TIMEOUT")
		get_tree().quit()
