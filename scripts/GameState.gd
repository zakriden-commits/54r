extends Node
## Вся логика игры: ночи, гости, проверки, последствия решений.

signal state_changed
signal guest_reacted(guest_index: int, kind: String)
signal night_resolved(result: Dictionary)

enum Phase {
	TV_NEWS,
	DOOR_KNOCK,
	ROOM_CHECK,
	NIGHT_RESULT,
	ENDING_WIN,
	ENDING_LOSE
}

const MAX_NIGHTS := 3
const MAX_DEAD_HUMANS := 1

var current_night: int = 1
var phase: Phase = Phase.TV_NEWS
var night_queue: Array[int] = []
var active_door_guest_index: int = -1
var guests_inside: Array[int] = []
var room_assignments: Dictionary = {}
var dead_humans: int = 0
var last_result: Dictionary = {}
var total_admitted: int = 0

# Settings
var music_volume: float = 0.75
var sfx_volume: float = 0.9
var voice_volume: float = 1.0
var mouse_sensitivity: float = 0.0022
var fullscreen: bool = false

var guests: Array[Dictionary] = []

var tv_broadcasts: Dictionary = {
	1: {
		"title": "НОЧЬ 1 — ЭКСТРЕННЫЙ ВЫПУСК",
		"voice": "res://assets/audio/voice/tv_night1.ogg",
		"line1": "В городе объявлен комендантский час. Существа, которые называют себя НЕЛЮДЯМИ, стучатся в двери и говорят голосами ваших соседей.",
		"line2": "Смотрите в глазок. Слушайте дыхание. Не верьте словам — верьте телу.",
		"signs": [
			"Глаза: не моргают, зрачок во весь глаз",
			"Дыхание: нет пара изо рта, плечи не дрожат"
		]
	},
	2: {
		"title": "НОЧЬ 2 — ОНИ УЧАТСЯ",
		"voice": "res://assets/audio/voice/tv_night2.ogg",
		"line1": "Вторая ночь карантина. Нелюди запомнили имена и адреса. Они отвечают быстро и слишком правильно.",
		"line2": "Задавайте простые вопросы о доме. Настоящий сосед путается, злится, мёрзнет. Нелюдь — никогда.",
		"signs": [
			"Речь: отвечают ровно, без страха и без злости",
			"Не чувствуют холода, кожа как воск"
		]
	},
	3: {
		"title": "НОЧЬ 3 — ПОСЛЕДНЕЕ ПРЕДУПРЕЖДЕНИЕ",
		"voice": "res://assets/audio/voice/tv_night3.ogg",
		"line1": "Если до рассвета в вашем доме останется хотя бы один Нелюдь — вы не проснётесь.",
		"line2": "И ещё: тот, кого вы выгоните в ночь, уже не вернётся. Решайте головой, а не жалостью.",
		"signs": [
			"Интересуются, кто ещё спит в доме",
			"В зеркале не отражаются"
		]
	}
}


func _ready() -> void:
	load_settings()
	reset_game()


func reset_game() -> void:
	current_night = 1
	phase = Phase.TV_NEWS
	active_door_guest_index = -1
	guests_inside.clear()
	room_assignments.clear()
	dead_humans = 0
	total_admitted = 0
	last_result = {}
	_init_guests()
	_start_night()
	emit_signal("state_changed")


func _init_guests() -> void:
	guests = [
		{
			"id": "elena",
			"name": "Елена",
			"night": 1,
			"is_human": true,
			"corrupt": 0.02,
			"fear": 0.85,
			"age_look": 0.0,
			"seed": 12,
			"look": {
				"skin": Color(0.80, 0.66, 0.56),
				"hair": Color(0.20, 0.12, 0.08),
				"coat": Color(0.30, 0.36, 0.33),
				"eye": Color(0.33, 0.43, 0.30),
				"hair_style": "long",
				"face_width": 0.94,
				"mouth_w": 0.95
			},
			"intro_voice": "res://assets/audio/voice/elena_intro.ogg",
			"intro_text": "Пожалуйста, откройте дверь! Я Елена, из двенадцатой квартиры. За мной кто-то бежал от самой остановки, у меня руки трясутся. Умоляю, впустите!",
			"questions": [
				{
					"q": "Где ты живёшь? Почему ты на улице?",
					"player_voice": "res://assets/audio/voice/player_ask_1.ogg",
					"a": "Третий этаж, квартира двенадцать! У меня дома осталась кошка. Я выбежала в аптеку, а потом везде погас свет. Посмотрите — я моргаю, я дрожу, я живая!",
					"voice": "res://assets/audio/voice/elena_answer.ogg"
				},
				{
					"q": "Тебе холодно? Покажи руки.",
					"player_voice": "res://assets/audio/voice/player_ask_2.ogg",
					"a": "Ещё бы... Пальцы почти не гнутся, зуб на зуб не попадает. Посмотрите, я вся дрожу. Пожалуйста, дайте мне просто согреться.",
					"voice": "res://assets/audio/voice/elena_ans2.ogg"
				}
			],
			"room": "Гостиная",
			"room_inspection": "Елена сидит на краю дивана, кутается в пальто и часто-часто моргает. Ладони красные от холода, дыхание сбивается от страха. Она человек.",
			"eyes_tell": "Зрачки сужаются на свету. Веки дрожат, она моргает каждые пару секунд.",
			"breath_tell": "Изо рта идёт пар. Плечи трясутся — от холода и страха.",
			"human_tell": true
		},
		{
			"id": "grigory",
			"name": "Дядя Гриша",
			"night": 2,
			"is_human": true,
			"corrupt": 0.0,
			"fear": 0.55,
			"age_look": 1.0,
			"seed": 31,
			"look": {
				"skin": Color(0.74, 0.60, 0.50),
				"hair": Color(0.55, 0.54, 0.51),
				"coat": Color(0.28, 0.22, 0.16),
				"eye": Color(0.35, 0.35, 0.31),
				"hair_style": "short",
				"beard": true,
				"face_width": 1.05,
				"mouth_w": 1.0
			},
			"intro_voice": "res://assets/audio/voice/grigory_intro.ogg",
			"intro_text": "Эй, внучок, это я, дядя Гриша со второго этажа. Колени совсем не держат, на улице жуть творится. Замёрз до костей, дай хоть на кухне посидеть до утра!",
			"questions": [
				{
					"q": "Где ты живёшь? Почему ты на улице?",
					"player_voice": "res://assets/audio/voice/player_ask_1.ogg",
					"a": "Квартира семь, сынок! Второй этаж, прямо над тобой. Вчера мы с тобой на лестнице здоровались, ты ещё пакет с хлебом нёс.",
					"voice": "res://assets/audio/voice/grigory_ans1.ogg"
				},
				{
					"q": "Тебе холодно? Покажи руки.",
					"player_voice": "res://assets/audio/voice/player_ask_2.ogg",
					"a": "Ох, руки совсем окоченели, внучок. Вон пар изо рта валит, видишь? Зубы стучат, только это не от страха, это от холода.",
					"voice": "res://assets/audio/voice/grigory_ans2.ogg"
				}
			],
			"room": "Кухня",
			"room_inspection": "Дядя Гриша сидит за кухонным столом, дует на замёрзшие пальцы и тяжело вздыхает. Обычный перепуганный старик, признаков Нелюдя нет.",
			"eyes_tell": "Глаза слезятся от ветра, он щурится и часто промаргивается.",
			"breath_tell": "Пар изо рта густой, как из чайника. Колени заметно дрожат.",
			"human_tell": true
		},
		{
			"id": "viktor",
			"name": "Виктор",
			"night": 2,
			"is_human": false,
			"corrupt": 0.95,
			"fear": 0.0,
			"age_look": 0.25,
			"seed": 47,
			"look": {
				"skin": Color(0.70, 0.68, 0.63),
				"hair": Color(0.09, 0.09, 0.10),
				"coat": Color(0.16, 0.18, 0.22),
				"eye": Color(0.62, 0.60, 0.52),
				"hair_style": "short",
				"face_width": 1.08,
				"mouth_w": 1.12
			},
			"intro_voice": "res://assets/audio/voice/viktor_intro.ogg",
			"intro_text": "Добрый вечер, сосед. Открой дверь, мне нужно войти внутрь. На улице темно, а в твоём доме горит свет. Впусти меня сейчас.",
			"questions": [
				{
					"q": "Где ты живёшь? Почему ты на улице?",
					"player_voice": "res://assets/audio/voice/player_ask_1.ogg",
					"a": "Я жил в этом доме. Кажется, в квартире ноль. Дверь была открыта, и я просто вошёл. Теперь вот стою у твоей.",
					"voice": "res://assets/audio/voice/viktor_ans1.ogg"
				},
				{
					"q": "Тебе холодно? Покажи руки.",
					"player_voice": "res://assets/audio/voice/player_ask_2.ogg",
					"a": "Холодно ли мне? Нет, я не чувствую холода. Зачем моргать, если так лучше видно? Открой дверь, мы будем друзьями.",
					"voice": "res://assets/audio/voice/viktor_answer.ogg"
				}
			],
			"room": "Спальня",
			"room_inspection": "Виктор стоит в углу спальни неподвижно и смотрит прямо на вас. За всю минуту он не моргнул ни разу. От него тянет могильным холодом, а ногти поцарапали обои.",
			"eyes_tell": "Зрачок во весь глаз. Он не моргает вообще — веки не двигаются, даже когда вы светите фонариком.",
			"breath_tell": "Пара изо рта нет. Грудная клетка не поднимается. Стоит абсолютно неподвижно.",
			"human_tell": false
		},
		{
			"id": "andrey",
			"name": "Андрей",
			"night": 3,
			"is_human": false,
			"corrupt": 1.0,
			"fear": 0.0,
			"age_look": 0.0,
			"seed": 88,
			"look": {
				"skin": Color(0.66, 0.64, 0.62),
				"hair": Color(0.08, 0.08, 0.09),
				"coat": Color(0.10, 0.10, 0.12),
				"eye": Color(0.70, 0.72, 0.66),
				"hair_style": "short",
				"hood": true,
				"face_width": 0.98,
				"mouth_w": 1.05
			},
			"intro_voice": "res://assets/audio/voice/andrey_intro.ogg",
			"intro_text": "Здравствуй. Я Андрей. Мне сказали, что здесь ещё остались живые. Я не боюсь темноты, но дождь мешает слушать. Впусти меня, я хочу посмотреть, кто ещё у тебя в комнатах.",
			"questions": [
				{
					"q": "Где ты живёшь? Почему ты на улице?",
					"player_voice": "res://assets/audio/voice/player_ask_1.ogg",
					"a": "Зачем мне знать, кто у тебя в доме? Чем больше людей в одном доме, тем... уютнее. Ты ведь не один здесь?",
					"voice": "res://assets/audio/voice/andrey_ans1.ogg"
				},
				{
					"q": "Тебе холодно? Покажи руки.",
					"player_voice": "res://assets/audio/voice/player_ask_2.ogg",
					"a": "Дождь не имеет значения. Температура тела — это просто цифра. Открой дверь, и я войду.",
					"voice": "res://assets/audio/voice/andrey_ans2.ogg"
				}
			],
			"room": "Спальня",
			"room_inspection": "Андрей стоит спиной к зеркалу и не отражается в нём. Его голос абсолютно ровный, без дыхания. Это Нелюдь.",
			"eyes_tell": "Зрачки не реагируют на свет. В зеркале напротив — пусто.",
			"breath_tell": "Он не дышит. И не дрожит. И улыбается слишком широко.",
			"human_tell": false
		}
	]


# ------------------------------------------------------------------ ночь

func _start_night() -> void:
	night_queue.clear()
	for i in range(guests.size()):
		if int(guests[i]["night"]) == current_night:
			guests[i]["decided"] = false
			guests[i]["admitted"] = false
			night_queue.append(i)
	phase = Phase.TV_NEWS
	active_door_guest_index = -1


func start_next_guest() -> void:
	if night_queue.is_empty():
		phase = Phase.ROOM_CHECK
		emit_signal("state_changed")
		return
	active_door_guest_index = night_queue.pop_front()
	phase = Phase.DOOR_KNOCK
	emit_signal("state_changed")


func door_guest() -> Dictionary:
	if active_door_guest_index < 0:
		return {}
	return guests[active_door_guest_index]


func admit_guest(idx: int) -> void:
	if idx < 0:
		return
	guests[idx]["decided"] = true
	guests[idx]["admitted"] = true
	total_admitted += 1
	if not guests_inside.has(idx):
		guests_inside.append(idx)
	room_assignments[guests[idx]["room"]] = idx
	active_door_guest_index = -1
	emit_signal("state_changed")


func reject_guest(idx: int) -> void:
	if idx < 0:
		return
	guests[idx]["decided"] = true
	guests[idx]["admitted"] = false
	if guests[idx]["is_human"]:
		dead_humans += 1
	active_door_guest_index = -1
	emit_signal("state_changed")


func kick_guest_from_room(room_name: String) -> void:
	if not room_assignments.has(room_name):
		return
	var idx: int = room_assignments[room_name]
	room_assignments.erase(room_name)
	guests_inside.erase(idx)
	guests[idx]["admitted"] = false
	if guests[idx]["is_human"]:
		dead_humans += 1
	emit_signal("state_changed")


func humans_inside() -> Array[int]:
	var out: Array[int] = []
	for i in guests_inside:
		if guests[i]["is_human"]:
			out.append(i)
	return out


func not_humans_inside() -> Array[int]:
	var out: Array[int] = []
	for i in guests_inside:
		if not guests[i]["is_human"]:
			out.append(i)
	return out


func finish_night() -> Dictionary:
	var monsters := not_humans_inside()
	var result := {"win": true, "title": "", "text": "", "kind": "dawn"}

	if not monsters.is_empty():
		var m: Dictionary = guests[monsters[0]]
		result = {
			"win": false,
			"kind": "death",
			"title": "ОНО БЫЛО В ДОМЕ",
			"text": "%s остался внутри. В три часа ночи дверь спальни тихо скрипнула — и вы услышали, как кто-то очень медленно вдохнул." % m["name"]
		}
		last_result = result
		phase = Phase.ENDING_LOSE
		AudioManager.play_voice("res://assets/audio/voice/ending_lose.ogg")
		emit_signal("state_changed")
		return result

	if dead_humans >= MAX_DEAD_HUMANS:
		result = {
			"win": false,
			"kind": "guilt",
			"title": "ВЫ ВЫЖИЛИ. НО НЕ ОНИ",
			"text": "К утру вы нашли на лестнице застывшее тело. Это был настоящий человек. Вы выгнали его в ночь, где охотятся Нелюди."
		}
		last_result = result
		phase = Phase.ENDING_LOSE
		AudioManager.play_voice("res://assets/audio/voice/ending_lose.ogg")
		emit_signal("state_changed")
		return result

	if current_night >= MAX_NIGHTS:
		result = {
			"win": true,
			"kind": "win",
			"title": "РАССВЕТ",
			"text": "Вы пережили три ночи. В доме остались только люди. Дверь больше никто не трогал."
		}
		last_result = result
		phase = Phase.ENDING_WIN
		AudioManager.play_voice("res://assets/audio/voice/ending_win.ogg")
		emit_signal("state_changed")
		return result

	result = {
		"win": true,
		"kind": "dawn",
		"title": "НОЧЬ %d ПЕРЕЖИТА" % current_night,
		"text": "Дом затих. На улице сереет. Осталось совсем немного до рассвета."
	}
	last_result = result
	phase = Phase.NIGHT_RESULT
	emit_signal("night_resolved", result)
	emit_signal("state_changed")
	return result


func go_to_next_night() -> void:
	if current_night >= MAX_NIGHTS:
		return
	current_night += 1
	guests_inside.clear()
	room_assignments.clear()
	_start_night()
	emit_signal("state_changed")


func tv_seen_this_night() -> bool:
	return bool(tv_broadcasts.get(current_night, {}).get("seen", false))


func mark_tv_seen() -> void:
	if tv_broadcasts.has(current_night):
		tv_broadcasts[current_night]["seen"] = true


# ------------------------------------------------------------------ настройки

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "voice", voice_volume)
	cfg.set_value("controls", "mouse_sens", mouse_sensitivity)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.save("user://settings.cfg")
	apply_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		music_volume = cfg.get_value("audio", "music", 0.75)
		sfx_volume = cfg.get_value("audio", "sfx", 0.9)
		voice_volume = cfg.get_value("audio", "voice", 1.0)
		mouse_sensitivity = cfg.get_value("controls", "mouse_sens", 0.0022)
		fullscreen = cfg.get_value("video", "fullscreen", false)
	apply_settings()


func apply_settings() -> void:
	_set_bus_vol("Music", music_volume)
	_set_bus_vol("SFX", sfx_volume)
	_set_bus_vol("Voice", voice_volume)
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _set_bus_vol(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(idx, linear <= 0.001)
