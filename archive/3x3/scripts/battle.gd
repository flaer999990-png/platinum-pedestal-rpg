extends Control

const CARD = preload("res://scenes/combatant_card.tscn")
const ACTION_BUTTON = preload("res://scenes/action_button.tscn")
const HEROES = [preload("res://data/units/hero.tres"), preload("res://data/units/illyria.tres"), preload("res://data/units/support.tres")]
const ENCOUNTERS = [preload("res://data/encounters/patrol.tres"), preload("res://data/encounters/large.tres"), preload("res://data/encounters/boss.tres")]
const KEYS = ["attack", "pierce2", "pierce3", "heal", "buff", "move", "item0", "item1", "item2"]
const ITEM_IDS = ["", "potion", "bandage", "tonic"]
const HELP = {
	"attack": "1 ОД. Урон 100% силы бойца. С любой позиции, только по фронту. Из тыла сначала E - пригибание.",
	"pierce2": "2 ОД. Урон 90% силы бойца по позициям 1 и 2 (100% / 50%). Выберите переднего врага.",
	"pierce3": "3 ОД. Урон 80% силы бойца по всему строю (100% / 50% / 25%). Выберите переднего врага.",
	"heal": "1 ОД. Лечение 22 HP до множителя тайминга. Любой союзник, без пригибания. Пробел - эффективность.",
	"buff": "1 ОД. Урон +30% на 2 личных хода цели. Пробел масштабирует силу и длительность; длительность округляется вверх. Новый баф заменяет старый.",
	"move": "1 ОД. Выберите соседнего союзника для обмена. Активный боец продолжает ход, очередь остальных пересчитывается.",
}
var bot_checks: Array = []
var bot_mode: bool = false
var model: CombatModel
var selected: String = ""
var busy: bool = false
var preparing: bool = true
var selected_target: Combatant
var displayed_hero: Combatant
var loadout_controls: Array = []
var action_buttons: Array[Button] = []
@onready var layout = $TopBar/Margin/Header
@onready var setup_panel = $Setup/Margin/Content
@onready var combat_panel = $Combat
@onready var timing = $Combat/Timing
@onready var hud = $Combat/HUD/Margin/Body

func _ready() -> void:
	get_window().title = "Платиновый пьедестал - пещерный бой"
	for encounter in ENCOUNTERS:
		setup_panel.get_node("Encounter").add_item(encounter.display_name)
	setup_panel.get_node("Encounter").item_selected.connect(_encounter_changed)
	setup_panel.get_node("Start").pressed.connect(start_battle)
	setup_panel.get_node("Heading/Formation").pressed.connect(open_formation_battle)
	layout.get_node("Restart").pressed.connect(show_preparation)
	_encounter_changed(0)
	for hero in HEROES:
		var label = Label.new()
		label.text = "%s\n%d HP / %d урона" % [hero.display_name, hero.health, hero.damage]
		setup_panel.get_node("Loadouts").add_child(label)
		var row = []
		for slot in range(3):
			var option = OptionButton.new()
			option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			option.focus_mode = Control.FOCUS_NONE
			option.add_item("Пусто")
			for id in ITEM_IDS.slice(1):
				option.add_item(CombatModel.ITEMS[id].name)
			option.select(slot + 1)
			setup_panel.get_node("Loadouts").add_child(option)
			row.append(option)
		loadout_controls.append(row)
	for index in range(9):
		var button = ACTION_BUTTON.instantiate()
		if index < 6:
			hud.get_node("Actions/Abilities").add_child(button)
		else:
			hud.get_node("Actions/Items").add_child(button)
			button.custom_minimum_size = Vector2(70, 70)
		action_buttons.append(button)
		button.pressed.connect(select_action.bind(KEYS[index]))
	var item_hint = Label.new()
	item_hint.text = "ЛИЧНЫЕ ПРЕДМЕТЫ\nСебе или соседу\nБез тайминга"
	item_hint.add_theme_font_size_override("font_size", 11)
	item_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.get_node("Actions/Items").add_child(item_hint)
	var end_button: Button = hud.get_node("Target/EndTurn")
	end_button.pressed.connect(end_turn)
	action_buttons.append(end_button)
	if "--smoke" in OS.get_cmdline_user_args():
		call_deferred("_smoke_test")
	if "--visual-bot" in OS.get_cmdline_user_args():
		call_deferred("_start_visual_bot")

func open_formation_battle() -> void:
	get_tree().change_scene_to_file("res://scenes/formation_battle.tscn")

func _encounter_changed(index: int) -> void:
	setup_panel.get_node("Description").text = ENCOUNTERS[index].description

func show_preparation() -> void:
	if busy:
		return
	preparing = true
	selected = ""
	$Setup.show()
	$SetupDim.show()
	combat_panel.hide()
	layout.get_node("Turn").text = "ПОДГОТОВКА"
	layout.get_node("Restart").disabled = false

func start_battle() -> void:
	if busy:
		return
	var loadouts = []
	for row in loadout_controls:
		var slots = []
		for option in row:
			slots.append(ITEM_IDS[option.selected])
		loadouts.append(slots)
	model = CombatModel.new()
	model.setup(HEROES, ENCOUNTERS[setup_panel.get_node("Encounter").selected].enemies, loadouts)
	preparing = false
	selected = ""
	selected_target = model.teams[1][0]
	displayed_hero = model.active
	$Setup.hide()
	$SetupDim.hide()
	combat_panel.show()
	timing.idle("Выберите действие и цель.")
	refresh()

func refresh() -> void:
	if preparing:
		return
	layout.get_node("Restart").disabled = busy
	if model.winner != -1:
		layout.get_node("Turn").text = "ПОБЕДА" if model.winner == 0 else "ПОРАЖЕНИЕ"
	else:
		layout.get_node("Turn").text = "%s   |   РАУНД %d" % ["ВАШ ХОД" if model.side == 0 else "ХОД ВРАГОВ", model.round_number]
	for team in range(2):
		var container = combat_panel.get_node("Board/Players" if team == 0 else "Board/Enemies")
		var units = model.teams[team].duplicate()
		if team == 0:
			units.reverse()
		var existing = container.get_children().filter(func(node): return node.has_method("show_unit"))
		var reuse = existing.size() == units.size()
		if reuse:
			for index in range(units.size()):
				reuse = reuse and existing[index].combatant == units[index]
		if not reuse:
			for child in container.get_children():
				container.remove_child(child)
				child.queue_free()
		var occupied = 0
		for unit in units:
			occupied += unit.definition.size
		if not reuse and team == 0:
			add_empty_slots(container, 3 - occupied)
		for index in range(units.size()):
			var unit = units[index]
			var card = existing[index] if reuse else CARD.instantiate()
			if not reuse:
				container.add_child(card)
				card.pressed.connect(target_clicked.bind(unit))
				card.mouse_entered.connect(inspect_target.bind(unit))
			var error = model.target_error(selected, unit) if not selected.is_empty() and not busy else ""
			card.show_unit(unit, model.position(unit), unit == model.active, not selected.is_empty() and not busy and error.is_empty(), error)
		if not reuse and team == 1:
			add_empty_slots(container, 3 - occupied)
	if model.side == 0 and model.active != null:
		displayed_hero = model.active
	elif model.side == 1 and not model.teams[0].is_empty():
		displayed_hero = model.teams[0][0]
	elif displayed_hero == null or displayed_hero.hp <= 0:
		displayed_hero = model.teams[0][0] if not model.teams[0].is_empty() else null
	_update_hero()
	_update_target()
	_refresh_coverage()
	var can_act = not busy and model.winner == -1 and model.side == 0
	for index in range(9):
		var key = KEYS[index]
		var icon_key = key
		var data: Dictionary = CombatModel.ACTIONS.get(key, {})
		if index >= 6:
			icon_key = displayed_hero.items[index - 6] if displayed_hero != null else ""
			data = CombatModel.ITEMS.get(icon_key, {}).duplicate()
			if not data.is_empty():
				data["cost"] = 1
		var enabled = can_act and not data.is_empty() and model.active != null and model.active.ap >= data.get("cost", 0)
		var help = HELP.get(key, "1 ОД. Одно применение. Без тайминга и пригибания. Только на себя или соседа.")
		action_buttons[index].configure(index + 1, icon_key, data, enabled, selected == key, help)
	action_buttons[9].disabled = not can_act
	combat_panel.get_node("Journal/Margin/Content/Log").text = "\n".join(model.messages)
	if model.winner != -1:
		selected = ""
		timing.idle("Бой окончен.")
		combat_panel.get_node("TargetHint").text = "Бой окончен. Подготовка / перезапуск - выбрать столкновение и начать снова."
	elif not busy and selected.is_empty():
		combat_panel.get_node("TargetHint").text = "Выберите действие 1-9 и цель на поле. Наведите мышь на кнопку или бойца, чтобы увидеть подробности."

func _update_hero() -> void:
	if displayed_hero == null:
		hud.get_node("Hero/Stats/Name").text = "Отряд погиб"
		hud.get_node("Hero/Portrait").texture = null
		hud.get_node("Hero/Stats/Health").value = 0
		hud.get_node("Hero/Stats/HealthText").text = "0 HP"
		hud.get_node("Hero/Stats/Position").text = "БОЙ ОКОНЧЕН"
		hud.get_node("Hero/Stats/AP").text = "◇◇◇  0/3"
		hud.get_node("Hero/Stats/Effect").text = ""
		return
	var unit = displayed_hero
	hud.get_node("Hero/Portrait").texture = BattleArt.portrait(unit.definition.id)
	hud.get_node("Hero/Stats/Name").text = unit.definition.display_name
	hud.get_node("Hero/Stats/Position").text = "ПОЗИЦИЯ %d   /   %s" % [model.position(unit) + 1, "ХОДИТ" if unit == model.active else ("ЗАЩИТА" if model.side == 1 else "ОЖИДАЕТ")]
	hud.get_node("Hero/Stats/Health").max_value = unit.definition.health
	hud.get_node("Hero/Stats/Health").value = unit.hp
	hud.get_node("Hero/Stats/HealthText").text = "%d / %d HP" % [unit.hp, unit.definition.health]
	hud.get_node("Hero/Stats/AP").text = "◆".repeat(unit.ap) + "◇".repeat(unit.definition.actions - unit.ap) + "  %d/%d" % [unit.ap, unit.definition.actions]
	var effect = "Урон %d   |   ОД %d" % [unit.definition.damage, unit.ap]
	if unit.buff_turns > 0:
		effect += "\nУсиление +%d%% / %d х." % [roundi(unit.buff * 100), unit.buff_turns]
	hud.get_node("Hero/Stats/Effect").text = effect

func inspect_target(unit: Combatant) -> void:
	selected_target = unit
	_update_target()
	_refresh_coverage()

func _refresh_coverage() -> void:
	var slots = []
	if model != null and not selected.is_empty() and not busy and selected_target != null:
		var data = model.action_data(selected)
		if data.get("kind") == "attack" and model.target_error(selected, selected_target).is_empty():
			for slot in range(data.width):
				slots.append(slot)
	for card in combat_panel.get_node("Board/Enemies").get_children():
		if card.has_method("set_coverage"):
			card.set_coverage(slots)

func _card(unit: Combatant):
	var container = combat_panel.get_node("Board/Players" if unit.team == 0 else "Board/Enemies")
	for card in container.get_children():
		if card.get("combatant") == unit:
			return card
	return null

func _windup(unit: Combatant, duck: bool = false) -> void:
	var card = _card(unit)
	if card != null:
		var tween = create_tween().set_parallel(true)
		if duck:
			tween.tween_property(card, "pose_scale", Vector2(1.04, 0.7), 0.20)
		else:
			tween.tween_property(card, "animation_offset", Vector2(18 if unit.team == 0 else -18, 0), 0.20)
			tween.tween_property(card, "flash", 0.6, 0.20)
	await get_tree().create_timer(0.20).timeout

func _check(kind: String, title: String) -> Dictionary:
	var start = Time.get_ticks_usec()
	var result = await timing.begin(kind, title)
	combat_panel.get_node("TargetHint").text = "%s: %s" % [title, CombatModel.GRADES[result.grade]]
	if bot_mode:
		bot_checks.append({"kind": kind, "grade": result.grade, "key": result.kind, "response_seconds": (Time.get_ticks_usec() - start) / 1000000.0, "title": title})
	var remaining = 0.60 - (Time.get_ticks_usec() - start) / 1000000.0
	if remaining > 0:
		await get_tree().create_timer(remaining).timeout
	timing.hide()
	return result

func _recover() -> void:
	for team in ["Players", "Enemies"]:
		for card in combat_panel.get_node("Board/" + team).get_children():
			if card.has_method("show_unit"):
				var tween = create_tween().set_parallel(true)
				tween.tween_property(card, "animation_offset", Vector2.ZERO, 0.25)
				tween.tween_property(card, "pose_scale", Vector2.ONE, 0.25)
				tween.tween_property(card, "flash", 0.0, 0.25)
	await get_tree().create_timer(0.25).timeout


func _update_target() -> void:
	if selected_target == null or model.position(selected_target) < 0:
		selected_target = model.teams[1][0] if not model.teams[1].is_empty() else null
	if selected_target == null:
		hud.get_node("Target/Name").text = "Противники повержены"
		hud.get_node("Target/Health").value = 0
		hud.get_node("Target/Info").text = ""
		return
	var unit = selected_target
	hud.get_node("Target/Name").text = unit.definition.display_name
	hud.get_node("Target/Health").max_value = unit.definition.health
	hud.get_node("Target/Health").value = unit.hp
	hud.get_node("Target/Info").text = "%d / %d HP   |   Позиции %d-%d\nБазовый урон %d   /   ОД %d" % [unit.hp, unit.definition.health, model.position(unit) + 1, model.position(unit) + unit.definition.size, unit.definition.damage, unit.ap]

func add_empty_slots(container: Control, count: int) -> void:
	for index in range(count):
		var spacer = Control.new()
		spacer.custom_minimum_size = Vector2(188, 0)
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		container.add_child(spacer)

func select_action(key: String) -> void:
	if preparing or busy or model.winner != -1 or model.side != 0:
		return
	var data = model.action_data(key)
	if data.is_empty() or model.active.ap < data.cost:
		combat_panel.get_node("TargetHint").text = "Ячейка пуста или недостаточно ОД."
		return
	selected = key
	refresh()
	combat_panel.get_node("TargetHint").text = "ЦЕЛЬ: " + HELP.get(key, "Предмет: выберите себя или непосредственного соседа. Без тайминга. Esc - отмена.")

func target_clicked(target: Combatant) -> void:
	if preparing or busy or selected.is_empty():
		return
	inspect_target(target)
	var error = model.target_error(selected, target)
	if not error.is_empty():
		combat_panel.get_node("TargetHint").text = error + " ОД не потрачены."
		return
	busy = true
	model.begin_action(selected, target)
	selected = ""
	var actor: Combatant = model.pending.actor
	var data: Dictionary = model.pending.data
	refresh()
	combat_panel.get_node("TargetHint").text = "%s: %s. Действие оплачено." % [actor.definition.display_name, data.name]
	if data.kind == "attack" and model.position(actor) > 0:
		var grades = []
		for ally in model.duck_targets():
			await _windup(ally, true)
			var duck = await _check("duck", "E - пригибается " + ally.definition.display_name)
			grades.append(duck.grade)
		if not model.resolve_individual_ducks(grades):
			refresh()
			await _recover()
			busy = false
			refresh()
			continue_battle()
			return
	if data.kind in ["attack", "heal", "buff"]:
		await _windup(actor)
		var result = await _check("attack", "Пробел - %s" % data.name)
		model.resolve_action(result.grade)
		refresh()
	else:
		model.resolve_action()
	await _recover()
	busy = false
	refresh()
	continue_battle()

func end_turn() -> void:
	if preparing or busy or model.winner != -1 or model.side != 0:
		return
	selected = ""
	model.finish_turn()
	refresh()
	continue_battle()

func continue_battle() -> void:
	if model.winner != -1:
		return
	if model.side == 1:
		enemy_sequence()
	else:
		timing.idle("Ваш ход. Выберите действие и допустимую цель.")

func enemy_sequence() -> void:
	if busy:
		return
	busy = true
	selected = ""
	while model.side == 1 and model.winner == -1:
		selected_target = model.active
		refresh()
		var attacker: Combatant = model.active
		combat_panel.get_node("TargetHint").text = "%s атакует позиции 1-%d. Одна общая защита. Без нажатия - полный урон." % [attacker.definition.display_name, attacker.definition.attack_width]
		await _windup(attacker)
		var result = await _check("defense", "%s: Q - парирование / E - уклонение" % attacker.definition.display_name)
		model.resolve_enemy(result.kind, result.grade)
		refresh()
		await _recover()
	busy = false
	refresh()
	if model.winner == -1:
		timing.idle("Ваш ход. Выберите действие и допустимую цель.")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or preparing or busy:
		return
	var code = event.physical_keycode
	if code >= KEY_1 and code <= KEY_9:
		select_action(KEYS[code - KEY_1])
	elif code == KEY_TAB:
		end_turn()
	elif code == KEY_ESCAPE:
		selected = ""
		refresh()
	get_viewport().set_input_as_handled()

func _smoke_test() -> void:
	start_battle()
	select_action("attack")
	var actor = model.active
	target_clicked(model.teams[1][0])
	await get_tree().create_timer(0.30).timeout
	var press = InputEventKey.new()
	press.physical_keycode = KEY_SPACE
	press.pressed = true
	Input.parse_input_event(press)
	await get_tree().create_timer(0.05).timeout
	press = InputEventKey.new()
	press.physical_keycode = KEY_SPACE
	press.pressed = false
	Input.parse_input_event(press)
	await get_tree().create_timer(0.9).timeout
	assert(not busy and actor.ap == 2)
	assert(model.teams[1][0].hp < model.teams[1][0].definition.health)
	for index in range(3):
		end_turn()
	await get_tree().create_timer(13.0).timeout
	assert(not busy and model.side == 0 and model.round_number == 2)
	assert(model.teams[0][0].hp < model.teams[0][0].definition.health)
	print("UI_SMOKE_PASS: action, timing input, enemy turn, return to player")
	get_tree().quit()

func _start_visual_bot() -> void:
	var encounter = 0
	var seed_number = 1
	var profile = "steady"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--encounter="):
			encounter = clampi(int(argument.get_slice("=", 1)), 0, 2)
		elif argument.begins_with("--seed="):
			seed_number = int(argument.get_slice("=", 1))
		elif argument.begins_with("--profile="):
			profile = argument.get_slice("=", 1)
	setup_panel.get_node("Encounter").select(encounter)
	start_battle()
	bot_mode = true
	layout.get_node("Title").text = "ТЕСТБОТ / ESC - СТОП"
	get_window().title = "Платиновый пьедестал - визуальный тестбот"
	var driver = load("res://scripts/visual_battle_bot.gd").new()
	driver.profile = profile
	driver.seed_value = seed_number
	driver.finished.connect(_finish_visual_bot.bind(encounter))
	add_child(driver)

func _finish_visual_bot(report: Dictionary, encounter: int) -> void:
	report["encounter"] = encounter
	report["checks_observer"] = bot_checks
	report["observer_winner"] = model.winner
	report["observer_rounds"] = model.round_number
	report["observer_log"] = model.messages
	var remaining = []
	for unit in model.teams[0]:
		remaining.append({"name": unit.definition.display_name, "hp": unit.hp, "ap": unit.ap})
	report["observer_survivors"] = remaining
	DirAccess.make_dir_recursive_absolute("res://output/test-bot")
	var path = "res://output/test-bot/%s-%d.json" % [report.profile, report.seed]
	var file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("VISUAL_BOT_REPORT: %s reason=%s actions=%d checks=%d observer_winner=%d" % [path, report.reason, report.actions.size(), bot_checks.size(), model.winner])
	bot_mode = false
	if report.reason != "stopped_by_user":
		get_tree().quit()
