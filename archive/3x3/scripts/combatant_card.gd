extends Button

var combatant: Combatant
var front_slot: int = 0
var active_now: bool = false
var valid_target: bool = false
var hovered: bool = false
var idle_clock: float = 0.0
var sprite_base: Vector2
var covered_slots: Array = []
var animation_offset: Vector2 = Vector2.ZERO
var pose_scale: Vector2 = Vector2.ONE
var flash: float = 0.0

func _ready() -> void:
	resized.connect(place_sprite)
	mouse_entered.connect(func(): hovered = true; queue_redraw())
	mouse_exited.connect(func(): hovered = false; queue_redraw())

func show_unit(unit: Combatant, slot: int, is_active: bool, eligible: bool, error: String) -> void:
	combatant = unit
	front_slot = slot
	active_now = is_active
	valid_target = eligible
	custom_minimum_size.x = 188 * unit.definition.size + 12 * (unit.definition.size - 1)
	$Sprite.texture = BattleArt.SPRITES[unit.definition.id]
	$Sprite.modulate = Color(1, 1, 1, 0.88 if unit.done else 1.0)
	tooltip_text = "%s\n%d / %d HP | %d ОД | позиции %d-%d" % [unit.definition.display_name, unit.hp, unit.definition.health, unit.ap, slot + 1, slot + unit.definition.size]
	if not error.is_empty():
		tooltip_text += "\n" + error
	elif eligible:
		tooltip_text += "\nДопустимая цель. Нажмите для выполнения действия."
	place_sprite()
	queue_redraw()

func place_sprite() -> void:
	if combatant == null or $Sprite.texture == null:
		return
	var desired_height: float = {"hero": 310, "illyria": 355, "support": 305, "rat": 165, "blind": 300, "nightmare": 390, "colossus": 425}[combatant.definition.id]
	var texture_size = $Sprite.texture.get_size()
	var dimensions = Vector2(desired_height * texture_size.x / texture_size.y, desired_height)
	$Sprite.size = dimensions
	sprite_base = Vector2((size.x - dimensions.x) * 0.5, size.y - 52 - dimensions.y)
	$Sprite.position = sprite_base

func _process(delta: float) -> void:
	if combatant == null:
		return
	idle_clock += delta
	$Sprite.position = sprite_base + animation_offset + Vector2(0, sin(idle_clock * 1.8 + combatant.uid) * 1.2) + Vector2(0, $Sprite.size.y * (1.0 - pose_scale.y))
	$Sprite.scale = pose_scale
	$Sprite.self_modulate = Color.WHITE.lerp(Color(1.7, 1.3, 0.7), flash)
	if active_now or hovered:
		queue_redraw()

func set_coverage(slots: Array) -> void:
	covered_slots = slots
	queue_redraw()

func _draw() -> void:
	if combatant == null:
		return
	var foot = Vector2(size.x * 0.5, size.y - 48)
	var gold = Color("d6a65c")
	var color = Color("bf7252") if combatant.team == 1 else Color("9d998e")
	if valid_target:
		color = Color("74d9b2")
	if active_now:
		color = gold
	var ring_width = minf(size.x * 0.42, 145)
	if active_now or valid_target or hovered:
		var ellipse = PackedVector2Array()
		for step in range(65):
			var angle = step * TAU / 64.0
			ellipse.append(foot + Vector2(cos(angle) * ring_width, sin(angle) * 13))
		draw_colored_polygon(ellipse, Color(color, 0.11))
		draw_polyline(ellipse, Color(color, 0.8), 1.8, true)
		if active_now:
			for mote in range(6):
				var angle = idle_clock * 0.5 + mote * TAU / 6.0
				draw_circle(foot + Vector2(cos(angle) * ring_width, sin(angle) * 13 - 3), 2, Color(gold, 0.8))
	var font = ThemeDB.fallback_font
	for occupied in range(combatant.definition.size):
		var center = Vector2(size.x * (occupied + 0.5) / combatant.definition.size, size.y - 25)
		var points = PackedVector2Array([center + Vector2(-23, 0), center + Vector2(-11, -13), center + Vector2(11, -13), center + Vector2(23, 0), center + Vector2(11, 13), center + Vector2(-11, 13), center + Vector2(-23, 0)])
		draw_colored_polygon(points, Color(0.025, 0.035, 0.045, 0.94))
		var affected = covered_slots.has(front_slot + occupied)
		var slot_color = Color("74efb8") if affected else (gold if active_now else (Color("bf7252") if combatant.team == 1 else Color("9d998e")))
		if affected:
			draw_rect(Rect2(center - Vector2(38, 19), Vector2(76, 38)), Color(0.2, 0.9, 0.65, 0.18))
		draw_polyline(points, slot_color, 2.5 if affected else 1.5, true)
		var text = str(front_slot + occupied + 1)
		draw_string(font, center + Vector2(-6, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, slot_color)
	var bar = Rect2(size.x * 0.22, size.y - 5, size.x * 0.56, 4)
	draw_rect(bar, Color("29191c"))
	bar.size.x *= float(combatant.hp) / combatant.definition.health
	draw_rect(bar, Color("c34e50") if combatant.team == 1 else Color("86b29e"))
