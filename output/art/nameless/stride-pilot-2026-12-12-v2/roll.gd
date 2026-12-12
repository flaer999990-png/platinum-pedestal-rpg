extends "res://output/art/nameless/stride-pilot-2026-12-12-v1/walker.gd"

# Точки на кромке подошвы относительно кости голеностопа.
const HEEL := Vector2(3.75,6)
const TOE := Vector2(-7.75,6)
const FLAT := 0.115
const PUSH := 0.425
const OFF := 0.60
var phase := [0.0,0.0]
var pitches := [0.0,0.0]
var soles := [Vector2.ZERO,Vector2.ZERO]
var joints_angle := [0.0,0.0]

func build(index: int, layers: Dictionary) -> void:
	for key in ["leg_near","leg_far"]:
		var img: Image = layers[key].duplicate()
		# В первой версии нижняя строка заканчивалась перед пяткой.
		# Продлеваем существующий кант до задней границы вырезки сапога.
		img.blit_rect(layers[key],Rect2i(5,101,5,1),Vector2i(11,101))
		layers[key] = img
	super.build(index,layers)

func roll_angle(u: float) -> float:
	if u<FLAT: return 15.0*(1.0-smoothstep(0,FLAT,u))
	if u<PUSH: return 0
	if u<OFF: return -23.0*smoothstep(PUSH,OFF,u)
	if u<0.695: return -23.0-8.0*smoothstep(OFF,0.695,u)
	if u<0.905: return -31.0+38.0*smoothstep(0.695,0.905,u)
	return 7.0+8.0*smoothstep(0.905,1.0,u)

func pose(travel: float, count: int) -> float:
	super.pose(travel,count)
	var steps := clampf(travel/STEP,0,count)
	var amplitude := smoothstep(0,0.62,minf(steps,count-steps))
	var weight := fposmod(steps,1.0)
	var compression := sin(PI*clampf((weight+0.07)/0.67,0,1))
	if weight>0.93: compression=sin(PI*(weight-0.93)/0.67)
	var y := 49.1 + amplitude*(1.24*compression*compression - 0.23*sin(PI*weight))
	var ankles: Array[Vector2] = []
	for i in 2:
		var u := fposmod(steps*0.5+0.5*i,1.0)
		phase[i]=u
		var swing := clampf((u-OFF)/(1.0-OFF),0,1)
		var walk := STEP/SCALE
		var base := Vector2(16.0+walk*(2*u-0.5-2*smoothstep(0,1,swing)),102.0-(0.8 if i==0 else 0.0))
		var pitch := deg_to_rad(roll_angle(u))*amplitude
		var lift := sin(PI*swing)*sin(PI*swing)*3.25*amplitude
		var pivot := HEEL if pitch>=0 else TOE
		base.y -= lift
		var ankle := base+Vector2(pivot.x,0)-pivot.rotated(pitch)
		ankles.append(ankle)
		pitches[i]=pitch
		soles[i]=base
		active[i]=u<=OFF or amplitude==0
		# Перспективная разница рядов переносится на всю ногу.
		limbs[i].hip.position=Vector2(0,-0.8 if i==0 else 0.0)
		var dx: float = ankle.x-16.0
		y=maxf(y,ankle.y-limbs[i].hip.position.y-sqrt(maxf(0,46.94*46.94-dx*dx)))
	hips.position.y = y
	# Ткань немного запаздывает за тазом, оставляя сгиб колена видимым.
	var swing_knee := sin(PI*clampf((float(phase[1])-0.57)/0.43,0,1))
	front.rotation += amplitude*0.085*swing_knee
	front.scale.y = 1.0-amplitude*(0.050+0.085*swing_knee)
	back.scale.y = 1.0-amplitude*0.038
	var error := 0.0
	for i in 2:
		var limb: Dictionary = limbs[i]
		var leg: Bone2D = limb.hip
		var knee: Bone2D = limb.knee
		var ankle: Bone2D = limb.ankle
		var target := ankles[i]-hips.position-leg.position
		var a := knee.position.length()
		var b := ankle.position.length()
		var d := target.length()
		var axis := target.normalized()
		var along := (a*a-b*b+d*d)/(2.0*d)
		var joint := axis*along-axis.orthogonal()*sqrt(maxf(0,a*a-along*along))
		leg.rotation = joint.angle()-PI/2
		knee.rotation = (target-joint).angle()-joint.angle()
		ankle.rotation = pitches[i]-leg.rotation-knee.rotation
		joints_angle[i] = absf(rad_to_deg(knee.rotation))
		var pivot := HEEL if pitches[i]>=0 else TOE
		var touch := bones.to_local(ankle.to_global(pivot))
		contacts[i] = touch
		error=maxf(error,touch.distance_to(soles[i]+Vector2(pivot.x,0))*SCALE)
	return error
