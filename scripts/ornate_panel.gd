extends PanelContainer

func _ready() -> void:
	resized.connect(queue_redraw)

func _draw() -> void:
	var gold = Color("a4773f")
	var bright = Color("dcaf68")
	for corner in [Vector2(5, 5), Vector2(size.x - 5, 5), Vector2(5, size.y - 5), size - Vector2(5, 5)]:
		var direction = Vector2(1 if corner.x < size.x * 0.5 else -1, 1 if corner.y < size.y * 0.5 else -1)
		draw_line(corner, corner + Vector2(22 * direction.x, 0), bright, 2)
		draw_line(corner, corner + Vector2(0, 22 * direction.y), bright, 2)
		var center = corner + direction * 5
		draw_colored_polygon(PackedVector2Array([center + Vector2(0, -4), center + Vector2(4, 0), center + Vector2(0, 4), center + Vector2(-4, 0)]), gold)
	for y in [2.0, size.y - 2]:
		var center = Vector2(size.x * 0.5, y)
		draw_polyline(PackedVector2Array([center + Vector2(-9, 0), center + Vector2(0, -7), center + Vector2(9, 0), center + Vector2(0, 7), center + Vector2(-9, 0)]), gold, 1.5, true)
