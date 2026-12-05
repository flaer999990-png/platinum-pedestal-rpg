extends SceneTree

const Game = preload("res://scenes/prologue_game.tscn")
const Save = preload("res://scripts/prologue_save.gd")
var app
var checks := 0
var failures := 0
var save_path: String

func _init() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func frames(count := 3) -> void:
	for index in count: await process_frame

func ready_camp() -> void:
	app.start_new_game()
	await frames()
	app.location.hud.close_modal()
	for point_id in app.state.CAMP_POINTS: app.state.inspect(point_id)
	app.state.take_diary()

func place_in_tunnel() -> void:
	app.state.enter_location("tunnel", "from_camp")
	app.show_location()
	await frames()

func approach_rat() -> void:
	app.location.player.position.x = 1395.0
	app.location._process(0.0)

func schedule_win() -> void:
	app.battle.model._hit(app.battle.model.unit_by_id("tunnel_rat"), 9999)
	app.battle.model._finished()
	app.battle._refresh()

func run() -> void:
	save_path = ProjectSettings.globalize_path("res://.tmp/prologue-pause-handoff-tests-%d/autosave.json" % OS.get_process_id())
	app = Game.instantiate()
	app.save_store = Save.new(save_path)
	root.add_child(app)
	await ready_camp()
	var camp = app.location
	camp._leave_camp()
	app.pause_game()
	await frames()
	check(app.mode == "pause" and app.location == camp and app.state.location_id == "camp", "An exit command waits while the pause is open")
	check(app.pending_world_action.is_valid(), "The deferred exit is retained")
	app.resume_game()
	await frames()
	check(app.mode == "exploration" and app.state.location_id == "tunnel", "The paused exit executes after resuming")
	check(app.location.player.position.x == 380.0, "A resumed exit uses the destination entrance")
	var saved = app.save_store.read_state()
	check(saved != null and saved.location_id == "tunnel" and saved.spawn_id == "from_camp", "The resumed transition writes the destination autosave")
	var before_battle := FileAccess.get_file_as_string(save_path)
	approach_rat()
	app.pause_game()
	await frames()
	check(app.mode == "pause" and app.location.encounter_pending and not is_instance_valid(app.battle), "A collision command waits while paused")
	check(app.pending_world_action.is_valid(), "The deferred encounter is retained")
	app.resume_game()
	await frames()
	check(app.mode == "battle" and is_instance_valid(app.battle), "The paused collision launches the battle after resuming")
	check(not is_instance_valid(app.location), "The resumed collision removes exploration exactly once")
	var finished_battle = app.battle
	schedule_win()
	app.pause_game()
	await frames(4)
	check(app.mode == "pause" and app.battle == finished_battle, "A completed battle does not replace the paused world")
	check(finished_battle._campaign_result_sent and app.pending_world_action.is_valid(), "The exactly-once result waits for pause to end")
	check(not app.state.flags.rat_defeated, "Victory is applied only after resuming")
	app.resume_game()
	await frames()
	check(app.mode == "exploration" and app.state.flags.rat_defeated, "The retained victory returns to exploration")
	check(app.location.player.position.x == 1395.0 and not app.location.get_node("Rat").visible, "The retained victory preserves return position and removes the rat")
	check(FileAccess.get_file_as_string(save_path) == before_battle, "A retained battle result does not create an extra autosave")
	await ready_camp()
	app.location._leave_camp()
	app.show_main_menu()
	app.start_new_game()
	await frames(4)
	check(app.mode == "exploration" and app.state.location_id == "camp", "An old deferred exit cannot change a newly started game")
	check(not app.state.has_diary and not app.state.camp_complete(), "An old exit cannot import old quest state")
	await place_in_tunnel()
	approach_rat()
	app.show_main_menu()
	app.start_new_game()
	await frames(4)
	check(app.mode == "exploration" and app.state.location_id == "camp" and not is_instance_valid(app.battle), "An old deferred collision cannot start a battle in a new game")
	await place_in_tunnel()
	app.begin_encounter("tunnel_rat", 1395.0)
	await frames()
	schedule_win()
	app.show_main_menu()
	app.start_new_game()
	await frames(4)
	check(app.mode == "exploration" and app.state.location_id == "camp" and not app.state.flags.rat_defeated, "An old deferred battle result cannot mutate a new game")
	check(app.state.member("hero").hp == app.state.UNITS.hero.health, "An old result cannot replace the new party health")
	await place_in_tunnel()
	approach_rat()
	app.pause_game()
	await frames()
	app.confirm_main_menu()
	check(app.mode == "confirm_menu" and app.pending_world_action.is_valid(), "The warning retains a paused pending encounter")
	app.primary.pressed.emit()
	check(app.mode == "main_menu" and not app.pending_world_action.is_valid(), "Leaving for the menu discards pending world actions")
	app.start_new_game()
	await frames(4)
	check(app.mode == "exploration" and not is_instance_valid(app.battle), "A discarded paused encounter cannot leak into the next game")
	await place_in_tunnel()
	app.state.has_backpack = true
	app.state.inventory.bandage = 1
	app.location.hud.refresh(app.state)
	check(app.location.hud.objective.text == "Продолжить путь по штольне", "The tunnel retains its own objective when the HUD refreshes")
	app.location.hud.show_inventory()
	app.location.hud.inventory_panel.heal.pressed.emit()
	check(app.location.hud.objective.text == "Продолжить путь по штольне" and not app.state.inventory.has("bandage"), "An inventory action cannot replace the tunnel objective with the camp quest")
	app.show_main_menu()
	app.queue_free()
	await frames()
	for suffix in ["", ".pending", ".previous"]:
		if FileAccess.file_exists(save_path + suffix): DirAccess.remove_absolute(save_path + suffix)
	DirAccess.remove_absolute(save_path.get_base_dir())
	print("PROLOGUE PAUSE HANDOFF CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
