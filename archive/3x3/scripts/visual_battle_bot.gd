extends Node
class_name VisualBattleBot

# The policy observes rendered pixels only. No scene controls, model or timing state.
signal finished(report: Dictionary)
var profile: String = "steady"
var seed_value: int = 1
var rng = RandomNumberGenerator.new()
var started: int
var next_action: float = 0.0
var pending_target: Vector2 = Vector2.ZERO
var target_at: float = 0.0
var pending_tap: int = 0
var tap_at: float = 0.0
var pressed_circle: bool = false
var previous_radius: float = 0.0
var calibrated_bands: Dictionary = {}
var circle_seen: float = 0.0
var last_circle: bool = false
var selected_defense: int = 0
var actions: Array = []
var observations: Array = []
var durations: Array = []
var action_count: int = 0
var stopped: bool = false
var injecting: bool = false
var last_image: Image
var last_capture: int = 0
var last_signature: String = ""
var repeated_signature: int = 0
var last_progress: float = 0.0
var frame_times: Array = []

func _ready() -> void:
	rng.seed = seed_value
	started = Time.get_ticks_usec()
	next_action = 0.4

func now() -> float:
	return (Time.get_ticks_usec() - started) / 1000000.0

func _input(event: InputEvent) -> void:
	if not injecting and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		finish("stopped_by_user")

func key(code: int) -> void:
	injecting = true
	for down in [true, false]:
		var event = InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	injecting = false

func click(point: Vector2) -> void:
	injecting = true
	for down in [true, false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	injecting = false

func pixel(image: Image, x: float, y: float) -> Color:
	return image.get_pixel(clampi(roundi(x * image.get_width() / 1600.0), 0, image.get_width() - 1), clampi(roundi(y * image.get_height() / 900.0), 0, image.get_height() - 1))

func zone(color: Color) -> int:
	if color.g > 0.25 and color.g > color.r * 1.15 and color.g > color.b * 1.12:
		return 2
	if color.r > 0.25 and color.r > color.g * 1.3:
		return 0
	if color.r > 0.3 and color.g > 0.25 and color.g > color.b * 1.3:
		return 1
	return -1

func circle(image: Image, center: Vector2) -> Dictionary:
	var green = 0
	var red = 0
	var yellow = 0
	var bands = {}
	var marker = 0.0
	var strongest = 0
	for radius in range(22, 68):
		var votes = [0, 0, 0]
		var bright = 0
		for ray in range(12):
			var angle = (ray + 0.3) * TAU / 12.0
			var color = pixel(image, center.x + cos(angle) * radius, center.y + sin(angle) * radius)
			if color.r > 0.84 and color.g > 0.72 and color.b > 0.43:
				bright += 1
			var grade = -1 if (color.r > 0.84 and color.g > 0.72 and color.b > 0.43) else zone(color)
			if grade >= 0:
				votes[grade] += 1
		var best = votes.find(votes.max())
		if votes[best] >= 5:
			bands[radius] = best
			if best == 2:
				green += 1
			if best == 0:
				red += 1
			if best == 1:
				yellow += 1
		if bright > strongest:
			strongest = bright
			marker = radius
	var core = pixel(image, center.x + 11, center.y + 10)
	var dark_core = core.r < 0.2 and core.g < 0.2 and core.b < 0.25
	return {"visible": dark_core and red >= 4 and (green >= 1 or yellow >= 2), "radius": marker if strongest >= 5 else 0.0, "bands": bands, "confidence": strongest / 12.0}

func enabled(image: Image, index: int) -> bool:
	var x = 521 + 92 * index
	if index >= 6:
		x = 521 + 78 * (index - 6)
	var y = 725 if index < 6 else 825
	var count = 0
	for dy in range(-10, 11, 4):
		var color = pixel(image, x, y + dy)
		if color.r > 0.3 and color.r > color.g * 1.12:
			count += 1
	return count >= 3

func single_key(image: Image, center: Vector2) -> int:
	# Character height distinguishes the large E from the small word ПРОБЕЛ.
	# Stay inside the dark key disc so its gold rim cannot look like text.
	var top = 20
	var bottom = -20
	for x in range(-8, 9):
		for y in range(-12, 12):
			var color = pixel(image, center.x + x, center.y + y)
			if color.r > 0.65 and color.g > 0.5 and color.b > 0.25:
				top = mini(top, y)
				bottom = maxi(bottom, y)
	return KEY_E if bottom - top >= 13 else KEY_SPACE

func health(image: Image) -> float:
	var filled = 0
	for x in range(212, 496):
		var color = pixel(image, x, 742)
		if color.r > 0.3 and color.r > color.g * 1.8:
			filled += 1
	return filled / 284.0

func active_position(image: Image) -> int:
	var scores = [0, 0, 0]
	for index in range(3):
		var x = [150, 383, 616][index]
		for radius in range(80, 111, 3):
			var score = 0
			for ray in range(32):
				var angle = ray * TAU / 32.0
				var color = pixel(image, x + cos(angle) * radius, 558 + sin(angle) * 13)
				if color.r > 0.65 and color.g > 0.43 and color.b < 0.5:
					score += 1
			scores[index] = maxi(scores[index], score)
	return scores.find(scores.max())

func _process(_delta: float) -> void:
	if stopped:
		return
	frame_times.append(_delta * 1000.0)
	var before = Time.get_ticks_usec()
	var image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	last_image = image
	durations.append((Time.get_ticks_usec() - before) / 1000.0)
	var time = now()
	if time > 180 or action_count >= 200:
		finish("budget_limit")
		return
	if image.get_width() * 9 != image.get_height() * 16:
		finish("unsupported_aspect_ratio")
		return
	# Recognize the end banner by its rendered gold-text extent, not winner state.
	var left = 1230
	var right = 440
	for x in range(440, 1230):
		for y in range(36, 65, 3):
			var color = pixel(image, x, y)
			if color.r > 0.65 and color.g > 0.55 and color.b > 0.3:
				left = mini(left, x)
				right = maxi(right, x)
	if action_count > 0 and right > left and right - left < 260:
		finish("visual_victory" if right - left < 175 else "visual_defeat")
		return
	if pending_target != Vector2.ZERO and time >= target_at:
		click(pending_target)
		pending_target = Vector2.ZERO
	var centers = [Vector2(706, 202), Vector2(894, 202)]
	var left_circle = circle(image, centers[0])
	var right_circle = circle(image, centers[1])
	var duo = left_circle.visible and right_circle.visible
	var center = Vector2(800, 202)
	var sample = circle(image, center)
	var code = single_key(image, center)
	if duo:
		if not last_circle:
			selected_defense = rng.randi_range(0, 1)
		center = centers[selected_defense]
		sample = left_circle if selected_defense == 0 else right_circle
		code = KEY_Q if selected_defense == 0 else KEY_E
	var visible: bool = duo or sample.visible
	if visible:
		if not last_circle or (sample.radius > previous_radius + 12 and sample.radius > 48):
			pressed_circle = false
			pending_tap = 0
			calibrated_bands = {}
			last_progress = time
			circle_seen = time
			observations.append({"event": "circle_seen", "time": time, "duo": duo})
		var wanted = 2 if profile == "precise" else 1
		var radius = int(sample.radius)
		for sample_radius in sample.bands:
			if absf(sample_radius - sample.radius) > 6:
				calibrated_bands[sample_radius] = sample.bands[sample_radius]
		var observed_zone = -1
		var distance = 100
		for sample_radius in calibrated_bands:
			if absi(sample_radius - radius) < distance:
				distance = absi(sample_radius - radius)
				observed_zone = calibrated_bands[sample_radius]
		if not pressed_circle and pending_tap == 0 and sample.radius > 0 and observed_zone >= wanted:
			var delay = rng.randf_range(0.0, 0.015) if profile == "precise" else rng.randf_range(0.025, 0.06)
			if profile == "late":
				delay = rng.randf_range(0.12, 0.22)
			pressed_circle = true
			if profile != "late" or rng.randf() >= 0.15:
				pending_tap = code
				tap_at = time + delay
				observations.append({"event": "visual_trigger", "time": time, "radius": sample.radius, "zone": observed_zone, "key": code, "confidence": sample.confidence, "delay": delay})
		previous_radius = sample.radius
	if pending_tap != 0 and time >= tap_at:
		key(pending_tap)
		observations.append({"event": "key", "time": time, "since_seen": time - circle_seen, "key": pending_tap})
		pending_tap = 0
	last_circle = visible
	if visible or pending_target != Vector2.ZERO or time < next_action:
		return
	if enabled(image, 0):
		var choice = 0
		if action_count % 5 == 1 and enabled(image, 1):
			choice = 1
		elif action_count % 7 == 2 and enabled(image, 2):
			choice = 2
		elif action_count % 9 == 3 and enabled(image, 4):
			choice = 4
		if action_count % 11 == 4 and enabled(image, 5):
			choice = 5
		elif action_count % 13 == 5 and enabled(image, 8):
			choice = 8
		if health(image) < 0.55 and enabled(image, 3):
			choice = 3
		if health(image) < 0.7:
			if enabled(image, 6):
				choice = 6
			elif enabled(image, 7):
				choice = 7
		var signature = str(active_position(image)) + ":" + str(roundi(health(image) * 100))
		for index in range(9):
			signature += "1" if enabled(image, index) else "0"
		if signature == last_signature:
			repeated_signature += 1
		else:
			repeated_signature = 0
			last_progress = time
		last_signature = signature
		if repeated_signature >= 3:
			observations.append({"event": "no_progress_fallback", "time": time, "attempted_key": choice + 1})
			choice = 0
			repeated_signature = 0
		if time - last_progress > 15:
			finish("no_visual_progress")
			return
		key(KEY_1 + choice)
		pending_target = Vector2(1000, 460) if choice < 3 else Vector2(616, 460)
		if choice in [3, 4, 6, 7, 8]:
			pending_target = Vector2([150, 383, 616][active_position(image)], 460)
		if choice == 5:
			var position_index = active_position(image)
			pending_target = Vector2(383 if position_index != 1 else 616, 460)
		target_at = time + 0.055
		next_action = time + 0.5
		action_count += 1
		actions.append({"time": time, "key": choice + 1, "observed_health": health(image)})
	elif time > 15 and actions.is_empty():
		finish("no_enabled_action_detected")

func finish(reason: String) -> void:
	if stopped:
		return
	stopped = true
	var total = 0.0
	for duration in durations:
		total += duration
	var frame_total = 0.0
	for duration in frame_times:
		frame_total += duration
	var report = {"mean_frame_ms": frame_total / max(1, frame_times.size()), "max_frame_ms": frame_times.max() if not frame_times.is_empty() else 0.0, "reason": reason, "seed": seed_value, "profile": profile, "duration": now(), "actions": actions, "observations": observations, "mean_capture_ms": total / max(1, durations.size()), "vision": "rendered viewport pixels; calibrated 1600x900 layout; no model/timer reads"}
	if last_image != null:
		var path = "res://output/test-bot/%s-%d-last.png" % [profile, seed_value]
		last_image.save_png(path)
	finished.emit(report)
