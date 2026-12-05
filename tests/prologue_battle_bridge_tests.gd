extends SceneTree

const Model = preload("res://scripts/formation_model.gd")
const Encounter = preload("res://scripts/formation_encounter.gd")
const Battle = preload("res://scenes/formation_battle.tscn")
const FormationTiming = preload("res://scripts/formation_timing.gd")
const Hero = preload("res://data/units/hero.tres")
const Rat = preload("res://data/units/rat.tres")

var checks := 0
var failures := 0
var battle
var reported: Array = []
var timing_result: Dictionary = {}
var timing_completed := false

func _init() -> void:
	run.call_deferred()

func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func encounter(hp: int, items: Array, rat_hp := 48, enemy_first := false) -> Resource:
	var settings = Encounter.new()
	settings.starting_units.append({"unit":Hero, "id":"hero", "team":"player", "pos":9,
		"hp":hp, "items":items, "initiative":10 if enemy_first else Hero.initiative})
	settings.starting_units.append({"unit":Rat, "id":"rat", "team":"enemy", "pos":10,
		"hp":rat_hp, "items":[], "initiative":Rat.initiative})
	return settings

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func inject_attack() -> void:
	if not is_instance_valid(battle) or not battle.timing.panel.accepting:
		return
	var panel = battle.timing.panel
	panel.started_at = Time.get_ticks_usec() - 570000
	key(KEY_SPACE, true)
	key(KEY_SPACE, false)

func receive(outcome: String, units: Array) -> void:
	reported.append({"outcome":outcome, "units":units, "busy":battle.busy,
		"events":battle.model.events.size(), "animation":battle.board.animated.duplicate()})

func wait_report() -> void:
	var deadline := Time.get_ticks_msec() + 6000
	while reported.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	expect(reported.size() == 1, "Campaign completion arrives once within its time budget")

func run_check(overlay) -> void:
	timing_completed = false
	timing_result = await overlay._check("hero", "attack", "Проверка паузы")
	timing_completed = true

func run() -> void:
	root.size = Vector2i(1600, 900)
	var model = Model.new()
	var supplied: Array = ["bandage", "", ""]
	var settings = encounter(37, supplied)
	model.start_encounter(settings)
	expect(model.unit_by_id("hero").hp == 37, "Incoming wounded health is preserved")
	expect(model.unit_by_id("hero").items == supplied, "Incoming personal slots are preserved")
	expect(model.begin_support("item0", 9), "Supplied bandage is available in its actual slot")
	model.finish_support({})
	expect(model.unit_by_id("hero").hp == 55 and model.unit_by_id("hero").items[0] == "",
		"Using the incoming item changes health and empties that slot")
	expect(supplied[0] == "bandage" and settings.starting_units[0].items[0] == "bandage",
		"Combat does not mutate the caller's item arrays")
	model.start_encounter(encounter(37, []))
	expect(model.unit_by_id("hero").items.is_empty() and model.legal_targets("item0").is_empty(),
		"Explicitly empty inventory never receives test stock")
	model.start_encounter(encounter(0, ["", "", ""]))
	expect(model.unit_by_id("hero").hp == 0 and model.outcome == "loss", "Zero health is not silently restored")
	model.start(0)
	expect(model.unit_by_id("hero").hp == Hero.health and model.unit_by_id("hero").items == ["potion", "bandage", "tonic"],
		"Standalone scenarios retain their existing defaults")

	battle = Battle.instantiate()
	battle.process_mode = Node.PROCESS_MODE_PAUSABLE
	battle.campaign_encounter = encounter(37, ["", "bandage", ""], 1)
	battle.campaign_finished.connect(receive)
	root.add_child(battle)
	await process_frame
	expect(not battle.choosing and battle.model.units.size() == 2, "Campaign starts the supplied encounter directly")
	expect(not battle.get_node("%Restart").visible and not battle.get_node("%Scenarios").visible
		and not battle.get_node("%Previous").visible, "Standalone restart and selection are hidden in the campaign")
	process_frame.connect(inject_attack)
	battle._select("attack")
	battle._cell_chosen(10)
	var animation_deadline := Time.get_ticks_msec() + 2500
	while battle.board.animated.is_empty() and Time.get_ticks_msec() < animation_deadline:
		await process_frame
	expect(not battle.board.animated.is_empty(), "The finishing attack reaches its visual motion")
	paused = true
	var frozen_motion: float = battle.board.motion
	await create_timer(0.35, true, false, true).timeout
	expect(is_equal_approx(battle.board.motion, frozen_motion) and reported.is_empty(),
		"Paused finishing animation freezes and cannot report victory early")
	paused = false
	await wait_report()
	process_frame.disconnect(inject_attack)
	if not reported.is_empty():
		expect(reported[0].outcome == "win" and not reported[0].busy and reported[0].events == 0
			and reported[0].animation.is_empty(), "Victory is reported after events and animation finish")
		expect(reported[0].units[0].hp == 37 and reported[0].units[0].items == ["", "bandage", ""],
			"Result carries actual surviving health and unused personal slots")
		expect(reported[0].units.size() == 2 and reported[0].units[1].hp == 0,
			"Result retains fallen participants even after removal from the visible board")
		reported[0].units[0].hp = 1
		expect(battle.model.unit_by_id("hero").hp == 37, "Completion gives the owner an independent snapshot")
	battle._refresh()
	battle._refresh()
	await process_frame
	expect(reported.size() == 1, "Repeated refreshes do not repeat the campaign outcome")
	battle.queue_free()
	await process_frame

	reported.clear()
	battle = Battle.instantiate()
	battle.process_mode = Node.PROCESS_MODE_PAUSABLE
	battle.campaign_encounter = encounter(1, [], 48, true)
	battle.campaign_finished.connect(receive)
	root.add_child(battle)
	await create_timer(0.08, true, false, true).timeout
	paused = true
	await create_timer(0.6, true, false, true).timeout
	expect(battle.model.unit_by_id("hero").hp == 1 and not battle.timing.panel.accepting,
		"Enemy decision delay does not enter a timing prompt while paused")
	paused = false
	await wait_report()
	if not reported.is_empty():
		expect(reported[0].outcome == "loss" and reported[0].units[0].hp == 0,
			"Loss reports all fallen player health instead of restarting")
	battle.get_node("%Restart").pressed.emit()
	battle.get_node("%Scenarios").pressed.emit()
	expect(battle.model.outcome == "loss" and not battle.choosing, "Standalone handlers cannot bypass campaign death")
	battle.queue_free()
	await process_frame

	var overlay = FormationTiming.new()
	overlay.process_mode = Node.PROCESS_MODE_PAUSABLE
	root.add_child(overlay)
	await process_frame
	run_check(overlay)
	await create_timer(0.05, true, false, true).timeout
	paused = true
	await create_timer(0.3, true, false, true).timeout
	expect(not overlay.panel.running and not timing_completed, "Windup timer does not continue while paused")
	paused = false
	var deadline := Time.get_ticks_msec() + 2000
	while not overlay.panel.accepting and Time.get_ticks_msec() < deadline:
		await process_frame
	expect(overlay.panel.accepting, "Windup resumes into the input window")
	await create_timer(0.08, true, false, true).timeout
	paused = true
	var frozen: float = overlay.panel.elapsed
	await create_timer(0.7, true, false, true).timeout
	expect(overlay.panel.accepting and is_equal_approx(overlay.panel.elapsed, frozen),
		"Paused input window neither expires nor advances its visible circle")
	key(KEY_SPACE, true)
	paused = false
	await process_frame
	expect(overlay.panel.accepting and not overlay.panel.consumed, "A key held across resume is not a timing press")
	expect(overlay.panel.elapsed < 0.3, "Wall time spent paused does not become timing elapsed")
	key(KEY_SPACE, false)
	await process_frame
	overlay.panel.started_at = Time.get_ticks_usec() - 560000
	key(KEY_SPACE, true)
	key(KEY_SPACE, false)
	expect(not overlay.panel.accepting and not timing_completed, "An early result remains visible until its active window ends")
	paused = true
	await create_timer(0.7, true, false, true).timeout
	expect(not timing_completed, "The post-input impact timer is also paused")
	paused = false
	deadline = Time.get_ticks_msec() + 2000
	while not timing_completed and Time.get_ticks_msec() < deadline:
		await process_frame
	expect(timing_completed and timing_result.get("grade", -1) == 2,
		"Resumed window keeps its original timing grade and finishes normally")
	overlay.queue_free()
	await process_frame
	print("PROLOGUE_BATTLE_BRIDGE: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
