extends "res://output/art/nameless/stride-pilot-2026-12-12-v2/review.gd"

const Runner := preload("res://output/art/nameless/run-pilot-2026-12-12-v1/runner.gd")
const DEST := "res://output/art/nameless/run-pilot-2026-12-12-v1/"
const TEMP_RUN := "res://.tmp/nameless-run-v1/"

func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEMP_RUN))
	var parts := Parts.new()
	var stage := create_view(Vector2i(128,136),true)
	var sheet := Image.create_empty(8*72,4*116,false,Image.FORMAT_RGBA8)
	for side in 2:
		var actor := Runner.new()
		stage.add_child(actor)
		actor.position = Vector2(64,122)
		actor.build(side,parts.extract(side))
		cached.append(actor)
		verify_cycle(actor)
		verify_stop(actor)
		await test_run(stage,actor)
		for j in 16:
			actor.gait(j/16.0,1.0)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			check(Rect2i(28,11,72,116).encloses(img.get_used_rect()),"Граница %s"%img.get_used_rect())
			sheet.blit_rect(img,Rect2i(28,11,72,116),Vector2i((j%8)*72,(2*side+int(j/8))*116))
		actor.hide()
	sheet.resize(1152,928,Image.INTERPOLATE_NEAREST)
	check(sheet.save_png(DEST+"phases.png")==OK,"Лист")
	var file := FileAccess.open(DEST+"contacts.csv",FileAccess.WRITE)
	file.store_string("\n".join(contact_log)+"\n")
	file.close()
	print("samples=",sample_count," IK=",peak," drift=",max_delta," contact=",max_gap," hits=",real_hits)
	if not "--sheet" in OS.get_cmdline_user_args() and failure_count==0: await record_run(stage)
	stage.queue_free()
	await process_frame
	await process_frame
	print("checks=",checks," errors=",failure_count," frames=",frames)
	quit(1 if failure_count else 0)

func verify_cycle(rig: Node2D) -> void:
	var direction := int(rig.side)*2-1
	for blend in [0.0,0.5,1.0]:
		var ref := [Vector2.ZERO,Vector2.ZERO]
		var prev := [-1,-1]
		var length_px := lerpf(Walker.STEP*2, Walker.RUN_CYCLE, blend)
		var flight := 0
		for k in 481:
			var c := k/240.0
			peak=maxf(peak,rig.gait(c,blend))
			sample_count+=1
			if blend==1:
				check(not (rig.active[0] and rig.active[1]),"Двойная опора в беге")
				if not true in rig.active: flight+=1
			for i in 2:
				if not rig.active[i]:
					prev[i]=-1
					continue
				var key := 0 if rig.pitches[i]>=0 else 1
				var p: Vector2 = (rig.bones.to_global(rig.contacts[i])-rig.global_position)*Walker.SCALE+Vector2(direction*c*length_px,0)
				if prev[i]==key: max_delta=maxf(max_delta,ref[i].distance_to(p))
				else: ref[i]=p
				prev[i]=key
		if blend==1: check(flight>150 and flight<192,"Длительность полёта")
		check(peak<0.001 and max_delta<0.001,"Удержание опоры")
	for i in 2:
		var angles := []
		for phase in [0,2,5,8,15]:
			rig.gait(phase/16.0+i*0.5,1.0)
			angles.append(snappedf(rig.joints_angle[i],0.1))
		print("side ",rig.side," leg ",i," knee ",angles)
		check(angles[1]>angles[0]+5.0 and angles[3]>angles[2]+20.0,"Сгиб колена")

func test_run(stage: SubViewport, rig: Node2D) -> void:
	var sprites := rig.find_children("*","Sprite2D",true,false)
	for sprite in sprites: sprite.hide()
	for i in 2:
		var key := "LegNear" if i==1 else "LegFar"
		for part in rig.meshes: rig.meshes[part].visible=part==key
		var sole_y := 122 if i==1 else 121
		for j in 32:
			var u := float(j)/32
			rig.gait(u+i*0.5,1.0)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			var boot: Bone2D = rig.limbs[i].ankle
			var heel := gap(img,floori(boot.to_global(Roll.HEEL).x),sole_y)
			var toe := gap(img,floori(boot.to_global(Roll.TOE).x),sole_y)
			var loose := disconnected(img)
			check(loose<=2 and img.get_used_rect().size.y>35,"Связность %d %d %d"%[i,j,loose])
			if rig.active[i]:
				real_hits+=1
				var error := absf(heel) if j<2 else (absf(toe) if j>6 else maxf(absf(toe),absf(heel)))
				max_gap=maxf(max_gap,error)
				check(error<=1.0,"Подошва %d %d пятка %d носок %d"%[i,j,heel,toe])
			if j==10: check(heel>=3 and toe<=1,"Толчок носком")
			if j==14: check(heel>0 and toe>0,"Полёт")
			contact_log.append("%d,%d,%.5f,%.2f,%.2f,%d,%d"%[rig.side,i,u,rad_to_deg(rig.pitches[i]),rig.joints_angle[i],heel,toe])
	for sprite in sprites: sprite.show()
	for mesh in rig.meshes.values(): mesh.show()

func verify_stop(rig: Node2D) -> void:
	rig.pose(0.0,12)
	var anchor: Vector2 = rig.contacts[0]
	for k in 10:
		var ease := 1.0-smoothstep(0,9,k)
		rig.gait(0,ease,ease,1.0)
		check(rig.contacts[0].distance_to(anchor)<0.001,"Пятка при остановке")
		if k==9: check(rig.active[0] and rig.active[1],"Возврат в стойку")

func timeline(direct: bool) -> Array[Vector4]:
	# Расстояние, полные циклы, доля бега, амплитуда на старте и остановке.
	var steps: Array[Vector4] = []
	for k in 14: steps.append(Vector4.ZERO)
	var dist := 0.0
	var cycles := 0.0
	var weight := 0.0
	var limit := 111 if direct else 172
	for k in limit:
		var shift := direct or (k>=36 and k<136)
		var d := SPEED*(1.5 if shift else 1.0)/RATE
		weight=move_toward(weight,float(shift),6.0/RATE)
		cycles+=d/lerpf(2*Runner.STEP,Runner.RUN_CYCLE,weight)
		dist+=d
		steps.append(Vector4(dist,cycles,weight,smoothstep(0,6,k+1)))
	# Закончить пробный маршрут в момент касания дальней пятки.
	var goal := ceilf(cycles)
	var stride := Runner.RUN_CYCLE if direct else 2*Runner.STEP
	while cycles<goal-0.00001:
		var d := minf((goal-cycles)*stride,SPEED*(1.5 if direct else 1.0)/RATE)
		dist+=d
		cycles+=d/stride
		steps.append(Vector4(dist,cycles,weight,1))
	steps[-1].y=goal
	if not direct:
		for k in range(steps.size()-7,steps.size()):
			steps[k].w=smoothstep(0.0,0.42,goal-steps[k].y)
	for k in 17:
		var ease := 1.0-smoothstep(0,9,k+1) if direct else 0.0
		steps.append(Vector4(dist,goal,ease,ease))
	return steps

func record_run(stage: SubViewport) -> void:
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
	var bg := view.get_texture().get_image().get_region(Rect2i(0,409,1600,328))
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
	for direct in [false,true]:
		var steps := timeline(direct)
		var total := steps[-1].x
		print("direct=",direct," frames per side=",steps.size()," first=",frames," distance=",total)
		for index in [1,0]:
			var rig = cached[index]
			rig.show()
			var dir: int = 2*index-1
			for info in steps:
				var pos := dir*(info.x-total*0.5)
				var pan := roundf(pos*minf(0.78,798.0/total))
				backdrop.position=Vector2(-400-pan,0)
				var landing := 1.0-smoothstep(0,0.18,steps[-1].y-info.y) if direct else 0.0
				var err: float = rig.gait(info.y,info.z,info.w,landing)
				check(err<0.001,"Переход")
				await RenderingServer.frame_post_draw
				var cut := stage.get_texture().get_image()
				check(Rect2i(1,1,126,134).encloses(cut.get_used_rect()),"Границы кадра")
				actor.texture = ImageTexture.create_from_image(cut)
				actor.position = Vector2(400+pos-pan,279)
				trace.hide()
				for dot in dots: dot.hide()
				await RenderingServer.frame_post_draw
				var img := canvas.get_texture().get_image()
				var area := Rect2i(roundi(actor.position.x)-105,140,210,160)
				check(img.save_png(TEMP_RUN+"base-%04d.png"%frames)==OK,"Сцена")
				check(img.get_region(area).save_png(TEMP_RUN+"leg-%04d.png"%frames)==OK,"Ноги")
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
				check(detail.save_png(TEMP_RUN+"foot-%04d.png"%frames)==OK,"Опора")
				frames+=1
			rig.hide()
	canvas.queue_free()
