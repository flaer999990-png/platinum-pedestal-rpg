extends RefCounted

# Masters are kept in output/art; these exports only trim transparent margins.
const SPRITES := {
	"hero":preload("res://assets/battle/pixel/hero.png"),
	"illyria":preload("res://assets/battle/pixel/illyria.png"),
	"support":preload("res://assets/battle/pixel/support.png"),
	"rat":preload("res://assets/battle/pixel/rat.png"),
	"blind":preload("res://assets/battle/pixel/blind.png"),
	"nightmare":preload("res://assets/battle/pixel/nightmare.png"),
	"colossus":preload("res://assets/battle/pixel/nightmare.png"),
}
const FACING := {"hero":1,"illyria":-1,"support":1,"rat":1,"blind":-1,"nightmare":-1,"colossus":-1}
const HEIGHT := {"hero":238.0,"illyria":248.0,"support":236.0,"rat":105.0,"blind":218.0,"nightmare":245.0,"colossus":290.0}

static func sprite(id: String) -> Texture2D:
	return SPRITES.get(id)
