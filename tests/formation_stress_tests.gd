extends SceneTree

const Model = preload("res://scripts/formation_model.gd")
const Config = preload("res://scripts/formation_encounter.gd")
const ACTIONS := ["attack","pierce2","pierce3","heal","buff","swap","item0","item1","item2","step","jump","leap_strike","rush_strike","guard"]
var checks := 0
var failures := 0
var actions_total := 0
var games := 0
var wins := 0
var losses := 0
var capped := 0

func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		if failures < 20:
			push_error(label)

func entry(kind: String, team: String, pos: int, id: String, initiative: int, abilities: Array = []) -> Dictionary:
	return {"unit":load("res://data/units/%s.tres" % kind),"team":team,"pos":pos,"id":id,"initiative":initiative,"abilities":abilities}

func fixture(placements: Array, wave: Array = [], round_at := 3):
	var setup = Config.new()
	setup.starting_units.assign(placements)
	setup.reinforcement_units.assign(wave)
	setup.wave_turn = round_at
	return setup

func _initialize() -> void:
	var seed_base := 1
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed-base="):
			seed_base = argument.trim_prefix("--seed-base=").to_int()
	terminal_state_regression()
	final_counter_and_pending_regression()
	jump_target_death_regression()
	support_and_wave_regression()
	for seed_value in range(seed_base,seed_base+160):
		fuzz_game(seed_value)
	print("FORMATION_STRESS: seed_base=%d games=%d actions=%d wins=%d losses=%d capped=%d checks=%d failures=%d" % [seed_base,games,actions_total,wins,losses,capped,checks,failures])
	quit(1 if failures else 0)

func terminal_state_regression() -> void:
	var model = Model.new()
	model.start_encounter(fixture([
		entry("hero","player",5,"jumper",90,["jump"]),
		entry("support","player",4,"support",80,["guard"]), entry("rat","enemy",6,"last",50)]))
	model.perform("jump",7)
	model.end_turn()
	model.unit_by_id("last").hp = 1
	model.perform("attack",6,{"factor":1.0,"failed_ducks":[]})
	expect(model.outcome == "win" and model.active_id.is_empty(), "Last-enemy death settles the outcome immediately")
	expect(model.unit_by_id("jumper").jump == 0, "A battle outcome clears an allied prepared jump")
	expect(model._pending_target == 0 and model._pending_action.is_empty() and model.pending_jump_strike().is_empty(), "No pending action remains after the outcome")
	for action in ACTIONS:
		expect(model.legal_targets(action).is_empty(), "A completed fight offers no actions: " + action)

func final_counter_and_pending_regression() -> void:
	var model = Model.new()
	model.start_encounter(fixture([
		entry("blind","enemy",10,"enemy",90,["jump"]), entry("hero","player",11,"hero",80)]))
	model.unit_by_id("enemy").hp = 1
	model.begin_attack(11)
	var actor := str(model.active_id)
	model.end_turn()
	expect(model.active_id == actor and model._pending_target == 11, "A pending timing cannot be skipped by ending the turn")
	expect(model.legal_targets("step").is_empty(), "No second action can start during a pending timing")
	model.finish_attack({"factor":0.0,"counter":true,"grade_index":2})
	expect(model.outcome == "win" and model._pending_target == 0 and model._pending_action.is_empty(), "A counter that kills the final enemy settles victory and clears timing state")
	expect(model.unit_by_id("hero").hp == model.unit_by_id("hero").max_hp, "Perfect avoidance prevents all incoming damage before the final counter")
	model.start_encounter(fixture([
		entry("hero","player",10,"hero",90,["rush"]), entry("rat","enemy",12,"rat",50)],
		[entry("rat","enemy",20,"wave",20)],3))
	var hero: Dictionary = model.unit_by_id("hero")
	hero.hp = 1
	model.perform("rush_strike",12,{"factor":0.0,"counter":true,"grade_index":2})
	expect(model.outcome == "loss" and hero.movement_points == 0, "A final hero killed by a counter cannot keep a movement reward")
	expect(model.pending_jump_strike().is_empty() and model._pending_target == 0 and model._pending_action.is_empty(), "Defeat leaves no action waiting for timing")
	expect(model.pending_wave_count() == 0 and model.wave_notice.is_empty(), "Defeat cancels arrivals that no longer belong to an active battle")

func jump_target_death_regression() -> void:
	var model = Model.new()
	model.start_encounter(fixture([
		entry("hero","player",10,"jumper",90,["jump","leap_strike"]),
		entry("support","player",14,"killer",80), entry("rat","enemy",11,"screen",60),
		entry("blind","enemy",13,"target",50)]))
	model.perform("leap_strike",12)
	model.unit_by_id("target").hp = 1
	model.perform("attack",13,{"factor":1.0})
	model.end_turn()
	model.end_turn()
	expect(model.active_id == "jumper" and model.unit_by_id("jumper").pos == 12, "A surviving jumper can land after its declared strike target died")
	expect(model.pending_jump_strike().is_empty() and model.unit_by_id("jumper").leap_target.is_empty(), "A dead leap target cancels the follow-up without leaving a pending strike")

func support_and_wave_regression() -> void:
	var model = Model.new()
	model.start_encounter(fixture([
		entry("hero","player",10,"hero",90), entry("support","player",9,"left",80),
		entry("illyria","player",11,"right",70), entry("rat","enemy",12,"enemy",50)]))
	model.unit_by_id("left").hp = 40
	model.unit_by_id("right").hp = 40
	expect(model.perform("heal",9,{"factor":1.0}) and model.unit_by_id("left").hp == 62, "Healing reaches the immediate ally on the left")
	expect(model.perform("heal",11,{"factor":1.0}) and model.unit_by_id("right").hp == 62, "Healing reaches the immediate ally on the right")
	var queue: Array = []
	for index in 30:
		var wave := entry("rat","enemy",1,"queue_%02d" % index,40-index)
		wave["round"] = 2 if index < 15 else 3
		queue.append(wave)
	model.start_encounter(fixture([
		entry("hero","player",2,"hero",90), entry("rat","enemy",1,"front",50)],queue,2))
	model.end_turn()
	model.end_turn()
	model.unit_by_id("front").hp = 1
	model.perform("attack",1,{"factor":1.0})
	expect(model.pending_wave_count() == 29 and model._alive_count("enemy") == 1, "A 30-enemy queue admits only the first ready enemy into one freed cell")
	expect(model.active_id == "hero" and model._acted.has("queue_00"), "An arriving enemy cannot act in the arrival round")
	var arriving: Dictionary = model.unit_by_id("queue_00")
	arriving.hp = 1
	model.perform("attack",1,{"factor":1.0})
	expect(model.pending_wave_count() == 28 and model._acted.has("queue_01"), "Consecutive kills admit consecutive ready enemies without giving a repeat turn")

func fuzz_game(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 239017
	var model = Model.new()
	if seed_value % 3 < 2:
		model.start(seed_value % 2, seed_value % 4 != 0)
	else:
		var wave: Array = []
		for i in rng.randi_range(0,8):
			var unit := entry("rat" if i % 2 == 0 else "blind","enemy",1 if i % 2 == 0 else 20,"wave_%d" % i,rng.randi_range(20,90),["jump"] if i % 2 else [])
			unit["round"] = rng.randi_range(2,5)
			wave.append(unit)
		model.start_encounter(fixture([
			entry("hero","player",9,"hero",rng.randi_range(60,90),["rush","jump","leap_strike"]),
			entry("support","player",10,"support",rng.randi_range(50,85),["guard"]),
			entry("illyria","player",12,"illyria",rng.randi_range(40,80)),
			entry("blind","enemy",8,"left",rng.randi_range(40,90),["jump"]),
			entry("rat","enemy",13,"right",rng.randi_range(30,80))],wave,2))
	var step_count := 0
	var known_turns: Dictionary = {}
	var last_turn := ""
	for i in 1500:
		check_invariants(model, seed_value, i)
		if model.outcome != "":
			break
		var turn_key := "%d:%s" % [model.round_number,model.active_id]
		if turn_key != last_turn:
			expect(not known_turns.has(turn_key), "A personal turn repeated at seed %d: %s" % [seed_value,turn_key])
			known_turns[turn_key] = true
			last_turn = turn_key
		var pending: Dictionary = model.pending_jump_strike()
		if not pending.is_empty():
			model.finish_jump_strike(random_effect(model,rng,int(pending.cell)))
		else:
			var actor: Dictionary = model.active_unit()
			var candidates: Array[Dictionary] = []
			for action in ACTIONS:
				for target in model.legal_targets(action):
					candidates.append({"action":action,"cell":int(target)})
			if candidates.is_empty() or rng.randf() < 0.06:
				model.end_turn()
			else:
				var attacks := candidates.filter(func(choice): return model.is_attack_action(choice.action))
				if not attacks.is_empty() and rng.randf() < 0.68:
					candidates = attacks
				var choice: Dictionary = candidates[rng.randi_range(0,candidates.size()-1)]
				var effect := random_effect(model,rng,choice.cell)
				var succeeded: bool = model.perform(choice.action,choice.cell,effect)
				expect(succeeded, "A published legal action failed at seed %d step %d: %s" % [seed_value,i,choice.action])
		step_count += 1
		actions_total += 1
		# UI consumes events every action; do the same so long runs stay bounded.
		model.events.clear()
	games += 1
	if model.outcome == "win": wins += 1
	elif model.outcome == "loss": losses += 1
	else: capped += 1
	check_invariants(model,seed_value,step_count)

func random_effect(model, rng: RandomNumberGenerator, cell: int) -> Dictionary:
	var grade := rng.randi_range(0,2)
	var actor: Dictionary = model.active_unit()
	var counter: bool = actor.get("team","") == "enemy" and rng.randf() < 0.14
	var failed: Array[String] = []
	if actor.get("team","") == "player" and rng.randf() < 0.08:
		for ally in model.duck_allies(cell):
			if rng.randf() < 0.5:
				failed.append(str(ally.id))
	return {"factor":0.0 if counter else [0.8,1.0,1.15][grade],"counter":counter,"grade_index":grade,"failed_ducks":failed}

func check_invariants(model, seed_value: int, step_index: int) -> void:
	var prefix := "seed %d step %d: " % [seed_value,step_index]
	var occupied: Dictionary = {}
	var ids: Dictionary = {}
	for unit in model.units:
		expect(not ids.has(unit.id),prefix+"duplicate living identity")
		ids[unit.id] = true
		expect(unit.hp > 0 and unit.hp <= unit.max_hp,prefix+"living HP bounds")
		expect(unit.ap >= 0 and unit.ap <= unit.max_ap,prefix+"AP bounds")
		expect(unit.movement_points >= 0,prefix+"negative movement points")
		for cell in range(int(unit.pos),int(unit.pos)+int(unit.size)):
			expect(cell >= 1 and cell <= model.width and not occupied.has(cell),prefix+"overlap or out-of-board placement")
			occupied[cell] = true
		expect(unit.jump == 0 or (unit.jump >= 1 and unit.jump+unit.size-1 <= model.width),prefix+"jump destination outside the board")
	if model.outcome.is_empty():
		var actor: Dictionary = model.active_unit()
		expect(not actor.is_empty() and actor.hp > 0,prefix+"missing living active actor")
		expect(not model._acted.has(model.active_id),prefix+"already-acted actor repeated its turn")
	else:
		expect(model.active_id.is_empty() and model._pending_target == 0 and model._pending_action.is_empty() and model.pending_jump_strike().is_empty(),prefix+"pending action after battle end")
		for unit in model.units:
			expect(unit.jump == 0 and unit.guard == 0 and unit.movement_points == 0,prefix+"stance or movement survived battle end")
	var queued_ids: Dictionary = {}
	for arrival in model.pending_wave_entries():
		expect(not ids.has(arrival.id) and not queued_ids.has(arrival.id),prefix+"duplicate queued/live identity")
		queued_ids[arrival.id] = true
