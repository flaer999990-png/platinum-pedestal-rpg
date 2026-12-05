extends SceneTree

const State = preload("res://scripts/prologue_state.gd")
const Save = preload("res://scripts/prologue_save.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func reject_without_mutation(state: RefCounted, candidate: Dictionary, label: String) -> void:
	var before: Dictionary = state.snapshot()
	check(not state.restore(candidate), label + " rejected")
	check(state.snapshot() == before, label + " cannot partially replace live progress")

func _run() -> void:
	var state = State.new()
	check(state.party.size() == 1 and state.party[0].id == "hero", "New game has only the hero")
	check(state.party[0].hp == State.UNITS.hero.health and state.party[0].items == ["", "", ""], "New game has configured HP and no test items")
	check(state.inventory.is_empty() and not state.has_backpack and not state.has_diary, "New game starts without camp finds")
	check(not state.loot_body() and not state.take_sleeping_bag(), "Backpack gates optional collection")
	state.inspect("exit")
	check(state.exit_found and not state.camp_complete() and not "Выполнено" in state.mission_text(), "Exit alone never completes camp quest")
	state.inspect("unknown-point")
	check(not state.inspected.has("unknown-point"), "Unknown object cannot satisfy inspection")
	for point_id in State.CAMP_POINTS:
		state.inspect(point_id)
	check(not state.camp_complete(), "Every inspection still requires taking the diary")
	check(not state.has_backpack and not state.body_looted and not state.sleeping_bag_taken and state.inventory.is_empty(), "Inspection does not collect optional objects")
	check(state.take_diary() and state.camp_complete(), "Camp can finish with every optional find left behind")
	check(not state.take_diary() and state.journal_entries.count("diary_pages") == 1, "Diary and its journal event are unique")
	for omitted_point in State.CAMP_POINTS:
		var incomplete = State.new()
		incomplete.take_diary()
		for point_id in State.CAMP_POINTS:
			if point_id != omitted_point: incomplete.inspect(point_id)
		check(not incomplete.camp_complete(), "Every required inspection matters: " + omitted_point)
	check(state.take_backpack() and not state.take_backpack(), "Backpack cannot be collected twice")
	check(state.loot_body() and state.inventory == {"bandage": 1, "shards": 3}, "Actual Resource loot uses stable item IDs")
	check(not state.loot_body() and state.inventory.get("shards") == 3, "Repeated body collection cannot duplicate loot")
	check(state.take_sleeping_bag() and not state.take_sleeping_bag() and state.inventory.get("sleeping_bag") == 1, "Sleeping bag is collected once")
	check("Повязка" in state.inventory_text() and "Мой дневник" in state.inventory_text(), "Stable IDs render as readable item names")

	var before: Dictionary = state.snapshot()
	check(not state.equip("bandage", "missing", 0) and state.snapshot() == before, "Unknown party target cannot consume stock")
	check(not state.equip("bandage", "hero", -1) and not state.equip("bandage", "hero", 3), "Only three personal slots exist")
	check(not state.equip("shards", "hero", 0) and not state.equip("potion", "hero", 0), "Noncombat and unowned items cannot be equipped")
	check(state.equip("bandage", "hero", 0), "Owned item can be moved into a personal slot")
	check(state.party[0].items == ["bandage", "", ""] and not state.inventory.has("bandage"), "Equipped item is removed from common stock")
	check(not state.equip("bandage", "hero", 1), "An equipped item cannot simultaneously occupy another slot")
	state.inventory["potion"] = 1
	check(state.equip("potion", "hero", 0), "Slot replacement accepts another actual item")
	check(state.inventory.get("bandage") == 1 and not state.inventory.has("potion") and state.party[0].items[0] == "potion", "Slot replacement returns exactly one previous item")
	check(state.unequip("hero", 0) and state.inventory.get("potion") == 1, "Removing a slot returns its item to stock")
	check(not state.unequip("hero", 0) and state.inventory.get("potion") == 1, "Removing an empty slot cannot duplicate an item")
	state.party[0].hp = 90
	check(state.heal_from_inventory("bandage", "hero") and state.party[0].hp == 95, "Outside healing caps health at its maximum")
	check(not state.inventory.has("bandage"), "Outside healing consumes the selected item")
	check(state.heal_from_inventory("potion", "hero") and state.party[0].hp == 95 and not state.inventory.has("potion"), "Healing at full health remains allowed and consumes the item")
	state.inventory["tonic"] = 1
	before = state.snapshot()
	check(not state.heal_from_inventory("tonic", "hero") and not state.heal_from_inventory("potion", "hero") and not state.heal_from_inventory("tonic", "missing"), "Nonhealing, unowned and invalid-target uses are rejected")
	check(state.snapshot() == before, "Rejected use leaves inventory and health unchanged")
	state.party.append({"id": "illyria", "kind": "illyria", "hp": 80, "items": ["", "", ""]})
	state.apply_battle_result("win", [
		{"id": "hero", "team": "player", "hp": 0, "items": ["", "bandage", ""], "buff": 0.2},
		{"id": "illyria", "team": "player", "hp": 37, "items": ["tonic", "", ""]},
		{"id": "hero", "team": "enemy", "hp": 80, "items": ["potion", "potion", "potion"]},
	])
	check(state.member("hero").hp == 1, "Victory restores a fallen party member to exactly one HP")
	check(state.member("illyria").hp == 37, "Victory preserves a surviving member's actual HP")
	check(state.member("hero").items == ["", "bandage", ""] and state.member("illyria").items == ["tonic", "", ""], "Battle result keeps unused personal items and empty used slots")
	check(not state.party[0].has("buff"), "Temporary battle buffs do not enter persistent party state")
	state.inventory["bandage"] = 1
	check(state.heal_from_inventory("bandage", "illyria") and state.member("illyria").hp == 55 and state.member("hero").hp == 1, "Outside healing changes the selected companion instead of always healing the hero")
	state.apply_battle_result("lose", [{"id": "hero", "team": "player", "hp": 0, "items": ["", "", ""]}])
	check(state.member("hero").hp == 0, "Defeat does not apply the victory recovery rule")
	state.party[0].hp = 71
	var fresh = State.new()
	check(fresh.party[0].hp == 95 and fresh.party[0].items == ["", "", ""] and fresh.inventory.is_empty() and not fresh.camp_complete(), "A fresh game is independent of previous party, items and progress")
	state.flags.woke = true
	state.flags.rat_defeated = true
	state.acquaintances = ["illyria"]
	check(state.enter_location("tunnel", "from_camp") and state.visited.get("tunnel"), "Entering a location opens its map region")
	before = state.snapshot()
	check(not state.enter_location("missing", "from_camp") and not state.enter_location("camp", "wrong-door") and state.snapshot() == before, "Invalid destinations and entrances preserve the current route")
	check(state.enter_location("camp", "from_tunnel") and state.visited.has("tunnel"), "Returning uses the matching entrance and retains explored map")

	var snapshot: Dictionary = state.snapshot()
	var restored = State.new()
	check(restored.restore(snapshot) and restored.snapshot() == snapshot, "All campaign fields survive a complete restore")
	snapshot.party[0].hp = 5
	snapshot.inventory.shards = 50
	check(restored.member("hero").hp == 71 and restored.inventory.shards == 3, "Restore owns its data instead of aliasing the input snapshot")
	var detached: Dictionary = restored.snapshot()
	detached.party[0].items[0] = "potion"
	detached.inspected.clear()
	check(restored.party[0].items[0] == "" and restored.camp_complete(), "A snapshot cannot mutate live slots or quest state")
	var good: Dictionary = restored.snapshot()
	var bad := good.duplicate(true)
	bad.version = 2
	reject_without_mutation(restored, bad, "Unsupported save version")
	bad = good.duplicate(true)
	bad.erase("has_diary")
	reject_without_mutation(restored, bad, "Missing required field")
	bad = good.duplicate(true)
	bad.spawn_id = "wrong-door"
	reject_without_mutation(restored, bad, "Unknown entrance")
	bad = good.duplicate(true)
	bad.inventory["unknown_item"] = 1
	reject_without_mutation(restored, bad, "Unknown inventory item")
	bad = good.duplicate(true)
	bad.inventory.shards = -1
	reject_without_mutation(restored, bad, "Negative inventory count")
	bad = good.duplicate(true)
	bad.inventory.shards = 0.5
	reject_without_mutation(restored, bad, "Fractional inventory count")
	bad = good.duplicate(true)
	bad.party.append(bad.party[0].duplicate(true))
	reject_without_mutation(restored, bad, "Duplicate party identity")
	bad = good.duplicate(true)
	bad.party[0].hp = 96
	reject_without_mutation(restored, bad, "HP above configured maximum")
	bad = good.duplicate(true)
	bad.party[0].items[0] = "unknown_item"
	reject_without_mutation(restored, bad, "Unknown personal item")
	bad = good.duplicate(true)
	bad.party[0].items.append("")
	reject_without_mutation(restored, bad, "Invalid personal slot count")
	bad = good.duplicate(true)
	bad.quests.inspect_camp = false
	reject_without_mutation(restored, bad, "Quest flag inconsistent with inspections")
	bad = good.duplicate(true)
	bad.inspected.exit = false
	reject_without_mutation(restored, bad, "Exit flag inconsistent with inspection")
	bad = good.duplicate(true)
	bad.visited.camp = false
	reject_without_mutation(restored, bad, "Current map region not visited")

	var directory := ProjectSettings.globalize_path("res://.tmp/prologue-state-tests-%d" % OS.get_process_id())
	var save_path := directory.path_join("autosave.json")
	var save = Save.new(save_path)
	check(not save.exists() and save.read_state() == null and not save.last_error.is_empty(), "Missing save returns a useful error")
	check(save.write_state(restored) and save.exists(), "First autosave is written to the injected test path")
	var from_disk = save.read_state()
	check(from_disk != null and from_disk.snapshot() == good, "JSON file round trip preserves actual state")
	restored.enter_location("tunnel", "from_camp")
	restored.party[0].hp = 13
	check(save.write_state(restored), "Next transition replaces the same autosave")
	from_disk = save.read_state()
	check(from_disk.location_id == "tunnel" and from_disk.spawn_id == "from_camp" and from_disk.party[0].hp == 13, "Load uses the latest transition entrance and health")
	check(not FileAccess.file_exists(save_path + ".previous") and not FileAccess.file_exists(save_path + ".pending"), "Successful replacement leaves only the current autosave")
	var valid_file := FileAccess.get_file_as_string(save_path)
	restored.party[0].hp = -1
	check(not save.write_state(restored) and FileAccess.get_file_as_string(save_path) == valid_file, "Invalid live state cannot overwrite the last valid save")
	restored.party[0].hp = 13
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	file.store_string("{ incomplete")
	file.close()
	check(save.read_state() == null and not save.last_error.is_empty(), "Truncated JSON is rejected without a runtime exception")
	check(FileAccess.get_file_as_string(save_path) == "{ incomplete", "Failed load does not rewrite a damaged save")
	file = FileAccess.open(save_path, FileAccess.WRITE)
	bad = restored.snapshot()
	bad.version = 999
	file.store_string(JSON.stringify(bad))
	file.close()
	check(save.read_state() == null and not save.last_error.is_empty(), "Unknown on-disk schema is rejected")
	check(save.write_state(restored), "A confirmed valid state can replace an invalid save")
	check(DirAccess.rename_absolute(save_path, save_path + ".previous") == OK, "Interruption fixture retains the last complete file")
	file = FileAccess.open(save_path + ".pending", FileAccess.WRITE)
	file.store_string("{ incomplete")
	file.close()
	from_disk = save.read_state()
	check(save.exists() and from_disk != null and from_disk.snapshot() == restored.snapshot(), "Interrupted replacement recovers the complete previous file")
	check(save.write_state(restored) and not FileAccess.file_exists(save_path + ".previous") and not FileAccess.file_exists(save_path + ".pending"), "Next successful write completes recovery and removes transaction files")
	for suffix in ["", ".previous", ".pending"]:
		if FileAccess.file_exists(save_path + suffix): DirAccess.remove_absolute(save_path + suffix)
	DirAccess.remove_absolute(directory)
	print("PROLOGUE STATE CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
