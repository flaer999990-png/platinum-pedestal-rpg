extends Node2D
# Локальная сетка привязана к подошвам. Два независимых ракурса.
const SCALE := 235.0/104.0
const ART := preload("res://scripts/formation_art.gd")
const STEP := 34.0 * float(ART.HEIGHT.illyria) / 235.0
const RUN_CYCLE := 84.0 * float(ART.HEIGHT.illyria) / 104.0
const HEIGHT := 102
var bones := Skeleton2D.new()
var hips: Bone2D
var spine: Bone2D
var head: Bone2D
var hood: Bone2D
var hair: Bone2D
var front: Bone2D
var back: Bone2D
var gear: Bone2D
var journal: Sprite2D
var limbs := []
var side := 0
var joints := {}
var contacts := []
var active := []
var meshes := {}

func bone(parent: Node2D, id: String, at: Vector2, length_px := 5.0) -> Bone2D:
	var part := Bone2D.new()
	part.name = id
	part.position = at
	part.set_autocalculate_length_and_angle(false)
	part.length = length_px
	part.bone_angle = PI/2.0
	part.rest = part.transform
	parent.add_child(part)
	joints[id] = part
	return part

func layer(image: Image, parent: Bone2D, id: String, z: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = id
	sprite.texture = ImageTexture.create_from_image(image)
	sprite.centered = false
	sprite.z_index = z
	sprite.position = parent.to_local(bones.to_global(Vector2.ZERO))
	parent.add_child(sprite)
	return sprite

func build(index: int, layers: Dictionary) -> void:
	side = index
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bones.name = "Skeleton2D"
	add_child(bones)
	hips = bone(bones,"Hips",Vector2(16,49))
	spine = bone(hips,"Spine",Vector2(0,-8))
	head = bone(spine,"Head",Vector2(0,-27))
	hair = bone(head,"Hair",Vector2(0,-8))
	hood = bone(spine,"Hood",Vector2(5,-23))
	front = bone(hips,"Front",Vector2(-3,-6))
	back = bone(hips,"Back",Vector2(5,-6))
	gear = bone(hips,"Gear",Vector2(0,-7))
	layer(layers.head,head,"Face",6)
	layer(layers.hair,hair,"HairArt",7)
	layer(layers.hood,hood,"HoodArt",5)
	layer(layers.torso,spine,"Shirt",4)
	layer(layers.front,front,"Hem",3)
	layer(layers.back,back,"Hem",2)
	layer(layers.belt,hips,"Belt",6)
	layer(layers.gear,gear,"GearArt",7)
	layer(layers.shoulder,spine,"Shoulder",9)
	journal = layer(layers.diary,spine,"Diary",8)
	for i in 2:
		var near := i==1
		var tag := "Near" if near else "Far"
		var label := "near" if near else "far"
		var leg := bone(hips,"Thigh"+tag,Vector2(-4,0),24)
		var knee := bone(leg,"Knee"+tag,Vector2(0,24),23)
		var ankle := bone(knee,"Boot"+tag,Vector2(0,23),6)
		var other := side if near else 1-side
		var sx := 24 if other==0 else 23
		var upper := bone(spine,"Shoulder"+tag,Vector2(sx-16,-17),14)
		var elbow := bone(upper,"Elbow"+tag,Vector2(1,14),14)
		var wrist := bone(elbow,"Hand"+tag,Vector2(-1,14),8)
		skin(layers["leg_"+label],"Leg"+tag,[leg,knee,ankle],73,96,1 if near else -1)
		skin(layers["arm_"+label],"Arm"+tag,[upper,elbow,wrist],38,52,8 if near else -2)
		if not near: meshes.ArmFar.modulate=Color(0.82,0.82,0.84)
		limbs.append({"hip":leg,"knee":knee,"ankle":ankle,"upper":upper,"elbow":elbow,"wrist":wrist})
	bones.position = Vector2(-16,-102)
	bones.scale.x = 1.0 if side==0 else -1.0
	if side==1: bones.position.x = 16
	pose(0.0,12)

func skin(tex: Image, id: String, chain: Array, middle: int, end: int, z: int) -> void:
	# Сплошная поверхность на всю руку или ногу. Сгиб распределён между соседними костями.
	var mesh := Polygon2D.new()
	mesh.name = id
	mesh.texture = ImageTexture.create_from_image(tex)
	mesh.z_index = z
	meshes[id] = mesh
	bones.add_child(mesh)
	mesh.skeleton = NodePath("..")
	var pts := PackedVector2Array()
	var faces: Array[PackedInt32Array] = []
	var weights := [PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
	var area := tex.get_used_rect()
	for y in range(area.position.y,area.end.y+1):
		var mid := smoothstep(middle-5.0,middle+4.0,y)
		var tip := smoothstep(end-5.0,float(end),y)
		var j := pts.size()
		for x in [area.position.x,area.end.x]:
			pts.append(Vector2(x,y))
			weights[0].append(1.0-mid)
			weights[1].append(mid-tip)
			weights[2].append(tip)
		if y<area.end.y: faces.append(PackedInt32Array([j,j+1,j+3,j+2]))
	mesh.polygon = pts
	mesh.uv = pts
	mesh.polygons = faces
	for i in 3: mesh.add_bone(bones.get_path_to(chain[i]),weights[i])

func pose(travel: float, count: int) -> float:
	var step := STEP/SCALE
	var current := clampf(travel/STEP,0.0,count)
	var index := mini(floori(current),count-1)
	var t := current-index
	var swing := clampf((t-0.13)/0.80,0.0,1.0)
	var u := smoothstep(0.0,1.0,swing)
	var strength := smoothstep(0,0.85,minf(current,count-current))
	var angle := current*PI
	var rocking := sin(angle)*sin(angle)
	var lift := sin(PI*swing)*2.8/SCALE
	var root_y := 49.0-0.26*rocking
	var goals: Array[Vector2] = []
	var pitches: Array[float] = []
	active.clear()
	contacts.clear()
	for i in 2:
		var on_floor := i==index%2
		var dx := (0.5-t + (0.0 if on_floor else u*2.0-1.0))*step
		var target := Vector2(16.0-dx,102.0-(0.8 if i==0 else 0.0)-(0.0 if on_floor else lift))
		var pitch := 0.0 if on_floor else -0.115*sin(TAU*swing)
		var ankle := target-Vector2(0,6).rotated(pitch)
		var start_x := 16.0+(1.45 if i==1 else -1.45)
		root_y = maxf(root_y,ankle.y-sqrt(46.95**2-(ankle.x-start_x)**2))
		goals.append(target)
		pitches.append(pitch)
		active.append(on_floor or swing<=0.0 or swing>=1.0)
	hips.position = Vector2(16,root_y)
	spine.rotation = strength*(0.024+0.013*cos(angle))
	head.rotation = -spine.rotation*0.68
	hair.rotation = -head.rotation
	hood.rotation = strength*(0.02+0.021*sin(angle*2.0-0.5))
	front.rotation = strength*(-0.047+0.056*cos(angle-0.32))
	back.rotation = strength*(-0.082+0.052*sin(angle*2.0-0.85))
	gear.rotation = strength*(0.027*sin(angle-0.6))
	var error := 0.0
	for i in 2:
		var limb: Dictionary = limbs[i]
		var leg: Bone2D = limb.hip
		var knee: Bone2D = limb.knee
		var ankle: Bone2D = limb.ankle
		leg.position.x = 1.45 if i==1 else -1.45
		var vec := goals[i]-Vector2(0,6).rotated(pitches[i])-hips.position-leg.position
		var d := vec.length()
		var along := (24.0*24.0-23.0*23.0+d*d)/(2.0*d)
		var joint := vec.normalized()*along+vec.normalized().orthogonal()*(-sqrt(maxf(0,24.0*24.0-along*along)))
		leg.rotation = joint.angle()-PI/2
		knee.rotation = (vec-joint).angle()-joint.angle()
		ankle.rotation = pitches[i]-leg.rotation-knee.rotation
		var measured := bones.to_local(ankle.to_global(Vector2(0,6)))
		error = maxf(error,measured.distance_to(goals[i])*SCALE)
		contacts.append(measured)
		# Вынесенной ноге соответствует отведённая назад рука.
		var sign_arm := 1.0 if i==1 else -1.0
		var upper: Bone2D = limb.upper
		var elbow: Bone2D = limb.elbow
		var hand: Bone2D = limb.wrist
		upper.position.x = (7.5 if side==0 else 6.5) if i==1 else -6.0
		upper.rotation = (-0.065 if i==1 else 0.016)+strength*(0.248*sign_arm*cos(angle-0.17)-0.07)
		elbow.rotation = 0.115+strength*(0.06+0.045*sign_arm*cos(angle-0.58))
		hand.rotation = strength*(-0.055*sign_arm*cos(angle-0.75))
	return error
