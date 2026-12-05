extends SceneTree
func _init() -> void:
	var driver = load("res://scripts/visual_battle_bot.gd").new()
	var image = Image.load_from_file("res://output/test-bot/late-1103-last.png")
	if image == null or image.is_empty():
		print("VISION_CALIBRATION: fixture unavailable")
		quit(1)
		return
	var position = driver.active_position(image)
	print("VISION_CALIBRATION: visible active position index=%d expected=0, health=%.3f" % [position, driver.health(image)])
	driver.free()
	quit(0 if position == 0 else 1)
