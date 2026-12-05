extends SceneTree

const State = preload("res://scripts/prologue_state.gd")
const Save = preload("res://scripts/prologue_save.gd")
const Game = preload("res://scenes/prologue_game.tscn")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func run() -> void:
	var save = Save.new(ProjectSettings.globalize_path("res://.tmp/prologue-process-save.json"))
	if "--write" in OS.get_cmdline_user_args():
		var state = State.new()
		for point_id in State.CAMP_POINTS: state.inspect(point_id)
		state.take_diary()
		state.take_backpack()
		state.loot_body()
		state.equip("bandage", "hero", 0)
		state.party[0].hp = 17
		state.flags.woke = true
		state.flags.rat_defeated = true
		state.enter_location("tunnel", "from_camp")
		check(save.write_state(state), "Writer process creates disk snapshot")
	else:
		check(save.exists(), "Save survives writer process exit")
		var before := FileAccess.get_file_as_string(save.path)
		var game = Game.instantiate()
		game.save_store = save
		root.add_child(game)
		await process_frame
		game.request_continue()
		await process_frame
		await process_frame
		check(game.mode == "exploration" and game.state.location_id == "tunnel", "Fresh process continues in saved scene")
		check(is_equal_approx(game.location.player.position.x, 380.0), "Fresh process restores matching entrance")
		check(game.state.party[0].hp == 17 and game.state.party[0].items[0] == "bandage", "Health and personal items persist across processes")
		check(game.state.inventory.get("shards", 0) == 3 and not game.state.inventory.has("bandage"), "No duplicate equipped stock after fresh process")
		check(game.state.camp_complete() and game.state.has_diary and game.state.visited.tunnel, "Quest, diary and map survive process exit")
		check(not game.location.get_node("Rat").visible, "Resolved encounter stays resolved after process exit")
		check(FileAccess.get_file_as_string(save.path) == before, "Loading never overwrites disk snapshot")
		game.queue_free()
		await process_frame
		DirAccess.remove_absolute(save.path)
	print("PROLOGUE PROCESS CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
