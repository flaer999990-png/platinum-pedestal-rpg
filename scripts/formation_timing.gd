extends Control

signal windup(unit_id: String, kind: String)

const TimingPanel = preload("res://scenes/timing_panel.tscn")
const TimingRules = preload("res://scripts/timing_panel.gd")
const WINDUP_SECONDS = 0.20

var panel = TimingPanel.instantiate()
var _pause_started_usec := 0
var _paused_total_usec := 0

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_pause_started_usec = Time.get_ticks_usec()
	elif what == NOTIFICATION_UNPAUSED:
		if _pause_started_usec > 0:
			_paused_total_usec += Time.get_ticks_usec() - _pause_started_usec
		_pause_started_usec = 0

func _active_clock_usec() -> int:
	var now := Time.get_ticks_usec()
	return now - _paused_total_usec - (now - _pause_started_usec if _pause_started_usec > 0 else 0)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -330.0
	panel.offset_right = 330.0
	panel.offset_top = 92.0
	panel.offset_bottom = 392.0
	panel.hide()
	hide()

func resolve(model, actor: Dictionary, target: Dictionary) -> Dictionary:
	show()
	var effect: Dictionary
	if actor.team == "player":
		effect = await _player_attack(model, actor, target)
	else:
		effect = await _enemy_attack(actor, target)
	hide()
	return effect

func resolve_support(actor: Dictionary, action: String) -> Dictionary:
	show()
	var data: Dictionary = CombatModel.ACTIONS.get(action, {})
	var check := await _check(str(actor.id), "attack", "Пробел - %s" % data.get("name", "действие"))
	hide()
	return {"factor":CombatModel.EFFICIENCY[check.grade], "failed_ducks":[], "counter":false,
		"grade":CombatModel.GRADES[check.grade], "grade_index":int(check.grade)}

func _player_attack(model, actor: Dictionary, target: Dictionary) -> Dictionary:
	var failed: Array = []
	var allies: Array = model.duck_allies(int(target.pos))
	var all_excellent := not allies.is_empty()
	for ally in allies:
		var duck := await _check(str(ally.id), "duck", "Пригибание · %s · E" % ally.label)
		if duck.grade > 0:
			windup.emit(str(ally.id),"duck_success")
		if duck.grade == 0:
			failed.append(ally.id)
		all_excellent = all_excellent and duck.grade == 2
	if not failed.is_empty():
		return {"factor": 0.0, "failed_ducks": failed, "counter": false, "grade": "Атака сорвана", "grade_index":0}
	var attack := await _check(str(actor.id), "attack", "%s атакует · Пробел" % actor.label)
	var factor: float = CombatModel.EFFICIENCY[attack.grade]
	if all_excellent:
		factor += 0.1
	return {"factor": factor, "failed_ducks": [], "counter": false, "grade": CombatModel.GRADES[attack.grade], "grade_index":int(attack.grade)}

func _enemy_attack(actor: Dictionary, target: Dictionary) -> Dictionary:
	var title := "%s атакует · %s защищается · Q / E" % [actor.label, target.label]
	var defense := await _check(str(actor.id), "defense", title)
	var factor := 1.0
	if defense.kind == "parry":
		factor = [1.0, 0.7, 0.5][defense.grade]
	elif defense.kind == "dodge":
		factor = [1.0, 0.5, 0.0][defense.grade]
	return {"factor": factor, "failed_ducks": [], "counter": defense.kind == "dodge" and defense.grade == 2,
		"grade": CombatModel.GRADES[defense.grade], "grade_index":1, "defense_grade":int(defense.grade)}

func _check(unit_id: String, kind: String, title: String) -> Dictionary:
	windup.emit(unit_id, kind)
	await get_tree().create_timer(WINDUP_SECONDS, false).timeout
	var started := _active_clock_usec()
	var result: Dictionary = await panel.begin(kind, title)
	# Keep the outcome visible until impact, including when the key was pressed early.
	var remaining := TimingRules.WINDOW_SECONDS - float(_active_clock_usec() - started) / 1000000.0
	if remaining > 0.0:
		await get_tree().create_timer(remaining, false).timeout
	panel.hide()
	return result
