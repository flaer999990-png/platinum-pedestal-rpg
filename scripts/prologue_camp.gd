extends "res://scripts/prologue_exploration.gd"

func _ready() -> void:
	DisplayServer.window_set_title("Платиновый пьедестал - Брошенный лагерь")
	super._ready()
	$Points/Diary.visible = not state.has_diary
	$Points/Backpack.visible = not state.has_backpack
	$Points/SleepingBag.visible = not state.sleeping_bag_taken
	if not state.flags.get("woke", false):
		state.flags.woke = true
		hud.show_message("Пробуждение", "Холод пробирает даже сквозь лежанку. Я открываю глаза. Надо мной каменный свод.\n\nДве разорванные палатки. Чужие вещи. Кто-то лежит без движения.\n\nКак я здесь оказался?", "Подняться")

func interact_nearest() -> void:
	if nearest == null or not nearest.visible or hud.panel.visible:
		return
	state.inspect(nearest.point_id)
	hud.refresh(state)
	match nearest.point_id:
		"diary":
			hud.show_message("Мой дневник", "На обложке знакомые потёртости. Это мой дневник.\n\nНесколько страниц вырваны почти под корень. Почему? Что было записано на них?", "Забрать дневник", _take_diary, "Пока оставить")
		"backpack":
			hud.show_message("Рюкзак авантюриста", "Кожа потёрта, но ремни и застёжки целы. Без него найденные вещи не унести.\n\nВзять рюкзак?", "Взять рюкзак", _take_backpack, "Оставить")
		"body":
			if state.body_looted:
				hud.show_message("Погибший искатель", "Он мёртв. Я уже забрал всё, что могло пригодиться.")
			elif not state.has_backpack:
				hud.show_message("Погибший искатель", "Он не дышит. Среди его вещей осталось немного полезного.\n\nСначала стоит найти, куда это сложить.")
			else:
				hud.show_message("Погибший искатель", "Он не дышит. Среди его вещей осталось то, что ещё может пригодиться.\n\n" + state.body_loot_text(), "Забрать вещи", _loot_body, "Оставить")
		"sleeping_bag":
			if state.has_backpack:
				hud.show_message("Спальник искателя", "Плотная ткань, ещё пригодный для ночлега. В пещере такая вещь может спасти от холода.\n\nМожно свернуть его и сложить в рюкзак.", "Сложить в рюкзак", _take_sleeping_bag, "Оставить")
			else:
				hud.show_message("Спальник искателя", "Он ещё пригоден для ночлега. Стоит забрать его, когда будет рюкзак.")
		"exit":
			if state.camp_complete():
				hud.show_message("Вход в брошенную штольню", "Пещера сужается. Дальше тянется тёмный туннель брошенной штольни.", "Войти в штольню", _leave_camp, "Остаться")
			else:
				hud.show_message("Выход из лагеря", "Сначала нужно осмотреть все точки лагеря и забрать дневник.\n\n" + state.mission_text())

func _leave_camp() -> void:
	if state.camp_complete(): request_transition($Points/Exit)

func _take_diary() -> void:
	if state.take_diary():
		$Points/Diary.hide()
		hud.refresh(state)
		hud.show_journal()

func _take_backpack() -> void:
	if state.take_backpack():
		$Points/Backpack.hide()
		hud.refresh(state)
		hud.show_toast("Рюкзак взят. [I] - открыть инвентарь.")

func _loot_body() -> void:
	if state.loot_body():
		hud.show_toast("Найденные вещи сложены в рюкзак.")

func _take_sleeping_bag() -> void:
	if state.take_sleeping_bag():
		$Points/SleepingBag.hide()
		hud.show_toast("Спальник сложен в рюкзак.")


