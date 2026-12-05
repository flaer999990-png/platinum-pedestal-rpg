extends Control

signal campaign_finished(outcome: String, units: Array)

const Rules = preload("res://scripts/formation_model.gd")
const Timing = preload("res://scripts/formation_timing.gd")
const Classic = preload("res://scripts/combat_model.gd")
const Art = preload("res://scripts/battle_art.gd")
const ActionButton = preload("res://scenes/formation_action_button.tscn")
const ACTIONS := ["attack","pierce2","pierce3","heal","buff","swap","item0","item1","item2","step","jump","leap_strike","rush_strike","guard"]
const HOTKEY_ACTIONS := ["attack","pierce2","pierce3","heal","buff","swap","item0","item1","item2"]
const ACTION_LABELS := {
	"attack":"Удар", "pierce2":"Пробить двоих", "pierce3":"Сквозной удар",
	"heal":"Лечение", "buff":"Усиление", "swap":"Обмен местами",
	"item0":"Предмет 1", "item1":"Предмет 2", "item2":"Предмет 3",
	"step":"Шаг", "jump":"Прыжок", "leap_strike":"Прыжок-удар",
	"rush_strike":"Рывок + удар", "guard":"Перехват",
}
const HELP := {
	"attack": "Атака 1 ОД: выберите ближайшего врага с любой стороны, через непрерывную цепь союзников.",
	"pierce2": "2 ОД: удар по двум клеткам врага, 100% и 50% урона.",
	"pierce3": "3 ОД: удар по трём клеткам врага, 100%, 50% и 25% урона.",
	"heal": "1 ОД. Лечение себя или союзника в соседней клетке слева либо справа. Пробел определяет силу лечения.",
	"buff": "1 ОД. Выберите союзника. Пробел определяет силу и длительность усиления.",
	"swap": "1 ОД. Выберите соседнего союзника того же размера для обмена позициями.",
	"item0": "Предмет из первого слота. Себе или соседу. Без тайминга.",
	"item1": "Предмет из второго слота. Себе или соседу. Без тайминга.",
	"item2": "Предмет из третьего слота. Себе или соседу. Без тайминга.",
	"step": "1 ОД. Выберите соседнюю свободную клетку впереди или позади бойца.",
	"jump": "2 ОД. Прыжок через одну или две клетки. Посадка должна быть свободна; приземление в следующий личный ход.",
	"leap_strike": "3 ОД. Подготовьте прыжок в клетку рядом с врагом. При посадке боец сразу ударит, если цель останется рядом.",
	"rush_strike": "2 ОД. Шаг и удар по соседнему врагу. Успешный удар даёт одно очко перемещения до конца личного хода.",
	"guard": "1 ОД. Прикройте соседнюю пустую клетку от прыжка. Завершите ход, чтобы сохранить стойку: атака, движение или поддержка отменяет перехват.",
}

@onready var board = %Board
@onready var action_grid: GridContainer = %ActionGrid
var buttons: Dictionary = {}
var model = Rules.new()
var timing = Timing.new()
var selected := ""
var scenario := 0
var choosing := true
var busy := false
var inspected := 0
var event_index := 0
var last_report := ""
var journal: PackedStringArray = []
var pending_results: Array[Dictionary] = []
var initiative_signature := ""
var campaign_encounter: Resource
var _campaign_result_scheduled := false
var _campaign_result_sent := false

func _ready() -> void:
	timing.name = "FormationTiming"
	add_child(timing)
	timing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	timing.hide()
	if timing.has_signal("windup"):
		timing.connect("windup",board.show_windup)
	%Scree.stream = _gravel_sound()
	%StartDefense.pressed.connect(_start.bind(0))
	%StartBreakthrough.pressed.connect(_start.bind(1))
	%Restart.pressed.connect(func(): _start(scenario))
	%Scenarios.pressed.connect(_choose)
	%Previous.pressed.connect(_choose)
	%EndTurn.pressed.connect(_pass)
	%LogToggle.pressed.connect(_toggle_journal)
	for action in ACTIONS:
		var button := ActionButton.instantiate()
		button.tooltip_text = HELP[action]
		button.pressed.connect(_select.bind(action))
		action_grid.add_child(button)
		buttons[action] = button
	board.model = model
	board.cell_chosen.connect(_cell_chosen)
	board.cell_inspected.connect(_inspect)
	if campaign_encounter == null:
		model.start(0)
		_choose()
	else:
		model.start_encounter(campaign_encounter)
		_begin_battle_presentation()

func _choose() -> void:
	if busy or campaign_encounter != null:
		return
	choosing = true
	%Setup.show()
	%Shade.show()
	%Hud.hide()
	%Header.hide()
	%Wave.hide()
	%InitiativePanel.hide()
	%JournalPanel.hide()
	board.targets = []
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _start(encounter: int) -> void:
	if busy or campaign_encounter != null:
		return
	scenario = encounter
	model.start(encounter, %EnemyIntercepts.button_pressed)
	_begin_battle_presentation()

func _begin_battle_presentation() -> void:
	choosing = false
	selected = ""
	event_index = model.events.size()
	last_report = ""
	journal.clear()
	pending_results.clear()
	%Log.text = ""
	initiative_signature = ""
	board.animated.clear()
	if board.has_method("reset_presentation"):
		board.reset_presentation()
	%Shade.hide()
	%Setup.hide()
	%Hud.show()
	%Header.show()
	%Wave.show()
	%InitiativePanel.show()
	%JournalPanel.hide()
	%LogToggle.text = "Журнал +"
	if campaign_encounter != null:
		%Restart.hide()
		%Scenarios.hide()
		%Previous.hide()
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh()
	_drive_enemies()

func _toggle_journal() -> void:
	%JournalPanel.visible = not %JournalPanel.visible
	%LogToggle.text = "Журнал -" if %JournalPanel.visible else "Журнал +"

func _append_log(message: String) -> void:
	if message.is_empty():
		return
	journal.append(message)
	%Log.text = "\n".join(journal)

func _flush_results() -> void:
	for result in pending_results:
		if board.has_method("show_result"):
			board.show_result(result)
	pending_results.clear()

func _player_ready() -> bool:
	return not choosing and not busy and model.outcome == "" and model.active_unit().get("team","") == "player"

func _select(action: String) -> void:
	if not _player_ready() or model.legal_targets(action).is_empty():
		return
	selected = action if selected != action else ""
	_refresh()

func _cell_chosen(cell: int) -> void:
	_inspect(cell)
	if not _player_ready() or selected.is_empty() or not model.legal_targets(selected).has(cell):
		return
	var action := selected
	selected = ""
	busy = true
	_refresh()
	await _act(action, cell)
	busy = false
	_refresh()
	_drive_enemies()

func _pass() -> void:
	if not _player_ready():
		return
	selected = ""
	busy = true
	model.end_turn()
	await _show_events()
	busy = false
	_refresh()
	_drive_enemies()

func _drive_enemies() -> void:
	if busy or choosing:
		return
	while model.outcome == "":
		var pending := model.pending_jump_strike()
		if not pending.is_empty():
			busy = true
			_refresh()
			await get_tree().create_timer(0.24, false).timeout
			var striker: Dictionary = model.unit_by_id(str(pending.actor_id))
			var target: Dictionary = model.unit_by_id(str(pending.target_id))
			if striker.is_empty() or target.is_empty():
				model.finish_jump_strike({})
			else:
				board.action_target = int(pending.cell)
				var jump_effect: Dictionary = await timing.resolve(model, striker, target)
				board.action_target = 0
				model.finish_jump_strike(jump_effect)
				await _show_events(str(jump_effect.get("grade", "")))
			busy = false
			_refresh()
			continue
		var actor: Dictionary = model.active_unit()
		if actor.is_empty() or actor.team != "enemy":
			break
		busy = true
		_refresh()
		await get_tree().create_timer(0.48, false).timeout
		var choice: Dictionary = model.enemy_choice()
		var action := str(choice.get("action","end"))
		var cell := int(choice.get("cell",0))
		if action == "end" or not model.legal_targets(action).has(cell):
			model.end_turn()
			await _show_events()
		else:
			await _act(action,cell)
		busy = false
	_refresh()

func _act(action: String, cell: int) -> void:
	var actor: Dictionary = model.active_unit()
	if board.has_method("focus_cell"):
		board.focus_cell(cell)
	var effect := {}
	if model.is_attack_action(action):
		if not model.begin_attack(cell, action):
			return
		_refresh()
		board.action_target = cell
		effect = await timing.resolve(model, actor, model.unit_at(cell))
		board.action_target = 0
		model.finish_attack(effect)
	elif action in ["heal", "buff"]:
		if not model.begin_support(action, cell):
			return
		_refresh()
		effect = await timing.resolve_support(actor, action)
		model.finish_support(effect)
	elif action.begins_with("item"):
		if not model.begin_support(action, cell):
			return
		model.finish_support({})
	else:
		if model.perform(action,cell) and action in ["jump", "leap_strike"]:
			%Scree.play()
	await _show_events(str(effect.get("grade","")))

func _show_events(grade: String = "") -> void:
	board.targets = []
	while event_index < model.events.size():
		var entry: Dictionary = model.events[event_index]
		event_index += 1
		var kind := str(entry.get("type",""))
		if kind == "result":
			pending_results.append(entry.duplicate())
			continue
		if entry.has("message"):
			last_report = str(entry.message)
			if kind == "attack" and not grade.is_empty():
				last_report = "%s. %s" % [grade,last_report]
			_append_log(last_report)
		if kind not in ["jump","intercept","step","swap","rush","attack"]:
			if kind == "support":
				_flush_results()
			continue
		if not entry.has("id") or not entry.has("from") or not entry.has("to"):
			continue
		board.animated = entry.duplicate()
		if kind == "swap" and event_index < model.events.size():
			var other: Dictionary = model.events[event_index]
			if other.type == "swap" and other.from == entry.to and other.to == entry.from:
				board.animated.swap_id = other.id
				event_index += 1
		board.motion = 0.0
		if kind == "intercept":
			%Hint.text = "Перехват! Прыжок сорван."
			%Scree.play()
		elif kind == "jump":
			%Hint.text = "Прорыв на позицию %d." % int(entry.to)
		var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(board, "motion", 1.0, 0.42 if kind in ["jump","intercept"] else 0.22)
		await tween.finished
		board.animated = {}
		_flush_results()
	_flush_results()
	model.events.clear()
	event_index = 0

func _refresh() -> void:
	if choosing:
		return
	var actor: Dictionary = model.active_unit()
	var player_ready := _player_ready()
	var alive: bool = model.outcome == ""
	%Turn.text = "Ход по инициативе   /   Раунд %d" % model.round_number if alive else ("Победа" if model.outcome == "win" else "Отряд пал")
	%Restart.disabled = busy
	%Scenarios.disabled = busy
	%Wave.text = model.wave_notice if alive else ""
	_update_actor(actor,alive)
	_update_initiative()
	for action in ACTIONS:
		var button: Button = buttons[action]
		button.disabled = not player_ready or model.legal_targets(action).is_empty()
		var hotkey_index := HOTKEY_ACTIONS.find(action)
		var prefix := str(hotkey_index + 1) if hotkey_index >= 0 else "·"
		var label: String = ACTION_LABELS[action]
		if action.begins_with("item") and not actor.is_empty():
			var item_slot: int = action.substr(4).to_int()
			var item_id: String = actor.items[item_slot] if item_slot < actor.items.size() else ""
			label = str({"potion":"Зелье","bandage":"Повязка","tonic":"Тоник"}.get(item_id,"Пусто"))
			button.tooltip_text = str(Classic.ITEMS.get(item_id,{}).get("name","Пусто")) + ". " + HELP[action]
		var icon_key: String = str(action)
		if action == "swap" or action in ["step","jump","leap_strike","rush_strike","guard"]:
			icon_key = "move" if action != "guard" else "buff"
		elif action.begins_with("item"):
			var slot: int = action.substr(4).to_int()
			icon_key = str(actor.items[slot]) if not actor.is_empty() and slot < actor.items.size() else ""
		button.configure(label,Art.ICONS.get(icon_key),prefix,model.action_cost(action),
			not button.disabled,selected == action)
		if action == "step" and int(actor.get("movement_points",0)) > 0:
			button.get_node("Cost").text = "1 ШАГ"
	%EndTurn.disabled = not player_ready
	%EndTurn.text = "Tab  СОХРАНИТЬ ПЕРЕХВАТ" if actor.get("guard",0) > 0 else "Tab  ЗАВЕРШИТЬ ХОД"
	board.targets = model.legal_targets(selected) if player_ready and HELP.has(selected) else []
	if not alive:
		%Hint.text = "Столкновение завершено." if campaign_encounter != null else "Столкновение завершено. Можно повторить бой или выбрать другую встречу."
	elif not selected.is_empty():
		%Hint.text = HELP[selected]
		if selected == "step" and int(actor.get("movement_points",0)) > 0:
			%Hint.text = "Дополнительный шаг: используется очко перемещения, обычные ОД не расходуются. Очко сгорает в конце личного хода."
		if actor.get("guard",0) > 0 and selected != "guard":
			%Hint.text += "  Внимание: действие отменит текущий перехват."
	elif player_ready:
		%Hint.text = "Выберите действие и клетку. 1-9 - привычные действия; новые приёмы выбираются кнопками. Tab завершает ход."
	else:
		%Hint.text = "Действует %s · инициатива %d." % [actor.get("label","противник"),actor.get("initiative",0)]
	_inspect(inspected)
	board.queue_redraw()
	if campaign_encounter != null and not alive and not busy and not _campaign_result_scheduled:
		_campaign_result_scheduled = true
		_emit_campaign_result.call_deferred()

func _emit_campaign_result() -> void:
	if _campaign_result_sent or not is_inside_tree() or model.outcome.is_empty():
		return
	_campaign_result_sent = true
	campaign_finished.emit(model.outcome, model.result_units())

func _inspect(cell: int) -> void:
	inspected = cell
	if choosing:
		return
	var parts := PackedStringArray()
	if cell > 0:
		var occupant: Dictionary = model.unit_at(cell)
		parts.append("Клетка %d" % cell)
		if not occupant.is_empty():
			parts.append("%s · %d/%d ОЗ" % [occupant.label,occupant.hp,occupant.max_hp])
		for unit in model.units:
			if unit.hp <= 0:
				continue
			if unit.guard == cell:
				parts.append("Прикрывает %s" % unit.label)
			if unit.jump == cell:
				parts.append("Сюда прыгнет %s" % unit.label)
	var occupant: Dictionary = model.unit_at(cell)
	%TargetName.text = str(occupant.get("label","Свободная клетка")) if cell > 0 else "Выберите клетку"
	%TargetHealth.visible = not occupant.is_empty()
	if not occupant.is_empty():
		%TargetHealth.max_value = occupant.max_hp
		%TargetHealth.value = occupant.hp
	%Inspect.text = "\n".join(parts)

func _update_actor(actor: Dictionary, alive: bool) -> void:
	var displayed := actor
	if displayed.is_empty():
		for unit in model.units:
			if unit.team == "player":
				displayed = unit
				break
	%Actor.text = str(displayed.get("label","Отряд пал"))
	%HeroPortrait.visible = not displayed.is_empty()
	%HeroHealth.visible = not displayed.is_empty()
	if displayed.is_empty():
		%HeroHealthText.text = ""
		%ActorAP.text = ""
		%ActorPosition.text = ""
		%ActorStatus.text = ""
		return
	%HeroPortrait.texture = Art.portrait(str(displayed.kind))
	%HeroHealth.max_value = displayed.max_hp
	%HeroHealth.value = displayed.hp
	%HeroHealthText.text = "%d / %d ОЗ" % [displayed.hp,displayed.max_hp]
	%ActorPosition.text = "КЛЕТКА %d   /   ИН %d" % [displayed.pos,displayed.initiative]
	%ActorAP.text = "%s   %d / %d ОД" % ["◆ ".repeat(maxi(0,displayed.ap)),displayed.ap,displayed.max_ap] if alive else %Turn.text
	if not alive:
		%ActorStatus.text = "Столкновение завершено"
		return
	%ActorStatus.text = ("Перехват клетки %d" % displayed.guard) if displayed.guard > 0 else (("Прыжок на %d" % displayed.jump) if displayed.jump > 0 else ("Ваш ход" if displayed.team == "player" else "Ход противника"))
	if int(displayed.get("movement_points",0)) > 0:
		%ActorStatus.text += "  ·  +%d шаг" % int(displayed.movement_points)

func _update_initiative() -> void:
	var ordered: Array = model.units.duplicate()
	ordered.sort_custom(func(a,b): return a.initiative > b.initiative if a.initiative != b.initiative else a.id < b.id)
	var signature: String = model.active_id + str(model.round_number)
	for unit in ordered:
		signature += str(unit.id) + str(model._acted.has(unit.id))
	if signature == initiative_signature:
		return
	initiative_signature = signature
	for child in %Initiative.get_children():
		%Initiative.remove_child(child)
		child.queue_free()
	for unit in ordered:
		var chip := Button.new()
		chip.focus_mode = Control.FOCUS_NONE
		chip.text = "%s %s · %d" % ["◆" if unit.id == model.active_id else ("✓" if model._acted.has(unit.id) else "·"),unit.label,unit.initiative]
		chip.add_theme_font_size_override("font_size",12)
		chip.modulate = Color("#ffd079") if unit.id == model.active_id else (Color("#9bc4ce") if unit.team == "player" else Color("#dc9c8b"))
		if model._acted.has(unit.id):
			chip.modulate.a = 0.45
		chip.tooltip_text = "Показать бойца на поле"
		var unit_id: String = str(unit.id)
		chip.pressed.connect(func():
			var current: Dictionary = model.unit_by_id(unit_id)
			if current.is_empty() or int(current.hp) <= 0:
				return
			var cell: int = int(current.pos)
			if board.has_method("focus_cell"): board.focus_cell(cell)
			_inspect(cell))
		%Initiative.add_child(chip)

func _unhandled_key_input(event: InputEvent) -> void:
	if not _player_ready() or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key >= KEY_1 and key <= KEY_9:
		_select(HOTKEY_ACTIONS[key-KEY_1])
	elif key == KEY_TAB:
		_pass()
	elif key == KEY_ESCAPE:
		selected = ""
		_refresh()
	else:
		return
	get_viewport().set_input_as_handled()

func _gravel_sound() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var frames := int(stream.mix_rate*0.23)
	var data := PackedByteArray()
	data.resize(frames*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1324
	var last := 0.0
	for i in frames:
		var t := float(i)/stream.mix_rate
		last = lerpf(last,rng.randf_range(-1,1),0.38)
		var grit := pow(maxf(0.0,cos(t*163)),3.0)*exp(-t*18)*minf(1,t*500)
		data.encode_s16(i*2,roundi(last*grit*23000))
	stream.data = data
	return stream

