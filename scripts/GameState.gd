extends Node

signal state_changed

enum Phase {
	TV_NEWS,
	DOOR_KNOCK,
	ROOM_CHECK,
	NIGHT_DONE,
	ENDING_WIN,
	ENDING_LOSE
}

var current_night: int = 1
var max_nights: int = 3
var phase: Phase = Phase.TV_NEWS

# Settings
var music_volume: float = 0.8
var sfx_volume: float = 0.85
var voice_volume: float = 1.0
var mouse_sensitivity: float = 0.0028
var fullscreen: bool = false

# Guest database
var guests: Array[Dictionary] = []
var active_door_guest_index: int = -1
var guests_inside: Array[int] = []  # indices into guests[]
var room_assignments: Dictionary = {}  # room_name -> guest_index

# TV Broadcasts per night
var tv_broadcasts: Dictionary = {
	1: {
		"title": "НОЧЬ 1 — ЭКСТРЕННЫЙ ВЫПУСК",
		"voice": "res://assets/audio/voice/tv_night1.ogg",
		"text": "В городе объявлен комендантский час. Существа, известные как НЕЛЮДИ, стучатся в двери под видом обычных людей.\n\nПРИЗНАК №1:\n• Они почти НЕ МОРГАЮТ, зрачки неестественно расширены.\n• Их кожа ЛЕДЯНАЯ, и они не чувствуют холода.",
		"signs": [
			"Не моргают, взгляд стеклянный",
			"Не чувствуют холода, кожа ледяная"
		]
	},
	2: {
		"title": "НОЧЬ 2 — НОВЫЕ ПРИЗНАКИ",
		"voice": "res://assets/audio/voice/tv_night2.ogg",
		"text": "Вторая ночь карантина. Нелюди научились подражать голосам, но всё ещё ошибаются.\n\nПРИЗНАК №2:\n• Они ПУТАЮТ простые факты о своём доме и прошлом.\n• От них нет пара на холоде, а в тишине слышен скрежет в стенах.",
		"signs": [
			"Путают простые факты (адрес, прошлое)",
			"Нет пара изо рта, странные звуки в комнате"
		]
	},
	3: {
		"title": "НОЧЬ 3 — ПОСЛЕДНЕЕ ПРЕДУПРЕЖДЕНИЕ",
		"voice": "res://assets/audio/voice/tv_night3.ogg",
		"text": "Если до рассвета в вашем доме останется хотя бы один Нелюдь — вы не переживёте эту ночь.\n\nПРИЗНАК №3:\n• Они говорят слишком РОВНО, без настоящего страха.\n• Избегают зеркал и расспрашивают, кто ещё есть в доме.",
		"signs": [
			"Говорят слишком ровно, без страха",
			"Интересуются, кто ещё прячется в комнатах"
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
	_init_guests()
	emit_signal("state_changed")


func _init_guests() -> void:
	guests = [
		{
			"id": "elena",
			"name": "Елена",
			"night": 1,
			"is_human": true,
			"portrait": "res://assets/art/guest_elena.png",
			"intro_voice": "res://assets/audio/voice/elena_intro.ogg",
			"answer_voice": "res://assets/audio/voice/elena_answer.ogg",
			"intro_text": "Пожалуйста, откройте дверь! Я Елена из соседнего подъезда. На улице кто-то бежал за мной, у меня руки трясутся от холода. Умоляю, впустите!",
			"questions": [
				{
					"q": "Где ты живёшь и почему вышла на улицу?",
					"a": "Третий этаж, квартира 12! У меня дома осталась кошка, я побежала в аптеку и свет везде погас. Посмотрите — я моргаю, я вся дрожу, я человек!"
				},
				{
					"q": "Ты чувствуешь холод?",
					"a": "Ещё бы... пальцы почти не гнутся, зуб на зуб не попадает. Пожалуйста, дайте просто согреться!"
				},
				{
					"q": "Посмотри прямо в глазок.",
					"a": "Смотрю! Глаза слезятся от ветра, я постоянно моргаю. Не бросайте меня здесь!"
				}
			],
			"room": "Гостиная",
			"room_inspection": "Елена сидит на краю дивана, кутается в пальто и часто моргает. Ладони тёплые, дыхание прерывистое от страха. Похоже, она действительно человек.",
			"decided": false,
			"admitted": false
		},
		{
			"id": "viktor",
			"name": "Виктор",
			"night": 1,
			"is_human": false,
			"portrait": "res://assets/art/guest_viktor.png",
			"intro_voice": "res://assets/audio/voice/viktor_intro.ogg",
			"answer_voice": "res://assets/audio/voice/viktor_answer.ogg",
			"intro_text": "Добрый вечер, сосед. Открой дверь, мне нужно войти внутрь. На улице темно, а в твоём доме горит свет. Впусти меня сейчас.",
			"questions": [
				{
					"q": "Тебе холодно? Почему ты не моргаешь?",
					"a": "Холодно ли мне? Нет, я не чувствую холода. Зачем моргать, если так лучше видно? Я жил в этом доме... кажется, в квартире ноль."
				},
				{
					"q": "Кто-то гнался за тобой?",
					"a": "Нет. Я просто шёл на свет. Внутри тепло и пахнет людьми. Открой дверь, мы будем друзьями."
				},
				{
					"q": "Что ты видел на улице?",
					"a": "Ничего особенного. Только тени. Они мне не мешают."
				}
			],
			"room": "Кухня",
			"room_inspection": "Виктор стоит в углу кухни неподвижно, глядя прямо на вас. Он НЕ МОРГНУЛ ни разу за минуту. От него тянет могильным холодом, а ногти поцарапали обои.",
			"decided": false,
			"admitted": false
		},
		{
			"id": "grigory",
			"name": "Дядя Гриша",
			"night": 2,
			"is_human": true,
			"portrait": "res://assets/art/guest_grigory.png",
			"intro_voice": "res://assets/audio/voice/grigory_intro.ogg",
			"answer_voice": "res://assets/audio/voice/grigory_intro.ogg",
			"intro_text": "Эй, внучок, это я, дядя Гриша со второго этажа. Колени совсем не держат, на улице жуть творится. Замёрз до костей, дай хоть на кухне посидеть до утра!",
			"questions": [
				{
					"q": "Назови свой номер квартиры и что было вчера?",
					"a": "Квартира семь, сынок! Вчера мы с тобой на лестнице здоровались, ты ещё пакет с хлебом нёс. Ох, руки совсем окоченели..."
				},
				{
					"q": "Почему ты так странно улыбаешься?",
					"a": "Да нервный тик у меня со страху, внучок, зубы стучат. Вон пар изо рта валит, видишь?"
				},
				{
					"q": "Слышал что-нибудь про Нелюдей?",
					"a": "По радио передавали! Говорят, они в глаза не смотрят нормально и не моргают. А я вон слепой почти, щурюсь всё время."
				}
			],
			"room": "Кухня",
			"room_inspection": "Дядя Гриша сидит за кухонным столом, потирает замёрзшие руки и тяжело вздыхает. Обычный перепуганный старик, признаков Нелюдя нет.",
			"decided": false,
			"admitted": false
		},
		{
			"id": "andrey",
			"name": "Андрей",
			"night": 3,
			"is_human": false,
			"portrait": "res://assets/art/guest_andrey.png",
			"intro_voice": "res://assets/audio/voice/andrey_intro.ogg",
			"answer_voice": "res://assets/audio/voice/andrey_intro.ogg",
			"intro_text": "Здравствуй. Я Андрей. Мне сказали, что здесь ещё остались живые. Я не боюсь темноты, но дождь мешает слушать. Впусти меня, я хочу посмотреть, кто ещё у тебя в комнатах.",
			"questions": [
				{
					"q": "Зачем тебе знать, кто у меня в комнатах?",
					"a": "Просто интересно. Чем больше людей в одном доме, тем... уютнее. Ты ведь не один здесь?"
				},
				{
					"q": "Ты замёрз под дождём?",
					"a": "Дождь не имеет значения. Температура тела — это просто цифра. Открой дверь."
				},
				{
					"q": "Ты боишься тех, кто снаружи?",
					"a": "Нет. Снаружи только свои. А вот внутри — тепло."
				}
			],
			"room": "Спальня",
			"room_inspection": "Андрей стоит спиной к зеркалу в спальне, не отражаясь в полумраке. Его голос абсолютно ровный, без дыхания. ЭТО НЕЛЮДЬ!",
			"decided": false,
			"admitted": false
		}
	]


func get_next_undecided_guest_for_night() -> int:
	for i in range(guests.size()):
		if guests[i]["night"] == current_night and not guests[i]["decided"]:
			return i
	return -1


func admit_guest(idx: int) -> void:
	if idx < 0 or idx >= guests.size():
		return
	guests[idx]["decided"] = true
	guests[idx]["admitted"] = true
	if not guests_inside.has(idx):
		guests_inside.append(idx)
	var room_name: String = guests[idx]["room"]
	room_assignments[room_name] = idx
	active_door_guest_index = -1
	_advance_after_door()


func reject_guest(idx: int) -> void:
	if idx < 0 or idx >= guests.size():
		return
	guests[idx]["decided"] = true
	guests[idx]["admitted"] = false
	active_door_guest_index = -1
	_advance_after_door()


func kick_guest_from_room(room_name: String) -> void:
	if room_assignments.has(room_name):
		var idx: int = room_assignments[room_name]
		room_assignments.erase(room_name)
		guests_inside.erase(idx)
		guests[idx]["admitted"] = false
		emit_signal("state_changed")


func _advance_after_door() -> void:
	var nxt := get_next_undecided_guest_for_night()
	if nxt != -1:
		active_door_guest_index = nxt
		phase = Phase.DOOR_KNOCK
	else:
		phase = Phase.ROOM_CHECK
	emit_signal("state_changed")


func finish_night() -> void:
	# Check if any Not-Human is still inside the house!
	for idx in guests_inside:
		if not guests[idx]["is_human"]:
			phase = Phase.ENDING_LOSE
			emit_signal("state_changed")
			return

	if current_night >= max_nights:
		phase = Phase.ENDING_WIN
	else:
		current_night += 1
		phase = Phase.TV_NEWS
	emit_signal("state_changed")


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
		music_volume = cfg.get_value("audio", "music", 0.8)
		sfx_volume = cfg.get_value("audio", "sfx", 0.85)
		voice_volume = cfg.get_value("audio", "voice", 1.0)
		mouse_sensitivity = cfg.get_value("controls", "mouse_sens", 0.0028)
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
		AudioServer.set_bus_volume_db(idx, linear_to_db(max(linear, 0.0001)))
		AudioServer.set_bus_mute(idx, linear <= 0.001)
