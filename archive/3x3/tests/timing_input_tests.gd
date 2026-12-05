extends SceneTree

var panel
var results: Array = []
var checks: int = 0
var failures: int = 0

func _init() -> void:
	call_deferred("run")

func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)

func key(code: int, pressed: bool = true, echo: bool = false) -> void:
	var event = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func set_clock(seconds: float) -> void:
	panel.started_at = Time.get_ticks_usec() - int((panel.PREPARE_TIME + seconds) * 1000000.0)
	panel._process(0.0)

func run() -> void:
	panel = load("res://scenes/timing_panel.tscn").instantiate()
	root.add_child(panel)
	panel.completed.connect(func(result): results.append(result))
	await process_frame
	panel.begin("attack", "attack")
	await process_frame
	set_clock(0.10)
	key(KEY_SPACE)
	expect(results.size() == 1 and results[0].grade == 0, "first early press gives poor")
	set_clock(0.57)
	key(KEY_SPACE)
	expect(results.size() == 1, "repeat cannot replace first result")
	panel.begin("attack", "held")
	await process_frame
	set_clock(0.57)
	key(KEY_SPACE, true, true)
	expect(results.size() == 1 and panel.running, "key echo ignored in next check")
	key(KEY_SPACE, false)
	await process_frame
	set_clock(0.57)
	key(KEY_SPACE)
	expect(results.size() == 2 and results[1].grade == 2, "release then new press accepted in next check")
	key(KEY_SPACE, false)
	panel.begin("defense", "defense")
	await process_frame
	set_clock(0.51)
	key(KEY_Q)
	key(KEY_Q, false)
	key(KEY_E)
	expect(results.size() == 3 and results[2].kind == "parry" and results[2].grade == 2, "first defense chooses parry, second key cannot change to dodge")
	key(KEY_E, false)
	panel.begin("defense", "defense")
	await process_frame
	set_clock(0.58)
	key(KEY_E)
	expect(results.size() == 4 and results[3].kind == "dodge" and results[3].grade == 2, "dodge input evaluated on its own narrower window")
	key(KEY_E, false)
	panel.begin("duck", "duck")
	await process_frame
	set_clock(0.4)
	key(KEY_SPACE)
	key(KEY_SPACE, false)
	expect(results.size() == 4 and panel.running, "unrelated key does not consume duck check")
	key(KEY_E)
	key(KEY_E, false)
	expect(results.size() == 5 and results[4].grade == 1, "one shared E input resolves duck")
	panel.begin("attack", "timeout")
	await process_frame
	set_clock(0.61)
	await process_frame
	await process_frame
	expect(results.size() == 6 and results[5].grade == 0 and results[5].kind == "", "no press resolves timeout as poor exactly once")
	panel.begin("attack", "before window")
	await process_frame
	set_clock(-0.2)
	key(KEY_SPACE)
	key(KEY_SPACE, false)
	expect(results.size() == 7 and results[6].grade == 0, "press during preparation is outside timing window and poor")
	for check_kind in panel.ZONES:
		var radii = panel.zone_radii(check_kind)
		expect(radii[0] > radii[1] and radii[1] > radii[2] and radii[2] > radii[3], check_kind + " fixed radial bands ordered outer red to inner green")
		expect(is_equal_approx(radii[1], panel.radius_at(panel.ZONES[check_kind][0])), check_kind + " good boundary matches elapsed time")
		expect(is_equal_approx(radii[2], panel.radius_at(panel.ZONES[check_kind][1])), check_kind + " excellent boundary matches elapsed time")
		var seconds = [panel.ZONES[check_kind][0] * 0.5, (panel.ZONES[check_kind][0] + panel.ZONES[check_kind][1]) * 0.5, (panel.ZONES[check_kind][1] + 0.6) * 0.5]
		for grade in range(3):
			var radius = panel.radius_at(seconds[grade])
			expect(radius <= radii[grade] and radius > radii[grade + 1] and CombatModel.timing_grade(check_kind, seconds[grade]) == grade, check_kind + " displayed band agrees with actual input grade " + str(grade))
	panel.kind = "defense"
	var centers = panel.circle_centers(660)
	expect(centers.size() == 2, "defense has exactly two circles")
	expect(is_equal_approx(centers[0].x + centers[1].x, 660), "defense circles symmetric around screen center")
	expect(centers[0].distance_to(centers[1]) > panel.OUTER_RADIUS * 2 + 20, "defense circles do not overlap")
	panel.kind = "attack"
	expect(panel.circle_centers(660).size() == 1, "attack and support have one circle")
	expect(is_equal_approx(panel.circle_centers(660)[0].x, 330), "single circle is centered")
	var parry = panel.zone_radii("parry")
	var dodge = panel.zone_radii("dodge")
	expect(is_equal_approx((parry[2] - parry[3]) / (dodge[2] - dodge[3]), 3.0), "excellent parry radial band three times dodge, matching 0.12 versus 0.04 seconds")
	var user_path = ProjectSettings.globalize_path("user://")
	expect(user_path.begins_with("D:"), "engine user data redirected to project drive")
	print("USER_DATA_PATH: " + user_path)
	print("TIMING_INPUT_TESTS: %d checks, %d failures" % [checks, failures])
	panel.queue_free()
	quit(0 if failures == 0 else 1)
