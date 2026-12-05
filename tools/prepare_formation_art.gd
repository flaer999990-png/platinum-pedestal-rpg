extends SceneTree

# Only trim transparent margins. Source RGB and alpha remain untouched.
const SOURCE := "res://output/art/pixel-cast-2026-12-04-v1/"
const OUTPUT := "res://assets/battle/pixel/"
const FILES := {"hero":"nameless", "illyria":"illyria-approved", "blind":"blind", "rat":"giant-rat", "nightmare":"cave-nightmare"}

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	for id in FILES:
		var source := Image.load_from_file(SOURCE + str(FILES[id]) + ".png")
		assert(source != null and not source.is_empty(), "Missing pixel master: " + str(id))
		var used := Rect2i()
		var found := false
		for y in source.get_height():
			for x in source.get_width():
				if source.get_pixel(x,y).a >= 0.5:
					if not found:
						used = Rect2i(x,y,1,1)
						found = true
					else:
						used = used.expand(Vector2i(x,y))
		assert(found, "Empty pixel master: " + str(id))
		used = used.grow(2).intersection(Rect2i(Vector2i.ZERO,source.get_size()))
		var trimmed := source.get_region(used)
		assert(trimmed.save_png(OUTPUT + str(id) + ".png") == OK)
		print("FORMATION_ART %s %s source_region=%s" % [id,trimmed.get_size(),used])
	quit()
