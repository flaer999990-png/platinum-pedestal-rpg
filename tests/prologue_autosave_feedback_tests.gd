extends SceneTree

const Game = preload("res://scenes/prologue_game.tscn")
const Controller = preload("res://scripts/prologue_game.gd")
const State = preload("res://scripts/prologue_state.gd")
const Save = preload("res://scripts/prologue_save.gd")
var app
var checks := 0
var failures := 0
var save_path := ""

func _init() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)
	return condition

func frames(count := 3) -> void:
	for index in count: await process_frame

func click(button: Button) -> void:
	await frames()
	var position := button.get_global_rect().get_center()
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

func block_writes() -> void:
	check(DirAccess.make_dir_absolute(save_path + ".pending") == OK, "Fixture blocks only the isolated temporary save")

func unblock_writes() -> void:
	if DirAccess.dir_exists_absolute(save_path + ".pending"):
		check(DirAccess.remove_absolute(save_path + ".pending") == OK, "Fixture removes its write blocker")

func finish() -> void:
	paused = false
	if is_instance_valid(app): app.queue_free()
	await frames()
	unblock_writes()
	for suffix in ["", ".previous", ".pending"]:
		if FileAccess.file_exists(save_path + suffix): DirAccess.remove_absolute(save_path + suffix)
	DirAccess.remove_absolute(save_path.get_base_dir())
	print("PROLOGUE AUTOSAVE FEEDBACK: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func run() -> void:
	root.size = Vector2i(1600, 900)
	save_path = ProjectSettings.globalize_path("res://.tmp/prologue-autosave-feedback-%d/autosave.json" % OS.get_process_id())
	var save = Save.new(save_path)
	var previous = State.new()
	previous.flags.woke = true
	previous.enter_location("tunnel", "from_camp")
	previous.party[0].hp = 37
	if not check(save.write_state(previous), "Fixture creates a previous checkpoint on disk"):
		await finish()
		return
	var previous_bytes := FileAccess.get_file_as_string(save_path)
	app = Game.instantiate()
	app.save_store = save
	root.add_child(app)
	await frames()
	check(app.save_summary.text == "Автосохранение: Заброшенная штольня", "Main menu describes the saved location")
	check(not app.continue_button.disabled and not app.save_indicator.visible, "Existing checkpoint enables Continue without reporting a new write")
	var location_ids: Array = Controller.LOCATIONS.keys()
	var spawn_ids: Array = State.SPAWNS.keys()
	location_ids.sort()
	spawn_ids.sort()
	check(location_ids == spawn_ids, "Every restorable location has a registered scene")
	for location_id: String in location_ids:
		check(Controller.LOCATIONS[location_id].scene is PackedScene and not str(Controller.LOCATIONS[location_id].name).is_empty(), "Registered location has a scene and readable name: " + location_id)

	block_writes()
	await click(app.get_node("UI/Screen/MainMenu/Center/Column/NewGame"))
	check(app.mode == "confirm_new", "New game still asks before replacing an existing checkpoint")
	await click(app.primary)
	if not check(app.mode == "save_error", "Failed new game opens the retry panel"):
		await finish()
		return
	check(app.state == null and app.world.get_child_count() == 0, "Failed initial write cannot start an unsaved new game")
	check(app.primary.text == "Повторить сохранение" and app.secondary.text == "Отмена", "New game failure offers retry or cancellation")
	check(FileAccess.get_file_as_string(save_path) == previous_bytes and not app.save_indicator.visible, "Failed new game preserves the previous file and never reports success")
	await click(app.primary)
	check(app.mode == "save_error" and FileAccess.get_file_as_string(save_path) == previous_bytes, "Repeated failed retry cannot replace the old checkpoint")
	await click(app.secondary)
	check(app.mode == "main_menu" and app.pending_save == null and FileAccess.get_file_as_string(save_path) == previous_bytes, "Cancelling a failed new game clears the retry and preserves the old checkpoint")
	unblock_writes()

	DirAccess.remove_absolute(save_path)
	app.show_main_menu()
	await frames()
	check(app.continue_button.disabled and app.save_summary.text == "Автосохранения пока нет", "No checkpoint has a clear menu summary and disabled Continue")
	block_writes()
	await click(app.get_node("UI/Screen/MainMenu/Center/Column/NewGame"))
	check(app.mode == "save_error" and not save.exists(), "First-ever failed new game does not create a checkpoint")
	unblock_writes()
	await click(app.primary)
	if not check(app.mode == "exploration" and is_instance_valid(app.location), "Retry starts the new game once writing becomes possible"):
		await finish()
		return
	var initial = save.read_state()
	check(initial != null and initial.location_id == "camp" and not initial.flags.woke, "Successful retry writes the beginning of awakening")
	check(app.location.hud.panel.visible and app.state.flags.woke, "Successful retry enters the actual awakening dialog")
	check(app.save_indicator.visible and app.save_indicator.text == "Автосохранение выполнено", "Only a successful write shows save confirmation")
	await create_timer(3.1, true, false, true).timeout
	check(not app.save_indicator.visible, "The success indicator disappears after its short display")
	app.location.hud.close_modal()
	for point_id in State.CAMP_POINTS: app.state.inspect(point_id)
	app.state.take_diary()
	app.state.take_backpack()
	app.state.loot_body()
	app.state.equip("bandage", "hero", 0)
	app.state.party[0].hp = 42
	var initial_bytes := FileAccess.get_file_as_string(save_path)
	block_writes()
	app.transition_to("tunnel", "from_camp")
	await frames()
	if not check(app.mode == "save_error" and paused and is_instance_valid(app.location), "Failed arrival write pauses the destination at a retry panel"):
		await finish()
		return
	var arrival_scene = app.location
	var arrival_snapshot: Dictionary = app.pending_save.snapshot()
	check(app.state.location_id == "tunnel" and arrival_scene.player.position.x == 380.0, "Write failure keeps the actual destination and entrance")
	check(app.primary.text == "Повторить сохранение" and app.secondary.text == "Продолжить без сохранения", "Arrival failure offers retry or explicit unsaved continuation")
	check("предыдущее автосохранение" in app.get_node("UI/Screen/Overlay/Center/Column/Body").text, "Write failure explains which progress will be restored after closing")
	check(FileAccess.get_file_as_string(save_path) == initial_bytes and not app.save_indicator.visible, "Failed arrival preserves the last checkpoint without a false success indicator")
	await click(app.primary)
	check(app.mode == "save_error" and paused and app.location == arrival_scene and FileAccess.get_file_as_string(save_path) == initial_bytes, "Repeated failure keeps the world frozen and does not recreate its scene")
	# Изменение живого состояния проверяет, что повтор пишет исходный снимок входа.
	app.state.party[0].hp = 41
	unblock_writes()
	await click(app.primary)
	var arrival = save.read_state()
	check(arrival != null and arrival.snapshot() == arrival_snapshot, "Retry persists the exact arrival snapshot instead of later live mutations")
	check(app.mode == "exploration" and not paused and app.location == arrival_scene, "Successful retry resumes the same scene without another arrival")
	check(app.state.party[0].hp == 41 and app.state.party[0].items[0] == "bandage" and not app.state.inventory.has("bandage"), "Retry neither rewinds live state nor duplicates its equipped item")
	check(app.pending_save == null and app.save_indicator.visible, "Successful retry clears pending data and shows confirmation")
	var arrival_bytes := FileAccess.get_file_as_string(save_path)

	block_writes()
	app.transition_to("camp", "from_tunnel")
	await frames()
	if not check(app.mode == "save_error" and paused, "A later failed transition has its own pending snapshot"):
		await finish()
		return
	await click(app.secondary)
	check(app.mode == "exploration" and not paused and app.state.location_id == "camp", "Explicit unsaved continuation resumes the destination")
	check(app.pending_save == null and not app.save_indicator.visible and FileAccess.get_file_as_string(save_path) == arrival_bytes, "Unsaved continuation clears retry without writing or reporting success")
	unblock_writes()
	app.try_pending_save()
	check(FileAccess.get_file_as_string(save_path) == arrival_bytes, "An abandoned retry cannot create a later unexpected checkpoint")
	app.show_main_menu()
	await frames()
	check(app.save_summary.text == "Автосохранение: Заброшенная штольня", "Menu summary uses the disk checkpoint rather than the unsaved current location")
	await click(app.continue_button)
	check(app.mode == "exploration" and app.state.location_id == "tunnel" and app.state.party[0].hp == 42, "Continue restores the last successful arrival after unsaved continuation")
	check(not app.save_indicator.visible and FileAccess.get_file_as_string(save_path) == arrival_bytes, "Loading neither reports a new save nor rewrites the existing checkpoint")
	var before_invalid: Dictionary = app.state.snapshot()
	var before_invalid_scene = app.location
	app.transition_to("missing_location", "from_camp")
	app.begin_encounter("missing_encounter", 380.0)
	check(app.mode == "exploration" and app.location == before_invalid_scene and app.state.snapshot() == before_invalid, "Unknown scene and encounter IDs cannot fall back to another location or start a battle")

	var template: Resource = Controller.ENCOUNTERS.tunnel_rat.resource
	check(template.starting_units.size() == 1 and template.starting_units[0].id == "tunnel_rat", "Encounter resource stores only its authored enemy")
	app.begin_encounter("tunnel_rat", 1395.0)
	await frames()
	if not check(app.mode == "battle" and is_instance_valid(app.battle), "Registered encounter still starts with the real party"):
		await finish()
		return
	check(app.battle.model.unit_by_id("hero").hp == 42 and app.battle.model.unit_by_id("hero").items[0] == "bandage", "Resource-backed encounter retains live health and personal stock")
	app.battle.campaign_encounter.starting_units[1].pos = 11
	app.battle.campaign_encounter.starting_units[1].items.append("tonic")
	check(template.starting_units.size() == 1 and template.starting_units[0].pos == 10 and template.starting_units[0].items.is_empty(), "Runtime encounter changes cannot mutate the shared authored resource")
	app.show_main_menu()
	await frames()
	var broken := FileAccess.open(save_path, FileAccess.WRITE)
	broken.store_string("{ incomplete")
	broken.close()
	app.show_main_menu()
	check(app.save_summary.text == "Автосохранение недоступно" and not app.save_indicator.visible, "Unreadable checkpoint gets an honest menu summary")
	await finish()
