extends "res://output/art/nameless/stride-pilot-2026-12-12-v2/roll.gd"

func pose(travel: float, count: int) -> float:
	var error := super.pose(travel,count)
	# Привязка новой ширины плеч к принятому движению рук.
	limbs[0].upper.position.x = -7.0 if side==0 else -8.0
	for limb in limbs:
		limb.upper.rotation *= 0.87
	limbs[1].upper.position.x = 8.5 if side==0 else 7.5
	head.rotation = -spine.rotation
	hair.rotation = 0.0
	bones.position.x = -17 if side==0 else 17
	return error
