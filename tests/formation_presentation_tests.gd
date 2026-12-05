extends SceneTree

const Model = preload("res://scripts/formation_model.gd")
const Config = preload("res://scripts/formation_encounter.gd")
const Board = preload("res://scripts/formation_board.gd")
var checks := 0
var failures := 0
var board
var clicked: Array[int] = []

func _init() -> void:
	run.call_deferred()

func expect(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func click_at(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event,true)

func fixture() -> void:
	var settings := Config.new()
	settings.starting_units.assign([
		{"unit":load("res://data/units/hero.tres"),"team":"player","pos":10,"id":"hero","initiative":78},
		{"unit":load("res://data/units/rat.tres"),"team":"enemy","pos":9,"id":"left","initiative":40},
		{"unit":load("res://data/units/rat.tres"),"team":"enemy","pos":11,"id":"right","initiative":30},
		{"unit":load("res://data/units/nightmare.tres"),"team":"enemy","pos":16,"id":"large","initiative":20},
	])
	board.model.start_encounter(settings)
	board.reset_presentation()

func run() -> void:
	root.size = Vector2i(1600,900)
	board = Board.new()
	board.position = Vector2(20,160)
	board.size = Vector2(1560,475)
	board.model = Model.new()
	root.add_child(board)
	board.set_process(false)
	board.cell_chosen.connect(func(cell): clicked.append(cell))
	fixture()
	await process_frame
	await camera_and_input()
	await results_and_reset()
	directions()
	await process_frame
	print("FORMATION_PRESENTATION: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func camera_and_input() -> void:
	for cell in range(1,21):
		board.focus_cell(cell,true)
		var point: Vector2 = board.cell_center(cell)
		expect(point.x > 0 and point.x < board.size.x,"All twenty cells can be brought inside the camera")
		click_at(board.position+point)
		expect(not clicked.is_empty() and clicked.back() == cell,"Hit testing selects the focused world cell after panning")
	board.focus_cell(1,true)
	board.pan(-100)
	board._process(.05)
	expect(board.cell_center(1).x > 0,"Pan cannot leave the left field boundary")
	board.focus_cell(20,true)
	board.pan(100)
	board._process(.05)
	expect(board.cell_center(20).x < board.size.x,"Pan cannot leave the right field boundary")
	var count := clicked.size()
	click_at(board.position+Vector2(35,board.size.y-20))
	expect(clicked.size() == count and board.cell_center(1).x > 0,"Overview navigation pans without selecting a combat target")
	board.focus_cell(10,true)
	var camera: float = board.camera_target
	click_at(board.position+Vector2(780,200),MOUSE_BUTTON_WHEEL_DOWN)
	expect(board.camera_target > camera and clicked.size() == count,"Mouse wheel pans without spending a targeting click")
	board._pointer = Vector2(board.size.x-1,200)
	board.targets = [9,11]
	board.action_target = 11
	board.reset_presentation()
	var reset_camera: float = board.camera_target
	board._process(.2)
	expect(is_equal_approx(board.camera_target,reset_camera),"Restart discards the old edge pointer instead of auto-panning")
	expect(board.targets.is_empty() and board.action_target == 0,"Restart discards the old target selection")
	for dimensions in [Vector2(1100,350),Vector2(1920,575)]:
		board.size = dimensions
		for cell in [1,20]:
			board.focus_cell(cell,true)
			click_at(board.position+board.cell_center(cell))
			expect(clicked.back() == cell,"Hit testing survives a changed viewport scale")
	board.size = Vector2(1560,475)
	fixture()
	await process_frame

func result_area(node: Node2D) -> Rect2:
	var bounds: Rect2 = node.visual_rect()
	bounds.position += node.position
	return bounds

func results_and_reset() -> void:
	board.show_result({"id":"hero","cell":10,"amount":-25,"percent":115,"grade_index":2,"kind":"damage"})
	board.show_result({"id":"hero","cell":10,"amount":-16,"percent":80,"grade_index":0,"kind":"damage"})
	board.show_result({"id":"right","cell":11,"amount":18,"percent":100,"kind":"heal"})
	expect(board._result_nodes.size() == 3,"Multi-target and repeated hits each produce a distinct result")
	var first: Node2D = board._result_nodes[0]
	var second: Node2D = board._result_nodes[1]
	var heal: Node2D = board._result_nodes[2]
	expect(first.text == "25" and first.detail == "115%","Damage and percentage come from the supplied model event")
	expect(first.tint.r > first.tint.g and second.tint.g > second.tint.b,"Excellent and poor damage retain red and yellow feedback")
	expect(heal.text == "+18" and heal.tint.g > heal.tint.r,"Healing is signed and green")
	expect(not result_area(first).intersects(result_area(second)),"Repeated results above one target do not overlap")
	var large: Dictionary = board.model.unit_by_id("large")
	board.focus_cell(17,true)
	board.show_result({"id":"large","cell":16,"amount":-45,"percent":175,"kind":"damage"})
	var large_popup: Node2D = board._result_nodes.back()
	var expected_x: float = board.cell_center(16).x+(float(large.size)-1)*board._pitch()*.5
	expect(is_equal_approx(large_popup.position.x,expected_x),"A multi-cell creature receives its result over its center")
	board.reset_presentation()
	large.pos = 19
	board.focus_cell(20,true)
	board.show_result({"id":"large","cell":19,"amount":-145,"percent":175,"kind":"damage"})
	large_popup = board._result_nodes.back()
	expect(result_area(large_popup).end.x <= board.size.x,"A large creature at the right boundary keeps its full damage popup on screen")
	expect(is_equal_approx(large_popup.position.x,board.cell_center(19).x+(float(large.size)-1)*board._pitch()*.5),
		"The right-boundary creature popup is still centered above its occupied cells")
	board.reset_presentation()
	board.focus_cell(1,true)
	board.show_result({"cell":1,"amount":0,"percent":0,"grade_index":2,"kind":"miss"})
	var miss: Node2D = board._result_nodes.back()
	expect(result_area(miss).position.x >= 0,"A long result at the left edge stays readable")
	board.focus_cell(20,true)
	board.show_result({"cell":20,"amount":0,"percent":0,"grade_index":2,"kind":"miss"})
	miss = board._result_nodes.back()
	expect(result_area(miss).end.x <= board.size.x,"A long result at the right edge stays readable")
	board.reset_presentation()
	var dead: Dictionary = board.model.unit_by_id("right")
	var death_cell: int = dead.pos
	board.model._hit(dead,9999)
	board.show_result({"id":"right","cell":death_cell,"amount":-48,"percent":100,"kind":"damage"})
	expect(board._fallen.size() == 1 and board._result_nodes.size() == 1,"Death retains both the departing figure and its numeric result")
	board.focus_cell(20,true)
	board._process(.01)
	var death_popup: Node2D = board._result_nodes.back()
	expect(int(death_popup.get_meta("cell")) == death_cell,"Death result keeps its original world cell through camera movement")
	await create_timer(1.8).timeout
	await process_frame
	board._process(1.8)
	expect(board._fallen.is_empty() and board._result_nodes.is_empty(),"Death and result effects finish and release their nodes")
	board.show_result({"cell":1,"amount":-10,"percent":100,"kind":"damage"})
	board.reset_presentation()
	await process_frame
	expect(board._result_nodes.is_empty() and board._fallen.is_empty(),"Reset removes every pending visual effect")

func directions() -> void:
	fixture()
	var hero: Dictionary = board.model.unit_by_id("hero")
	expect(board._facing(hero) == -1,"Fixture naturally faces the nearer left threat")
	board.action_target = 11
	board.show_windup("hero","attack")
	expect(board._presentation_facing(hero) == 1,"Attack windup faces the selected right target when surrounded")
	board.action_target = 9
	board.show_windup("hero","attack")
	expect(board._presentation_facing(hero) == -1,"Attack windup faces the selected left target")
	board.animated = {"id":"hero","type":"jump","from":10,"to":13}
	expect(board._presentation_facing(hero) == 1,"Jump travels facing its right landing")
	hero.pos = 13
	board.animated = {"id":"hero","type":"attack","from":13,"to":12}
	expect(board._presentation_facing(hero) == -1,"Post-jump attack can turn toward a left target")
	board.animated = {"id":"hero","type":"jump","from":13,"to":10}
	expect(board._presentation_facing(hero) == -1,"Jump travels facing its left landing")
	board.animated = {"id":"hero","type":"attack","from":10,"to":11}
	expect(board._presentation_facing(hero) == 1,"Post-jump attack can turn toward a right target")
	board.reset_presentation()
