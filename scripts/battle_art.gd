extends RefCounted
class_name BattleArt

const SPRITES = {
	"hero": preload("res://assets/battle/sprites/hero.png"),
	"illyria": preload("res://assets/battle/sprites/illyria.png"),
	"support": preload("res://assets/battle/sprites/support.png"),
	"rat": preload("res://assets/battle/sprites/rat.png"),
	"blind": preload("res://assets/battle/sprites/blind.png"),
	"nightmare": preload("res://assets/battle/sprites/nightmare.png"),
	"colossus": preload("res://assets/battle/sprites/nightmare.png"),
}
const PORTRAITS = {
	"hero": preload("res://assets/battle/portraits/hero.png"),
	"illyria": preload("res://assets/battle/illyria-portrait.png"),
	"support": preload("res://assets/battle/portraits/support.png"),
}
const ICONS = {
	"attack": preload("res://assets/battle/icons/attack.png"),
	"pierce2": preload("res://assets/battle/icons/pierce2.png"),
	"pierce3": preload("res://assets/battle/icons/pierce3.png"),
	"heal": preload("res://assets/battle/icons/heal.png"),
	"buff": preload("res://assets/battle/icons/buff.png"),
	"move": preload("res://assets/battle/icons/move.png"),
	"potion": preload("res://assets/battle/icons/potion.png"),
	"bandage": preload("res://assets/battle/icons/bandage.png"),
	"tonic": preload("res://assets/battle/icons/tonic.png"),
}

static func portrait(id: String) -> Texture2D:
	var texture: Texture2D = PORTRAITS.get(id, SPRITES.get(id))
	var atlas = AtlasTexture.new()
	atlas.atlas = texture
	var dimensions = texture.get_size()
	if id == "illyria":
		atlas.region = Rect2(dimensions.x * 0.30, 0, dimensions.x * 0.67, dimensions.y * 0.58)
	elif PORTRAITS.has(id):
		atlas.region = Rect2(dimensions.x * 0.12, 0, dimensions.x * 0.75, dimensions.y * 0.65)
	else:
		atlas.region = Rect2(Vector2.ZERO, dimensions)
	return atlas
