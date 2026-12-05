extends SceneTree

var checks := 0
var failures := 0
var camp: Node2D
var capture := false
var transitions: Array = []

func _initialize() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	call_deferred("_run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func key(code: int, pressed := true, auto_release := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame
	if pressed and auto_release:
		event = InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		Input.parse_input_event(event)
		await process_frame

func click(button: Button) -> void:
	# A newly opened book changes its container layout on deferred frames.
	# Read coordinates only after that layout has settled.
	await process_frame
	await process_frame
	var event := InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(event)
	await process_frame
	await process_frame

func approach(id: String) -> void:
	camp.player.position.x = camp.get_node("Points/" + id).position.x
	await process_frame
	await key(KEY_E)

func shot(file_name: String) -> void:
	if not capture:
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://output/prologue-preview/" + file_name + ".png")

func _run() -> void:
	root.size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://output/prologue-preview"))
	camp = load("res://scenes/prologue_camp.tscn").instantiate()
	camp.transition_requested.connect(func(destination, entrance): transitions.append([destination, entrance]))
	root.add_child(camp)
	current_scene = camp
	await process_frame
	await process_frame
	check(camp.hud.panel.visible and not camp.player.movement_enabled, "Waking dialog pauses movement")
	check(not camp.hud.inventory_button.visible and not camp.hud.journal_button.visible, "Locked interfaces hidden")
	await click(camp.hud.primary)
	check(not camp.hud.panel.visible and camp.player.movement_enabled, "Waking button works")
	await shot("camp-start")
	await key(KEY_I)
	check(not camp.hud.panel.visible and camp.hud.toast.visible, "Inventory locked before backpack")
	await key(KEY_J)
	check(not camp.hud.panel.visible and not camp.state.has_diary, "Journal locked before diary")
	await approach("Exit")
	check(camp.state.exit_found and not camp.state.camp_complete(), "Exit inspection alone leaves the quest incomplete")
	check(not "Выполнено" in camp.hud.body_label.text and camp.hud.primary.text != "Войти в штольню", "Incomplete quest never offers the transition action")
	await click(camp.hud.primary)
	check(transitions.is_empty(), "Inspecting the exit early never leaves camp")
	await approach("Body")
	check(camp.hud.panel.visible and not camp.state.body_looted, "Body inspection without backpack")
	check(camp.state.inspected.get("body", false), "Body inspection is retained without taking its loot")
	check(not camp.hud.secondary.visible, "Locked loot has no collect action")
	await key(KEY_ESCAPE)
	await approach("SleepingBag")
	check("рюкзак" in camp.hud.body_label.text and not camp.state.sleeping_bag_taken, "Sleeping bag explains backpack gate")
	await key(KEY_ESCAPE)
	await approach("Backpack")
	await click(camp.hud.secondary)
	check(not camp.state.has_backpack and camp.get_node("Points/Backpack").visible, "Declining backpack preserves it")
	check(camp.state.inspected.get("backpack", false), "Declining an item preserves the fact of inspection")
	await approach("Diary")
	await click(camp.hud.secondary)
	check(camp.state.inspected.size() == 5 and not camp.state.has_diary and not camp.state.camp_complete(), "All five inspections without the diary still cannot complete the quest")
	await approach("Exit")
	check(camp.hud.primary.text != "Войти в штольню", "Diary refusal still blocks the actual exit UI")
	await key(KEY_ESCAPE)
	await approach("Diary")
	await click(camp.hud.primary)
	check(camp.state.has_diary and not camp.get_node("Points/Diary").visible, "Diary taken and removed")
	check(camp.hud.panel_mode == "journal" and camp.hud.journal_button.visible, "Diary unlocks journal")
	check(camp.state.camp_complete() and not camp.state.has_backpack and not camp.state.body_looted and not camp.state.sleeping_bag_taken, "Taking only the diary completes the inspected camp without optional finds")
	await click(camp.hud.get_node("Screen/Dialog/Margin/Column/Tabs/Thoughts"))
	check("Вырванные страницы" in camp.hud.body_label.text, "Thoughts tab")
	await click(camp.hud.get_node("Screen/Dialog/Margin/Column/Tabs/Characters"))
	check("Знакомства" in camp.hud.body_label.text, "Biographies tab")
	await key(KEY_J)
	check(not camp.hud.panel.visible, "Journal shortcut closes it")
	await approach("Exit")
	check(camp.hud.primary.text == "Войти в штольню", "Complete quest offers the real transition")
	await click(camp.hud.primary)
	check(transitions == [["tunnel", "from_camp"]], "Exit interaction requests the correct destination and entrance")
	var shared_state = camp.state
	camp.queue_free()
	await process_frame
	camp = load("res://scenes/prologue_camp.tscn").instantiate()
	camp.state = shared_state
	camp.spawn_id = "from_tunnel"
	camp.transition_requested.connect(func(destination, entrance): transitions.append([destination, entrance]))
	root.add_child(camp)
	current_scene = camp
	await process_frame
	await process_frame
	check(not camp.hud.panel.visible and camp.player.position.x == 2460.0, "Returning spawns at the matching entrance without replaying awakening")
	check(not camp.get_node("Points/Diary").visible and camp.get_node("Points/Backpack").visible, "Returning restores collected and deliberately left object visibility")
	check(camp.state.camp_complete() and camp.state.inspected.size() == 5, "Returning retains quest completion and all inspections")
	await approach("Backpack")
	await click(camp.hud.primary)
	check(camp.state.has_backpack and not camp.get_node("Points/Backpack").visible, "Backpack taken and removed")
	check(camp.hud.inventory_button.visible, "Inventory unlocked")
	await key(KEY_I)
	check(camp.hud.panel_mode == "inventory" and "Мой дневник" in camp.hud.body_label.text, "Inventory displays owned diary")
	var paused_x: float = camp.player.position.x
	await key(KEY_D, true, false)
	check(is_equal_approx(camp.player.position.x, paused_x), "No walking through modal UI")
	await key(KEY_I)
	await create_timer(0.05).timeout
	check(is_equal_approx(camp.player.position.x, paused_x), "Holding movement while closing a modal cannot carry into exploration")
	await key(KEY_D, false)
	await approach("Body")
	await click(camp.hud.primary)
	check(camp.state.body_looted and camp.state.inventory.get("shards") == 3, "Body collection through UI")
	await approach("Body")
	check("уже забрал" in camp.hud.body_label.text, "Repeat inspection cannot duplicate loot")
	await key(KEY_ESCAPE)
	await approach("SleepingBag")
	await click(camp.hud.primary)
	check(camp.state.sleeping_bag_taken and not camp.get_node("Points/SleepingBag").visible, "Sleeping bag taken through UI")
	camp.player.position.x = 1470
	await process_frame
	await shot("camp-middle")
	await key(KEY_I)
	check("Шарды" in camp.hud.body_label.text and "Спальник" in camp.hud.body_label.text, "Inventory contains collected loot")
	var inventory_ui = camp.hud.inventory_panel
	check(inventory_ui.visible and inventory_ui.selected_item() == "bandage" and inventory_ui.selected_target() == "hero", "Inventory selects actual owned item and party target")
	await click(inventory_ui.get_node("Actions/Equip0"))
	check(camp.state.party[0].items[0] == "bandage" and not camp.state.inventory.has("bandage"), "Actual equip button moves the item out of shared stock")
	check(inventory_ui.heal.disabled, "No shared healing item remains after equipping the last copy")
	await click(inventory_ui.slots[0])
	check(camp.state.party[0].items[0] == "" and camp.state.inventory.get("bandage") == 1, "Actual personal-slot button returns exactly one item")
	check(not inventory_ui.heal.disabled and camp.state.party[0].hp == 95, "Healing remains available at full HP")
	await click(inventory_ui.heal)
	check(camp.state.party[0].hp == 95 and not camp.state.inventory.has("bandage"), "Actual heal button consumes a full-health item without exceeding max HP")
	check(inventory_ui.heal.disabled and inventory_ui.items.item_count == 0, "Consumed final item disappears from selectable stock")
	await shot("inventory")
	await key(KEY_ESCAPE)
	await approach("Exit")
	check(camp.state.exit_found and "штольн" in camp.hud.body_label.text, "Exit boundary dialog reached")
	check(camp.hud.objective.text == "Осмотреть лагерь: выполнено", "Objective shows actual camp quest completion")
	check(camp.player.position.x >= 2460, "Exit belongs to right end")
	await shot("exit")
	await key(KEY_ESCAPE)
	await key(KEY_J)
	check("Выполнено" in camp.hud.body_label.text, "Journal reflects exit discovery")
	await key(KEY_ESCAPE)
	# Exercise the real key polling, not a call to a movement helper.
	var before: float = camp.player.position.x
	var movement := InputEventKey.new()
	movement.physical_keycode = KEY_A
	movement.keycode = KEY_A
	movement.pressed = true
	Input.parse_input_event(movement)
	await create_timer(0.15).timeout
	await key(KEY_A, false)
	check(camp.player.position.x < before, "A moves the actual exploration player")
	check(camp.camera.position.x <= 2080.0, "Camera remains inside panorama")
	camp.state.flags.camp_tunnel_blocked = true
	await approach("Exit")
	await click(camp.hud.primary)
	check(transitions.size() == 1 and "не пройти" in camp.hud.body_label.text, "A story block can close an otherwise completed exit")
	camp.state.flags.camp_tunnel_blocked = false
	await key(KEY_ESCAPE)
	await approach("Exit")
	await click(camp.hud.primary)
	check(transitions.size() == 2, "Removing the story block restores backtracking")
	print("PROLOGUE CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)

