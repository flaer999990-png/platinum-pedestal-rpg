extends SceneTree

const Game = preload("res://scenes/prologue_game.tscn")
const State = preload("res://scripts/prologue_state.gd")
const Save = preload("res://scripts/prologue_save.gd")
var app
var checks := 0
var failures := 0
var capture := false
var save_path := ""
var timing_enabled := false
var race_pause_seen := false

func _init() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	call_deferred("run")

func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func frames(count := 3) -> void:
	for index in count: await process_frame

func key_event(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func press(code: Key) -> void:
	key_event(code, true)
	await process_frame
	key_event(code, false)
	await frames()

func click_at(position: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
	await frames()

func click(button: Control) -> void:
	await frames()
	await click_at(button.get_global_rect().get_center())

func approach(point: String) -> void:
	app.location.player.position.x = app.location.get_node("Points/" + point).position.x
	await frames()
	await press(KEY_E)

func spawn_app() -> void:
	if is_instance_valid(app):
		root.remove_child(app)
		app.queue_free()
		await frames()
	app = Game.instantiate()
	app.save_store = Save.new(save_path)
	root.add_child(app)
	current_scene = app
	await frames()

func wait_mode(expected: String, seconds := 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while app.mode != expected and Time.get_ticks_msec() < deadline:
		await process_frame
	var reached: bool = app.mode == expected
	expect(reached, "Runtime reaches mode %s within its budget (got %s)" % [expected, app.mode])
	return reached

func wait_battle_idle() -> void:
	var deadline := Time.get_ticks_msec() + 8000
	while app.mode == "battle" and app.battle.busy and Time.get_ticks_msec() < deadline:
		await process_frame
	expect(app.mode != "battle" or not app.battle.busy, "Real battle action releases controls or returns its outcome")
	await frames()

func inject_timing() -> void:
	if not timing_enabled or not is_instance_valid(app) or app.mode != "battle" or paused or not is_instance_valid(app.battle): return
	var panel = app.battle.timing.panel
	if not panel.accepting or panel.consumed: return
	var code: Key = KEY_SPACE
	if panel.kind == "defense": code = KEY_Q
	elif panel.kind == "duck": code = KEY_E
	panel.started_at = Time.get_ticks_usec() - 570000
	key_event(code, true)
	key_event(code, false)

func battle_action(action: String, cell: int, settle := true) -> void:
	var fight = app.battle
	await click(fight.buttons[action])
	fight.board.focus_cell(cell, true)
	await frames()
	await click_at(fight.board.get_global_transform() * fight.board.cell_center(cell))
	if settle: await wait_battle_idle()

func shot(name: String) -> void:
	if not capture: return
	await frames()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://output/prologue-stage2-preview/" + name + ".png")

func finish() -> void:
	timing_enabled = false
	if process_frame.is_connected(inject_timing): process_frame.disconnect(inject_timing)
	for code in [KEY_A, KEY_D, KEY_E, KEY_I, KEY_J, KEY_SPACE, KEY_Q]: key_event(code, false)
	paused = false
	if is_instance_valid(app): app.queue_free()
	await frames()
	for suffix in ["", ".pending", ".previous"]:
		if FileAccess.file_exists(save_path + suffix): DirAccess.remove_absolute(save_path + suffix)
	DirAccess.remove_absolute(save_path.get_base_dir())
	print("PROLOGUE_FLOW: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func run() -> void:
	root.size = Vector2i(1600, 900)
	save_path = ProjectSettings.globalize_path("res://.tmp/prologue-flow-tests/autosave.json")
	for suffix in ["", ".pending", ".previous"]:
		if FileAccess.file_exists(save_path + suffix): DirAccess.remove_absolute(save_path + suffix)
	if capture: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://output/prologue-stage2-preview"))
	process_frame.connect(inject_timing)
	await spawn_app()
	expect(app.mode == "main_menu" and app.continue_button.disabled, "No save starts at the real main menu with Continue disabled")
	await shot("main-menu")
	await click(app.get_node("UI/Screen/MainMenu/Center/Column/NewGame"))
	if not await wait_mode("exploration"):
		await finish()
		return
	expect(FileAccess.file_exists(save_path), "New game immediately creates an actual save file")
	var initial = app.save_store.read_state()
	expect(initial != null and initial.location_id == "camp" and initial.spawn_id == "start" and not initial.flags.woke,
		"Initial disk checkpoint restores the beginning of awakening")
	expect(app.location.hud.panel.visible and not app.location.player.movement_enabled, "New game enters waking dialogue rather than a battle scenario")
	await click(app.location.hud.primary)
	await shot("camp")
	await click(app.menu_button)
	expect(app.mode == "pause" and paused, "Actual Menu button pauses exploration")
	var frozen_x: float = app.location.player.position.x
	key_event(KEY_D, true)
	await create_timer(0.15, true, false, true).timeout
	expect(app.location.player.position.x == frozen_x, "Paused exploration ignores held movement")
	await click(app.secondary)
	expect(app.mode == "confirm_menu" and paused, "Leaving pause asks about unsaved progress")
	await click(app.secondary)
	expect(app.mode == "pause" and paused, "Cancelling menu exit returns to paused gameplay")
	await click(app.primary)
	await create_timer(0.08, true, false, true).timeout
	expect(app.mode == "exploration" and not paused and app.location.player.position.x == frozen_x, "Resume does not carry a held movement key into exploration")
	key_event(KEY_D, false)
	await frames()
	await approach("Exit")
	expect(app.state.inspected.get("exit", false) and not app.state.camp_complete(), "Real exit inspection alone cannot satisfy the camp gate")
	await click(app.location.hud.primary)
	expect(app.state.location_id == "camp", "Incomplete exit action keeps the actual world in camp")
	for point in ["Body", "SleepingBag", "Backpack", "Diary"]:
		await approach(point)
		await click(app.location.hud.secondary if app.location.hud.secondary.visible else app.location.hud.primary)
	expect(app.state.inspected.size() == 5 and not app.state.has_diary and not app.state.camp_complete(), "Refusing every optional find and the diary preserves inspections but keeps the gate closed")
	await approach("Diary")
	await click(app.location.hud.primary)
	await press(KEY_J)
	expect(app.state.camp_complete() and not app.state.has_backpack, "Only the required diary is enough after all five inspections")
	await approach("Backpack")
	await click(app.location.hud.primary)
	await approach("Body")
	await click(app.location.hud.primary)
	await press(KEY_I)
	await click(app.location.hud.inventory_panel.get_node("Actions/Equip0"))
	expect(app.state.party[0].items == ["bandage", "", ""] and not app.state.inventory.has("bandage"), "Actual inventory UI reserves only the found bandage for the upcoming fight")
	await shot("inventory")
	await press(KEY_I)
	# A wounded fixture proves handoff without introducing any new production loot or balance.
	app.state.party[0].hp = 50
	await approach("Exit")
	await click(app.location.hud.primary)
	if not await wait_mode("exploration"):
		await finish()
		return
	expect(app.state.location_id == "tunnel" and app.location.player.position.x == 380.0, "Exit UI enters the tunnel at its matching arrival point")
	var arrival = app.save_store.read_state()
	var arrival_bytes := FileAccess.get_file_as_string(save_path)
	expect(arrival != null and arrival.location_id == "tunnel" and arrival.spawn_id == "from_camp" and arrival.visited.get("tunnel", false), "Transition writes the destination and newly visited map region to disk")
	expect(arrival.party[0].hp == 50 and arrival.party[0].items == ["bandage", "", ""] and arrival.camp_complete(), "Arrival checkpoint contains actual wounded health, assigned stock, quest and inspections")
	await shot("tunnel")
	app.location.player.position.x = 1700.0
	await frames()
	if not await wait_mode("battle"):
		await finish()
		return
	expect(app.battle_return_x <= 1405.0 and app.battle_return_x >= 1385.0, "Rat contact blocks physical passage and records the actual encounter position")
	expect(app.battle.model.unit_by_id("hero").hp == 50 and app.battle.model.unit_by_id("hero").items == ["bandage", "", ""], "Automatic encounter receives actual health and personal stock without prototype freebies")
	expect(app.battle.model.units.size() == 2 and not app.battle.choosing, "Encounter contains only the hero and one rat, with no scenario selection")
	await shot("battle")
	await battle_action("item0", 9)
	expect(app.battle.model.unit_by_id("hero").hp == 68 and app.battle.model.unit_by_id("hero").items[0] == "", "Real battle item action heals and consumes the supplied bandage")
	timing_enabled = false
	await battle_action("attack", 10, false)
	var deadline := Time.get_ticks_msec() + 2500
	while not app.battle.timing.panel.accepting and Time.get_ticks_msec() < deadline: await process_frame
	expect(app.battle.timing.panel.accepting, "Actual attack reaches its timing window")
	await click(app.menu_button)
	var frozen_time: float = app.battle.timing.panel.elapsed
	var frozen_health: int = app.battle.model.unit_by_id("tunnel_rat").hp
	await shot("pause")
	await create_timer(0.7, true, false, true).timeout
	expect(app.mode == "pause" and paused and app.battle.timing.panel.accepting and is_equal_approx(app.battle.timing.panel.elapsed, frozen_time), "Game pause holds the real timing window past its normal timeout")
	expect(app.battle.model.unit_by_id("tunnel_rat").hp == frozen_health, "No combat result resolves under the pause overlay")
	key_event(KEY_SPACE, true)
	await click(app.primary)
	await frames()
	expect(app.mode == "battle" and app.battle.timing.panel.accepting and not app.battle.timing.panel.consumed, "A timing key held through resume cannot score a hit")
	key_event(KEY_SPACE, false)
	await frames()
	timing_enabled = true
	await wait_battle_idle()
	await battle_action("attack", 10)
	if not await wait_mode("exploration"):
		await finish()
		return
	timing_enabled = false
	expect(app.state.flags.rat_defeated and not app.location.get_node("Rat").visible, "Victory removes the exploration enemy and records the completed encounter")
	expect(app.location.player.position.x == app.battle_return_x and app.state.party[0].hp == 68 and app.state.party[0].items == ["", "", ""], "Victory returns to the contact position with actual health and consumed slot")
	expect(FileAccess.get_file_as_string(save_path) == arrival_bytes, "Victory does not create an unapproved save or overwrite the arrival checkpoint")
	app.location.player.position.x = 1700.0
	await frames()
	expect(app.mode == "exploration", "Passing the defeated rat cannot repeat its encounter")
	await approach("CampExit")
	await frames()
	expect(app.state.location_id == "camp" and app.location.player.position.x == 2460.0 and not app.location.hud.panel.visible, "Backtracking uses the matching camp entrance without replaying awakening")
	expect(not app.location.get_node("Points/Diary").visible and not app.location.get_node("Points/Backpack").visible, "Returning scene restores collected object visibility")
	var returned = app.save_store.read_state()
	expect(returned.flags.rat_defeated and returned.party[0].hp == 68 and returned.party[0].items == ["", "", ""] and returned.camp_complete(), "Return transition persists victory, actual item expenditure and camp progress")
	await spawn_app()
	await click(app.continue_button)
	expect(app.state.location_id == "camp" and app.location.player.position.x == 2460.0 and app.state.flags.rat_defeated, "A new app instance restores world state from the real save file")
	await approach("Body")
	await click(app.location.hud.primary)
	expect(app.state.inventory.get("shards") == 3 and not app.state.inventory.has("bandage"), "Reload cannot award collected loot again")
	# Independent defeat branch: one HP and no defense input ensure a genuine enemy kill.
	arrival.party[0].hp = 1
	expect(app.save_store.write_state(arrival), "Defeat fixture writes a valid arrival checkpoint")
	await spawn_app()
	await click(app.continue_button)
	app.location.player.position.x = 1400.0
	if not await wait_mode("battle"):
		await finish()
		return
	var death_checkpoint := FileAccess.get_file_as_string(save_path)
	await press(KEY_TAB)
	if not await wait_mode("death"):
		await finish()
		return
	expect(paused and app.state.party[0].hp == 0 and not app.menu_button.visible, "Actual full-party defeat stops gameplay at the death overlay")
	expect(app.primary.text == "Загрузить автосохранение" and app.secondary.text == "В главное меню" and not app.cancel.visible, "Death offers only autosave loading or the main menu")
	expect(FileAccess.get_file_as_string(save_path) == death_checkpoint, "Death never overwrites the surviving checkpoint")
	await shot("death")
	await click(app.primary)
	expect(app.mode == "exploration" and not paused and app.state.party[0].hp == 1 and not app.state.flags.rat_defeated and app.location.player.position.x == 380.0, "Death loading restores the saved arrival rather than restarting the battle in place")
	await click(app.menu_button)
	await click(app.secondary)
	await click(app.primary)
	expect(app.mode == "main_menu" and not paused and not app.continue_button.disabled, "Confirmed menu return preserves the save and clears pause")
	await click(app.get_node("UI/Screen/MainMenu/Center/Column/NewGame"))
	expect(app.mode == "confirm_new", "Existing save requires explicit new-game confirmation")
	await click(app.secondary)
	expect(app.mode == "main_menu" and FileAccess.get_file_as_string(save_path) == death_checkpoint, "Cancelling new game preserves the existing checkpoint byte for byte")
	await click(app.get_node("UI/Screen/MainMenu/Center/Column/NewGame"))
	await click(app.primary)
	expect(app.mode == "exploration" and app.state.location_id == "camp" and app.state.inspected.is_empty() and not app.state.has_diary and not app.state.has_backpack and app.state.party[0].hp == 95, "Confirmed new game resets all prior progress and returns to awakening")
	expect(app.save_store.read_state().spawn_id == "start" and not app.save_store.read_state().flags.rat_defeated, "Confirmed new game replaces the previous save with a clean initial checkpoint")
	await deferred_pause_regression(arrival)
	await finish()

func deferred_pause_regression(arrival: RefCounted) -> void:
	arrival.party[0].hp = 95
	arrival.party[0].items = ["", "", ""]
	expect(app.save_store.write_state(arrival), "Deferred-result regression prepares its own arrival checkpoint")
	await spawn_app()
	await click(app.continue_button)
	app.location.player.position.x = 1400.0
	if not await wait_mode("battle"): return
	# The owner receives campaign_finished deferred; a menu command can run before that delivery.
	app.battle.campaign_finished.connect(func(_outcome: String, _units: Array):
		app.menu_button.pressed.emit()
		race_pause_seen = app.mode == "pause")
	timing_enabled = true
	await battle_action("attack", 10)
	await battle_action("attack", 10)
	var deadline := Time.get_ticks_msec() + 3000
	while not race_pause_seen and Time.get_ticks_msec() < deadline: await process_frame
	expect(race_pause_seen, "Controlled event ordering puts the menu command before deferred campaign completion")
	await frames()
	expect(app.mode == "pause" and paused and app.pending_world_action.is_valid() and not app.state.flags.rat_defeated,
		"Deferred victory waits under pause without changing exploration state")
	if app.mode == "pause": await click(app.primary)
	var restored := await wait_mode("exploration", 1.5)
	expect(restored and app.state.flags.rat_defeated, "A deferred victory is retained when pause opens before owner delivery")
	timing_enabled = false
