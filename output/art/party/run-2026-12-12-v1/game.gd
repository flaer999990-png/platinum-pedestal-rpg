extends SceneTree

# Внешний сценарий проверки экспортированного PCK при --fixed-fps 60.
func _initialize() -> void:
	record.call_deferred()

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func match_atlas(sprite: Sprite2D, reference: String) -> bool:
	var game: Image=sprite.texture.atlas.get_image()
	var ref := Image.load_from_file(reference)
	if game.get_size()!=Vector2i(4096,3808) or ref.get_size()!=game.get_size(): return false
	game.premultiply_alpha()
	ref.premultiply_alpha()
	return game.get_data()==ref.get_data()

func record() -> void:
	var args := OS.get_cmdline_user_args()
	var scene = load("res://scenes/prologue_illyria_chamber.tscn").instantiate()
	scene.state.encounters_completed.upper_guard=true
	scene.state.take_diary()
	if not scene.state.recruit_illyria():
		quit(1)
		return
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.presentation.music.stop()
	scene.player.position=Vector2(550,688)
	scene.actors.illyria.position=Vector2(435.5,688)
	scene.player.sprite.flip_h=false
	scene.camera.position=Vector2(800,450)
	scene.camera.force_update_scroll()
	scene.presentation.sync_party()
	var small := root.size==Vector2i(1120,630)
	var stream := FileAccess.open(args[0].path_join("run.rgba"),FileAccess.WRITE) if not small else null
	var ok := small or (stream!=null and root.size==Vector2i(1600,900))
	ok=ok and match_atlas(scene.player.sprite,args[1])
	print("atlas=",ok," size=",root.size)
	var rows := [{},{}]
	var phases := [{},{}]
	for k in (100 if small else 600):
		if not ok: break
		if k in [60,250,400,496]: key(KEY_SHIFT,true)
		if k in [155,345,480,576]: key(KEY_SHIFT,false)
		if k in [20,400]: key(KEY_D,true)
		if k in [185,466]: key(KEY_D,false)
		if k in [210,496]: key(KEY_A,true)
		if k in [375,562]: key(KEY_A,false)
		await process_frame
		await RenderingServer.frame_post_draw
		var sprite: Sprite2D=scene.player.sprite
		var region: Rect2=sprite.texture.region
		var row := int(region.position.y/136)-7
		var face := int(sprite.flip_h)
		rows[face][row]=true
		if row==3: phases[face][int(region.position.x/128)%16]=true
		if k in [10,45,95,170,200,230,285,360,395,430,485,532,595]:
			var expected := 3 if k in [95,285,430,532] else (1 if k in [45,170,230,360] else 0)
			ok=ok and row==expected and sprite.flip_h==(k in [230,285,360,395,532,595])
			print("frame=",k," x=",scene.player.position.x," row=",row," left=",sprite.flip_h)
			if k in [395,595]: ok=ok and absf(scene.player.position.x-550)<1.0
		var shot := root.get_texture().get_image()
		if small:
			if k==95: ok=ok and shot.save_png(args[0].path_join("small.png"))==OK
		else:
			shot.convert(Image.FORMAT_RGBA8)
			stream.store_buffer(shot.get_data())
	if stream: stream.close()
	if not small:
		for i in 2:
			ok=ok and phases[i].size()==16
			for row in 7: ok=ok and rows[i].has(row)
	for code in [KEY_A,KEY_D,KEY_SHIFT]: key(code,false)
	for voice in scene.presentation.voices: voice.stop()
	scene.queue_free()
	for i in 12: await process_frame
	print("phases=",phases[0].size(),"/",phases[1].size()," rows=",rows," ok=",ok)
	quit(0 if ok else 1)
