extends SceneTree

const FormationTiming = preload("res://scripts/formation_timing.gd")

class Board extends RefCounted:
	var ducks: Array = []
	func duck_allies(_cell: int) -> Array:
		return ducks

var overlay
var board = Board.new()
var checks := 0
var failures := 0
var inputs: Array = []
var cues: Array = []
var successful_ducks: Array = []

func _init() -> void:
	call_deferred("run")

func expect(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func _inject():
	if not overlay.panel.accepting or inputs.is_empty():
		return
	var press: Array = inputs.pop_front()
	var panel = overlay.panel
	expect(panel.kind == press[0], "Unexpected timing prompt: " + panel.kind)
	panel.started_at = Time.get_ticks_usec() - int(press[2] * 1000000.0)
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = press[1]
		event.keycode = press[1]
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func run() -> void:
	overlay = FormationTiming.new()
	root.add_child(overlay)
	await process_frame
	expect(not overlay.visible, "Invisible idle overlay allows board input")
	var actor = {"id":"hero", "label":"Искатель", "team":"player", "pos":6}
	var target = {"id":"blind", "label":"Слепец", "team":"enemy", "pos":3}
	board.ducks = [{"id":"support", "label":"Копейщик"}, {"id":"elf", "label":"Иллирия"}]
	overlay.windup.connect(func(id, kind):
		if kind == "duck_success": successful_ducks.append(id)
		else: cues.append([id,kind]))
	process_frame.connect(_inject)
	inputs = [["duck",KEY_E,0.52],["duck",KEY_E,0.53],["attack",KEY_SPACE,0.56]]
	var effect: Dictionary = await overlay.resolve(board,actor,target)
	expect(cues == [["support","duck"],["elf","duck"],["hero","attack"]], "Allies are prompted in attack order even when attacking left")
	expect(is_equal_approx(effect.factor,1.25) and effect.failed_ducks.is_empty(), "Perfect chain bonuses apply once")
	expect(successful_ducks == ["support","elf"],"Only successful duck checks trigger a crouch pose")
	expect(not overlay.visible and not overlay.panel.running, "Attack releases mouse and keyboard capture")
	cues.clear()
	successful_ducks.clear()
	inputs = [["duck",KEY_E,0.10],["duck",KEY_E,0.34]]
	effect = await overlay.resolve(board,actor,target)
	expect(cues == [["support","duck"],["elf","duck"]], "Failed duck still checks the following ally; attack is cancelled")
	expect(effect.failed_ducks == ["support"] and is_zero_approx(effect.factor), "Only failing ally takes friendly fire")
	expect(successful_ducks == ["elf"],"Failed ally never displays a successful crouch")
	inputs = [["defense",KEY_Q,0.51]]
	effect = await overlay.resolve(board,target,actor)
	expect(is_equal_approx(effect.factor,0.5) and not effect.counter, "Perfect parry halves damage")
	expect(effect.grade_index == 1 and effect.defense_grade == 2,
		"Excellent defense is not displayed as a red critical hit against the defender")
	inputs = [["defense",KEY_E,0.58]]
	effect = await overlay.resolve(board,target,actor)
	expect(is_zero_approx(effect.factor) and effect.counter, "Perfect dodge yields counter")
	effect = await overlay.resolve(board,target,actor)
	expect(is_equal_approx(effect.factor,1) and not effect.counter and not overlay.visible, "Defense timeout applies full damage and releases overlay")
	process_frame.disconnect(_inject)
	overlay.queue_free()
	await process_frame
	print("FORMATION_TIMING_TESTS: %s checks, %s failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
