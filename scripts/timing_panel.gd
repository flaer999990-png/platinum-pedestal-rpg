extends Control

signal completed(result: Dictionary)
const PREPARE_TIME = 0.0
const OUTER_RADIUS = 60.0
const INNER_RADIUS = 21.0
const WINDOW_SECONDS = 0.6
const ZONES = {"attack": [0.4, 0.54], "duck": [0.25, 0.5], "parry": [0.3, 0.48], "dodge": [0.46, 0.56]}
const ZONE_COLORS = [Color("a53e44"), Color("d5a649"), Color("54c48c")]
var kind: String = ""
var elapsed: float = 0.0
var started_at: int = 0
var running: bool = false
var accepting: bool = false
var consumed: bool = false
var armed: bool = false
var _pause_started_usec := 0

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_pause_started_usec = Time.get_ticks_usec()
	elif what == NOTIFICATION_UNPAUSED:
		if _pause_started_usec > 0 and running:
			started_at += Time.get_ticks_usec() - _pause_started_usec
		_pause_started_usec = 0
		armed = false

func _ready() -> void:
	$Margin/Content/Rail.draw.connect(_draw_rail)

func begin(check_kind: String, title: String) -> Dictionary:
	show()
	kind = check_kind
	elapsed = -PREPARE_TIME
	started_at = Time.get_ticks_usec()
	running = true
	accepting = true
	consumed = false
	armed = not (Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_Q) or Input.is_physical_key_pressed(KEY_E))
	$Margin/Content/Title.text = title
	$Margin/Content/Hint.text = "Первое нажатие. Окно 0,60 с. Зелёный - отлично."
	return await completed

func _process(_delta: float) -> void:
	if not running or get_tree().paused:
		return
	elapsed = (Time.get_ticks_usec() - started_at) / 1000000.0 - PREPARE_TIME
	# A held key cannot carry into the next check.
	if not Input.is_physical_key_pressed(KEY_SPACE) and not Input.is_physical_key_pressed(KEY_Q) and not Input.is_physical_key_pressed(KEY_E):
		armed = true
	if elapsed >= 0.6:
		finish("", 0)
	$Margin/Content/Rail.queue_redraw()

func _input(event: InputEvent) -> void:
	if get_tree().paused or not running or not accepting or not event is InputEventKey or not event.pressed or event.echo:
		return
	var code = event.physical_keycode
	var chosen = ""
	if kind == "defense":
		if code == KEY_Q:
			chosen = "parry"
		elif code == KEY_E:
			chosen = "dodge"
	elif kind == "duck" and code == KEY_E:
		chosen = "duck"
	elif kind == "attack" and code == KEY_SPACE:
		chosen = "attack"
	if chosen.is_empty():
		return
	get_viewport().set_input_as_handled()
	if not armed or consumed:
		return
	consumed = true
	var exact_time = (Time.get_ticks_usec() - started_at) / 1000000.0 - PREPARE_TIME
	elapsed = exact_time
	finish(chosen, CombatModel.timing_grade(chosen, exact_time))

func finish(chosen: String, grade: int) -> void:
	if not accepting:
		return
	accepting = false
	running = false
	$Margin/Content/Title.text = "%s: %s" % [("Нет нажатия" if chosen.is_empty() else {"attack": "Пробел", "duck": "E - пригибание", "parry": "Q - парирование", "dodge": "E - уклонение"}[chosen]), CombatModel.GRADES[grade]]
	$Margin/Content/Hint.text = "Проверка завершена. Повторные нажатия не учитываются."
	$Margin/Content/Rail.queue_redraw()
	completed.emit({"kind": chosen, "grade": grade})

func idle(message: String) -> void:
	hide()
	$Margin/Content/Title.text = message
	$Margin/Content/Hint.text = "Пробел - атака / поддержка. E - пригибание. При защите: Q - парирование или E - уклонение."
	kind = ""
	$Margin/Content/Rail.queue_redraw()

static func radius_at(seconds: float) -> float:
	return lerpf(OUTER_RADIUS, INNER_RADIUS, clampf(seconds / WINDOW_SECONDS, 0.0, 1.0))

static func zone_radii(check_kind: String) -> Array:
	return [OUTER_RADIUS, radius_at(ZONES[check_kind][0]), radius_at(ZONES[check_kind][1]), INNER_RADIUS]

func circle_centers(width: float) -> Array[Vector2]:
	if kind == "defense":
		return [Vector2(width * 0.5 - 94, 88), Vector2(width * 0.5 + 94, 88)]
	return [Vector2(width * 0.5, 88)]

func _draw_rail() -> void:
	var rail: Control = $Margin/Content/Rail
	if kind.is_empty():
		return
	var rows = ["parry", "dodge"] if kind == "defense" else [kind]
	var centers = circle_centers(rail.size.x)
	var font = ThemeDB.fallback_font
	for index in range(rows.size()):
		var row: String = rows[index]
		var center: Vector2 = centers[index]
		var radii = zone_radii(row)
		# Fixed concentric bands represent exactly the same elapsed-time windows.
		rail.draw_circle(center, OUTER_RADIUS + 11, Color(0.025, 0.035, 0.045, 0.94))
		for zone in range(3):
			var outer: float = radii[zone]
			var inner: float = radii[zone + 1]
			rail.draw_arc(center, (outer + inner) * 0.5, 0, TAU, 128, Color(ZONE_COLORS[zone], 0.68), outer - inner, true)
		for radius in radii:
			rail.draw_arc(center, radius, 0, TAU, 128, Color(0.95, 0.76, 0.41, 0.5), 1.2, true)
		for tick in range(12):
			var direction = Vector2.from_angle(tick * TAU / 12.0)
			rail.draw_line(center + direction * (OUTER_RADIUS + 5), center + direction * (OUTER_RADIUS + 11), Color("aa7a40"), 2, true)
		var moving_radius = radius_at(elapsed)
		if elapsed < 0:
			moving_radius = OUTER_RADIUS + 6
		var color = Color("ffe5a7")
		rail.draw_arc(center, moving_radius, 0, TAU, 128, Color(color, 0.07), 10, true)
		rail.draw_arc(center, moving_radius, 0, TAU, 128, Color(color, 0.22), 6, true)
		rail.draw_arc(center, moving_radius, 0, TAU, 128, color, 2.5, true)
		rail.draw_circle(center, INNER_RADIUS - 3, Color("10171c"))
		rail.draw_arc(center, INNER_RADIUS - 3, 0, TAU, 64, Color("b88b4f"), 1.5, true)
		var key_text: String = {"attack": "ПРОБЕЛ", "duck": "E", "parry": "Q", "dodge": "E"}[row]
		var font_size = 12 if row == "attack" else 25
		var text_width = font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		rail.draw_string(font, center + Vector2(-text_width * 0.5, font_size * 0.34), key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("ffdfa1"))
		var caption: String = {"attack": "АТАКА / ПОДДЕРЖКА", "duck": "ПРИГИБАНИЕ", "parry": "ПАРИРОВАНИЕ", "dodge": "УКЛОНЕНИЕ"}[row]
		var caption_width = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		rail.draw_string(font, center + Vector2(-caption_width * 0.5, OUTER_RADIUS + 28), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("e8cfaa"))
