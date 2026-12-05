extends SceneTree

var checks := 0
var failures := 0
var app

func _init() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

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

func press(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)

func settle() -> void:
	var deadline := Time.get_ticks_msec()+20000
	while app.busy and Time.get_ticks_msec()<deadline:
		await process_frame
	expect(not app.busy, "Initiative actors and timing prompts resolve")

func choose_cell(cell: int) -> void:
	click_at(app.board.get_global_transform() * app.board.cell_center(cell))

func run() -> void:
	root.size = Vector2i(1600,900)
	change_scene_to_file("res://scenes/formation_battle.tscn")
	await scene_changed
	await process_frame
	app = current_scene
	if app == null or app.name != "FormationBattle":
		push_error("The project did not open the twenty-cell battle scene")
		quit(1)
		return
	expect(app.choosing, "Encounter selection opens")
	expect(app.buttons.size() == 14, "The merged interface shows classic actions and formation moves")
	Engine.time_scale = 5.0
	click(app.get_node("%EnemyIntercepts"))
	click(app.get_node("%StartBreakthrough"))
	await process_frame
	await process_frame
	expect(not app.choosing and app.model.width == 20 and app.model.active_id == "hero",
		"The twenty-cell scenario begins with the fastest actor")
	expect(app.model.unit_by_id("illyria").initiative != app.model.unit_by_id("blind").initiative,
		"Character and monster base initiatives differ")
	expect(app.buttons["pierce2"].position.x > app.buttons["attack"].position.x,
		"The action grid lays out separate hit targets")
	click(app.buttons["step"])
	choose_cell(10)
	await settle()
	expect(app.model.unit_by_id("hero").pos == 10,"A step updates the actor position during its personal turn")
	click(app.get_node("%Initiative").get_child(0))
	expect(app.inspected == 10,"Initiative chip follows the actor after a move in the same turn")
	click(app.get_node("%Restart"))
	press(KEY_4)
	expect(app.selected == "heal", "Legacy 1-9 action mapping remains intact")
	press(KEY_ESCAPE)
	click(app.buttons["leap_strike"])
	expect(app.board.targets.has(14), "Leap-strike highlights its landing cell beside the target")
	choose_cell(14)
	await settle()
	expect(app.model.unit_by_id("hero").jump == 14, "Player can telegraph the combined leap and attack")
	click(app.get_node("%EndTurn"))
	await settle()
	expect(app.model.active_id == "support", "The next player character acts after enemies by initiative")
	click(app.get_node("%EndTurn"))
	await settle()
	await settle()
	expect(app.model.unit_by_id("hero").pos == 14, "The hero lands behind the frontline after its next initiative turn")
	expect(app.model.unit_by_id("blind").hp < app.model.unit_by_id("blind").max_hp,
		"The landing resolves the linked attack using the combat timing system")
	expect(not app.journal.is_empty(), "Completed actions remain in the journal")
	var saved_log: String = app.get_node("%Log").text
	click(app.get_node("%LogToggle"))
	expect(app.get_node("%JournalPanel").visible, "Journal opens through its header button")
	click(app.get_node("%LogToggle"))
	expect(not app.get_node("%JournalPanel").visible and app.get_node("%Log").text == saved_log,
		"Collapsing the journal preserves accumulated entries")
	expect(app.get_node("%Initiative").get_child_count() == app.model.units.size(),
		"Initiative displays all living actors")
	expect(app.buttons["attack"].get_node("Icon").texture != null, "Attack uses an illustrated icon")
	expect(app.get_node("%HeroPortrait").texture != null, "Active actor portrait is present")
	for control in [app.get_node("%Hud"),app.get_node("%ActionGrid"),app.get_node("%EndTurn")]:
		expect(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(control.get_global_rect()),
			"Combat controls fit within the base viewport")
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://output/combat-visual/formation-finished.png")
	click(app.get_node("%Restart"))
	expect(app.model.unit_by_id("hero").pos == 11 and app.model.unit_by_id("hero").jump == 0,
		"Restart resets positions, intents, and the initiative queue")
	click(app.get_node("%Scenarios"))
	expect(app.choosing, "Scenario selection returns to the twenty-cell setup")
	Engine.time_scale = 1.0
	await create_timer(0.65,true,false,true).timeout
	print("FORMATION_UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
