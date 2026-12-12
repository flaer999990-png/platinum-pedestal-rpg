extends "res://output/art/party/walk-2026-12-12-v2/review.gd"

const V3 := "res://output/art/party/walk-2026-12-12-v3/"
const Lean = preload(V3+"walk.gd")
var metrics := PackedStringArray(["side,phase,lean_degrees,shoulder_mid_x,head_shift_from_v1,near_elbow_deg,far_elbow_deg"])

func save(pic: Image, label: String) -> void:
	check(pic.save_png(V3+label+".png")==OK,label)

# Разрыв между воротом и наплечником не обязательно отделяет целый фрагмент.
func shoulder_gaps(pic: Image, side: int) -> int:
	var gaps := 0
	for y in range(34,48):
		var line := 0
		for x in range(60,89):
			var px := 127-x if side else x
			if pic.get_pixel(px,y).a>0.5:
				if line==2:
					gaps+=1
					break
				line=1
			elif line==1: line=2
	return gaps

func start() -> void:
	var stage := create_view(Vector2i(128,136),true)
	var first := Image.load_from_file(DEST+"walk.png")
	var last := Image.load_from_file(V2+"walk.png")
	first.convert(Image.FORMAT_RGBA8)
	last.convert(Image.FORMAT_RGBA8)
	var atlas := Image.create_empty(128*16,136*2,false,Image.FORMAT_RGBA8)
	var key := Image.create_empty(4*60,2*114,false,Image.FORMAT_RGBA8)
	key.fill(Color("776c67"))
	var shoulder := Image.create_empty(8*46,4*51,false,Image.FORMAT_RGBA8)
	shoulder.fill(Color("a19084"))
	for s in 2:
		var actor := Lean.new()
		stage.add_child(actor)
		actor.position=Vector2(64,122)
		actor.build(s,layers_for(s))
		verify_roll(actor)
		await test_pixels(stage,actor)
		var peaks := []
		var span := []
		var shoulders := []
		var previous_gaps := 0
		var gaps := 0
		for j in PHASES:
			actor.pose((2+j/8.0)*Walker.STEP,COUNT)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			var pos := Vector2i(j*128,s*136)
			var rect := Rect2i(pos,Vector2i(128,136))
			var v1 := first.get_region(rect)
			var v2 := last.get_region(rect)
			previous[s].append(v2)
			clips[s].append(img)
			var dir := 2*s-1
			var shift := Vector2i(dir*5,0)
			var face := Rect2i(51,17,26,15)
			var face_new := Rect2i(face.position+shift,face.size)
			var bottom := Rect2i(0,96,128,40)
			check(v1.get_region(face).get_data()==img.get_region(face_new).get_data(),"Смещение головы %d %d"%[s,j])
			check(v1.get_region(bottom).get_data()==img.get_region(bottom).get_data(),"Стопы")
			check(Rect2i(1,1,126,134).encloses(img.get_used_rect()),"Границы")
			check(disconnected(img)==0,"Силуэт %d %d"%[s,j])
			previous_gaps += shoulder_gaps(v2,s)
			gaps += shoulder_gaps(img,s)
			var mid: Vector2 = (actor.limbs[1].upper.global_position+actor.limbs[0].upper.global_position)*0.5
			var advance := (mid.x-actor.hips.global_position.x)*dir
			peaks.append(advance)
			shoulders.append(mid)
			span.append(rad_to_deg(actor.limbs[1].elbow.rotation))
			check(advance>1.5 and actor.spine.rotation<0,"Наклон от таза %d %d"%[s,j])
			check(absf(float(span.back())-rad_to_deg(actor.limbs[0].elbow.rotation))<25.0,"Углы рук")
			metrics.append("%d,%d,%.3f,%.3f,%d,%.3f,%.3f"%[s,j,-rad_to_deg(actor.spine.rotation),advance,shift.x,span.back(),rad_to_deg(actor.limbs[0].elbow.rotation)])
			atlas.blit_rect(img,Rect2i(0,0,128,136),pos)
			shoulder.blend_rect(img,Rect2i(41,15,46,51),Vector2i((j%8)*46,(s*2+int(j/8))*51))
			if j in KEY: key.blend_rect(img,Rect2i(34,14,60,114),Vector2i(KEY.find(j)*60,s*114))
		print("Направление ",s," смещение плеч вперёд ",peaks.min()," ... ",peaks.max()," локти ",span.min()," ... ",span.max())
		print("Строки с разрывом плеча: ",previous_gaps," -> ",gaps)
		check(gaps==0,"Зазоры у плеча")
		check(span.max()-span.min()>18.0,"Динамика локтя")
		for j in PHASES:
			actor.pose((4+j/8.0)*Walker.STEP,COUNT)
			var mid: Vector2 = (actor.limbs[1].upper.global_position+actor.limbs[0].upper.global_position)*0.5
			check(mid.distance_to(shoulders[j])<0.001,"Повторяемость позы")
		actor.pose(4*Walker.STEP,COUNT)
		await RenderingServer.frame_post_draw
		var loop := stage.get_texture().get_image()
		loop.convert(Image.FORMAT_RGBA8)
		check(loop.get_data()==clips[s][0].get_data(),"Стык цикла")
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
	key.resize(960,912,Image.INTERPOLATE_NEAREST)
	save(key,"key")
	shoulder.resize(1472,816,Image.INTERPOLATE_NEAREST)
	save(shoulder,"shoulder")
	var file := FileAccess.open(V3+"contacts.csv",FileAccess.WRITE)
	file.store_string("\n".join(contact_log)+"\n")
	file.close()
	check(FileAccess.get_file_as_bytes(DEST+"contacts.csv")==FileAccess.get_file_as_bytes(V3+"contacts.csv"),"Совпадение опор с v1")
	file=FileAccess.open(V3+"motion.csv",FileAccess.WRITE)
	file.store_string("\n".join(metrics)+"\n")
	file.close()
	stage.queue_free()
	await process_frame
	if "--record" in OS.get_cmdline_user_args() and failure_count==0:
		await capture_pass()
	print("checks=",checks," errors=",failure_count)
	quit(1 if failure_count else 0)
