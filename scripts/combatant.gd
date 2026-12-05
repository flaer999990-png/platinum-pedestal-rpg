extends RefCounted
class_name Combatant

var definition: UnitDefinition
var uid: int
var team: int
var hp: int
var ap: int
var done: bool = false
var items: Array = []
var buff: float = 0.0
var buff_turns: int = 0

func _init(data: UnitDefinition, identity: int, side: int) -> void:
	definition = data
	uid = identity
	team = side
	hp = data.health
	ap = data.actions

func attack_power() -> float:
	return definition.damage * (1.0 + buff)
