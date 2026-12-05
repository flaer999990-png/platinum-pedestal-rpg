extends SceneTree

var app
var checks := 0
var failures := 0
var profile := 1
var injected := 0
var completed_games := 0

func _init() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func click_at(point: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event,true)

func click(control: Control) -> void:
	click_at(control.get_global_rect().get_center())

func press(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)

func inject_timing() -> void:
	if app == null or not is_instance_valid(app):
		return
	var panel = app.timing.panel
	if not panel.accepting or panel.consumed:
		return
	# These are explicit timing boundary conditions, not measurements of human skill.
	var key: Key = KEY_SPACE
	var elapsed: float = [0.1,0.46,0.57][profile]
	if panel.kind == "duck":
		key = KEY_E
		elapsed = [0.1,0.35,0.54][profile]
	elif panel.kind == "defense":
		key = KEY_Q
		elapsed = [0.1,0.4,0.53][profile]
	panel.started_at = Time.get_ticks_usec()-int(elapsed*1000000.0)
	press(key)
	injected += 1

func settle() -> void:
	var deadline := Time.get_ticks_msec()+30000
	while app.busy and Time.get_ticks_msec()<deadline:
		await process_frame
	expect(not app.busy,"Battle sequence releases controls within its time budget")

func choose(action: String, cell: int) -> void:
	click(app.buttons[action])
	app.board.focus_cell(cell,true)
	click_at(app.board.get_global_transform()*app.board.cell_center(cell))
	await settle()

func strategy(mobile: bool) -> Dictionary:
	var model = app.model
	var actor: Dictionary = model.active_unit()
	if actor.get("jump",0) > 0 or actor.get("guard",0) > 0:
		return {"action":"end","cell":0}
	if actor.hp < actor.max_hp*.38:
		for action in ["item0","item1","heal"]:
			var available: Array = model.legal_targets(action)
			if available.has(actor.pos):
				return {"action":action,"cell":actor.pos}
	if mobile and model.round_number == 1 and actor.id == "hero":
		var leaps: Array = model.legal_targets("leap_strike")
		if not leaps.is_empty():
			return {"action":"leap_strike","cell":leaps[0]}
	if model.has_ability(actor,"guard"):
		for foe in model.units:
			if foe.team != actor.team and foe.jump > 0 and model.legal_targets("guard").has(foe.jump):
				return {"action":"guard","cell":foe.jump}
	var best := {}
	var best_score := -1.0
	for action in ["attack","pierce2","pierce3","rush_strike"]:
		for cell in model.legal_targets(action):
			var hits: Dictionary = model._attack_profile(actor,cell,action,1.0)
			var score := 0.0
			for id in hits:
				score += minf(float(hits[id]),float(model.unit_by_id(id).hp))
			score /= maxf(1.0,float(model.action_cost(action)))
			if score > best_score:
				best_score = score
				best = {"action":action,"cell":cell}
	if not best.is_empty():
		return best
	var nearest := {}
	var distance := 9999
	for foe in model.units:
		if foe.team != actor.team:
			var gap := absi(int(foe.pos)-int(actor.pos))
			if gap < distance:
				distance = gap
				nearest = foe
	for cell in model.legal_targets("step"):
		if not nearest.is_empty() and signi(int(cell)-int(actor.pos)) == signi(int(nearest.pos)-int(actor.pos)):
			return {"action":"step","cell":cell}
	return {"action":"end","cell":0}

func check_invariants() -> bool:
	var seen := {}
	for unit in app.model.units:
		if unit.hp <= 0 or unit.hp > unit.max_hp or unit.ap < 0 or int(unit.get("movement_points",0)) < 0:
			return false
		for cell in range(int(unit.pos),int(unit.pos+unit.size)):
			if cell < 1 or cell > app.model.width or seen.has(cell):
				return false
			seen[cell] = true
	return true

func run() -> void:
	root.size = Vector2i(1600,900)
	change_scene_to_file("res://scenes/formation_battle.tscn")
	await scene_changed
	await process_frame
	app = current_scene
	Engine.time_scale = 8.0
	process_frame.connect(inject_timing)
	for scenario in [0,1]:
		for timing_profile in [0,1,2]:
			profile = timing_profile
			app._choose()
			app.get_node("%EnemyIntercepts").button_pressed = true
			click(app.get_node("%StartDefense") if scenario == 0 else app.get_node("%StartBreakthrough"))
			await settle()
			var actions := 0
			while app.model.outcome.is_empty() and actions < 450:
				expect(app._player_ready(),"Autoplay returns to an actionable player or a terminal state")
				if not app._player_ready():
					break
				var choice := strategy(profile == 2)
				var before := str(app.model.active_id)+str(app.model.round_number)+str(app.model.units)
				if choice.action == "end":
					press(KEY_TAB)
					await settle()
				else:
					await choose(choice.action,choice.cell)
				actions += 1
				expect(check_invariants(),"UI action preserves health, AP, positions and occupancy")
				var after := str(app.model.active_id)+str(app.model.round_number)+str(app.model.units)
				expect(before != after or not app.model.outcome.is_empty(),"A UI command causes a real state transition")
			expect(app.model.outcome in ["win","loss"],"Every full UI battle reaches a terminal state")
			expect(app.model._pending_target == 0 and app.model.pending_jump_strike().is_empty(),
				"The terminal state retains no unfinished action")
			expect(not app.busy and not app.timing.visible,"The terminal state releases input")
			expect(not app.journal.is_empty(),"The completed fight retains its action history")
			var history: String = app.get_node("%Log").text
			click(app.get_node("%LogToggle"))
			click(app.get_node("%LogToggle"))
			expect(app.get_node("%Log").text == history,"Journal retains the whole fight after toggling")
			print("FORMATION_PLAYTHROUGH: scenario=%d profile=%d result=%s rounds=%d actions=%d" % [scenario,profile,app.model.outcome,app.model.round_number,actions])
			completed_games += 1
	process_frame.disconnect(inject_timing)
	Engine.time_scale = 1.0
	print("FORMATION_PLAYTHROUGHS: %d games, %d checks, %d failures, %d injected timing conditions" % [completed_games,checks,failures,injected])
	quit(1 if failures else 0)
