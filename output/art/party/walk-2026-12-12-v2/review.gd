extends "res://output/art/party/walk-2026-12-12-v1/review.gd"

const V2 := "res://output/art/party/walk-2026-12-12-v2/"
const Upper = preload(V2+"walk.gd")
const FOLDER := "res://.tmp/"
var motion := PackedStringArray(["side,phase,near_shoulder_x,near_shoulder_y,belt_x,near_elbow_deg,far_elbow_deg,near_wrist_x,far_wrist_x"])
var previous := [[],[]]

func layers_for(s: int) -> Dictionary:
	var parts := {}
	var prefix := "right-" if s else "left-"
	for key in ["head","hair","torso","shoulder","belt","hood","back","front","gear","diary","leg_near","leg_far","arm_near","arm_far"]:
		var pic := Image.load_from_file(DEST+"layers/"+prefix+key+".png")
		parts[key]=pic
	# В повороте видна верхняя кромка дальнего рукава, закрытая в прошлой позе.
	var other := "left-" if s else "right-"
	parts.arm_far=Image.load_from_file(DEST+"layers/"+other+"arm_near.png")
	return parts

func save(img: Image, label: String) -> void:
	check(img.save_png(V2+label+".png")==OK,label)

func start() -> void:
	var stage := create_view(Vector2i(128,136),true)
	var poses := Image.create_empty(4*60,2*114,false,Image.FORMAT_RGBA8)
	poses.fill(Color("75685f"))
	var atlas := Image.create_empty(128*16,136*2,false,Image.FORMAT_RGBA8)
	var before := Image.load_from_file(DEST+"walk.png")
	var close := Image.create_empty(4*64,4*80,false,Image.FORMAT_RGBA8)
	close.fill(Color("796e65"))
	for s in 2:
		var actor := Upper.new()
		stage.add_child(actor)
		actor.position = Vector2(64,122)
		actor.build(s,layers_for(s))
		verify_roll(actor)
		await test_pixels(stage,actor)
		var reference := Image.load_from_file(Body.INPUT+("hero-right.png" if s else "hero-left.png"))
		reference.convert(Image.FORMAT_RGBA8)
		var facial := Rect2i(57,24,14,9)
		var face := reference.get_region(facial).get_data()
		var elbows := [[],[]]
		var shoulders := []
		var buckle := []
		var poses_by_phase := []
		for j in PHASES:
			actor.pose((2.0+j/8.0)*Walker.STEP,COUNT)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			var pos := Vector2i(j*128,s*136)
			var old := before.get_region(Rect2i(pos,Vector2i(128,136)))
			old.convert(Image.FORMAT_RGBA8)
			previous[s].append(old)
			check(Rect2i(1,1,126,134).encloses(img.get_used_rect()),"Границы")
			check(disconnected(img)==0,"Связность фигуры %d %d"%[s,j])
			var stable := false
			for dx in range(-5,6):
				for dy in range(-3,4):
					if img.get_region(Rect2i(facial.position+Vector2i(dx,dy),facial.size)).get_data()==face: stable=true
			check(stable,"Лицо "+str(s)+" "+str(j))
			var bottom := Rect2i(0,96,128,40)
			check(old.get_region(bottom).get_data()==img.get_region(bottom).get_data(),"Голени и сапоги")
			for i in 2:
				elbows[i].append(rad_to_deg(actor.limbs[i].elbow.rotation))
			var shoulder: Vector2 = actor.limbs[1].upper.global_position
			shoulders.append(shoulder.x)
			buckle.append(actor.belt_shift)
			poses_by_phase.append(shoulder)
			# В момент смены направления плечи проходят середину чуть позже пояса.
			if j in [0,8]:
				check(actor.belt_shift*actor.shoulder_shift < -1.0,"Встречный поворот в опоре")
			motion.append("%d,%d,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.2f"%[s,j,shoulder.x,shoulder.y,actor.belt_shift,elbows[1][j],elbows[0][j],actor.limbs[1].wrist.global_position.x,actor.limbs[0].wrist.global_position.x])
			clips[s].append(img)
			atlas.blit_rect(img,Rect2i(0,0,128,136),pos)
			if j in KEY:
				poses.blend_rect(img,Rect2i(34,14,60,114),Vector2i(KEY.find(j)*60,s*114))
			if j%4==0:
				close.blend_rect(old,Rect2i(32,11,64,80),Vector2i(16*j,160*s))
				close.blend_rect(img,Rect2i(32,11,64,80),Vector2i(16*j,160*s+80))
		for angles in elbows:
			check(angles.max()-angles.min()>18.0 and angles.min()>0,"Сгиб локтя")
		print("Плечо ",shoulders.max()-shoulders.min()," локоть ",elbows[1].min()," ... ",elbows[1].max())
		check(shoulders.max()-shoulders.min()>3.5,"Амплитуда плеча")
		var opposed := 0.0
		for j in PHASES:
			opposed += (shoulders[j]-shoulders[(j+8)%16])*(1-2*s)*buckle[j]
			actor.pose((4.0+j/8.0)*Walker.STEP,COUNT)
			check(actor.limbs[1].upper.global_position.distance_to(poses_by_phase[j])<0.001,"Повторяемость плеча")
		check(opposed/PHASES < -1.5,"Встречный поворот за цикл")
		actor.pose(4.0*Walker.STEP,COUNT)
		await RenderingServer.frame_post_draw
		var loop := stage.get_texture().get_image()
		loop.convert(Image.FORMAT_RGBA8)
		check(loop.get_data()==clips[s][0].get_data(),"Стык цикла")
		# Смена слоёв на самом широком развороте в обе стороны.
		for p in [0,8]:
			actor.pose((2+p/8.0)*Walker.STEP,COUNT)
			var variants := []
			for variant in 4:
				actor.journal.visible = variant%2==1
				actor.gear.visible = variant<2
				await RenderingServer.frame_post_draw
				var pic := stage.get_texture().get_image()
				check(disconnected(pic)==0,"Связность варианта")
				for other in variants: check(other!=pic.get_data(),"Экипировка")
				variants.append(pic.get_data())
		actor.hide()
	save(atlas,"walk")
	poses.resize(960,912,Image.INTERPOLATE_NEAREST)
	save(poses,"key")
	close.resize(768,960,Image.INTERPOLATE_NEAREST)
	save(close,"detail")
	var file := FileAccess.open(V2+"contacts.csv",FileAccess.WRITE)
	file.store_string("\n".join(contact_log)+"\n")
	file.close()
	check(FileAccess.get_file_as_bytes(DEST+"contacts.csv")==FileAccess.get_file_as_bytes(V2+"contacts.csv"),"Совпадение опор с предыдущей версией")
	file=FileAccess.open(V2+"motion.csv",FileAccess.WRITE)
	file.store_string("\n".join(motion)+"\n")
	file.close()
	print("samples=",sample_count," IK=",peak," drift=",max_delta," contact=",max_gap," hits=",real_hits)
	stage.queue_free()
	await process_frame
	if "--record" in OS.get_cmdline_user_args() and failure_count==0:
		await capture_pass()
	print("checks=",checks," errors=",failure_count)
	quit(1 if failure_count else 0)

func capture_pass() -> void:
	var room := preload("res://scenes/prologue_key_chamber.tscn").instantiate()
	var view := create_view(Vector2i(1600,900),false)
	room.state.encounters_completed.upper_guard=true
	room.state.take_diary()
	check(room.state.recruit_illyria(),"Отряд")
	view.add_child(room)
	await process_frame
	await process_frame
	room.set_process(false)
	room.player.set_process(false)
	room.presentation.set_process(false)
	room.presentation.music.stop()
	room.hud.hide()
	room.player.hide()
	room.actors.illyria.hide()
	room.camera.position=Vector2(800,450)
	room.camera.force_update_scroll()
	await RenderingServer.frame_post_draw
	var bg := view.get_texture().get_image().get_region(Rect2i(300,408,800,328))
	view.queue_free()
	var canvas := create_view(Vector2i(800,328),false)
	var backdrop := Sprite2D.new()
	backdrop.centered=false
	backdrop.texture=ImageTexture.create_from_image(bg)
	canvas.add_child(backdrop)
	var hero := Sprite2D.new()
	hero.centered=false
	hero.offset=Vector2(-64,-122)
	hero.scale=Vector2.ONE*Walker.SCALE
	canvas.add_child(hero)
	var total := roundi(16*Walker.STEP/SPEED*RATE)
	var film := FileAccess.open(FOLDER+"nm-268e9-upper-pass.rgb",FileAccess.WRITE)
	var comparison := FileAccess.open(FOLDER+"nm-268e9-upper-compare.rgb",FileAccess.WRITE)
	var compare := Image.create_empty(400,296,false,Image.FORMAT_RGB8)
	for side in [1,0]:
		var textures := []
		for clip in clips[side]: textures.append(ImageTexture.create_from_image(clip))
		for k in total:
			var distance := k*SPEED/float(RATE)
			var j := roundi(distance/(2*Walker.STEP)*16)%16
			hero.position=Vector2(400+(2*side-1)*(distance-8*Walker.STEP),280)
			hero.texture=textures[j]
			await RenderingServer.frame_post_draw
			var snap := canvas.get_texture().get_image()
			snap.convert(Image.FORMAT_RGB8)
			film.store_buffer(snap.get_data())
			if k in [49,57] and side==1: save(snap,"sample-"+str(k))
			var crop := Rect2i(roundi(hero.position.x)-100,12,200,296)
			compare.blit_rect(snap,crop,Vector2i(200,0))
			hero.texture=ImageTexture.create_from_image(previous[side][j])
			await RenderingServer.frame_post_draw
			var prev := canvas.get_texture().get_image()
			prev.convert(Image.FORMAT_RGB8)
			compare.blit_rect(prev,crop,Vector2i.ZERO)
			comparison.store_buffer(compare.get_data())
			check(compare.get_region(Rect2i(0,217,200,79)).get_data()==compare.get_region(Rect2i(200,217,200,79)).get_data(),"Стопы в сравнении")
			frames+=1
	film.close()
	comparison.close()
	canvas.queue_free()
	await process_frame
	print("Проход ",frames," кадров, скорость ",SPEED," шаг ",Walker.STEP)
