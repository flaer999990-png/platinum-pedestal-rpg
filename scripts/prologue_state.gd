extends RefCounted

const CONTENT = preload("res://data/prologue/camp_content.tres")
const COMBAT = preload("res://scripts/combat_model.gd")
const UNITS = {
	"hero": preload("res://data/units/hero.tres"),
	"illyria": preload("res://data/units/illyria.tres"),
	"support": preload("res://data/units/support.tres"),
}
const CAMP_POINTS = ["body", "diary", "sleeping_bag", "backpack", "exit"]
const ITEM_NAMES = {"shards": "Шарды", "bandage": "Повязка", "potion": "Зелье", "tonic": "Тоник", "sleeping_bag": "Спальник искателя"}
const SPAWNS = {"camp": ["start", "from_tunnel"], "tunnel": ["from_camp"]}
var has_backpack := false
var has_diary := false
var body_looted := false
var sleeping_bag_taken := false
var exit_found := false
var inventory: Dictionary = {}
var inspected: Dictionary = {}
var flags: Dictionary = {"woke": false, "rat_defeated": false}
var visited: Dictionary = {"camp": true}
var journal_entries: Array = ["awakening"]
var acquaintances: Array = []
var location_id := "camp"
var spawn_id := "start"
var party: Array = [{"id": "hero", "kind": "hero", "hp": UNITS.hero.health, "items": ["", "", ""]}]

func inspect(point_id: String) -> void:
	if point_id in CAMP_POINTS:
		inspected[point_id] = true
		if point_id == "exit": exit_found = true

func camp_complete() -> bool:
	if not has_diary: return false
	for point_id in CAMP_POINTS:
		if not inspected.get(point_id, false): return false
	return true

func take_backpack() -> bool:
	if has_backpack: return false
	has_backpack = true
	return true

func take_diary() -> bool:
	if has_diary: return false
	has_diary = true
	if not "diary_pages" in journal_entries: journal_entries.append("diary_pages")
	return true

func loot_body() -> bool:
	if not has_backpack or body_looted: return false
	body_looted = true
	for item: String in CONTENT.body_loot:
		inventory[item] = int(inventory.get(item, 0)) + int(CONTENT.body_loot[item])
	return true

func take_sleeping_bag() -> bool:
	if not has_backpack or sleeping_bag_taken: return false
	sleeping_bag_taken = true
	inventory["sleeping_bag"] = int(inventory.get("sleeping_bag", 0)) + 1
	return true

func member(identity: String) -> Dictionary:
	for unit: Dictionary in party:
		if unit.id == identity: return unit
	return {}

func equip(item_id: String, identity: String, slot: int) -> bool:
	var unit := member(identity)
	if unit.is_empty() or slot < 0 or slot >= 3 or not COMBAT.ITEMS.has(item_id) or int(inventory.get(item_id, 0)) <= 0: return false
	var previous: String = unit.items[slot]
	_remove_stock(item_id)
	if not previous.is_empty(): inventory[previous] = int(inventory.get(previous, 0)) + 1
	unit.items[slot] = item_id
	return true

func unequip(identity: String, slot: int) -> bool:
	var unit := member(identity)
	if unit.is_empty() or slot < 0 or slot >= 3 or str(unit.items[slot]).is_empty(): return false
	var item_id: String = unit.items[slot]
	inventory[item_id] = int(inventory.get(item_id, 0)) + 1
	unit.items[slot] = ""
	return true

func heal_from_inventory(item_id: String, identity: String) -> bool:
	var unit := member(identity)
	var item: Dictionary = COMBAT.ITEMS.get(item_id, {})
	if unit.is_empty() or item.get("kind", "") != "heal" or int(inventory.get(item_id, 0)) <= 0: return false
	_remove_stock(item_id)
	unit.hp = mini(int(unit.hp) + int(item.power), int(UNITS[unit.kind].health))
	return true

func _remove_stock(item_id: String) -> void:
	var count := int(inventory.get(item_id, 0)) - 1
	if count <= 0: inventory.erase(item_id)
	else: inventory[item_id] = count

func apply_battle_result(outcome: String, units: Array) -> void:
	for entry: Dictionary in units:
		if entry.get("team", "") != "player": continue
		var unit := member(str(entry.id))
		if unit.is_empty(): continue
		unit.hp = clampi(int(entry.hp), 0, int(UNITS[unit.kind].health))
		if outcome == "win" and unit.hp == 0: unit.hp = 1
		unit.items = entry.items.duplicate()
	# Buffs and in-battle clocks have no representation in the campaign.

func enter_location(destination: String, entrance: String) -> bool:
	if not SPAWNS.has(destination) or not entrance in SPAWNS[destination]: return false
	location_id = destination
	spawn_id = entrance
	visited[destination] = true
	return true

func mission_text() -> String:
	var lines := PackedStringArray(["Осмотреть лагерь", "", "Выполнено." if camp_complete() else "Осмотреть все точки и забрать дневник."])
	var names := ["Погибший искатель", "Дневник", "Спальник", "Рюкзак", "Выход"]
	for index in CAMP_POINTS.size():
		lines.append(("✓ " if inspected.get(CAMP_POINTS[index], false) else "○ ") + names[index])
	lines.append(("✓ " if has_diary else "○ ") + "Дневник взят")
	return "\n".join(lines)

func thoughts_text() -> String:
	var text := "Пробуждение\nЯ очнулся на лежанке в пещере. Рядом разорванные палатки и погибший искатель. Что здесь произошло?"
	if "diary_pages" in journal_entries:
		text += "\n\nВырванные страницы\nЭтот дневник мой. Но часть страниц вырвана. Что было на них? И кто хотел, чтобы я этого не прочёл?"
	return text

func inventory_text() -> String:
	var lines := PackedStringArray()
	if has_diary: lines.append("Мой дневник  ·  1")
	for item: String in inventory:
		lines.append("%s  ·  %d" % [ITEM_NAMES.get(item, item), int(inventory[item])])
	return "\n".join(lines) if not lines.is_empty() else "Рюкзак пуст."

func body_loot_text() -> String:
	var lines := PackedStringArray()
	for item: String in CONTENT.body_loot:
		lines.append("%s  ·  %d" % [ITEM_NAMES.get(item, item), int(CONTENT.body_loot[item])])
	return "\n".join(lines)

func snapshot() -> Dictionary:
	return {"version": 1, "location_id": location_id, "spawn_id": spawn_id,
		"has_backpack": has_backpack, "has_diary": has_diary, "body_looted": body_looted,
		"sleeping_bag_taken": sleeping_bag_taken, "exit_found": exit_found,
		"inventory": inventory.duplicate(true), "inspected": inspected.duplicate(true),
		"flags": flags.duplicate(true), "visited": visited.duplicate(true),
		"journal_entries": journal_entries.duplicate(), "acquaintances": acquaintances.duplicate(),
		"party": party.duplicate(true), "quests": {"inspect_camp": camp_complete()}}

func restore(data: Dictionary) -> bool:
	# Validate the complete boundary before changing any live state.
	if data.get("version") != 1 or not SPAWNS.has(data.get("location_id", "")): return false
	if not data.get("spawn_id", "") in SPAWNS[data.location_id]: return false
	for key in ["has_backpack", "has_diary", "body_looted", "sleeping_bag_taken", "exit_found"]:
		if not data.get(key) is bool: return false
	for key in ["inventory", "inspected", "flags", "visited", "quests"]:
		if not data.get(key) is Dictionary: return false
	for item in data.inventory:
		if not ITEM_NAMES.has(item) or not _whole_number(data.inventory[item], 1, 999999): return false
	for key in ["inspected", "flags", "visited"]:
		for identity in data[key]:
			if not identity is String or not data[key][identity] is bool: return false
	for point_id in data.inspected:
		if not point_id in CAMP_POINTS: return false
	if not data.flags.get("woke") is bool or not data.flags.get("rat_defeated") is bool or not data.visited.get(data.location_id, false): return false
	for key in ["journal_entries", "acquaintances"]:
		if not data.get(key) is Array: return false
		for identity in data[key]:
			if not identity is String: return false
	if not data.get("party") is Array or data.party.is_empty() or data.party.size() > 4: return false
	var identities := {}
	for unit in data.party:
		if not unit is Dictionary or not unit.get("id") is String or unit.id.is_empty() or identities.has(unit.id) or not UNITS.has(unit.get("kind", "")): return false
		identities[unit.id] = true
		if not _whole_number(unit.get("hp"), 0, int(UNITS[unit.kind].health)) or not unit.get("items") is Array or unit.items.size() != 3: return false
		for item in unit.items:
			if not item is String or (not item.is_empty() and not COMBAT.ITEMS.has(item)): return false
	var complete: bool = data.has_diary
	for point_id in CAMP_POINTS: complete = complete and data.inspected.get(point_id, false)
	if data.quests.get("inspect_camp") != complete or data.exit_found != data.inspected.get("exit", false): return false
	location_id = data.location_id
	spawn_id = data.spawn_id
	has_backpack = data.has_backpack
	has_diary = data.has_diary
	body_looted = data.body_looted
	sleeping_bag_taken = data.sleeping_bag_taken
	exit_found = data.exit_found
	inventory = data.inventory.duplicate(true)
	for item in inventory: inventory[item] = int(inventory[item])
	inspected = data.inspected.duplicate(true)
	flags = data.flags.duplicate(true)
	visited = data.visited.duplicate(true)
	journal_entries = data.journal_entries.duplicate()
	acquaintances = data.acquaintances.duplicate()
	party = data.party.duplicate(true)
	for unit: Dictionary in party: unit.hp = int(unit.hp)
	return true

static func _whole_number(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and value >= minimum and value <= maximum
