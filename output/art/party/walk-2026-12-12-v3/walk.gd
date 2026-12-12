extends "res://output/art/party/walk-2026-12-12-v2/walk.gd"

# Ось X направлена назад в общей системе обоих скелетов.
const LEAN := -0.126
const HEAD_OFFSET := -5.0

func build(index: int, layers: Dictionary) -> void:
	# У капюшона и плеча общий край без запаса. Сохраняем рисунок стойки
	# одним слоем до шва рукава, не растягиваем его отдельными костями.
	var patch := Rect2i(0,0,34,28)
	for key in ["hood","shoulder"]:
		layers.torso.blend_rect(layers[key],patch,Vector2i.ZERO)
		layers[key].fill(Color(0,0,0,0))
	layers.arm_near.fill_rect(Rect2i(0,0,34,25),Color(0,0,0,0))
	# Край шеи за подбородком уходит под голову на две строки.
	for y in [13,14]:
		layers.torso.blit_rect(layers.torso,Rect2i(14,15,7,1),Vector2i(14,y))
	super.build(index,layers)

func pose(travel: float, count: int) -> float:
	var error := super.pose(travel,count)
	var steps := clampf(travel/STEP,0.0,count)
	var a := PI*steps
	var power := smoothstep(0.0,0.75,minf(steps,count-steps))
	var weight := sin(a-0.12)*power
	var old_tilt := spine.rotation
	# Наклон от таза. Отклонение шага мало по сравнению с основным углом.
	var lean := LEAN*power + 0.011*weight + 0.007*power*sin(2*a-0.8)
	spine.rotation = lean
	spine.position = Vector2(0,-8).rotated(lean)
	var shirt: Sprite2D = spine.get_node("Shirt")
	shirt.scale.x=1.0-0.063*chest_turn
	# Поперечные ряды ткани остаются на одной высоте. Продольная ось
	# следует наклону позвоночника. Это сохраняет ступени у воротника.
	for item in [shirt,journal]:
		item.rotation=-lean
		item.skew=lean
		var turn := 0.48 if item==shirt else 0.72
		item.position=Vector2(0,-41)+Vector2(-16*item.scale.x-turn*chest_turn,0).rotated(-lean)
	# Исходная траектория v1 с постоянным смещением вместе с торсом.
	# У головы нет добавочного маха или выдвижения при переносе веса.
	var base := smoothstep(0.0,0.85,minf(steps,count-steps))*(0.024+0.013*cos(a))
	var aim := Vector2(0,-8)+Vector2(0,-27).rotated(base)
	aim.x += HEAD_OFFSET*power
	head.position=(aim-spine.position).rotated(-lean)
	head.rotation=-lean
	hair.rotation=0
	for i in 2:
		var arm: Bone2D=limbs[i].upper
		arm.rotation+=old_tilt-lean
		arm.position.y+=arm.position.x*(old_tilt-lean)*0.7
	return error
