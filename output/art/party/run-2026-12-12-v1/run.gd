extends "res://output/art/party/walk-2026-12-12-v3/walk.gd"

const Source := preload("res://output/art/nameless/run-pilot-2026-12-12-v1/runner.gd")
const LAYERS := "res://output/art/party/walk-2026-12-12-v1/layers/"
# Только на стенде. Скрытый скелет рассчитывает принятые опоры и сгибы.
var motion := Source.new()
var seam := Sprite2D.new()

func setup(index: int) -> void:
	var layers := {}
	var prefix := "right-" if index else "left-"
	for key in ["head","hair","torso","shoulder","belt","hood","back","front","gear","diary","leg_near","leg_far","arm_near"]:
		layers[key]=Image.load_from_file(LAYERS+prefix+key+".png")
	layers.arm_far=Image.load_from_file(LAYERS+("left-" if index else "right-")+"arm_near.png")
	add_child(motion)
	motion.hide()
	motion.build(index,layers.duplicate())
	# Острый угол ткани при повороте держится на одной диагональной точке.
	if index==1:
		layers.front.blit_rect(layers.front,Rect2i(5,69,1,1),Vector2i(5,70))
	# Внутренняя сторона оката из ткани этого же рукава. Верхний срез
	# уходит под плащ, нижний перекрывается движущимся предплечьем.
	var lining: Image=layers.arm_near.get_region(Rect2i(21,21,11,11))
	for y in 4:
		var cut := 7+y
		lining.fill_rect(Rect2i(cut,y,11-cut,1),Color.TRANSPARENT)
	build(index,layers)
	seam.texture=ImageTexture.create_from_image(lining)
	seam.z_index=-3
	seam.centered=false
	hips.add_child(seam)

func place_seam() -> void:
	var arm: Bone2D=limbs[1].upper
	var reach := clampf(-arm.rotation/0.70,0.0,1.0)
	seam.position=Vector2(4.0+3.3*reach+side,-31.0)

func gait(cycle: float, blend: float) -> float:
	var c := fposmod(cycle,1.0)
	var err := pose((2.0+2.0*c)*STEP,16)
	if blend==0.0: return err
	err=motion.gait(c,blend)
	hips.position=motion.hips.position
	front.scale=motion.front.scale
	back.scale=motion.back.scale
	front.rotation=motion.front.rotation
	back.rotation=motion.back.rotation
	gear.rotation=motion.gear.rotation+hips.get_node("Belt").rotation
	# Ракурс, компенсированная траектория головы и единый ворот остаются от шага.
	for i in 2:
		var limb: Dictionary = limbs[i]
		var source: Dictionary = motion.limbs[i]
		for joint in ["hip","knee","ankle"]:
			limb[joint].transform=source[joint].transform
		var swing := (1.0 if i else -1.0)*cos(TAU*c-0.22)
		if i==1: limb.upper.position.x-=blend*maxf(0.0,-swing)*0.7
		# Угол плеча в пространстве груди. Сгиб и кисть запаздывают за махом.
		limb.upper.rotation=lerpf(limb.upper.rotation,0.475*swing-0.23,blend)
		limb.elbow.rotation=lerpf(limb.elbow.rotation,0.79+0.11*swing,blend)
		limb.wrist.rotation=lerpf(limb.wrist.rotation,-0.08-0.09*swing,blend)
		soles[i]=motion.soles[i]
		active[i]=motion.active[i]
		pitches[i]=motion.pitches[i]
		joints_angle[i]=motion.joints_angle[i]
		var pivot := HEEL if pitches[i]>=0 else TOE
		contacts[i]=bones.to_local(limb.ankle.to_global(pivot))
		err=maxf(err,contacts[i].distance_to(motion.contacts[i])*SCALE)
	place_seam()
	return err

func sample_row(row: int, frame: int) -> void:
	var c := frame/16.0
	if row!=6:
		gait(c,0.5 if row==2 else 1.0)
		return
	# Последняя фаза удерживается при остановке с Shift, как в игровом атласе.
	var parts := joints.values()
	parts.append_array([spine.get_node("Shirt"),journal,hips.get_node("Belt")])
	pose(0.0,16)
	var rest := {}
	for part in parts: rest[part]=part.transform
	gait(c,0.82)
	for part in parts: part.transform=rest[part].interpolate_with(part.transform,0.68)
	for i in 2:
		var limb: Dictionary = limbs[i]
		var boot: Bone2D = limb.ankle
		var bottom := maxf(boot.to_global(HEEL).y,boot.to_global(TOE).y)
		var floor_y := 102.0-(0.8 if i==0 else 0.0)
		var lift: float = (floor_y-soles[i].y)*0.68
		limb.hip.position.y+=global_position.y+floor_y-102.0-lift-bottom
		limb.hip.position.x+=(6.0 if i else -6.0)*0.32
	place_seam()
