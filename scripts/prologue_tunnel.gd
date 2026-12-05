extends "res://scripts/prologue_exploration.gd"

var encounter_pending := false

func _ready() -> void:
	location_id = "tunnel"
	if spawn_id == "start": spawn_id = "from_camp"
	super._ready()
	$Rat.visible = not state.flags.get("rat_defeated", false)
	hud.objective.text = "Продолжить путь по штольне"

func _spawn_x() -> float:
	return 380.0

func _process(delta: float) -> void:
	super._process(delta)
	if not $Rat.visible or encounter_pending: return
	player.position.x = minf(player.position.x, $Rat.position.x - 125.0)
	if not hud.panel.visible and player.movement_enabled and player.position.x >= $Rat.position.x - 145.0:
		encounter_pending = true
		player.movement_enabled = false
		encounter_requested.emit("tunnel_rat", player.position.x)
