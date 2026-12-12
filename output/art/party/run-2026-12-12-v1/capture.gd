extends SceneTree

const Gait := preload("res://scripts/hero_locomotion.gd")
const Player := preload("res://scripts/prologue_player.gd")
const Room := preload("res://scenes/prologue_illyria_chamber.tscn")
const HERE := "res://output/art/party/run-2026-12-12-v1/"
const Integration := preload(HERE+"integrate.gd")
var errors := 0

func _initialize() -> void:
	record.call_deferred()

func viewport(size: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.size=size
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	view.canvas_item_default_texture_filter=Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(view)
	return view

func background() -> ImageTexture:
	var view := viewport(Vector2i(1600,900))
	var room = Room.instantiate()
	view.add_child(room)
	await process_frame
	await process_frame
	room.set_process(false)
	room.player.set_process(false)
	room.presentation.set_process(false)
	room.presentation.music.stop()
	room.presentation.music.stream=null
	room.hud.hide()
	room.player.hide()
	room.get_node("IllyriaNpc").hide()
	room.camera.position=Vector2(1092,450)
	room.camera.force_update_scroll()
	await RenderingServer.frame_post_draw
	var pic := view.get_texture().get_image().get_region(Rect2i(0,409,1600,328))
	view.queue_free()
	return ImageTexture.create_from_image(pic)

func preview_atlas() -> ImageTexture:
	# Подмена только в памяти стенда. Остальные строки берутся из игры.
	var src := Image.load_from_file(HERE+"run.png")
	var dst := Gait.ATLAS.get_image()
	if not Integration.merge(dst,src): errors+=1
	return ImageTexture.create_from_image(dst)

func record() -> void:
	var bg := await background()
	var atlas := preview_atlas()
	# Без аргумента сравниваем интеграцию с эталоном. Для записи «до»
	# можно передать сохранённый атлас предыдущей версии после --.
	var args := OS.get_cmdline_user_args()
	var previous: Texture2D=Gait.ATLAS
	if args.size(): previous=ImageTexture.create_from_image(Image.load_from_file(args[0]))
	var views := [viewport(Vector2i(800,328)),viewport(Vector2i(800,328))]
	var sprites: Array[Sprite2D]=[]
	var backdrops: Array[Sprite2D]=[]
	for view in views:
		var back := Sprite2D.new()
		back.texture=bg
		back.centered=false
		view.add_child(back)
		backdrops.append(back)
		var actor := Sprite2D.new()
		view.add_child(actor)
		sprites.append(actor)
	var normal := FileAccess.open("res://.tmp/nm-run-preview.rgb",FileAccess.WRITE)
	var pair := FileAccess.open("res://.tmp/nm-run-pair.rgb",FileAccess.WRITE)
	var player := Player.new()
	var frames := 0
	var seen := [{},{}]
	for sprint: bool in [false,true]:
		for side: int in [1,0]:
			var record_data := {"sprite":sprites[0],"texture":AtlasTexture.new()}
			var alt := AtlasTexture.new()
			alt.atlas=atlas
			var distance := 0.0
			var sign_x := side*2-1
			var end := 100 if sprint else 220
			var total := (80*1.5 if sprint else 90+110*1.5)*Player.SPEED/60.0
			for k in range(end+20):
				var moving := k>=20 and k<end
				var shift := sprint or (k>=65 and k<175)
				var delta := player.movement_speed(shift)/60.0 if moving else 0.0
				distance+=delta
				var pan := clampf(distance-215,0.0,maxf(0,total-430))
				var x := 400.0+sign_x*(distance-pan-minf(215,total*0.5))
				for i in 2:
					backdrops[i].position.x=-400-sign_x*(pan-maxf(0,total-430)*0.5)
					sprites[i].position=Vector2(x,279)
					sprites[i].flip_h=side==0
				Gait.apply(record_data,delta,1.0/60,shift,k/60.0,1.0,true,false)
				record_data.texture.atlas=previous
				alt.region=record_data.texture.region
				sprites[1].texture=alt
				sprites[1].centered=false
				sprites[1].offset=sprites[0].offset
				sprites[1].scale=sprites[0].scale
				var row := int(alt.region.position.y/136)%7
				if not seen[side].has(row): seen[side][row]={}
				seen[side][row][int(alt.region.position.x/128)%16]=true
				await RenderingServer.frame_post_draw
				var after: Image=views[1].get_texture().get_image()
				after.convert(Image.FORMAT_RGB8)
				normal.store_buffer(after.get_data())
				if not sprint and k>=46 and k<198:
					var before: Image=views[0].get_texture().get_image()
					before.convert(Image.FORMAT_RGB8)
					var area := Rect2i(roundi(x)-130,6,260,300)
					var split := Image.create_empty(520,300,false,Image.FORMAT_RGB8)
					split.blit_rect(before,area,Vector2i.ZERO)
					split.blit_rect(after,area,Vector2i(260,0))
					var same := before.get_data()==after.get_data()
					if (args.is_empty() or row==1) and not same: errors+=1
					if args.size() and row==3 and same: errors+=1
					pair.store_buffer(split.get_data())
				frames+=1
			if record_data.motion!=0 or absf(distance-total)>0.01: errors+=1
	for side in 2:
		for row in 7:
			if not seen[side].has(row): errors+=1
		print("side=",side," poses=",seen[side].get(3,{}).size()," rows=",seen[side].keys())
		if seen[side].get(3,{}).size()!=16: errors+=1
	player.free()
	for view in views: view.free()
	normal.close()
	pair.close()
	print("frames=",frames," errors=",errors)
	quit(1 if errors else 0)
