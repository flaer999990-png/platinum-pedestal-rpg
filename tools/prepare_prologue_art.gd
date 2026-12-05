extends SceneTree

const SOURCE := "res://output/art/prologue-camp-2026-12-05-v1/"
const TARGET := "res://assets/prologue/camp/"
# Coordinates refer to the deliberately spaced generated sheet, not a sprite grid.
const REGIONS := {
	"tent-torn-a": Rect2(0, 0, 0.5, 0.44),
	"tent-torn-b": Rect2(0.5, 0, 0.5, 0.44),
	"adventurer": Rect2(0, 0.44, 0.5, 0.25),
	"sleeping-bag": Rect2(0.5, 0.44, 0.5, 0.25),
	"backpack": Rect2(0, 0.69, 0.27, 0.31),
	"diary": Rect2(0.29, 0.69, 0.21, 0.31),
	"waking-bed": Rect2(0.5, 0.69, 0.5, 0.31),
}

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TARGET))
	var sheet := Image.load_from_file(SOURCE + "camp-props-original.png")
	var cave := Image.load_from_file(SOURCE + "cave-original.png")
	if sheet == null or cave == null:
		push_error("Missing prologue master images.")
		quit(1)
		return
	var manifest := {"source_size": [sheet.get_width(), sheet.get_height()], "exports": {}, "alpha_policy": "Deterministic cutout export: alpha >= 0.5 becomes 1, all other alpha becomes 0; RGB unchanged, no resizing."}
	for id: String in REGIONS:
		var region: Rect2 = REGIONS[id]
		var rect := Rect2i(int(region.position.x * sheet.get_width()), int(region.position.y * sheet.get_height()), int(region.size.x * sheet.get_width()), int(region.size.y * sheet.get_height()))
		var piece := sheet.get_region(rect)
		# The generator leaves faint alpha across empty gutters. Export a binary
		# cutout mask before measuring bounds; keep the untouched master above.
		for y in piece.get_height():
			for x in piece.get_width():
				var color := piece.get_pixel(x, y)
				color.a = 1.0 if color.a >= 0.5 else 0.0
				piece.set_pixel(x, y, color)
		var used := piece.get_used_rect()
		if used.size.x == 0:
			push_error("Empty prologue sprite: " + id)
			quit(1)
			return
		var trimmed := piece.get_region(used)
		var semi := 0
		for y in trimmed.get_height():
			for x in trimmed.get_width():
				var alpha := trimmed.get_pixel(x, y).a
				if alpha > 0.0 and alpha < 1.0:
					semi += 1
		var error := trimmed.save_png(TARGET + id + "-v1.png")
		if error != OK:
			quit(1)
			return
		manifest.exports[id] = {"size": [trimmed.get_width(), trimmed.get_height()], "source_rect": [rect.position.x + used.position.x, rect.position.y + used.position.y, used.size.x, used.size.y], "partial_alpha_pixels": semi}
	cave.save_png(TARGET + "cave-v1.png")
	var file := FileAccess.open(SOURCE + "export-manifest.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest, "\t") + "\n")
	print(JSON.stringify(manifest))
	quit()

