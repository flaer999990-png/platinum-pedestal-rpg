extends Node2D

const SPEED := 265.0
const LEFT_LIMIT := 135.0
const RIGHT_LIMIT := 2770.0
var movement_enabled := false
var input_armed := false
@onready var sprite: Sprite2D = $Sprite

func _process(delta: float) -> void:
	if not movement_enabled:
		input_armed = false
		return
	if not input_armed:
		input_armed = not (Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
		return
	var direction := float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	if direction != 0:
		position.x = clampf(position.x + direction * SPEED * delta, LEFT_LIMIT, RIGHT_LIMIT)
		sprite.flip_h = direction < 0

