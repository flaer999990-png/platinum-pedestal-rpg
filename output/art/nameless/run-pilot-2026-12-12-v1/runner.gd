extends "res://output/art/nameless/stride-pilot-2026-12-12-v2/roll.gd"

# Два шага за цикл. Фазы сопоставлены с принятым бегом Иллирии v3.
const ANGLE := [6,0,0,0,-8,-24,-39,-49,-53,-47,-36,-23,-10,0,7,9,6]
const REACH := [15.25,20,23.5,23,19.5,14,7.5,0,-7,-12.5,-14,-11]
const CLEAR := [0,2,6,9,9,7,4.5,3.5,3,2.7,1.8,0]
const PELVIS := [50.8,52.1,52.9,52.8,52.0,51.25,49.6,48.8,50.8]

func sample(values: Array, t: float) -> float:
	var a := clampi(floori(t),0,values.size()-2)
	return lerpf(values[a],values[a+1],clampf(t-a,0,1))

func gait(cycle: float, blend: float, power := 1.0, landing := 0.0) -> float:
	var w := clampf(blend,0.0,1.0)
	var c := fposmod(cycle,1.0)
	var walk_error := super.pose((2.0+c*2.0)*STEP,12)
	if power==0: return super.pose(0.0,12)
	if w==0 and power==1: return walk_error
	var wave := TAU*c
	var offset := fposmod(16*c,8.0)
	var y := lerpf(49.1,lerpf(hips.position.y,sample(PELVIS,offset),w),power)
	var ankles: Array[Vector2] = []
	for i in 2:
		var u: float = phase[i]
		var f := 16.0*u
		var forward := -11.0+84.0*u if f<=5 else sample(REACH,f-5)
		var altitude := 0.0 if f<=5 else sample(CLEAR,f-5)
		var walk: Vector2 = soles[i]
		var run := Vector2(16.0+forward*RUN_CYCLE/(84.0*SCALE),102.0-0.8*(1-i)-altitude)
		# В конце маршрута поставить дальнюю пятку в точку покоя ещё в полёте.
		if i==0: run.x+=landing*(11.0*RUN_CYCLE/84.0-0.5*STEP)/SCALE
		var base := walk.lerp(run,w)
		var pitch := lerpf(pitches[i],deg_to_rad(sample(ANGLE,f)),w)*power
		var pivot := HEEL if pitch>=0.0 else TOE
		var at := base+Vector2(pivot.x,0)-pivot.rotated(pitch)
		ankles.append(at)
		sole_set(i,base,pitch)
		y=maxf(y,at.y-limbs[i].hip.position.y-sqrt(maxf(0,46.94**2-(at.x-16.0)**2)))
	hips.position.y=y
	var lean := -0.126-0.012*sin(PI*minf(1,offset/5.0))
	spine.rotation = lerpf(spine.rotation,lean,w)*power
	head.rotation = -spine.rotation*0.68
	hair.rotation = 0.0
	hood.rotation = lerpf(hood.rotation,-0.05+0.026*sin(2*wave-0.55),w)*power
	front.scale.y = lerpf(1.0,lerpf(front.scale.y,0.83+0.02*sin(2*wave-0.4),w),power)
	back.scale.y = lerpf(1.0,lerpf(back.scale.y,0.86,w),power)
	front.rotation = lerpf(front.rotation,0.12+0.10*cos(wave-0.2),w)*power
	back.rotation = lerpf(back.rotation,-0.22+0.065*sin(2*wave-1.0),w)*power
	gear.rotation = lerpf(gear.rotation,-0.045+0.052*sin(wave-0.4),w)*power
	var error := 0.0
	for i in 2:
		var limb: Dictionary = limbs[i]
		var thigh: Bone2D = limb.hip
		var knee: Bone2D = limb.knee
		var boot: Bone2D = limb.ankle
		var target := ankles[i]-hips.position-thigh.position
		var a := knee.position.length()
		var b := boot.position.length()
		var along := (a*a-b*b+target.length_squared())/(2.0*target.length())
		var axis := target.normalized()
		var joint := axis*along-axis.orthogonal()*sqrt(maxf(0,a*a-along*along))
		thigh.rotation=joint.angle()-PI/2
		knee.rotation=(target-joint).angle()-joint.angle()
		boot.rotation=pitches[i]-thigh.rotation-knee.rotation
		joints_angle[i]=absf(rad_to_deg(knee.rotation))
		var pivot := HEEL if pitches[i]>=0 else TOE
		var pos := bones.to_local(boot.to_global(pivot))
		contacts[i]=pos
		error=maxf(error,pos.distance_to(soles[i]+Vector2(pivot.x,0))*SCALE)
		var s := (1.0 if i==1 else -1.0)*cos(wave-0.22)
		var upper: Bone2D = limb.upper
		var elbow: Bone2D = limb.elbow
		var hand: Bone2D = limb.wrist
		upper.rotation=lerpf(-0.065 if i==1 else 0.016,lerpf(upper.rotation,0.475*s-0.23,w),power)
		elbow.rotation=lerpf(0.115,lerpf(elbow.rotation,0.79+0.11*s,w),power)
		hand.rotation=lerpf(hand.rotation,-0.08-0.09*s,w)*power
	return error

func sole_set(i: int, base: Vector2, pitch: float) -> void:
	pitches[i]=pitch
	soles[i]=base
	active[i]=absf(base.y-(102.0-0.8*(1-i)))<0.0001
