extends SceneTree

const Model = preload("res://scripts/formation_model.gd")
const Config = preload("res://scripts/formation_encounter.gd")
var m = Model.new()
var checks := 0
var failures := 0

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func entry(kind: String, team: String, pos: int, id: String, initiative: int, abilities: Array = []) -> Dictionary:
	return {"unit":load("res://data/units/%s.tres" % kind), "team":team, "pos":pos, "id":id,
		"initiative":initiative, "abilities":abilities}

func fixture(placements: Array, wave: Array = [], wave_turn := 99):
	var c = Config.new()
	c.width = 20
	c.wave_turn = wave_turn
	c.starting_units.assign(placements)
	c.reinforcement_units.assign(wave)
	return c

func pass_until(id: String) -> void:
	for i in 40:
		if m.active_id == id:
			return
		var pending := m.pending_jump_strike()
		if not pending.is_empty():
			m.finish_jump_strike({"factor":1.0})
		else:
			m.end_turn()
	expect(false, "Actor did not enter the initiative queue: " + id)

func initiative_and_rounds() -> void:
	m.start_encounter(fixture([
		entry("hero","player",8,"hero",90), entry("blind","enemy",9,"blind",75),
		entry("support","player",7,"support",60), entry("rat","enemy",10,"rat",50)]))
	expect(m.width == 20 and m.active_id == "hero", "The battle opens on twenty positions with the fastest actor")
	m.end_turn()
	expect(m.active_id == "blind" and m.active_unit().team == "enemy", "Individual initiative interleaves enemy and player turns")
	m.end_turn()
	expect(m.active_id == "support", "The next actor follows the shared initiative order")
	m.end_turn()
	expect(m.active_id == "rat" and m.round_number == 1, "A round lasts until each living actor has acted")
	m.end_turn()
	expect(m.active_id == "hero" and m.round_number == 2, "Initiative order resets at the next round")
	expect(Model.MAX_PLAYER_UNITS == 4, "Player party size is capped at four")
	m.start_encounter(fixture([
		entry("hero","player",5,"hero_a",90), entry("illyria","player",6,"illyria",80),
		entry("support","player",7,"support",70), entry("hero","player",8,"hero_b",60),
		entry("rat","enemy",9,"rat",50)]))
	expect(m._alive_count("player") == 4, "The model supports a full four-character party")

func bidirectional_and_multi_hit() -> void:
	m.start_encounter(fixture([
		entry("hero","player",11,"hero",90), entry("support","player",10,"support",60),
		entry("illyria","player",9,"illyria",55), entry("rat","enemy",12,"rat",50),
		entry("blind","enemy",13,"blind",45), entry("rat","enemy",8,"rat_left",40)]))
	expect(m.legal_targets("attack") == [8,12], "Contact attacks can face either way after the line is surrounded")
	expect(m.duck_allies(8).map(func(a): return a.id) == ["support","illyria"], "Rear support checks follow the chosen attack direction")
	expect(m.begin_attack(12,"pierce2"), "Two-cell strike is selectable in formation")
	expect(m.finish_attack({"factor":1.0,"failed_ducks":[]}), "Two-cell strike resolves")
	expect(m.unit_by_id("rat").hp == 28 and m.unit_by_id("blind").hp == 56, "Classic 90%-scaled 100%/50% damage carries into adjacent board cells")
	expect(m.legal_targets("swap").has(10), "Classic ally exchange is available on the grid")
	expect(m.perform("swap",10) and m.unit_by_id("hero").pos == 10 and m.unit_by_id("support").pos == 11,
		"Exchange keeps the actors in their cells without changing initiative")

func movement_combos_and_specialties() -> void:
	m.start_encounter(fixture([
		entry("hero","player",10,"hero",90,["rush"]), entry("rat","enemy",12,"target",65)]))
	expect(m.legal_targets("rush_strike").has(12), "The rush ability combines one movement cell with a strike")
	expect(m.legal_targets("step").has(9) and m.legal_targets("step").has(11), "A regular step costs one AP in either direction")
	expect(m.perform("rush_strike",12,{"factor":1.0}) and m.unit_by_id("hero").pos == 11,
		"The rush moves into the empty cell and then hits the target")
	expect(m.unit_by_id("target").hp == 26 and m.unit_by_id("hero").ap == 1, "Combined movement and attack spend two AP")
	m.start_encounter(fixture([
		entry("hero","player",10,"hero",90,["jump","leap_strike"]),
		entry("rat","enemy",11,"tank",65), entry("blind","enemy",13,"target",50),
		entry("illyria","player",8,"illyria",55)]))
	expect(m.legal_targets("jump").has(12), "Leaps can cross the tank and declare a landing behind it")
	expect(m.legal_targets("leap_strike").has(12), "The leap-and-strike ability can target a foe beside the landing cell")
	pass_until("illyria")
	expect(not m.has_ability(m.unit_by_id("illyria"),"jump") and m.legal_targets("jump").is_empty(),
		"Illyria cannot use a leap she does not possess")

func predicted_intercept_and_leap_strike() -> void:
	var c = fixture([
		entry("hero","player",5,"jumper",90,["jump","leap_strike"]),
		entry("rat","enemy",6,"tank",70), entry("blind","enemy",8,"guard",80,["guard"]),
	])
	m.start_encounter(c)
	expect(m.perform("jump",7), "Jump intent is announced before movement")
	m.end_turn()
	expect(m.active_id == "guard" and m.perform("guard",7), "The next initiative actor can predict and cover the landing")
	m.end_turn()
	pass_until("jumper")
	expect(m.unit_by_id("jumper").pos == 5 and m.unit_by_id("guard").guard == 0, "A prepared guard cancels the jump once")
	m.start_encounter(fixture([
		entry("hero","player",10,"jumper",90,["jump","leap_strike"]),
		entry("rat","enemy",11,"tank",70), entry("blind","enemy",13,"target",50),
	]))
	expect(m.perform("leap_strike",12), "A combined leap announces its destination and target")
	pass_until("jumper")
	expect(m.unit_by_id("jumper").pos == 12 and not m.pending_jump_strike().is_empty(), "The leap lands and queues the immediate strike")
	var before: int = m.unit_by_id("target").hp
	expect(m.finish_jump_strike({"factor":1.0}) and m.unit_by_id("target").hp == before - 22,
		"The jump strike uses the existing attack timing result")

func supports_and_items() -> void:
	m.start_encounter(fixture([
		entry("hero","player",5,"hero",90), entry("support","player",6,"support",60),
		entry("rat","enemy",8,"rat",50)]))
	var support: Dictionary = m.unit_by_id("support")
	support.hp = 30
	expect(m.perform("heal",6,{"factor":1.15}) and support.hp == 56, "Timed healing keeps its classic amount and multiplier")
	expect(m.perform("buff",5,{"factor":1.15}) and m.unit_by_id("hero").buff_turns == 3,
		"Timed buffs round duration up as in classic combat")
	var items_before: int = m.unit_by_id("hero").items.size()
	expect(m.begin_support("item0",5) and m.finish_support({}), "Legacy item can be used without a timing prompt")
	expect(m.unit_by_id("hero").items.size() == items_before and m.unit_by_id("hero").items[0] == "",
		"Used item is consumed from its original slot")

func revised_jump_and_heal_range() -> void:
	m.start_encounter(fixture([
		entry("hero","player",10,"hero",90,["jump"]),
		entry("support","player",11,"near",60), entry("illyria","player",12,"far",55),
		entry("rat","enemy",9,"rat",50)]))
	expect(m.legal_targets("jump").has(13) and not m.legal_targets("jump").has(14),
		"Base jump crosses at most two intermediate cells")
	expect(m.legal_targets("jump").has(8), "The same jump limit applies to the left")
	expect(m.legal_targets("heal").has(10) and m.legal_targets("heal").has(11) and not m.legal_targets("heal").has(12),
		"Healing reaches self and immediate neighbour but not a second ally")
	var ap_before: int = m.active_unit().ap
	expect(not m.begin_support("heal",12) and m.active_unit().ap == ap_before,
		"An out-of-range heal never spends AP")
	m.active_unit().hp = 40
	expect(m.perform("item0",10) and m.unit_by_id("hero").hp == 70 and m.unit_by_id("hero").items[0] == "",
		"The direct item action heals and consumes its slot instead of silently spending AP")
	m.start_encounter(fixture([
		entry("hero","player",10,"hero",90), entry("blind","enemy",6,"jumper",80,["jump"]),
		entry("rat","enemy",7,"screen",50)]))
	pass_until("jumper")
	expect(m.enemy_choice() == {"action":"jump","cell":9},
		"An enemy on the left can jump right through its screen towards the party")

func visible_results_and_death() -> void:
	m.start_encounter(fixture([
		entry("hero","player",10,"hero",90), entry("rat","enemy",11,"rat",50)]))
	m.unit_by_id("rat").hp = 5
	m.perform("attack",11,{"factor":1.15,"grade_index":2})
	var results: Array = m.events.filter(func(e): return e.type == "result")
	expect(results.size() == 1, "One damage result is emitted for each affected target")
	var hit: Dictionary = results[0]
	expect(hit.id == "rat" and hit.cell == 11 and hit.pos == 11 and hit.amount == -5,
		"A killed target keeps the impact cell and actual HP loss for floating text")
	expect(is_equal_approx(hit.percent,115.0) and hit.grade_index == 2 and hit.kind == "damage",
		"Damage results preserve the final damage factor and timing grade separately")
	m.start_encounter(fixture([
		entry("hero","player",10,"hero",90), entry("support","player",11,"support",60),
		entry("rat","enemy",12,"rat",50)]))
	m.unit_by_id("support").hp = 70
	m.perform("heal",11,{"factor":1.15,"grade_index":2})
	results = m.events.filter(func(e): return e.type == "result")
	expect(results.size() == 1 and results[0].amount == 5 and results[0].kind == "heal" and is_equal_approx(results[0].percent,115.0),
		"Healing shows actual restored HP while keeping the ability multiplier")
	m.begin_attack(12)
	m.finish_attack({"factor":0.0,"grade_index":2})
	results = m.events.filter(func(e): return e.type == "result" and e.kind == "miss")
	expect(results.size() == 1 and results[0].amount == 0, "A full avoidance emits a zero-damage miss result")

func phased_wave_arrival() -> void:
	var later := entry("rat","enemy",1,"later",30)
	later["round"] = 3
	m.start_encounter(fixture([
		entry("hero","player",10,"hero",90), entry("rat","enemy",11,"front",20),
	], [later], 1))
	expect(m.unit_by_id("later").is_empty() and m.pending_wave_count() == 1,
		"A scheduled reinforcement waits for its authored round even if its entrance is free")
	for i in 4:
		m.end_turn()
	expect(m.round_number == 3 and not m.unit_by_id("later").is_empty(),
		"A later reinforcement enters on its own phase without imposing an enemy count cap")

func movement_point_grants() -> void:
	var setup = fixture([
		entry("hero","player",10,"hero",90,["rush"]), entry("nightmare","enemy",12,"target",50)])
	m.start_encounter(setup)
	var hero: Dictionary = m.unit_by_id("hero")
	hero.ap = 2
	expect(m.begin_attack(12,"rush_strike") and hero.ap == 0 and hero.movement_points == 0,
		"A rush spends AP before the timing outcome and grants no movement early")
	expect(m.finish_attack({"factor":1.0}) and hero.ap == 0 and hero.movement_points == 1 and m.active_id == "hero",
		"A resolved rush grants one movement point before automatic turn completion")
	expect(m.legal_targets("attack").is_empty() and not m.begin_attack(12),
		"A movement point cannot pay for an attack")
	expect(m.legal_targets("step").has(10) and m.perform("step",10) and hero.ap == 0 and hero.movement_points == 0,
		"A free step consumes movement instead of making AP negative")
	expect(m.active_id == "target", "The turn completes when both AP and movement are exhausted")
	m.start_encounter(setup)
	hero = m.unit_by_id("hero")
	m.perform("rush_strike",12,{"factor":1.0})
	expect(hero.ap == 1 and hero.movement_points == 1, "Movement grants never increase ordinary AP")
	m.end_turn()
	expect(hero.movement_points == 0, "Tab/end-turn discards an unused movement point")
	pass_until("hero")
	expect(hero.movement_points == 0 and hero.ap == hero.max_ap, "The next personal turn cannot inherit an old movement grant")
	m.start_encounter(setup)
	hero = m.unit_by_id("hero")
	m.perform("rush_strike",12,{"factor":0.0})
	expect(hero.movement_points == 0, "A fully avoided rush grants no movement point")
	m.start_encounter(setup)
	hero = m.unit_by_id("hero")
	m.perform("rush_strike",12,{"factor":0.0,"failed_ducks":["test"]})
	expect(hero.movement_points == 0, "A failed attack sequence grants no movement point")
	m.start_encounter(setup)
	hero = m.unit_by_id("hero")
	hero.hp = 1
	m.perform("rush_strike",12,{"factor":0.0,"counter":true})
	expect(hero.hp == 0 and hero.movement_points == 0, "A counter-killed attacker receives no movement reward")

func unbounded_wave_queue() -> void:
	var waves: Array = []
	for i in 25:
		waves.append(entry("rat","enemy",19,"reinforcement_%02d" % i,30-i))
	var c = fixture([
		entry("hero","player",18,"hero",90), entry("rat","enemy",19,"front",20),
		entry("support","enemy",20,"blocker",10),
	], waves, 1)
	m.start_encounter(c)
	expect(m.pending_wave_count() == 25, "Authored waves have no arbitrary enemy-count limit")
	m.unit_by_id("front").hp = 1
	expect(m.perform("attack",19,{"factor":1.0}) and not m.unit_by_id("reinforcement_00").is_empty(),
		"A queued enemy enters as soon as its marked cell becomes free")
	expect(m.pending_wave_count() == 24 and m._alive_count("enemy") == 2,
		"Occupied entrance queues the remaining wave instead of deleting it")

func check_no_overlap() -> bool:
	for cell in range(1,m.width+1):
		var occupants := 0
		for u in m.units:
			if u.hp > 0 and cell >= u.pos and cell < u.pos + u.size:
				occupants += 1
		if occupants > 1:
			return false
	return true

func bot_turn() -> void:
	var actor := m.active_unit()
	if actor.is_empty():
		return
	if actor.team == "enemy":
		var choice: Dictionary = m.enemy_choice()
		if choice.action == "attack":
			if m.begin_attack(choice.cell): m.finish_attack({"factor":0.7,"failed_ducks":[]})
		elif choice.action != "end":
			m.perform(choice.action,choice.cell)
		else:
			m.end_turn()
		return
	for action in ["pierce3","pierce2","attack"]:
		var targets: Array = m.legal_targets(action)
		if not targets.is_empty():
			m.begin_attack(targets.back(), action)
			m.finish_attack({"factor":1.0,"failed_ducks":[]})
			return
	for action in ["heal","item0","item1","item2"]:
		var targets: Array = m.legal_targets(action)
		for cell in targets:
			var unit := m.unit_at(cell)
			if unit.hp < unit.max_hp * 0.6:
				if m.begin_support(action,cell): m.finish_support({"factor":1.0})
				return
	var steps: Array = m.legal_targets("step")
	if not steps.is_empty():
		var nearest: Dictionary = {}
		for foe in m.units:
			if foe.hp > 0 and foe.team == "enemy" and (nearest.is_empty() or absi(foe.pos-actor.pos) < absi(nearest.pos-actor.pos)):
				nearest = foe
		if not nearest.is_empty():
			var wanted := signi(int(nearest.pos)-int(actor.pos))
			for cell in steps:
				if signi(cell-int(actor.pos)) == wanted:
					m.perform("step",cell)
					return
	m.end_turn()

func bot_integration_run() -> void:
	for scenario in [0, 1]:
		m.start(scenario)
		var actions := 0
		for turn in 5000:
			if m.outcome != "":
				break
			var pending := m.pending_jump_strike()
			if not pending.is_empty():
				m.finish_jump_strike({"factor":1.0})
			else:
				bot_turn()
			actions += 1
			expect(check_no_overlap(), "Bot never overlaps occupied cells")
			if actions > 2000:
				break
		expect(m.outcome in ["win","loss"], "Bot battle reaches a terminal state without stalling")
		expect(actions < 2000, "Bot battle completes within the safety bound")
		print("FORMATION_BOT: scenario=%d outcome=%s rounds=%d actors=%d" % [scenario,m.outcome,m.round_number,actions])

func _initialize() -> void:
	initiative_and_rounds()
	bidirectional_and_multi_hit()
	movement_combos_and_specialties()
	predicted_intercept_and_leap_strike()
	supports_and_items()
	revised_jump_and_heal_range()
	visible_results_and_death()
	phased_wave_arrival()
	movement_point_grants()
	unbounded_wave_queue()
	bot_integration_run()
	print("FORMATION_RULES: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
