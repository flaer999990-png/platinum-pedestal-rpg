extends SceneTree

const Formation = preload("res://scripts/formation_model.gd")
const Classic = preload("res://scripts/combat_model.gd")
const Config = preload("res://scripts/formation_encounter.gd")
const Hero = preload("res://data/units/hero.tres")
const Rat = preload("res://data/units/rat.tres")
var checks := 0
var failures := 0

func _init() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func actor(stats: Resource, team: String, cell: int, id: String, initiative: int) -> Dictionary:
	return {"unit":stats,"team":team,"pos":cell,"id":id,"initiative":initiative}

func compare_friendly_fire() -> void:
	for action in ["attack","pierce2","pierce3"]:
		for bonus in [0.0,0.3]:
			for failed_index in [0,1]:
				var classic = Classic.new()
				classic.setup([Hero,Hero,Hero],[Rat])
				classic.active = classic.teams[0][2]
				classic.active.buff = bonus
				var started: bool = classic.begin_action(action,classic.teams[1][0])
				expect(started,"Legacy fixture accepts " + action)
				classic.resolve_individual_ducks([0,1] if failed_index == 0 else [1,0])
				var expected_hp: int = classic.teams[0][1 if failed_index == 0 else 0].hp
				for direction in [-1,1]:
					var model = Formation.new()
					var config = Config.new()
					config.starting_units.assign([
						actor(Hero,"player",10,"hero",90),
						actor(Hero,"player",10+direction,"near",80),
						actor(Hero,"player",10+direction*2,"far",70),
						actor(Rat,"enemy",10+direction*3,"rat",50)])
					model.start_encounter(config)
					model.active_unit().buff = bonus
					var failed_id := "near" if failed_index == 0 else "far"
					var ok: bool = model.perform(action,10+direction*3,
						{"factor":0.0,"failed_ducks":[failed_id],"grade_index":0})
					expect(ok,"Formation fixture accepts " + action)
					expect(model.unit_by_id(failed_id).hp == expected_hp,
						"Friendly fire matches legacy base: action=%s buff=%.1f failed=%s direction=%d expected_hp=%d actual_hp=%d" %
						[action,bonus,failed_id,direction,expected_hp,model.unit_by_id(failed_id).hp])
					var results: Array = model.events.filter(func(e): return e.type == "result")
					if not results.is_empty():
						var multiplier: float = (1.0+bonus)*Classic.ACTIONS[action].scale*(0.5 if failed_index == 0 else 0.25)
						expect(is_equal_approx(float(results[0].percent),multiplier*100.0),
							"Friendly-fire percentage matches the base damage modifiers")

func click_at(point: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event,true)

func click(control: Control) -> void:
	click_at(control.get_global_rect().get_center())

func run() -> void:
	compare_friendly_fire()
	root.size = Vector2i(1600,900)
	change_scene_to_file("res://scenes/formation_battle.tscn")
	await scene_changed
	await process_frame
	var app = current_scene
	click(app.get_node("%StartBreakthrough"))
	await process_frame
	app.board.focus_cell(20,true)
	click_at(app.board.get_global_transform()*app.board.cell_center(20))
	expect(app.inspected == 20,"The player can inspect a distant empty cell")
	click(app.get_node("%Restart"))
	expect(app.inspected == 0 and app.get_node("%TargetName").text == "Выберите клетку",
		"Restart clears the old inspected target")
	expect(not app.get_node("%TargetHealth").visible and app.get_node("%Inspect").text.is_empty(),
		"Restart leaves no old target details on screen")
	var config = Config.new()
	var weak = Rat.duplicate()
	weak.health = 1
	config.starting_units.assign([
		actor(Hero,"player",10,"hero",90),actor(weak,"enemy",11,"rat",50)])
	app.model.start_encounter(config)
	app.board.reset_presentation()
	app._refresh()
	click(app.buttons["attack"])
	click_at(app.board.get_global_transform()*app.board.cell_center(11))
	var deadline := Time.get_ticks_msec()+5000
	while app.busy and Time.get_ticks_msec()<deadline:
		await process_frame
	expect(app.model.outcome == "win" and not app.busy,"The final hit reaches a settled victory through UI input")
	expect(app.get_node("%ActorStatus").text == "Столкновение завершено",
		"Victory does not label a survivor as currently taking a turn")
	expect(app.get_node("%EndTurn").disabled,"A completed battle disables the end-turn command")
	print("FORMATION_CYCLE_REGRESSIONS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
