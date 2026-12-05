extends Node

const State = preload("res://scripts/prologue_state.gd")
const Save = preload("res://scripts/prologue_save.gd")
const Camp = preload("res://scenes/prologue_camp.tscn")
const Tunnel = preload("res://scenes/prologue_tunnel.tscn")
const Battle = preload("res://scenes/formation_battle.tscn")
const LOCATIONS = {
	"camp": {"scene": Camp, "name": "Брошенный лагерь"},
	"tunnel": {"scene": Tunnel, "name": "Заброшенная штольня"},
}
const ENCOUNTERS = {
	"tunnel_rat": {"resource": preload("res://data/prologue/tunnel_rat.tres"), "completed_flag": "rat_defeated"},
}
var state: RefCounted
var save_store = Save.new()
var location: Node
var battle: Control
var mode := "main_menu"
var battle_return_x := 0.0
var world_generation := 0
var pending_world_action := Callable()
var primary_action := Callable()
var secondary_action := Callable()
var cancel_action := Callable()
var pending_save: RefCounted
var pending_save_new_game := false
var active_encounter_id := ""
var save_indicator_remaining := 0.0
@onready var world: Node = $World
@onready var menu: Control = $UI/Screen/MainMenu
@onready var overlay: Control = $UI/Screen/Overlay
@onready var menu_button: Button = $UI/Screen/MenuButton
@onready var continue_button: Button = $UI/Screen/MainMenu/Center/Column/Continue
@onready var save_summary: Label = $UI/Screen/MainMenu/Center/Column/SaveSummary
@onready var save_indicator: Label = $UI/Screen/SaveIndicator
@onready var primary: Button = $UI/Screen/Overlay/Center/Column/Actions/Primary
@onready var secondary: Button = $UI/Screen/Overlay/Center/Column/Actions/Secondary
@onready var cancel: Button = $UI/Screen/Overlay/Center/Column/Actions/Cancel

func _ready() -> void:
	$UI/Screen/MainMenu/Center/Column/NewGame.pressed.connect(request_new_game)
	continue_button.pressed.connect(request_continue)
	$UI/Screen/MainMenu/Center/Column/Quit.pressed.connect(func(): get_tree().quit())
	menu_button.pressed.connect(pause_game)
	primary.pressed.connect(func():
		if primary_action.is_valid(): primary_action.call())
	secondary.pressed.connect(func():
		if secondary_action.is_valid(): secondary_action.call())
	cancel.pressed.connect(func():
		if cancel_action.is_valid(): cancel_action.call())
	show_main_menu()

func _exit_tree() -> void:
	get_tree().paused = false

func _process(delta: float) -> void:
	if save_indicator.visible:
		save_indicator_remaining -= delta
		if save_indicator_remaining <= 0.0: save_indicator.hide()

func _clear_world() -> void:
	world_generation += 1
	pending_world_action = Callable()
	for child in world.get_children():
		world.remove_child(child)
		child.queue_free()
	location = null
	battle = null
	active_encounter_id = ""

func show_main_menu() -> void:
	_clear_world()
	get_tree().paused = false
	mode = "main_menu"
	state = null
	pending_save = null
	pending_save_new_game = false
	menu.show()
	overlay.hide()
	menu_button.hide()
	save_indicator.hide()
	continue_button.disabled = not save_store.exists()
	if continue_button.disabled:
		save_summary.text = "Автосохранения пока нет"
	else:
		var saved = save_store.read_state()
		save_summary.text = "Автосохранение: " + LOCATIONS[saved.location_id].name if saved != null else "Автосохранение недоступно"
	$UI/Screen/MainMenu/Center/Column/NewGame.grab_focus()
	DisplayServer.window_set_title("Платиновый пьедестал")

func request_new_game() -> void:
	if save_store.exists():
		mode = "confirm_new"
		show_overlay("Новая игра", "Начать заново? Существующее автосохранение будет заменено.", "Начать заново", start_new_game, "Отмена", show_main_menu)
	else:
		start_new_game()

func start_new_game() -> void:
	pending_save = State.new()
	pending_save_new_game = true
	try_pending_save()

func try_pending_save() -> void:
	if pending_save == null: return
	if not save_store.write_state(pending_save):
		mode = "save_error"
		var explanation := "Новая игра не начата. Прежнее автосохранение, если оно было, не изменено." if pending_save_new_game else "Прогресс в этой локации не сохранён. После закрытия игры продолжение загрузит предыдущее автосохранение."
		show_overlay("Не удалось сохранить игру", save_store.last_error + "\n\n" + explanation,
			"Повторить сохранение", try_pending_save,
			"Отмена" if pending_save_new_game else "Продолжить без сохранения",
			show_main_menu if pending_save_new_game else continue_without_save)
		return
	var saved = pending_save
	var starting_new_game := pending_save_new_game
	pending_save = null
	pending_save_new_game = false
	if starting_new_game:
		state = saved
		show_location()
	else:
		resume_game()
	save_indicator.text = "Автосохранение выполнено"
	save_indicator_remaining = 3.0
	save_indicator.show()

func continue_without_save() -> void:
	pending_save = null
	pending_save_new_game = false
	resume_game()

func request_continue() -> void:
	var loaded = save_store.read_state()
	if loaded == null:
		show_notice(save_store.last_error, show_death if mode == "death" else show_main_menu)
		return
	state = loaded
	show_location()

func show_location(return_x := -1.0) -> void:
	if not LOCATIONS.has(state.location_id):
		show_notice("Не удалось открыть сохранённую локацию.", show_main_menu)
		return
	_clear_world()
	get_tree().paused = false
	mode = "exploration"
	menu.hide()
	overlay.hide()
	menu_button.show()
	save_indicator.hide()
	location = LOCATIONS[state.location_id].scene.instantiate()
	location.state = state
	location.spawn_id = state.spawn_id
	location.resume_x = return_x
	location.transition_requested.connect(transition_to.bind(world_generation), CONNECT_DEFERRED)
	location.encounter_requested.connect(begin_encounter.bind(world_generation), CONNECT_DEFERRED)
	world.add_child(location)

func transition_to(destination: String, entrance: String, source_generation := -1) -> void:
	if not _current_source(source_generation) or not is_instance_valid(location): return
	if _queue_when_paused(transition_to.bind(destination, entrance, world_generation)): return
	if mode != "exploration" or not LOCATIONS.has(destination) or not state.enter_location(destination, entrance): return
	var checkpoint = State.new()
	if not checkpoint.restore(state.snapshot()): return
	show_location()
	pending_save = checkpoint
	pending_save_new_game = false
	try_pending_save()

func begin_encounter(encounter_id: String, return_x: float, source_generation := -1) -> void:
	if not _current_source(source_generation) or not is_instance_valid(location): return
	if _queue_when_paused(begin_encounter.bind(encounter_id, return_x, world_generation)): return
	if mode != "exploration" or not ENCOUNTERS.has(encounter_id): return
	var settings: Dictionary = ENCOUNTERS[encounter_id]
	if state.flags.get(settings.completed_flag, false): return
	battle_return_x = return_x
	var encounter = settings.resource.duplicate(true)
	var participants: Array[Dictionary] = []
	for index in state.party.size():
		var unit: Dictionary = state.party[index]
		participants.append({"unit": State.UNITS[unit.kind], "team": "player", "pos": 9 - index,
			"id": unit.id, "hp": unit.hp, "items": unit.items.duplicate(),
			"abilities": ["jump", "leap_strike", "rush"] if unit.kind == "hero" else []})
	for participant: Dictionary in encounter.starting_units:
		participants.append(participant.duplicate(true))
	encounter.starting_units = participants
	_clear_world()
	active_encounter_id = encounter_id
	save_indicator.hide()
	mode = "battle"
	battle = Battle.instantiate()
	battle.campaign_encounter = encounter
	battle.campaign_finished.connect(_battle_finished.bind(world_generation), CONNECT_DEFERRED)
	world.add_child(battle)
	battle.get_node("Header").offset_right = -195.0

func _battle_finished(outcome: String, units: Array, source_generation := -1) -> void:
	if not _current_source(source_generation) or not is_instance_valid(battle): return
	if _queue_when_paused(_battle_finished.bind(outcome, units.duplicate(true), world_generation)): return
	if mode != "battle": return
	state.apply_battle_result(outcome, units)
	if outcome == "win":
		state.flags[ENCOUNTERS[active_encounter_id].completed_flag] = true
		show_location(battle_return_x)
	else:
		show_death()

func _current_source(source_generation: int) -> bool:
	return source_generation == -1 or source_generation == world_generation

func _queue_when_paused(action: Callable) -> bool:
	if not get_tree().paused: return false
	if mode in ["pause", "confirm_menu", "notice", "save_error"] and not pending_world_action.is_valid():
		pending_world_action = action
	return true

func show_death() -> void:
	mode = "death"
	menu_button.hide()
	show_overlay("Вы не выжили", "Вы не выжили в этом мире, потому что были слабы.", "Загрузить автосохранение", request_continue, "В главное меню", show_main_menu)
	primary.disabled = not save_store.exists()

func pause_game() -> void:
	if not mode in ["exploration", "battle"]: return
	mode = "pause"
	show_overlay("Пауза", "", "Вернуться в игру", resume_game, "В главное меню", confirm_main_menu)

func confirm_main_menu() -> void:
	mode = "confirm_menu"
	show_overlay("В главное меню", "Изменения после последнего автосохранения будут потеряны. Вернуться в главное меню?", "В главное меню", show_main_menu, "Остаться", pause_panel)

func pause_panel() -> void:
	mode = "pause"
	show_overlay("Пауза", "", "Вернуться в игру", resume_game, "В главное меню", confirm_main_menu)

func resume_game() -> void:
	overlay.hide()
	mode = "battle" if is_instance_valid(battle) else "exploration"
	if is_instance_valid(location):
		location.input_armed = false
		location.player.input_armed = false
	get_tree().paused = false
	var pending := pending_world_action
	pending_world_action = Callable()
	if pending.is_valid(): pending.call_deferred()

func show_notice(message: String, back: Callable) -> void:
	mode = "notice"
	show_overlay("Не удалось выполнить действие", message, "Вернуться", back)

func show_overlay(title: String, message: String, accept_label: String, accept: Callable, other_label := "", other := Callable()) -> void:
	get_tree().paused = world.get_child_count() > 0
	overlay.show()
	$UI/Screen/Overlay/Center/Column/Title.text = title
	$UI/Screen/Overlay/Center/Column/Body.text = message
	primary.text = accept_label
	primary.disabled = false
	primary_action = accept
	secondary.text = other_label
	secondary.visible = not other_label.is_empty()
	secondary_action = other
	cancel.hide()
	primary.grab_focus()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key != KEY_ESCAPE: return
	if mode == "pause": resume_game()
	elif mode == "confirm_menu": pause_panel()
	elif mode == "confirm_new": show_main_menu()
	else: return
	get_viewport().set_input_as_handled()
