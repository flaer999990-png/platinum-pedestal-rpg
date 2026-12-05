extends SceneTree

# Mechanical extraction only. Original generated pixels and alpha are preserved.
func _init() -> void:
	extract("res://assets/battle/source/fighters-original.png", 3, 2, "sprites", ["hero", "illyria", "support", "rat", "blind", "nightmare"], [Rect2i(30, 8, 425, 500), Rect2i(540, 0, 410, 510), Rect2i(1060, 25, 470, 485), Rect2i(0, 600, 512, 420), Rect2i(515, 550, 400, 465), Rect2i(920, 520, 616, 500)])
	extract("res://assets/battle/source/icons-original.png", 3, 3, "icons", ["attack", "pierce2", "pierce3", "heal", "buff", "move", "potion", "bandage", "tonic"])
	extract("res://assets/battle/source/portraits-original.png", 2, 1, "portraits", ["hero", "support"])
	quit()

func extract(path: String, columns: int, rows: int, folder: String, ids: Array, regions: Array = []) -> void:
	var image = Image.load_from_file(path)
	assert(image != null and not image.is_empty(), "Missing asset kit: " + path)
	var output = "res://assets/battle/" + folder
	DirAccess.make_dir_recursive_absolute(output)
	for index in range(ids.size()):
		var left = floori(float(index % columns) * image.get_width() / columns)
		var right = floori(float(index % columns + 1) * image.get_width() / columns)
		var top = floori(float(index / columns) * image.get_height() / rows)
		var bottom = floori(float(index / columns + 1) * image.get_height() / rows)
		var region = regions[index] if not regions.is_empty() else Rect2i(left, top, right - left, bottom - top)
		var cell = image.get_region(region)
		var used = visible_bounds(cell)
		assert(used.has_area(), "Empty asset cell: " + ids[index])
		var trimmed = cell.get_region(used)
		assert(trimmed.save_png(output + "/" + ids[index] + ".png") == OK)
		print("EXTRACTED %s: %s, alpha=%s" % [ids[index], trimmed.get_size(), trimmed.detect_alpha()])

func visible_bounds(image: Image) -> Rect2i:
	# Ignore invisible generator specks when measuring, without altering any pixel.
	var bounds = Rect2i()
	var found = false
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			if image.get_pixel(x, y).a >= 0.5:
				if not found:
					bounds = Rect2i(x, y, 1, 1)
					found = true
				else:
					bounds = bounds.expand(Vector2i(x, y))
	return bounds.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
