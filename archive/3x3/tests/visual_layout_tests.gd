extends SceneTree

var app
var checks: int = 0
var failures: int = 0
var capture_enabled: bool = false

func _init() -> void:
	call_deferred("run")

func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)

func key(code: int) -> void:
	for pressed in [true, false]:
		var event = InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func click(control: Control) -> void:
	var point = control.get_global_rect().get_center()
	for pressed in [true, false]:
		var event = InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func card_for(unit: Combatant):
	var container = app.combat_panel.get_node("Board/Players" if unit.team == 0 else "Board/Enemies")
	for card in container.get_children():
		if card.get("combatant") == unit:
			return card
	return null

func resolve_check(code: int, elapsed: float) -> void:
	app.timing.started_at = Time.get_ticks_usec() - int((app.timing.PREPARE_TIME + elapsed) * 1000000.0)
	app.timing._process(0.0)
	key(code)

func capture(name: String) -> void:
	if not capture_enabled:
		return
	await RenderingServer.frame_post_draw
	var image = root.get_texture().get_image()
	var path = "res://output/combat-visual/" + name + ".png"
	expect(image.save_png(path) == OK, "saved actual viewport capture " + name)

func check_layout() -> void:
	var viewport = Rect2(Vector2.ZERO, Vector2(1600, 900))
	var hud: Control = app.combat_panel.get_node("HUD")
	expect(viewport.encloses(hud.get_global_rect()), "HUD stays inside 1600x900 canvas")
	for index in range(10):
		var button: Control = app.action_buttons[index]
		expect(button.is_visible_in_tree() and hud.get_global_rect().encloses(button.get_global_rect()), "action button visible inside HUD " + str(index + 1))
	var abilities = app.hud.get_node("Actions/Abilities").get_global_rect()
	var target = app.hud.get_node("Target").get_global_rect()
	expect(not abilities.intersects(target), "abilities and target panel do not overlap")
	var left = app.combat_panel.get_node("Board/Players").get_global_rect()
	var right = app.combat_panel.get_node("Board/Enemies").get_global_rect()
	expect(not left.intersects(right), "teams retain a gap at the front")

func run() -> void:
	capture_enabled = DisplayServer.get_name() != "headless" and "--capture" in OS.get_cmdline_user_args()
	root.size = Vector2i(1600, 900)
	root.content_scale_size = Vector2i(1600, 900)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	app = load("res://scenes/battle.tscn").instantiate()
	root.add_child(app)
	current_scene = app
	await process_frame
	await process_frame
	expect(app.preparing and app.loadout_controls.size() == 3, "preparation and nine personal slots available")
	expect(Rect2(Vector2.ZERO, Vector2(1600, 900)).encloses(app.get_node("Setup").get_global_rect()), "preparation panel inside canvas")
	await capture("preparation")
	app.setup_panel.get_node("Encounter").select(1)
	app._encounter_changed(1)
	click(app.setup_panel.get_node("Start"))
	await process_frame
	await process_frame
	expect(not app.preparing and app.model.teams[1].size() == 2, "start button loads large encounter")
	check_layout()
	var actor = app.model.active
	click(app.action_buttons[0])
	await process_frame
	await process_frame
	expect(app.selected == "attack" and actor.ap == 3, "mouse action selection preserves AP")
	click(card_for(app.model.teams[1][1]))
	expect(actor.ap == 3 and not app.busy, "clicking rear target is rejected without AP cost")
	click(card_for(app.model.teams[1][0]))
	await create_timer(0.25).timeout
	expect(app.busy and actor.ap == 2 and app.timing.kind == "attack", "valid world sprite starts paid attack and one circle")
	resolve_check(KEY_SPACE, 0.57)
	await create_timer(0.9).timeout
	expect(not app.busy and app.model.teams[1][0].hp == 154, "sprite attack resolves excellent damage")
	key(KEY_6)
	await process_frame
	await process_frame
	var neighbor = app.model.teams[0][1]
	click(card_for(neighbor))
	await create_timer(0.4).timeout
	expect(app.model.active == actor and app.model.position(actor) == 1 and actor.ap == 1, "keyboard selection and sprite neighbor exchange preserve active turn")
	key(KEY_7)
	await process_frame
	await process_frame
	click(card_for(actor))
	await create_timer(0.4).timeout
	expect(actor.items[0] == "" and app.model.active == neighbor, "personal item consumed through UI and next actor selected")
	expect(app.hud.get_node("Hero/Stats/Name").text == "Иллирия", "HUD follows active hero after exchange and AP exhaustion")
	app.inspect_target(app.model.teams[1][0])
	await capture("battle-player")
	# Skip remaining personal turns; the normal enemy coroutine starts defense.
	app.end_turn()
	app.end_turn()
	await create_timer(0.50).timeout
	expect(app.model.side == 1 and app.timing.kind == "defense" and app.busy, "normal enemy phase presents common Q/E defense")
	expect(app.timing.circle_centers(660).size() == 2, "two defense circles available in real battle scene")
	await capture("battle-circles")
	if "--capture-only" in OS.get_cmdline_user_args():
		print("VISUAL_CAPTURE: %d checks, %d failures" % [checks, failures])
		quit(0 if failures == 0 else 1)
		return
	# Finish the same fight and two other encounters through UI input.
	await autoplay()
	expect(app.model.winner == 0, "large encounter completed through UI")
	for encounter_index in [0, 2]:
		app.show_preparation()
		app.setup_panel.get_node("Encounter").select(encounter_index)
		click(app.setup_panel.get_node("Start"))
		await process_frame
		await process_frame
		check_layout()
		await autoplay()
		expect(app.model.winner == 0, "UI full fight completed, encounter " + str(encounter_index))
	app.show_preparation()
	expect(app.preparing and app.get_node("Setup").visible, "restart returns to editable preparation")
	app.setup_panel.get_node("Encounter").select(2)
	app.start_battle()
	for unit in app.model.teams[0]:
		unit.hp = 1
	for index in range(3):
		app.end_turn()
	await create_timer(0.25).timeout
	resolve_check(KEY_Q, 0.1)
	await create_timer(0.9).timeout
	expect(app.model.winner == 1 and not app.busy, "party defeat resolves and leaves restart available")
	expect(app.hud.get_node("Hero/Stats/Health").value == 0 and app.hud.get_node("Hero/Portrait").texture == null, "defeat clears stale hero health and portrait")
	expect(app.layout.get_node("Restart").disabled == false, "restart enabled after party defeat")
	print("VISUAL_UI_TESTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func autoplay() -> void:
	var steps = 0
	while app.model.winner == -1 and steps < 1000:
		steps += 1
		if app.busy:
			if app.timing.running:
				await process_frame
				var check = app.timing.kind
				if check == "defense":
					resolve_check(KEY_Q, 0.51)
				elif check == "duck":
					resolve_check(KEY_E, 0.4)
				else:
					resolve_check(KEY_SPACE, 0.45)
			await create_timer(0.06).timeout
		else:
			if app.model.side == 0:
				click(app.action_buttons[0])
				await process_frame
				await process_frame
				click(card_for(app.model.teams[1][0]))
			await process_frame
	await create_timer(0.4).timeout
	expect(steps < 1000, "UI battle terminates within bounded input loop")
