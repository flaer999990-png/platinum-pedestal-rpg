extends Node2D

@export var point_id := ""
@export var display_name := ""
@export var action_name := "Осмотреть"
@export var interaction_radius := 155.0
@export var destination := ""
@export var entrance := ""
@export var blocked_flag := ""
@onready var sprite: Sprite2D = $Sprite

func _ready() -> void:
	if sprite.texture:
		sprite.offset.y = -sprite.texture.get_height() * 0.5

func set_highlighted(value: bool) -> void:
	sprite.modulate = Color(1.15, 1.15, 1.12) if value else Color.WHITE

