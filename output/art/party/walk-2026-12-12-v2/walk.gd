extends "res://output/art/party/walk-2026-12-12-v1/walk.gd"

# Оси в пространстве исходного скелета. Вперёд соответствует отрицательному X.
# Таз поворачивается в проекции пояса. Суставы ног сохраняют опору из v1.
var shoulder_shift := 0.0
var belt_shift := 0.0
var chest_turn := 0.0

func build(index: int, layers: Dictionary) -> void:
	# Перекрыть кромки под пряжкой и воротником при независимом повороте.
	var shirt: Image = layers.torso
	var belt: Image = layers.belt
	for y in range(40,44):
		shirt.blit_rect(shirt,Rect2i(10,38,17,1),Vector2i(10,y))
	for y in [39,45]:
		belt.blit_rect(belt,Rect2i(11,40 if y==39 else 44,15,1),Vector2i(11,y))
	super.build(index,layers)

func pose(travel: float, count: int) -> float:
	var error := super.pose(travel,count)
	var steps := clampf(travel/STEP,0.0,count)
	var power := smoothstep(0.0,0.75,minf(steps,count-steps))
	var a := PI*steps
	# При касании дальней пятки ближнее плечо впереди. Плечи чуть отстают
	# от поворота пояса, боковой перенос приходится на середину опоры.
	var hips_turn := cos(a+0.07)*power
	chest_turn = cos(a-0.18)*power
	var weight := sin(a-0.12)*power
	belt_shift = 1.15*hips_turn
	var belt: Sprite2D = hips.get_node("Belt")
	belt.rotation = -0.045*weight
	belt.position = Vector2(belt_shift,-7.0)-Vector2(16,42).rotated(belt.rotation)
	gear.position.x = belt_shift
	gear.rotation += belt.rotation
	front.position.x = -3+0.55*belt_shift
	back.position.x = 5+0.55*belt_shift
	# Разворот груди меняет ширину видимой части рубахи между плечами.
	var tilt := power*(0.039+0.016*sin(2*a-0.8))+0.044*weight
	spine.rotation = tilt
	spine.position.x = -0.47*chest_turn
	var shirt: Sprite2D = spine.get_node("Shirt")
	shirt.scale.x = 1.0-0.075*chest_turn
	shirt.position.x = -16*shirt.scale.x-0.5*chest_turn
	journal.position.x = -16-0.93*chest_turn
	hood.position.x = 5-0.84*chest_turn
	# Лицо держит взгляд по ходу движения, шея компенсирует наклон.
	head.position.x = 0.34*chest_turn+0.52*weight
	head.rotation = -tilt
	hair.rotation = 0.0
	shoulder_shift = -1.65*chest_turn
	var cap: Sprite2D = spine.get_node("Shoulder")
	cap.position = Vector2(-16+shoulder_shift,-41-0.75*weight)
	for i in 2:
		var sign_side := 1.0 if i==1 else -1.0
		var upper: Bone2D = limbs[i].upper
		var elbow: Bone2D = limbs[i].elbow
		var hand: Bone2D = limbs[i].wrist
		upper.position = Vector2(upper.position.x,-17.0)+Vector2(shoulder_shift,-0.75*weight)*sign_side
		# Рука идёт навстречу противоположной ноге. Сгиб увеличивается
		# при выносе кисти, после смены направления локоть раскрывается.
		var swing := sign_side*cos(a-0.22)
		var reach := sign_side*cos(a-0.48)
		upper.rotation = lerpf(upper.rotation,deg_to_rad(-9.0+12.0*swing)-tilt*0.55,power)
		elbow.rotation = lerpf(elbow.rotation,deg_to_rad(17.0+11.5*reach+1.8*sin(2*a-0.55)),power)
		hand.rotation = power*deg_to_rad(-4.5-6.0*sign_side*cos(a-0.85))
	return error
