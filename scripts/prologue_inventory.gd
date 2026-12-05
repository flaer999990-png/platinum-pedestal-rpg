extends VBoxContainer

signal changed
var state: RefCounted
@onready var items: OptionButton = $Items
@onready var targets: OptionButton = $Targets
@onready var heal: Button = $Actions/Heal
@onready var slots: Array = [$Slots/Slot0, $Slots/Slot1, $Slots/Slot2]

func _ready() -> void:
	items.item_selected.connect(func(_index: int): refresh())
	targets.item_selected.connect(func(_index: int): refresh())
	heal.pressed.connect(_heal)
	for index in 3:
		get_node("Actions/Equip" + str(index)).pressed.connect(_equip.bind(index))
		slots[index].pressed.connect(_unequip.bind(index))

func setup(new_state: RefCounted) -> void:
	state = new_state
	$Status.text = ""
	refresh()

func selected_item() -> String:
	return str(items.get_item_metadata(items.selected)) if items.selected >= 0 else ""

func selected_target() -> String:
	return str(targets.get_item_metadata(targets.selected)) if targets.selected >= 0 else ""

func refresh() -> void:
	if state == null: return
	var old_item := selected_item()
	var old_target := selected_target()
	items.clear()
	targets.clear()
	for item_id: String in state.inventory:
		if not state.COMBAT.ITEMS.has(item_id): continue
		items.add_item("%s  × %d" % [state.ITEM_NAMES[item_id], state.inventory[item_id]])
		items.set_item_metadata(items.item_count - 1, item_id)
		if item_id == old_item: items.select(items.item_count - 1)
	for unit: Dictionary in state.party:
		var data = state.UNITS[unit.kind]
		targets.add_item("%s  ·  Здоровье %d / %d" % [data.display_name, unit.hp, data.health])
		targets.set_item_metadata(targets.item_count - 1, unit.id)
		if unit.id == old_target: targets.select(targets.item_count - 1)
	var item_id := selected_item()
	var unit: Dictionary = state.member(selected_target())
	heal.disabled = item_id.is_empty() or state.COMBAT.ITEMS.get(item_id, {}).get("kind", "") != "heal"
	for index in 3:
		get_node("Actions/Equip" + str(index)).disabled = item_id.is_empty() or unit.is_empty()
		var equipped: String = "" if unit.is_empty() else str(unit.items[index])
		slots[index].text = "Ячейка %d: %s" % [index + 1, "пусто" if equipped.is_empty() else state.ITEM_NAMES[equipped] + "  ·  вернуть в рюкзак"]
		slots[index].disabled = equipped.is_empty()

func _equip(slot: int) -> void:
	if state.equip(selected_item(), selected_target(), slot):
		$Status.text = "Предмет помещён в боевую ячейку."
		refresh()
		changed.emit()

func _unequip(slot: int) -> void:
	if state.unequip(selected_target(), slot):
		$Status.text = "Предмет возвращён в рюкзак."
		refresh()
		changed.emit()

func _heal() -> void:
	if state.heal_from_inventory(selected_item(), selected_target()):
		$Status.text = "Лечебный предмет использован."
		refresh()
		changed.emit()
