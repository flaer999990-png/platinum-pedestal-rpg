extends SceneTree

const Model = preload("res://scripts/formation_model.gd")
const Config = preload("res://scripts/formation_encounter.gd")
const Hero = preload("res://data/units/hero.tres")
const Rat = preload("res://data/units/rat.tres")
const Blind = preload("res://data/units/blind.tres")
const Tank = preload("res://data/units/nightmare.tres")
var checks := 0
var failures := 0

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func unit(stats: Resource, team: String, cell: int, id: String, initiative: int = 50, abilities: Array = []) -> Dictionary:
	return {"unit":stats,"team":team,"pos":cell,"id":id,"initiative":initiative,"abilities":abilities}

func fixture(entries: Array):
	var config := Config.new()
	config.starting_units.assign(entries)
	var model = Model.new()
	model.start_encounter(config)
	return model

func _initialize() -> void:
	for direction in [-1,1]:
		var blocked = fixture([
			unit(Blind,"enemy",10,"enemy",90),
			unit(Rat,"enemy",10+direction,"screen",60),
			unit(Hero,"player",10+direction*2,"hero")])
		var ap: int = blocked.active_unit().ap
		expect(blocked.legal_targets("attack").is_empty(),"An enemy cannot strike through its own frontline")
		expect(not blocked.begin_attack(10+direction*2) and blocked.active_unit().ap == ap,
			"A blocked attack never spends AP")
		expect(blocked.enemy_choice().action == "end","A screened melee mob waits instead of attacking through its ally")

		var gap = fixture([unit(Rat,"enemy",10,"enemy",90),unit(Hero,"player",10+direction*2,"hero")])
		expect(gap.legal_targets("attack").is_empty(),"An empty cell is outside ordinary melee reach")
		var choice: Dictionary = gap.enemy_choice()
		expect(choice.action == "step" and choice.cell == 10+direction,"A melee mob approaches the target")
		expect(gap.perform(choice.action,choice.cell),"The approach uses an ordinary legal step")
		expect(gap.legal_targets("attack").has(10+direction*2),"The enemy can attack after reaching contact")

		var front = fixture([
			unit(Blind,"enemy",10,"enemy",90),
			unit(Hero,"player",10+direction,"front"),
			unit(Hero,"player",10+direction*2,"rear",40)])
		expect(front.legal_targets("attack") == [10+direction],"Only the immediately adjacent character can be selected")
		expect(not front.begin_attack(10+direction*2),"The rear character cannot be selected through a defender")
		var rear_hp: int = front.unit_by_id("rear").hp
		expect(front.perform("attack",10+direction,{"factor":1.0}),"An adjacent ordinary attack resolves")
		expect(front.unit_by_id("rear").hp == rear_hp,"An old attack_width stat does not grant hidden penetration")
		expect(front.legal_targets("pierce2").is_empty() and front.legal_targets("pierce3").is_empty(),
			"Enemy piercing attacks require an explicitly assigned ability")

		var special = fixture([
			unit(Blind,"enemy",10,"enemy",90,["pierce2"]),
			unit(Hero,"player",10+direction,"front"),
			unit(Hero,"player",10+direction*2,"rear",40)])
		expect(special.legal_targets("pierce2").has(10+direction),"An authored piercing ability is available explicitly")
		expect(special.enemy_choice().action == "pierce2","Enemy AI uses the explicitly assigned piercing action")
		expect(special.perform("pierce2",10+direction,{"factor":1.0}),"The special piercing attack resolves")
		expect(special.unit_by_id("rear").hp < special.unit_by_id("rear").max_hp,
			"Only a special piercing action can damage the protected rear character")
		var screened_special = fixture([
			unit(Blind,"enemy",10,"enemy",90,["pierce2"]),
			unit(Rat,"enemy",10+direction,"screen",60),
			unit(Hero,"player",10+direction*2,"hero")])
		expect(screened_special.legal_targets("pierce2").is_empty(),
			"Piercing an opposing formation does not grant shooting through the enemy's own ally")

	var large = fixture([
		unit(Tank,"enemy",10,"tank",90),
		unit(Hero,"player",9,"left"),
		unit(Hero,"player",12,"right",40)])
	expect(large.legal_targets("attack") == [9,12],"Melee contact is measured at both edges of a large creature")
	var player = fixture([
		unit(Hero,"player",10,"hero",90),
		unit(Hero,"player",11,"ally",60),
		unit(Rat,"enemy",12,"enemy")])
	expect(player.legal_targets("attack").has(12) and player.duck_allies(12).size() == 1,
		"The player's established attack and ducking rules remain available")
	print("ENEMY_CONTACT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
