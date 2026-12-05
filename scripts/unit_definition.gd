extends Resource
class_name UnitDefinition

@export var id: String = ""
@export var display_name: String = ""
@export_range(1, 999) var health: int = 70
@export_range(1, 999) var damage: int = 20
@export_range(1, 999) var initiative: int = 50
@export_range(1, 3) var size: int = 1
@export_range(1, 9) var actions: int = 3
@export_range(1, 3) var attack_width: int = 1
@export var tint: Color = Color("447b9e")
