extends "res://output/art/nameless/stride-pilot-2026-12-12-v2/review.gd"

const DEST := "res://output/art/party/walk-2026-12-12-v1/"
const Body := preload(DEST+"parts.gd")
const Gait := preload(DEST+"walk.gd")
const KEY := [8,10,13,0]
const PHASES := 16
var clips := [[],[]]

func save(img: Image, label: String) -> void:
	check(img.save_png(DEST+label+".png")==OK,label)

func start() -> void:
	var parts := Body.new()
	var stage := create_view(Vector2i(128,136),true)
	var poses := Image.create_empty(4*60,2*114,false,Image.FORMAT_RGBA8)
	poses.fill(Color("75685f"))
	var atlas := Image.create_empty(128*16,136*2,false,Image.FORMAT_RGBA8)
	for s in 2:
		var actor := Gait.new()
		stage.add_child(actor)
		actor.position = Vector2(64,122)
		var layers := parts.extract(s)
		for y in range(46,74):
			var row: Image = layers.leg_near.get_region(Rect2i(0,y,34,1))
			check(row.get_used_rect().size.x>=6 and disconnected(row)==0,"Складка бедра")
		actor.build(s,layers)
		verify_roll(actor)
		await test_pixels(stage,actor)
		var reference := Image.load_from_file(Body.INPUT+("hero-right.png" if s else "hero-left.png"))
		reference.convert(Image.FORMAT_RGBA8)
		var facial := Rect2i(57,24,14,9)
		var face := reference.get_region(facial).get_data()
		for j in PHASES:
			actor.pose((2.0+j/8.0)*Walker.STEP,COUNT)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			check(Rect2i(1,1,126,134).encloses(img.get_used_rect()),"Границы")
			var loose := disconnected(img)
			if loose>0: print("Отдельные точки ",s," ",j," ",loose)
			check(loose==0,"Связность фигуры")
			var stable := false
			for dx in range(-4,5):
				for dy in range(-3,4):
					if img.get_region(Rect2i(facial.position+Vector2i(dx,dy),facial.size)).get_data()==face: stable=true
			check(stable,"Лицо "+str(s)+" "+str(j))
			clips[s].append(img)
			atlas.blit_rect(img,Rect2i(0,0,128,136),Vector2i(j*128,s*136))
			if j in KEY:
				poses.blend_rect(img,Rect2i(34,14,60,114),Vector2i(KEY.find(j)*60,s*114))
		actor.pose(4.0*Walker.STEP,COUNT)
		await RenderingServer.frame_post_draw
		var loop := stage.get_texture().get_image()
		loop.convert(Image.FORMAT_RGBA8)
		check(loop.get_data()==clips[s][0].get_data(),"Стык цикла")
		actor.pose(3.0*Walker.STEP,COUNT)
		var masks := []
		for variant in 4:
			actor.journal.visible=bool(variant%2)
			actor.gear.visible=variant<2
			await RenderingServer.frame_post_draw
			var test := stage.get_texture().get_image()
			check(disconnected(test)==0,"Связность варианта")
			for prior in masks: check(prior!=test.get_data(),"Смена снаряжения")
			masks.append(test.get_data())
		actor.hide()
	save(atlas,"walk")
	poses.resize(960,912,Image.INTERPOLATE_NEAREST)
	save(poses,"key")
	var file := FileAccess.open(DEST+"contacts.csv",FileAccess.WRITE)
	file.store_string("\n".join(contact_log)+"\n")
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
	var actor := Sprite2D.new()
	actor.centered=false
	actor.offset=Vector2(-64,-122)
	actor.scale=Vector2.ONE*Walker.SCALE
	canvas.add_child(actor)
	var total := roundi(16*Walker.STEP/SPEED*RATE)
	var folder := "res://.tmp/nm-walk-3q-268e9/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for side in [1,0]:
		var textures := []
		for clip in clips[side]: textures.append(ImageTexture.create_from_image(clip))
		for k in total:
			var distance := k*SPEED/float(RATE)
			var j := roundi(distance/(2*Walker.STEP)*16)%16
			actor.texture=textures[j]
			actor.position=Vector2(400+(2*side-1)*(distance-8*Walker.STEP),280)
			await RenderingServer.frame_post_draw
			var snap := canvas.get_texture().get_image()
			check(snap.save_png(folder+"pass-%04d.png"%frames)==OK,"Запись")
			frames+=1
	canvas.queue_free()
	await process_frame
	print("Проход ",frames," кадров, скорость ",SPEED," шаг ",Walker.STEP)
