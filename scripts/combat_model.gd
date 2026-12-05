extends RefCounted
class_name CombatModel

const WEIGHTS = [1.0, 0.5, 0.25]
const EFFICIENCY = [0.8, 1.0, 1.15]
const GRADES = ["Плохо", "Хорошо", "Отлично"]
const ACTIONS = {
	"attack": {"name": "Атака", "cost": 1, "width": 1, "kind": "attack", "scale": 1.0},
	"pierce2": {"name": "Пробить двоих", "cost": 2, "width": 2, "kind": "attack", "scale": 0.9},
	"pierce3": {"name": "Сквозной удар", "cost": 3, "width": 3, "kind": "attack", "scale": 0.8},
	"heal": {"name": "Лечение", "cost": 1, "kind": "heal", "power": 22.0},
	"buff": {"name": "Усиление", "cost": 1, "kind": "buff", "power": 0.3, "duration": 2.0},
	"move": {"name": "Обмен местами", "cost": 1, "kind": "move"},
}
const ITEMS = {
	"potion": {"name": "Зелье +30 HP", "kind": "heal", "power": 30},
	"bandage": {"name": "Повязка +18 HP", "kind": "heal", "power": 18},
	"tonic": {"name": "Тоник +20% / 2 хода", "kind": "buff", "power": 0.2, "duration": 2},
}
var teams: Array = [[], []]
var side: int = 0
var active: Combatant
var round_number: int = 1
var winner: int = -1
var pending: Dictionary = {}
var messages: Array[String] = []

func setup(heroes: Array, enemies: Array, loadouts: Array = []) -> void:
	teams = [[], []]
	side = 0
	round_number = 1
	winner = -1
	pending = {}
	messages.clear()
	var identity = 0
	for team in range(2):
		var definitions = heroes if team == 0 else enemies
		var occupied = 0
		for data in definitions:
			assert(data is UnitDefinition and data.health > 0 and data.size > 0)
			occupied += data.size
			assert(occupied <= 3, "Строй не может занимать более трёх позиций")
			var unit = Combatant.new(data, identity, team)
			if team == 0:
				unit.items = loadouts[identity].duplicate() if identity < loadouts.size() else ["potion", "bandage", "tonic"]
			teams[team].append(unit)
			identity += 1
	active = teams[0][0]
	log_event("Бой начат. Ход команды игрока.")

func log_event(message: String) -> void:
	messages.append(message)

func position(unit: Combatant) -> int:
	var slot = 0
	for other in teams[unit.team]:
		if other == unit:
			return slot
		slot += other.definition.size
	return -1

func action_data(key: String) -> Dictionary:
	if key.begins_with("item"):
		var slot = int(key.right(1))
		if active == null or slot >= active.items.size() or not ITEMS.has(active.items[slot]):
			return {}
		var data = ITEMS[active.items[slot]].duplicate()
		data["cost"] = 1
		data["kind"] = "item"
		data["slot"] = slot
		return data
	return ACTIONS.get(key, {})

func target_error(key: String, target: Combatant) -> String:
	if winner != -1 or active == null or side != 0 or not pending.is_empty():
		return "Сейчас действие недоступно."
	var data = action_data(key)
	if data.is_empty():
		return "Ячейка пуста. Предметы готовятся до боя."
	if active.ap < data.cost:
		return "Недостаточно ОД: нужно %d." % data.cost
	if target == null or target.hp <= 0 or position(target) < 0:
		return "Нужна живая цель."
	match data.kind:
		"attack":
			if target.team == 0 or position(target) != 0:
				return "Выберите переднего врага. Задние позиции поражаются пробивающим ударом."
		"heal", "buff":
			if target.team != 0:
				return "Выберите себя или любого союзника."
		"move":
			if target.team != 0 or absi(position(active) - position(target)) != 1:
				return "Обмен возможен только с соседним союзником."
		"item":
			if target.team != 0 or absi(position(active) - position(target)) > 1:
				return "Предмет можно дать себе или соседу."
	return ""

func begin_action(key: String, target: Combatant) -> bool:
	var error = target_error(key, target)
	if not error.is_empty():
		return false
	var data = action_data(key)
	active.ap -= data.cost
	pending = {"key": key, "data": data, "actor": active, "target": target, "bonus": 0.0, "base": active.attack_power() * data.get("scale", 1.0)}
	log_event("%s: %s (%d ОД)." % [active.definition.display_name, data.name, data.cost])
	return true

func duck_targets() -> Array:
	var result = []
	var slot = position(pending.actor)
	for ally in teams[0]:
		if position(ally) < slot:
			result.push_front(ally)
	return result

func resolve_duck(grade: int) -> bool:
	var grades = []
	for ally in duck_targets():
		grades.append(grade)
	return resolve_individual_ducks(grades)

func resolve_individual_ducks(grades: Array) -> bool:
	assert(not pending.is_empty())
	var targets = duck_targets()
	assert(grades.size() == targets.size())
	var slot = position(pending.actor)
	var hits = {}
	var excellent = true
	for index in range(targets.size()):
		var ally = targets[index]
		var grade: int = grades[index]
		log_event("%s - пригибание: %s." % [ally.definition.display_name, GRADES[grade]])
		excellent = excellent and grade == 2
		if grade == 0:
			hits[ally] = pending.base * (0.5 if position(ally) == slot - 1 else 0.25)
	if not hits.is_empty():
		apply_hits(hits)
		log_event("Атака сорвана. Повреждены только провалившие пригибание. ОД не возвращаются.")
		complete_action()
		return false
	pending.bonus = 0.1 if excellent and not targets.is_empty() else 0.0
	return true

func resolve_action(grade: int = 1) -> void:
	assert(not pending.is_empty())
	var actor: Combatant = pending.actor
	var target: Combatant = pending.target
	var data: Dictionary = pending.data
	match data.kind:
		"attack":
			log_event("Удар: %s." % GRADES[grade])
			apply_hits(spread(teams[1], data.width, pending.base * (EFFICIENCY[grade] + pending.bonus)))
		"heal":
			heal(target, data.power * EFFICIENCY[grade])
			log_event("Поддержка: %s." % GRADES[grade])
		"buff":
			grant_buff(target, data.power * EFFICIENCY[grade], ceili(data.duration * EFFICIENCY[grade]))
			log_event("Поддержка: %s." % GRADES[grade])
		"move":
			var from = teams[0].find(actor)
			var to = teams[0].find(target)
			teams[0][from] = target
			teams[0][to] = actor
			log_event("Соседи обменялись. %s продолжает личный ход." % actor.definition.display_name)
		"item":
			var item: Dictionary = ITEMS[actor.items[data.slot]]
			actor.items[data.slot] = ""
			if item.kind == "heal":
				heal(target, item.power)
			else:
				grant_buff(target, item.power, item.duration)
	complete_action()

func heal(target: Combatant, power: float) -> void:
	var amount = mini(ceili(power), target.definition.health - target.hp)
	target.hp += amount
	log_event("%s: +%d HP." % [target.definition.display_name, amount])

func grant_buff(target: Combatant, power: float, duration: int) -> void:
	target.buff = power
	target.buff_turns = duration
	log_event("%s: урон +%d%% на %d личных хода. Повторное усиление заменяет предыдущее." % [target.definition.display_name, roundi(power * 100), duration])

func spread(team: Array, width: int, base: float) -> Dictionary:
	var hits = {}
	var slot = 0
	for unit in team:
		var amount = 0.0
		for occupied in range(unit.definition.size):
			if slot < width and slot < WEIGHTS.size():
				amount += base * WEIGHTS[slot]
			slot += 1
		if amount > 0.0:
			hits[unit] = amount
	return hits

func apply_hits(hits: Dictionary) -> void:
	for unit in hits:
		var damage = ceili(hits[unit])
		unit.hp = maxi(0, unit.hp - damage)
		log_event("%s: -%d HP." % [unit.definition.display_name, damage])
	compact()

func compact() -> void:
	for team in teams:
		for index in range(team.size() - 1, -1, -1):
			if team[index].hp <= 0:
				log_event("%s погибает. Строй смыкается." % team[index].definition.display_name)
				team.remove_at(index)
	if teams[0].is_empty():
		winner = 1
	elif teams[1].is_empty():
		winner = 0

func complete_action() -> void:
	pending = {}
	if winner != -1:
		active = null
		return
	if active == null or active.hp <= 0 or active.ap <= 0:
		finish_turn()

func finish_turn() -> void:
	if winner != -1 or not pending.is_empty():
		return
	if active != null:
		active.done = true
		if active.buff_turns > 0:
			active.buff_turns -= 1
			if active.buff_turns == 0:
				active.buff = 0.0
	active = null
	for unit in teams[side]:
		if not unit.done:
			active = unit
			return
	side = 1 - side
	if side == 0:
		round_number += 1
	for unit in teams[side]:
		unit.ap = unit.definition.actions
		unit.done = false
	active = teams[side][0]
	log_event("Ход команды %s." % ("игрока" if side == 0 else "врага"))

func resolve_enemy(defense: String, grade: int) -> void:
	assert(side == 1 and active != null and winner == -1)
	var attacker = active
	var hits = spread(teams[0], attacker.definition.attack_width, attacker.attack_power())
	attacker.ap -= 1
	var factor = 1.0
	if defense == "parry":
		factor = [1.0, 0.7, 0.5][grade]
	elif defense == "dodge":
		factor = [1.0, 0.5, 0.0][grade]
	log_event("Защита: %s, %s." % [("парирование" if defense == "parry" else "уклонение") if not defense.is_empty() else "нет нажатия", GRADES[grade]])
	if defense == "dodge" and grade == 2:
		# Each defender's counter is a separate hit, rounded once for that defender.
		var counters = []
		for defender in hits:
			counters.append(ceili(defender.definition.damage * 0.75))
		for damage in counters:
			attacker.hp = maxi(0, attacker.hp - damage)
			log_event("Контратака в %s: -%d HP." % [attacker.definition.display_name, damage])
		compact()
	else:
		for target in hits:
			hits[target] *= factor
		apply_hits(hits)
	complete_action()

static func timing_grade(kind: String, elapsed: float) -> int:
	if elapsed < 0.0 or elapsed >= 0.6:
		return 0
	var windows = {"attack": [0.4, 0.54], "duck": [0.25, 0.5], "parry": [0.3, 0.48], "dodge": [0.46, 0.56]}
	var boundaries: Array = windows[kind]
	if elapsed < boundaries[0]:
		return 0
	return 1 if elapsed < boundaries[1] else 2
