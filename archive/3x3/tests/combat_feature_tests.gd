extends SceneTree
var app
var checks = 0
var failures = 0
func _init() -> void:
	call_deferred("run")
func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL: " + label)
func key(code: int) -> void:
	for down in [true, false]:
		var event = InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
func grade(code: int, elapsed: float) -> void:
	app.timing.started_at = Time.get_ticks_usec() - int(elapsed * 1000000.0)
	app.timing._process(0.0)
	key(code)
func run() -> void:
	app = load("res://scenes/battle.tscn").instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	app.setup_panel.get_node("Encounter").select(2)
	app.start_battle()
	app.select_action("pierce2")
	var creature = app.combat_panel.get_node("Board/Enemies").get_child(0)
	expect(creature.combatant.definition.size == 3, "three-slot creature used for partial coverage")
	expect(creature.covered_slots == [0, 1], "two-cost pierce previews positions one and two only")
	expect(not creature.covered_slots.has(2), "third occupied position is not falsely marked")
	expect(app.model.active.ap == 3, "preview never costs AP")
	app.select_action("attack")
	expect(creature.covered_slots == [0], "ordinary hit covers one slot of a large creature")
	app.selected = ""
	app.refresh()
	var enemy = app.model.teams[1][0]
	var hp = enemy.hp
	app.select_action("attack")
	app.target_clicked(enemy)
	await create_timer(0.25).timeout
	expect(app.timing.running and app.timing.elapsed >= 0, "circle appears already active without preparation")
	expect(app.timing.PREPARE_TIME == 0, "no hidden preparation interval")
	key(KEY_SPACE)
	await create_timer(0.1).timeout
	expect(enemy.hp == hp, "early press locks result without applying damage before contact")
	await create_timer(0.8).timeout
	expect(enemy.hp == hp - 18, "damage applied once at impact using poor multiplier")
	expect(not app.busy and app.model.active.ap == 2, "recovery finishes before next input")
	app.end_turn()
	app.end_turn()
	var actor = app.model.active
	var front = app.model.teams[0][0]
	var second = app.model.teams[0][1]
	var front_hp = front.hp
	var second_hp = second.hp
	app.select_action("attack")
	app.target_clicked(enemy)
	await create_timer(0.25).timeout
	expect(app.timing.kind == "duck" and app.timing.get_node("Margin/Content/Title").text.contains(second.definition.display_name), "rear shot first checks the adjacent ally")
	grade(KEY_E, 0.1)
	await create_timer(0.8).timeout
	expect(second.hp == second_hp, "failed first ally is not damaged before both checks finish")
	expect(app.timing.running and app.timing.get_node("Margin/Content/Title").text.contains(front.definition.display_name), "second ally still receives an independent check")
	grade(KEY_E, 0.4)
	await create_timer(0.9).timeout
	expect(second.hp == second_hp - 9 and front.hp == front_hp, "only failed ally receives friendly damage")
	expect(enemy.hp == hp - 18, "any failed duck prevents enemy damage")
	expect(actor.ap == 2 and not app.busy, "individual checks charge AP once and return control")
	var log = "\n".join(app.model.messages)
	expect(log.contains("Иллирия - пригибание: Плохо") and log.contains("Искатель - пригибание: Хорошо"), "log identifies both individual results")
	var panel = load("res://scenes/timing_panel.tscn").instantiate()
	root.add_child(panel)
	var results = []
	panel.completed.connect(func(result): results.append(result))
	panel.begin("duck", "fresh")
	key(KEY_E)
	expect(results.size() == 1, "fresh press accepted immediately without an arming frame")
	expect(app.timing.OUTER_RADIUS == 60, "reduced indicator radius")
	print("FEATURE_TESTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
