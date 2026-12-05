extends Node2D

signal transition_requested(destination: String, entrance: String)
signal encounter_requested(encounter_id: String, return_x: float)
const State = preload("res://scripts/prologue_state.gd")
var state = State.new()
var spawn_id := "start"
var resume_x := -1.0
var nearest: Node2D
var input_armed := false
@export var location_id := "camp"
@onready var player = $Player
@onready var camera: Camera2D = $Camera
@onready var hud = $HUD
@onready var points: Node2D = $Points

func _ready() -> void:
	$Background.scale = Vector2(2880.0 / $Background.texture.get_width(), 960.0 / $Background.texture.get_height())
	player.position.x = resume_x if resume_x >= 0.0 else _spawn_x()
	hud.modal_changed.connect(func(open: bool):
		player.movement_enabled = not open
		input_armed = false)
	hud.inventory_requested.connect(open_inventory)
	hud.journal_requested.connect(open_journal)
	hud.location_id = location_id
	hud.refresh(state)
	hud.get_node("Screen/Header/Column/Row/Title").text = "Брошенный лагерь" if location_id == "camp" else "Заброшенная штольня"
	player.movement_enabled = true

func _spawn_x() -> float:
	return 2460.0 if spawn_id == "from_tunnel" else 325.0

func _process(_delta: float) -> void:
	var half_width := get_viewport_rect().size.x * 0.5
	camera.position.x = clampf(player.position.x + 220.0, half_width, 2880.0 - half_width)
	if not Input.is_physical_key_pressed(KEY_E) and not Input.is_physical_key_pressed(KEY_I) and not Input.is_physical_key_pressed(KEY_J):
		input_armed = true
	nearest = null
	var distance := INF
	for point in points.get_children():
		var current_distance: float = absf(point.position.x - player.position.x)
		if point.visible and current_distance <= point.interaction_radius and current_distance < distance:
			distance = current_distance
			nearest = point
	for point in points.get_children():
		point.set_highlighted(point == nearest and not hud.panel.visible)
	hud.prompt.visible = nearest != null and not hud.panel.visible
	if nearest != null:
		hud.prompt.text = "[E]  %s  ·  %s" % [nearest.display_name, nearest.action_name]

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key == KEY_ESCAPE:
		if hud.panel.visible: hud.close_modal()
		get_viewport().set_input_as_handled()
		return
	if hud.panel.visible:
		if (key == KEY_I and hud.panel_mode == "inventory") or (key == KEY_J and hud.panel_mode == "journal"): hud.close_modal()
		return
	if not input_armed: return
	match key:
		KEY_E: interact_nearest()
		KEY_I: open_inventory()
		KEY_J: open_journal()
		_: return
	get_viewport().set_input_as_handled()

func interact_nearest() -> void:
	if nearest == null or not nearest.visible or hud.panel.visible: return
	request_transition(nearest)

func request_transition(point: Node2D) -> void:
	if point.destination.is_empty(): return
	if not point.blocked_flag.is_empty() and state.flags.get(point.blocked_flag, false):
		hud.show_message(point.display_name, "Сейчас здесь не пройти.")
		return
	player.movement_enabled = false
	input_armed = false
	transition_requested.emit(point.destination, point.entrance)

func open_inventory() -> void:
	if state.has_backpack: hud.show_inventory()
	else: hud.show_toast("Сначала нужен рюкзак.")

func open_journal() -> void:
	if state.has_diary: hud.show_journal()
	else: hud.show_toast("Сначала нужно найти мой дневник.")
