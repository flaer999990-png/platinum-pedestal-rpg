extends "res://output/art/nameless/stride-pilot-2026-12-12-v1/walk_preview.gd"

const Roll := preload("res://output/art/nameless/stride-pilot-2026-12-12-v2/roll.gd")
const SAVE := "res://output/art/nameless/stride-pilot-2026-12-12-v2/"
const TMP := "res://.tmp/nameless-walk-v2/"
var max_delta := 0.0
var max_gap := 0.0
var sample_count := 0
var real_hits := 0
var contact_log := PackedStringArray(["direction,leg,phase,pitch_deg,knee_deg,heel_gap_px,toe_gap_px"])

func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP))
	var parts := Parts.new()
	var stage := create_view(Vector2i(128,136),true)
	var sheet := Image.create_empty(8*60,4*80,false,Image.FORMAT_RGBA8)
	for side in 2:
		var actor := Roll.new()
		stage.add_child(actor)
		actor.position = Vector2(64,122)
		actor.build(side,parts.extract(side))
		cached.append(actor)
		verify_roll(actor)
		await test_pixels(stage,actor)
		for j in 16:
			actor.pose((2.0+j/8.0)*Walker.STEP,COUNT)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			check(Rect2i(1,1,126,134).encloses(img.get_used_rect()),"Граница")
			sheet.blit_rect(img,Rect2i(34,49,60,80),Vector2i((j%8)*60,(2*side+int(j/8))*80))
		actor.hide()
	sheet.resize(1440,960,Image.INTERPOLATE_NEAREST)
	check(sheet.save_png(SAVE+"phases.png")==OK,"Лист")
	var file := FileAccess.open(SAVE+"contacts.csv",FileAccess.WRITE)
	file.store_string("\n".join(contact_log)+"\n")
	file.close()
	print("samples=",sample_count," IK=",peak," drift=",max_delta," contact=",max_gap," hits=",real_hits)
	if not "--sheet" in OS.get_cmdline_user_args() and failure_count==0: await record(stage)
	stage.queue_free()
	await process_frame
	await process_frame
	print("checks=",checks," errors=",failure_count," frames=",frames)
	quit(1 if failure_count else 0)

func verify_roll(rig: Node2D) -> void:
	var direction := rig.side*2-1 as int
	var ref := [Vector2.ZERO,Vector2.ZERO]
	var prev := [-1,-1]
	for k in range(60*COUNT+1):
		var travel := Walker.STEP*k/60.0
		peak=maxf(peak,rig.pose(travel,COUNT))
		sample_count+=1
		for i in 2:
			var u: float = rig.phase[i]
			if not rig.active[i]:
				prev[i]=-1
				continue
			var key := 0 if rig.pitches[i]>=0 else 1
			var p: Vector2 = (rig.bones.to_global(rig.contacts[i])-rig.global_position)*Walker.SCALE+Vector2(direction*travel,0)
			if prev[i]==key: max_delta=maxf(max_delta,ref[i].distance_to(p))
			else: ref[i]=p
			prev[i]=key
	check(peak<0.001 and max_delta<0.001,"Удержание опоры")
	for i in 2:
		var angles := []
		for phase in [0.0,0.12,0.35,0.7]:
			rig.pose((2.0+i+2.0*phase)*Walker.STEP,COUNT)
			angles.append(snappedf(rig.joints_angle[i],0.1))
		print("side ",rig.side," leg ",i," knee ",angles)
		check(angles[1]>angles[2]+6.0 and angles[3]>angles[2]+20.0,"Сгиб колена")

func gap(img: Image, x: int, floor_y: int) -> int:
	for y in range(floor_y+1,floor_y-13,-1):
		for dx in [-1,0,1]:
			if img.get_pixel(x+dx,y).a>0.5: return floor_y-y-1
	return 13

func test_pixels(stage: SubViewport, rig: Node2D) -> void:
	var sprites := rig.find_children("*","Sprite2D",true,false)
	for sprite in sprites: sprite.hide()
	for i in 2:
		var key := "LegNear" if i==1 else "LegFar"
		for part in rig.meshes: rig.meshes[part].visible=part==key
		var sole_y := 122 if i==1 else 121
		for j in 32:
			var u := float(j)/32
			rig.pose((2.0+i+2.0*u)*Walker.STEP,COUNT)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			var boot: Bone2D = rig.limbs[i].ankle
			var heel := gap(img,floori(boot.to_global(Roll.HEEL).x),sole_y)
			var toe := gap(img,floori(boot.to_global(Roll.TOE).x),sole_y)
			var loose := disconnected(img)
			check(loose<=2 and img.get_used_rect().size.y>40,"Связность %d %d %d"%[i,j,loose])
			if rig.active[i]:
				real_hits+=1
				var error := absf(heel) if u<Roll.FLAT else (absf(toe) if u>Roll.PUSH else maxf(absf(toe),absf(heel)))
				max_gap=maxf(max_gap,error)
				check(error<=1.0,"Подошва %d %d пятка %d носок %d"%[i,j,heel,toe])
			if j==0: check(toe>=2 and heel<=1,"Приземление с пятки")
			if j==18: check(heel>=2 and toe<=1,"Толчок носком")
			if j==23: check(heel>0 and toe>0,"Перенос")
			contact_log.append("%d,%d,%.5f,%.2f,%.2f,%d,%d"%[rig.side,i,u,rad_to_deg(rig.pitches[i]),rig.joints_angle[i],heel,toe])
	for sprite in sprites: sprite.show()
	for mesh in rig.meshes.values(): mesh.show()

func record(stage: SubViewport) -> void:
	var view := create_view(Vector2i(1600,900),false)
	var scene = ROOM.instantiate()
	scene.state.encounters_completed["upper_guard"]=true
	scene.state.has_diary = true
	check(scene.state.recruit_illyria(),"Пещера")
	view.add_child(scene)
	await process_frame
	await process_frame
	scene.set_process(false)
	scene.player.set_process(false)
	scene.presentation.set_process(false)
	scene.presentation.music.stop()
	scene.presentation.music.stream=null
	scene.hud.hide()
	scene.actors.illyria.hide()
	scene.player.hide()
	scene.camera.position = Vector2(1092,450)
	scene.camera.force_update_scroll()
	await RenderingServer.frame_post_draw
	var bg := view.get_texture().get_image().get_region(Rect2i(400,409,800,328))
	view.queue_free()
	var canvas := create_view(Vector2i(800,328),false)
	var backdrop := Sprite2D.new()
	backdrop.centered=false
	backdrop.texture=ImageTexture.create_from_image(bg)
	canvas.add_child(backdrop)
	var actor := Sprite2D.new()
	actor.centered=false
	actor.offset=Vector2(-64,-122)
	actor.scale=Vector2.ONE*Walker.SCALE
	canvas.add_child(actor)
	var trace := Line2D.new()
	trace.width=1.2
	trace.default_color=Color("f7c665")
	canvas.add_child(trace)
	var dots := []
	for j in 5:
		var marker := ColorRect.new()
		marker.size=Vector2(5,5) if j==1 else Vector2(3,3)
		marker.color=Color("ffdb88")
		dots.append(marker)
		canvas.add_child(marker)
	var times := ceili(RUN_LENGTH/SPEED*RATE)
	for index in [1,0]:
		var rig = cached[index]
		rig.show()
		var dir: int = 2*index-1
		for k in range(-HOLD,times+HOLD):
			var dist := clampf(k*SPEED/float(RATE),0,RUN_LENGTH)
			rig.pose(dist,COUNT)
			await RenderingServer.frame_post_draw
			var cut := stage.get_texture().get_image()
			actor.texture = ImageTexture.create_from_image(cut)
			actor.position = Vector2(400+dir*(dist-0.5*RUN_LENGTH),279)
			trace.hide()
			for dot in dots: dot.hide()
			await RenderingServer.frame_post_draw
			var img := canvas.get_texture().get_image()
			var area := Rect2i(roundi(actor.position.x)-100,139,200,160)
			check(img.save_png(TMP+"base-%04d.png"%frames)==OK,"Сцена")
			check(img.get_region(area).save_png(TMP+"leg-%04d.png"%frames)==OK,"Ноги")
			var leg: Dictionary = rig.limbs[1]
			var ankle: Bone2D = leg.ankle
			var coords := [leg.hip.global_position,leg.knee.global_position,ankle.global_position,
				ankle.to_global(Roll.HEEL),ankle.to_global(Roll.TOE)]
			trace.clear_points()
			for j in 5:
				var p: Vector2 = actor.position+(coords[j]-rig.global_position)*Walker.SCALE
				var dot: ColorRect = dots[j]
				if j<3: trace.add_point(p)
				else:
					dot.color=Color("72edb1") if rig.active[1] and absf(p.y-279)<0.24 else Color("cca2ff")
					p.y+=4
				dot.position=p-dot.size*0.5
				dot.show()
			trace.show()
			await RenderingServer.frame_post_draw
			var detail := canvas.get_texture().get_image().get_region(area)
			check(detail.save_png(TMP+"foot-%04d.png"%frames)==OK,"Опора")
			frames+=1
		rig.hide()
	canvas.queue_free()
