extends Node2D

const FADED_ALPHA := 0.32
const FADE_RATE := 3.8

@export var far_motion := 0.20
@export var middle_motion := 0.55
@export var ground_motion := 1.00
@export var near_motion := 1.15

@onready var far: Node2D = $Far
@onready var middle: Node2D = $Middle
@onready var ground: Node2D = $Ground
@onready var near: Node2D = $Near

var _foreground: Dictionary = {}
var _source_images: Dictionary = {}
var _frame_bounds: Dictionary = {}

func _ready() -> void:
	for child in near.get_children():
		var fragment := child as Sprite2D
		if fragment == null or fragment.texture == null:
			continue
		var image := fragment.texture.get_image()
		if image == null or image.is_empty():
			continue
		var alpha := BitMap.new()
		alpha.create_from_image_alpha(image, 0.5)
		var bounds := image.get_used_rect()
		var polygons := alpha.opaque_to_polygons(bounds, 1.0)
		_foreground[fragment] = {"bounds": Rect2(bounds), "polygons": polygons}

func sync_camera(camera: Camera2D) -> void:
	var left := camera.position.x - camera.get_viewport_rect().size.x * 0.5
	# Subtract the camera motion from these world positions to get screen motion.
	far.position.x = (1.0 - far_motion) * left
	middle.position.x = (1.0 - middle_motion) * left
	ground.position.x = (1.0 - ground_motion) * left
	near.position.x = (1.0 - near_motion) * left

func fade_overlaps(camera: Camera2D, hero: Sprite2D, points: Node2D, delta: float) -> void:
	var viewport := camera.get_viewport_rect().size
	var view := Rect2(camera.global_position - viewport * 0.5, viewport)
	var targets: Array[Rect2] = []
	add_visible_bounds(targets, hero, view)
	for point in points.get_children():
		if not point.is_visible_in_tree():
			continue
		var sprite := point.get_node_or_null("Sprite") as Sprite2D
		if point.has_meta("visual_target"):
			sprite = point.get_meta("visual_target") as Sprite2D
		add_visible_bounds(targets, sprite, view)
	for fragment: Sprite2D in _foreground:
		var shape: Dictionary = _foreground[fragment]
		var alpha := FADED_ALPHA if overlaps(fragment, shape, targets) else 1.0
		fragment.self_modulate.a = move_toward(fragment.self_modulate.a, alpha, FADE_RATE * delta)

func add_visible_bounds(targets: Array[Rect2], sprite: Sprite2D, viewport: Rect2) -> void:
	if sprite == null or sprite.texture == null or not sprite.is_visible_in_tree():
		return
	var sprite_rect := sprite.get_rect()
	if not viewport.intersects(sprite.global_transform * sprite_rect):
		return
	var source := sprite.texture
	var frame := Rect2i(Vector2i.ZERO, Vector2i(source.get_size()))
	if source is AtlasTexture:
		frame = Rect2i(source.region)
		source = source.atlas
	if source == null:
		return
	var key := "%d:%s" % [source.get_instance_id(), frame]
	if not _frame_bounds.has(key):
		if not _source_images.has(source):
			_source_images[source] = source.get_image()
		var image: Image = _source_images[source]
		if image == null or image.is_empty():
			return
		_frame_bounds[key] = image.get_region(frame).get_used_rect()
	var bounds: Rect2i = _frame_bounds[key]
	if not bounds.has_area():
		return
	if sprite.flip_h:
		bounds.position.x = frame.size.x - bounds.end.x
	if sprite.flip_v:
		bounds.position.y = frame.size.y - bounds.end.y
	var target := sprite.global_transform * Rect2(sprite_rect.position + Vector2(bounds.position), Vector2(bounds.size))
	target = target.intersection(viewport)
	if target.has_area():
		targets.append(target)

func overlaps(fragment: Sprite2D, shape: Dictionary, targets: Array[Rect2]) -> bool:
	var inverse := fragment.global_transform.affine_inverse()
	var offset := fragment.get_rect().position
	for target in targets:
		var rect := inverse * target
		rect.position -= offset
		if not rect.intersects(shape.bounds):
			continue
		var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])
		for polygon: PackedVector2Array in shape.polygons:
			if not Geometry2D.intersect_polygons(polygon, corners).is_empty():
				return true
	return false
