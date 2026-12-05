extends RefCounted

const Classic = preload("res://scripts/combat_model.gd")
const ENCOUNTERS = [
	preload("res://data/formation/defense.tres"),
	preload("res://data/formation/breakthrough.tres"),
]
const CELL_WEIGHTS := [1.0, 0.5, 0.25]
const MAX_PLAYER_UNITS := 4

var width := 20
var active_id := ""
var round_number := 0
var outcome := ""
var message := ""
var wave_notice := ""
var units: Array[Dictionary] = []
var events: Array[Dictionary] = []
var _units_by_id: Dictionary = {}
var encounter: Resource
var enemy_intercepts := true
var _acted: Dictionary = {}
var _pending_wave: Array[Dictionary] = []
var _wave_started := false
var _guard_sequence := 0
var _pending_target := 0
var _pending_action := ""
var _jump_strike: Dictionary = {}

func start(scenario: int, intercepts := true) -> void:
	start_encounter(ENCOUNTERS[scenario], intercepts)

func start_encounter(settings: Resource, intercepts := true) -> void:
	encounter = settings
	width = int(settings.width)
	enemy_intercepts = intercepts
	outcome = ""
	message = ""
	wave_notice = ""
	active_id = ""
	round_number = 1
	_guard_sequence = 0
	_pending_target = 0
	_pending_action = ""
	_jump_strike.clear()
	_acted.clear()
	_pending_wave.clear()
	_wave_started = settings.reinforcement_units.is_empty()
	units.clear()
	events.clear()
	_units_by_id.clear()
	for entry in settings.starting_units:
		_spawn(entry)
	assert(_alive_count("player") <= MAX_PLAYER_UNITS, "The player party cannot exceed four characters")
	for entry in settings.reinforcement_units:
		_pending_wave.append(entry.duplicate())
	_attempt_wave()
	_next_actor()

func _spawn(entry: Dictionary) -> Dictionary:
	assert(not _units_by_id.has(str(entry.id)), "Duplicate actor id: %s" % str(entry.id))
	var stats: UnitDefinition = entry.unit
	assert(_fits(int(entry.pos), stats.size), "Actor placement overlaps or leaves the board: %s" % str(entry.id))
	var abilities: Array = entry.get("abilities", [])
	if abilities.is_empty() and not str(entry.get("ability", "")).is_empty():
		abilities = [str(entry.ability)]
	var items: Array = entry.get("items", ["potion", "bandage", "tonic"] if entry.team == "player" else []).duplicate()
	var initial_hp := int(entry.get("hp", stats.health))
	assert(initial_hp >= 0 and initial_hp <= stats.health, "Actor health is outside its definition: %s" % str(entry.id))
	var u := {
		"id": str(entry.id), "kind": stats.id,
		"label": "Копейщик" if stats.id == "support" else stats.display_name,
		"team": str(entry.team), "pos": int(entry.pos), "size": stats.size,
		"hp": initial_hp, "max_hp": stats.health, "damage": stats.damage,
		"attack_width": stats.attack_width, "initiative": int(entry.get("initiative", stats.initiative)),
		"ap": 0, "max_ap": stats.actions, "movement_points": 0, "abilities": abilities.duplicate(),
		"items": items, "buff": 0.0, "buff_turns": 0,
		"jump": 0, "origin": 0, "leap_target": "", "guard": 0, "guard_order": 0,
	}
	units.append(u)
	_units_by_id[u.id] = u
	return u

func has_ability(u: Dictionary, ability: String) -> bool:
	return u.get("abilities", []).has(ability)

func unit_at(cell: int) -> Dictionary:
	for u in units:
		if u.hp > 0 and cell >= u.pos and cell < u.pos + u.size:
			return u
	return {}

func unit_by_id(id: String) -> Dictionary:
	return _units_by_id.get(id, {})

func result_units() -> Array:
	return _units_by_id.values().duplicate(true)

func active_unit() -> Dictionary:
	return unit_by_id(active_id)

func pending_jump_strike() -> Dictionary:
	return _jump_strike.duplicate()

func pending_wave_count() -> int:
	return _pending_wave.size()

func pending_wave_entries() -> Array[Dictionary]:
	return _pending_wave.duplicate()

func _action_data(action: String) -> Dictionary:
	if action.begins_with("item"):
		var actor := active_unit()
		var slot := action.substr(4).to_int()
		if actor.is_empty() or slot < 0 or slot >= actor.items.size():
			return {}
		var item_id: String = actor.items[slot]
		if item_id.is_empty() or not Classic.ITEMS.has(item_id):
			return {}
		var item: Dictionary = Classic.ITEMS[item_id].duplicate()
		item["effect_kind"] = item.kind
		item["kind"] = "item"
		item["slot"] = slot
		item["item_id"] = item_id
		item["cost"] = 1
		return item
	if action == "step":
		return {"name":"Шаг", "kind":"step", "cost":encounter.costs.get("step",1)}
	if action == "jump":
		return {"name":"Прыжок", "kind":"jump", "cost":encounter.costs.get("jump",2)}
	if action == "guard":
		return {"name":"Перехват", "kind":"guard", "cost":encounter.costs.get("guard",1)}
	if action == "swap":
		return Classic.ACTIONS["move"]
	if action == "leap_strike":
		return {"name":"Прыжок-удар", "kind":"leap_strike", "cost":encounter.costs.get("leap_strike",3)}
	if action == "rush_strike":
		return {"name":"Рывок с ударом", "kind":"rush_strike", "cost":encounter.costs.get("rush_strike",2),
			"movement_grant":encounter.movement_grants.get("rush_strike",0)}
	return Classic.ACTIONS.get(action, {})

func action_cost(action: String) -> int:
	var data := _action_data(action)
	return int(data.get("cost", 0))

func is_attack_action(action: String) -> bool:
	if action == "rush_strike":
		return true
	return str(_action_data(action).get("kind", "")) == "attack"

func _fits(left: int, span: int, except_id := "") -> bool:
	if left < 1 or left + span - 1 > width:
		return false
	for cell in range(left, left + span):
		var other := unit_at(cell)
		if not other.is_empty() and other.id != except_id:
			return false
	return true

func _event(kind: String, u: Dictionary, src: int, dest: int, detail: String) -> void:
	message = detail
	events.append({"type":kind, "id":u.get("id", ""), "from":src, "to":dest, "message":detail})

func _result(u: Dictionary, amount: int, percent: float, effect: Dictionary, kind: String) -> void:
	var grade: int = int(effect.get("grade_index", 1))
	events.append({"type":"result", "id":u.id, "cell":u.pos, "pos":u.pos,
		"size":u.size, "kind":kind, "amount":amount, "percent":percent,
		"grade_index":clampi(grade, 0, 2)})

func _alive_count(team: String) -> int:
	var count := 0
	for u in units:
		if u.hp > 0 and u.team == team:
			count += 1
	return count

func _finished() -> bool:
	if _alive_count("player") == 0:
		outcome = "loss"
	elif _alive_count("enemy") == 0 and _pending_wave.is_empty():
		outcome = "win"
	if outcome != "":
		active_id = ""
		_pending_target = 0
		_pending_action = ""
		_jump_strike.clear()
		_pending_wave.clear()
		wave_notice = ""
		for unit in _units_by_id.values():
			unit.jump = 0
			unit.origin = 0
			unit.leap_target = ""
			unit.guard = 0
			unit.movement_points = 0
		return true
	return false

func _attempt_wave() -> void:
	if _pending_wave.is_empty():
		_wave_started = true
		wave_notice = ""
		return
	if round_number < int(encounter.wave_turn):
		if round_number >= int(encounter.wave_turn) - 1:
			wave_notice = "Подкрепление приближается. Места входа отмечены на поле."
		return
	_wave_started = true
	var spawned := 0
	var remaining: Array[Dictionary] = []
	for entry in _pending_wave:
		if round_number < int(entry.get("round", encounter.wave_turn)):
			remaining.append(entry)
		elif _fits(int(entry.pos), int(entry.unit.size)):
			var unit := _spawn(entry)
			# Every arrival waits until the next round, regardless of its initiative slot.
			_acted[unit.id] = true
			spawned += 1
		else:
			remaining.append(entry)
	_pending_wave = remaining
	if spawned > 0:
		wave_notice = "Подкрепление вошло на поле. Очередь у занятого входа: %d." % _pending_wave.size()
		_event("wave", {}, 0, 0, "Враги вошли на поле: %d. В очереди: %d." % [spawned, _pending_wave.size()])
	elif not _pending_wave.is_empty():
		var due := false
		for entry in _pending_wave:
			due = due or round_number >= int(entry.get("round", encounter.wave_turn))
		wave_notice = "Вход занят. Подкрепление войдёт, когда освободится место." if due else "Следующая волна приближается. Места входа отмечены на поле."

func _next_round() -> void:
	round_number += 1
	_acted.clear()
	_attempt_wave()

func _next_actor() -> void:
	if _pending_target != 0 or not _jump_strike.is_empty():
		return
	while not _finished():
		_attempt_wave()
		var next := {}
		for u in units:
			if u.hp <= 0 or _acted.has(u.id):
				continue
			if next.is_empty() or u.initiative > next.initiative or (u.initiative == next.initiative and u.id < next.id):
				next = u
		if next.is_empty():
			_next_round()
			continue
		active_id = next.id
		next.ap = next.max_ap
		next.movement_points = 0
		if next.jump > 0:
			_land(next)
		if next.hp <= 0:
			_acted[next.id] = true
			continue
		return

func end_turn() -> void:
	if active_id == "" or outcome != "" or _pending_target != 0 or not _jump_strike.is_empty():
		return
	var actor := active_unit()
	actor.movement_points = 0
	if actor.has("buff_turns") and actor.buff_turns > 0:
		actor.buff_turns -= 1
		if actor.buff_turns == 0:
			actor.buff = 0.0
	_acted[active_id] = true
	_attempt_wave()
	_next_actor()

func _land(u: Dictionary) -> void:
	var dest: int = u.jump
	var origin: int = u.origin
	var leap_target: String = u.leap_target
	u.jump = 0
	u.origin = 0
	u.leap_target = ""
	if u.pos != origin or not _fits(dest, u.size):
		_event("cancel", u, u.pos, dest, "%s: приземление сорвано." % u.label)
		return
	var first := {}
	for guarder in units:
		if guarder.hp > 0 and guarder.team != u.team and guarder.guard == dest and (first.is_empty() or guarder.guard_order < first.guard_order):
			first = guarder
	if not first.is_empty():
		first.guard = 0
		_event("intercept", u, u.pos, dest, "%s перехватывает прыжок в клетку %d." % [first.label, dest])
		events.back()["defender_id"] = first.id
		return
	var src: int = u.pos
	u.pos = dest
	_event("jump", u, src, dest, "%s приземляется в клетке %d." % [u.label, dest])
	if not leap_target.is_empty():
		var target := unit_by_id(leap_target)
		var direction := signi(dest - origin)
		var attack_cell: int = dest + int(u.size) if direction > 0 else dest - 1
		if not target.is_empty() and target.team != u.team and unit_at(attack_cell).get("id", "") == target.id:
			_jump_strike = {"actor_id":u.id, "target_id":target.id, "cell":attack_cell}
			_event("leap_strike", u, src, dest, "%s приземлился и сразу открывает удар по %s." % [u.label, target.label])
		else:
			_event("cancel", u, src, dest, "Цель ушла из-под удара после прыжка.")

func _contact_enemy(u: Dictionary, direction: int) -> Dictionary:
	var cell: int = u.pos - 1 if direction < 0 else u.pos + u.size
	while cell >= 1 and cell <= width:
		var other := unit_at(cell)
		if other.is_empty():
			return {}
		if other.team != u.team:
			return other
		if u.team == "enemy":
			return {}
		cell = other.pos - 1 if direction < 0 else other.pos + other.size
	return {}

func _attack_cells(u: Dictionary, action: String) -> Array:
	var out: Array = []
	for direction in [-1, 1]:
		var first := _contact_enemy(u, direction)
		if not first.is_empty():
			out.append(int(first.pos if direction > 0 else first.pos + first.size - 1))
	return out

func _jump_destinations(u: Dictionary) -> Array:
	var result: Array = []
	if not has_ability(u, "jump") or u.jump > 0:
		return result
	for direction in [-1, 1]:
		for distance in range(2, int(encounter.jump_range) + 1):
			var dest: int = u.pos + direction * distance
			if not _fits(dest, u.size):
				continue
			var crossed := false
			var lo: int = mini(int(u.pos), dest) + int(u.size)
			var hi: int = maxi(int(u.pos), dest)
			for cell in range(lo, hi):
				if not unit_at(cell).is_empty():
					crossed = true
			if crossed:
				result.append(dest)
	return result

func _leap_strike_destinations(u: Dictionary) -> Array:
	var result: Array = []
	if not has_ability(u, "leap_strike") or u.jump > 0:
		return result
	for dest in _jump_destinations(u):
		var direction := signi(dest - int(u.pos))
		var target_cell: int = dest + u.size if direction > 0 else dest - 1
		var target := unit_at(target_cell)
		if not target.is_empty() and target.team != u.team:
			result.append(dest)
	return result

func _rush_strike_targets(u: Dictionary) -> Array:
	var result: Array = []
	if not has_ability(u, "rush"):
		return result
	for direction in [-1, 1]:
		var landing: int = u.pos + direction
		if not _fits(landing, u.size, u.id):
			continue
		var target_cell: int = landing - 1 if direction < 0 else landing + u.size
		var target := unit_at(target_cell)
		if not target.is_empty() and target.team != u.team:
			result.append(int(target.pos if direction > 0 else target.pos + target.size - 1))
	return result

func _adjacent_allies(u: Dictionary) -> Array:
	var result: Array = []
	for other in units:
		if other.hp <= 0 or other.team != u.team or other.id == u.id:
			continue
		if other.pos + other.size == u.pos or u.pos + u.size == other.pos:
			result.append(other)
	return result

func legal_targets(action: String) -> Array:
	var result: Array = []
	var u := active_unit()
	var data := _action_data(action)
	if u.is_empty() or outcome != "" or _pending_target != 0 or not _jump_strike.is_empty() or data.is_empty():
		return result
	if u.ap < action_cost(action) and not (action == "step" and int(u.movement_points) > 0):
		return result
	match action:
		"step":
			for direction in [-1, 1]:
				var dest: int = u.pos + direction
				if _fits(dest, u.size, u.id):
					result.append(dest)
		"swap", "move":
			for ally in _adjacent_allies(u):
				if ally.size == u.size and _fits(ally.pos, u.size, ally.id) and _fits(u.pos, ally.size, u.id):
					result.append(int(ally.pos))
		"jump":
			result = _jump_destinations(u)
		"leap_strike":
			result = _leap_strike_destinations(u)
		"guard":
			if has_ability(u, "guard"):
				for direction in [-1, 1]:
					var cell: int = u.pos - 1 if direction < 0 else u.pos + u.size
					if _fits(cell, 1) and u.guard != cell:
						result.append(cell)
		"attack", "pierce2", "pierce3":
			if u.team != "enemy" or action == "attack" or has_ability(u,action):
				result = _attack_cells(u, action)
		"rush_strike":
			result = _rush_strike_targets(u)
		"heal", "buff":
			var kind: String = str(data.get("kind", ""))
			if kind in ["heal", "buff"]:
				for ally in units:
					if ally.hp > 0 and ally.team == u.team and (action != "heal" or ally.id == u.id or _adjacent_allies(u).has(ally)):
						result.append(int(ally.pos))
		_: # Items retain the old self-or-immediate-neighbour target rule.
			if data.kind == "item":
				for ally in units:
					if ally.hp > 0 and ally.team == u.team and (ally.id == u.id or _adjacent_allies(u).has(ally)):
						result.append(int(ally.pos))
	return result

func duck_allies(cell: int) -> Array:
	var u := active_unit()
	var result: Array = []
	if u.is_empty():
		return result
	var direction := signi(cell - int(u.pos))
	if direction == 0:
		return result
	var check_cell: int = u.pos - 1 if direction < 0 else u.pos + u.size
	while check_cell >= 1 and check_cell <= width:
		var ally := unit_at(check_cell)
		if ally.is_empty() or ally.team != u.team:
			break
		result.append(ally)
		check_cell = ally.pos - 1 if direction < 0 else ally.pos + ally.size
	return result

func _displace(u: Dictionary, to: int, kind: String) -> void:
	if u.jump > 0:
		_event("cancel", u, u.pos, u.jump, "%s теряет подготовленный прыжок." % u.label)
	u.jump = 0
	u.origin = 0
	u.leap_target = ""
	u.guard = 0
	var src: int = u.pos
	u.pos = to
	_event(kind, u, src, to, "%s занимает клетку %d." % [u.label, to])

func _hit(u: Dictionary, damage: float) -> void:
	if u.is_empty() or u.hp <= 0:
		return
	u.hp = maxi(0, u.hp - ceili(damage))
	if u.hp == 0:
		u.jump = 0
		u.origin = 0
		u.leap_target = ""
		u.guard = 0
		u.movement_points = 0
		units.erase(u)
	_attempt_wave()

func _attack_width(u: Dictionary, action: String) -> int:
	return int(_action_data(action).get("width", 1))

func _attack_profile(u: Dictionary, cell: int, action: String, factor: float) -> Dictionary:
	var target := unit_at(cell)
	if target.is_empty() or target.team == u.team:
		return {}
	var direction := signi(cell - int(u.pos))
	var cursor: int = target.pos if direction > 0 else target.pos + target.size - 1
	var width_cells := _attack_width(u, action)
	var hits: Dictionary = {}
	var attack := _action_data(action)
	var base: float = float(u.damage) * (1.0 + float(u.buff)) * float(attack.get("scale",1.0)) * factor
	for index in width_cells:
		if cursor < 1 or cursor > width:
			break
		var victim := unit_at(cursor)
		if victim.is_empty() or victim.team == u.team:
			break
		hits[victim.id] = float(hits.get(victim.id, 0.0)) + base * CELL_WEIGHTS[index]
		cursor += direction
	return hits

func _apply_attack(u: Dictionary, cell: int, action: String, effect: Dictionary) -> String:
	var failed: Array = effect.get("failed_ducks", [])
	if not failed.is_empty():
		var lane := duck_allies(cell)
		var attack: Dictionary = _action_data(action)
		var base: float = float(u.damage) * (1.0 + float(u.buff)) * float(attack.get("scale",1.0))
		for index in lane.size():
			if failed.has(lane[index].id):
				var before: int = lane[index].hp
				var damage: float = base * (0.5 if index == 0 else 0.25)
				_hit(lane[index], damage)
				_result(lane[index], int(lane[index].hp) - before, damage / maxf(1.0,float(u.damage)) * 100.0, {"grade_index":0}, "damage")
		return "Атака сорвана: %d союзник не успел пригнуться." % failed.size()
	var hits := _attack_profile(u, cell, action, float(effect.get("factor",1.0)))
	var details := PackedStringArray()
	for id in hits:
		var victim := unit_by_id(str(id))
		var before: int = victim.hp
		_hit(victim, hits[id])
		_result(victim, int(victim.hp) - before, float(hits[id]) / maxf(1.0, float(u.damage)) * 100.0, effect, "miss" if hits[id] <= 0.0 else "damage")
		details.append("%s -%d ОЗ" % [victim.label, before - victim.hp])
	if effect.get("counter",false):
		for id in hits:
			var victim := unit_by_id(str(id))
			if not victim.is_empty() and u.hp > 0:
				var before: int = u.hp
				_hit(u, victim.damage * 0.75)
				_result(u, int(u.hp) - before, 75.0, {"grade_index":2}, "damage")
	return "Удар: " + (", ".join(details) if not details.is_empty() else "цель уже ушла") + (" Контратака!" if effect.get("counter",false) else "")

func begin_attack(cell: int, action := "attack") -> bool:
	if not is_attack_action(action) or not legal_targets(action).has(cell):
		return false
	var u := active_unit()
	if action == "rush_strike":
		var direction := signi(cell - int(u.pos))
		_displace(u, u.pos + direction, "rush")
	u.ap -= action_cost(action)
	u.guard = 0
	_pending_target = cell
	_pending_action = action
	return true

func finish_attack(effect: Dictionary) -> bool:
	if _pending_target == 0:
		return false
	var cell := _pending_target
	var action := _pending_action
	_pending_target = 0
	_pending_action = ""
	var u := active_unit()
	if u.is_empty():
		return false
	var target := unit_at(cell)
	var connected: bool = not target.is_empty() and target.team != u.team and float(effect.get("factor",1.0)) > 0.0 and effect.get("failed_ducks",[]).is_empty()
	var detail := _apply_attack(u, cell, action, effect)
	_event("attack", u, u.pos, cell, detail)
	if connected and u.hp > 0:
		var movement: int = maxi(0, int(_action_data(action).get("movement_grant",0)))
		if movement > 0:
			u.movement_points += movement
			_event("movement", u, u.pos, u.pos, "%s получает %d очко перемещения до конца своего хода." % [u.label,movement])
	_complete_if_needed(u)
	return true

func finish_jump_strike(effect: Dictionary) -> bool:
	if _jump_strike.is_empty():
		return false
	var strike := _jump_strike.duplicate()
	_jump_strike.clear()
	var u := unit_by_id(strike.actor_id)
	if u.is_empty() or u.hp <= 0:
		_next_actor()
		return false
	var target := unit_by_id(strike.target_id)
	if target.is_empty() or target.hp <= 0 or unit_at(int(strike.cell)).get("id", "") != target.id:
		_event("cancel", u, u.pos, int(strike.cell), "После приземления цель больше не рядом.")
		_next_actor()
		return false
	var detail := _apply_attack(u, int(strike.cell), "attack", effect)
	_event("attack", u, u.pos, int(strike.cell), "Прыжок-удар. " + detail)
	_complete_if_needed(u)
	return true

func _complete_if_needed(u: Dictionary) -> void:
	if not _finished() and (u.hp <= 0 or (u.ap <= 0 and u.movement_points <= 0)):
		end_turn()

func perform(action: String, cell: int, effect := {}) -> bool:
	if is_attack_action(action):
		if not begin_attack(cell, action):
			return false
		return finish_attack(effect)
	if action in ["heal", "buff"] or action.begins_with("item"):
		if not begin_support(action, cell):
			return false
		return finish_support(effect)
	if not legal_targets(action).has(cell):
		return false
	var u := active_unit()
	var other := unit_at(cell)
	var data := _action_data(action)
	if action == "step" and u.movement_points > 0:
		u.movement_points -= 1
	else:
		u.ap -= action_cost(action)
	u.guard = 0
	match action:
		"step":
			_displace(u, u.pos + signi(cell - int(u.pos)), "step")
		"swap", "move":
			var old: int = u.pos
			_displace(u, other.pos, "swap")
			_displace(other, old, "swap")
		"guard":
			_guard_sequence += 1
			u.guard_order = _guard_sequence
			u.guard = cell
			_event("guard", u, u.pos, cell, "%s прикрывает клетку %d." % [u.label, cell])
		"jump", "leap_strike":
			u.jump = cell
			u.origin = u.pos
			if action == "leap_strike":
				var direction := signi(cell - int(u.pos))
				var target_cell: int = cell + u.size if direction > 0 else cell - 1
				u.leap_target = str(unit_at(target_cell).id)
			_event("intent", u, u.pos, cell, "%s готовит %s на клетку %d." % [u.label, data.name.to_lower(), cell])
	_complete_if_needed(u)
	return true

func begin_support(action: String, cell: int) -> bool:
	if action not in ["heal", "buff"] and not action.begins_with("item"):
		return false
	if not legal_targets(action).has(cell):
		return false
	var u := active_unit()
	u.ap -= action_cost(action)
	u.guard = 0
	_pending_target = cell
	_pending_action = action
	return true

func finish_support(effect: Dictionary) -> bool:
	if _pending_target == 0 or _pending_action.is_empty():
		return false
	var cell := _pending_target
	var action := _pending_action
	_pending_target = 0
	_pending_action = ""
	var u := active_unit()
	var target := unit_at(cell)
	var data := _action_data(action)
	var factor: float = float(effect.get("factor",1.0))
	if action.begins_with("item"):
		var slot: int = int(data.slot)
		u.items[slot] = ""
	var effect_kind: String = str(data.get("effect_kind", data.get("kind", "")))
	if effect_kind == "heal":
		var amount: int = mini(ceili(float(data.get("power",0.0)) * factor), target.max_hp - target.hp)
		target.hp += amount
		_result(target, amount, factor * 100.0, effect, "heal")
		_event("support", u, u.pos, target.pos, "%s восстанавливает %d ОЗ бойцу %s." % [u.label, amount, target.label])
	else:
		target.buff = float(data.get("power",0.0)) * factor
		target.buff_turns = ceili(float(data.get("duration",1.0)) * factor)
		_result(target, 0, target.buff * 100.0, effect, "buff")
		_event("support", u, u.pos, target.pos, "%s усиливает урон бойца %s на %d%%." % [u.label, target.label, roundi(target.buff * 100.0)])
	_complete_if_needed(u)
	return true

func _choice(action: String, cell: int) -> Dictionary:
	return {"action":action, "cell":cell}

func enemy_choice() -> Dictionary:
	var u := active_unit()
	if u.is_empty() or u.team != "enemy" or u.guard > 0 or u.jump > 0:
		return _choice("end",0)
	if has_ability(u, "guard"):
		for foe in units:
			if foe.hp > 0 and foe.team != u.team and foe.jump > 0 and legal_targets("guard").has(foe.jump):
				return _choice("guard",foe.jump) if enemy_intercepts else _choice("end",0)
	if has_ability(u, "leap_strike"):
		var combos := legal_targets("leap_strike")
		if not combos.is_empty():
			return _choice("leap_strike",combos[0])
	if has_ability(u, "jump"):
		var jumps := legal_targets("jump")
		var best_jump := 0
		var best_jump_score := 0
		var current_gap := width
		for foe in units:
			if foe.hp > 0 and foe.team != u.team:
				current_gap = mini(current_gap, absi(int(foe.pos) - int(u.pos)))
		for dest in jumps:
			var gap := width
			var left_enemy := false
			var right_enemy := false
			for foe in units:
				if foe.hp > 0 and foe.team != u.team:
					gap = mini(gap, absi(int(foe.pos) - int(dest)))
					left_enemy = left_enemy or foe.pos < dest
					right_enemy = right_enemy or foe.pos > dest
			var score: int = current_gap - gap + (3 if left_enemy and right_enemy else 0)
			if score > best_jump_score:
				best_jump_score = score
				best_jump = dest
		if best_jump > 0:
			return _choice("jump",best_jump)
	for action in ["pierce3","pierce2"]:
		var special_hits := legal_targets(action)
		if not special_hits.is_empty():
			return _choice(action,special_hits[0])
	var hits := legal_targets("attack")
	if not hits.is_empty():
		return _choice("attack", hits[0])
	var best_direction := 0
	var best_distance := width + 1
	for foe in units:
		if foe.hp > 0 and foe.team != u.team:
			var distance := absi(int(foe.pos) - int(u.pos))
			if distance < best_distance:
				best_distance = distance
				best_direction = signi(int(foe.pos) - int(u.pos))
	for dest in legal_targets("step"):
		if signi(int(dest) - int(u.pos)) == best_direction:
			return _choice("step",dest)
	return _choice("end",0)
