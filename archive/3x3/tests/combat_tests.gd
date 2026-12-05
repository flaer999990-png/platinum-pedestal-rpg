extends SceneTree

var checks: int = 0
var failures: int = 0

func _init() -> void:
	test_queue()
	test_cost_and_duck()
	test_spread_and_death()
	test_defense()
	test_items_and_support()
	test_timings()
	test_resources()
	test_complete_fights()
	test_individual_ducks()
	print("COMBAT_TESTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)

func definition(id: String, size: int = 1, damage: int = 11, hp: int = 1000, width: int = 1, ap: int = 3) -> UnitDefinition:
	var data = UnitDefinition.new()
	data.id = id
	data.display_name = id
	data.size = size
	data.damage = damage
	data.health = hp
	data.attack_width = width
	data.actions = ap
	return data

func battle(enemy_size: int = 1, enemy_width: int = 1) -> CombatModel:
	var model = CombatModel.new()
	var enemies = [definition("enemy", enemy_size, 11, 1000, enemy_width)]
	if enemy_size < 3:
		enemies.append(definition("rear"))
	model.setup([definition("A"), definition("B"), definition("C")], enemies)
	return model

func test_queue() -> void:
	var model = battle()
	var a = model.teams[0][0]
	var b = model.teams[0][1]
	var c = model.teams[0][2]
	expect(model.begin_action("move", b), "adjacent swap accepted")
	model.resolve_action()
	expect(model.active == a and a.ap == 2, "swap preserves actor and remaining AP")
	expect(model.teams[0] == [b, a, c], "swap changes formation")
	model.finish_turn()
	expect(model.active == b, "unacted queue recomputed from new front")
	model.begin_action("move", a)
	model.resolve_action()
	model.finish_turn()
	expect(model.active == c and a.done, "already finished unit cannot repeat after swap")
	model.finish_turn()
	expect(model.side == 1, "side changes after three unique personal turns")
	while model.side == 1:
		model.finish_turn()
	expect(model.active == a and a.ap == 3 and not a.done and model.round_number == 2, "new player phase resets AP and position order")
	a.ap = 1
	model.begin_action("move", b)
	model.resolve_action()
	expect(model.active == b and a.done, "last AP swap completes before auto advance")
	model.finish_turn()
	expect(model.active == c, "finished moved unit excluded from queue")

func test_cost_and_duck() -> void:
	var model = battle()
	var a = model.active
	var enemy = model.teams[1][0]
	expect(not model.begin_action("attack", model.teams[1][1]) and a.ap == 3, "rear target rejected without AP cost")
	expect(not model.begin_action("move", model.teams[0][2]) and a.ap == 3, "non-adjacent swap rejected without AP cost")
	model.action_data("attack")
	expect(a.ap == 3, "selecting action data never costs AP")
	model.finish_turn()
	var b = model.active
	var old_hp = a.hp
	var enemy_hp = enemy.hp
	model.begin_action("attack", enemy)
	expect(b.ap == 2, "AP charged at valid target before timing")
	expect(not model.resolve_duck(0), "poor duck cancels attack")
	expect(b.ap == 2 and enemy.hp == enemy_hp and a.hp == old_hp - 6, "cancel keeps AP cost, friendly 50% rounded up, enemy unharmed")
	expect(model.pending.is_empty() and model.active == b, "cancel exits timing chain and preserves turn with AP")
	model.finish_turn()
	var c = model.active
	var a_hp = a.hp
	var b_hp = b.hp
	c.ap = 1
	model.begin_action("attack", enemy)
	model.resolve_duck(0)
	expect(a.hp == a_hp - 3 and b.hp == b_hp - 6, "third-slot duck failure uses 25% front and 50% second")
	expect(model.side == 1 and c.done, "failed attack on final AP auto ends actor only after resolution")
	model = battle()
	model.finish_turn()
	enemy = model.teams[1][0]
	model.begin_action("attack", enemy)
	model.resolve_duck(2)
	model.resolve_action(0)
	expect(enemy.hp == 990, "excellent duck adds 10 percentage points to poor attack")

func test_spread_and_death() -> void:
	var model = battle(2)
	var large = model.teams[1][0]
	var rear = model.teams[1][1]
	var hits = model.spread(model.teams[1], 3, 10.1)
	model.apply_hits(hits)
	expect(large.hp == 984, "large damage summed before final ceil: 10.1 * 1.5 = 15.15 -> 16")
	expect(rear.hp == 997, "rear behind large uses position 3: 2.525 -> 3")
	model = battle(3)
	large = model.teams[1][0]
	model.apply_hits(model.spread(model.teams[1], 3, 100))
	expect(large.hp == 825, "three-slot creature takes 175% across full width")
	model = battle(2)
	large = model.teams[1][0]
	rear = model.teams[1][1]
	large.hp = 1
	model.apply_hits(model.spread(model.teams[1], 3, 4))
	expect(model.position(rear) == 0 and rear.hp == 999, "snapshot damage precedes death compaction, no extra hit")
	expect(model.target_error("attack", rear).is_empty(), "rear becomes legal front after death")
	model.apply_hits({rear: 9999})
	expect(model.winner == 0, "last enemy death records victory")
	model = battle(3)
	for index in range(3):
		model.finish_turn()
	large = model.active
	for index in range(3):
		model.resolve_enemy("parry", 2)
	expect(large.done and model.side == 0 and model.round_number == 2, "large occupies three slots but has one personal turn with three actions")

func to_enemy_turn(model: CombatModel) -> void:
	for index in range(3):
		model.finish_turn()

func test_defense() -> void:
	for defense in ["parry", "dodge", ""]:
		for grade in range(3):
			var model = battle(3, 3)
			to_enemy_turn(model)
			var heroes = model.teams[0].duplicate()
			var enemy = model.active
			var factor = 1.0
			if defense == "parry":
				factor = [1.0, 0.7, 0.5][grade]
			elif defense == "dodge":
				factor = [1.0, 0.5, 0.0][grade]
			model.resolve_enemy(defense, grade)
			for slot in range(3):
				expect(heroes[slot].hp == 1000 - ceili(11 * CombatModel.WEIGHTS[slot] * factor), "common defense coefficient and final ceil %s/%d/slot%d" % [defense, grade, slot])
				expect(heroes[slot].ap == 3, "defense and counter cost no hero AP")
			var counter = defense == "dodge" and grade == 2
			expect(enemy.hp == (973 if counter else 1000), "all three targets counter attacker using 75% own base, individual rounding")
	var model = battle(3, 3)
	to_enemy_turn(model)
	model.active.hp = 1
	model.resolve_enemy("dodge", 2)
	expect(model.winner == 0 and model.active == null, "counter kill ends battle without stale attacker")
	model = battle(1, 1)
	var front = model.teams[0][0]
	var next = model.teams[0][1]
	front.hp = 1
	to_enemy_turn(model)
	model.resolve_enemy("", 0)
	expect(model.position(next) == 0 and next.hp == 1000, "enemy hit death compacts without redirecting already resolved damage")

func test_items_and_support() -> void:
	var model = battle()
	var a = model.active
	var b = model.teams[0][1]
	var c = model.teams[0][2]
	a.hp = 900
	b.hp = 900
	c.hp = 900
	expect(not model.begin_action("item0", c) and a.ap == 3, "item cannot jump from slot 1 to 3")
	expect(not model.begin_action("item0", model.teams[1][0]), "item cannot target enemy")
	model.begin_action("item0", b)
	model.resolve_action()
	expect(b.hp == 930 and a.ap == 2 and a.items[0] == "", "item immediate effect, cost, own slot consumed without timing")
	expect(not model.begin_action("item0", b) and a.ap == 2, "empty consumed slot rejected without cost")
	model.begin_action("heal", c)
	model.resolve_action(2)
	expect(c.hp == 926, "support crosses formation and excellent heal rounds up")
	model.begin_action("buff", c)
	model.resolve_action(2)
	expect(is_equal_approx(c.buff, 0.345) and c.buff_turns == 3, "excellent support scales both strength and duration")
	expect(model.active == b, "support final AP completes then advances")
	for target in [a, b, c]:
		expect(model.target_error("item1", target).is_empty(), "middle-position items can reach every teammate")
	model.begin_action("buff", c)
	model.resolve_action(0)
	expect(is_equal_approx(c.buff, 0.24) and c.buff_turns == 2, "poor rebuff replaces previous strength and duration")
	model.finish_turn()
	expect(not model.target_error("item1", a).is_empty(), "item cannot jump from slot 3 to 1")
	model.finish_turn()
	expect(c.buff_turns == 1, "buff duration consumes one completed personal turn")

func test_timings() -> void:
	var windows = {"attack": [0.4, 0.54], "duck": [0.25, 0.5], "parry": [0.3, 0.48], "dodge": [0.46, 0.56]}
	for kind in windows:
		var a = windows[kind][0]
		var b = windows[kind][1]
		expect(CombatModel.timing_grade(kind, -0.01) == 0, kind + " early -> poor")
		expect(CombatModel.timing_grade(kind, a - 0.00001) == 0, kind + " poor upper boundary")
		expect(CombatModel.timing_grade(kind, a) == 1, kind + " good lower boundary")
		expect(CombatModel.timing_grade(kind, b - 0.00001) == 1, kind + " good upper boundary")
		expect(CombatModel.timing_grade(kind, b) == 2, kind + " excellent lower boundary")
		expect(CombatModel.timing_grade(kind, 0.59999) == 2, kind + " excellent upper boundary")
		expect(CombatModel.timing_grade(kind, 0.6) == 0, kind + " outside window -> poor")

func test_resources() -> void:
	var ids = {}
	for id in ["hero", "illyria", "support", "rat", "blind", "nightmare", "colossus"]:
		var unit = load("res://data/units/%s.tres" % id)
		expect(unit is UnitDefinition and unit.id == id and not ids.has(id), "valid unique unit resource " + id)
		ids[id] = true
		expect(unit.health > 0 and unit.damage > 0 and unit.size >= 1 and unit.size <= 3 and unit.attack_width <= 3 and unit.actions > 0, "unit ranges " + id)
	for id in ["patrol", "large", "boss"]:
		var encounter = load("res://data/encounters/%s.tres" % id)
		var size = 0
		for unit in encounter.enemies:
			size += unit.size
		expect(size == 3, "encounter occupies exactly three slots " + id)

func test_complete_fights() -> void:
	for id in ["patrol", "large", "boss"]:
		var heroes = [load("res://data/units/hero.tres"), load("res://data/units/illyria.tres"), load("res://data/units/support.tres")]
		var encounter = load("res://data/encounters/%s.tres" % id)
		var model = CombatModel.new()
		model.setup(heroes, encounter.enemies)
		var steps = 0
		while model.winner == -1 and steps < 500:
			steps += 1
			if model.side == 0:
				model.begin_action("attack", model.teams[1][0])
				if model.position(model.active) > 0:
					model.resolve_duck(1)
				model.resolve_action(1)
			else:
				model.resolve_enemy("parry", 1)
		expect(model.winner != -1 and model.pending.is_empty(), "full encounter terminates: " + id)
		print("SIMULATION %s: winner=%d rounds=%d actions=%d" % [id, model.winner, model.round_number, steps])

func test_individual_ducks() -> void:
	for grades in [[0, 1], [1, 0], [0, 0], [1, 1], [2, 1], [2, 2], [0, 2], [2, 0]]:
		var model = battle()
		var front = model.teams[0][0]
		var second = model.teams[0][1]
		var enemy = model.teams[1][0]
		model.finish_turn()
		model.finish_turn()
		var actor = model.active
		model.begin_action("attack", enemy)
		var targets = model.duck_targets()
		expect(targets == [second, front], "individual duck order follows projectile from rear")
		var completed = model.resolve_individual_ducks(grades)
		expect(second.hp == 1000 - (6 if grades[0] == 0 else 0), "only failed second ally takes 50 percent")
		expect(front.hp == 1000 - (3 if grades[1] == 0 else 0), "only failed front ally takes 25 percent")
		expect(actor.ap == 2, "individual sequence costs AP once")
		if grades.has(0):
			expect(not completed and model.pending.is_empty() and enemy.hp == 1000, "any failed duck aborts enemy damage after all results")
		else:
			expect(completed and is_equal_approx(model.pending.bonus, 0.1 if grades == [2, 2] else 0.0), "single excellent bonus only when both excellent")
			model.resolve_action(1)
	var model = battle()
	model.teams[0][0].hp = 1
	model.teams[0][1].hp = 1
	model.finish_turn()
	model.finish_turn()
	var actor = model.active
	model.begin_action("attack", model.teams[1][0])
	model.resolve_individual_ducks([0, 0])
	expect(model.teams[0].size() == 1 and model.position(actor) == 0, "failed allies die and compact after both checks")
	expect(model.active == actor and actor.ap == 2, "surviving rear actor continues without repeated AP")
