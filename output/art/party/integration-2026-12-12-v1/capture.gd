extends SceneTree

# Внешний сценарий для --main-pack и --fixed-fps 60. В сборку не входит.
func _initialize() -> void:
	record.call_deferred()

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func record() -> void:
	var folder := OS.get_cmdline_user_args()[0]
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
	scene.player.position=Vector2(650,688)
	scene.actors.illyria.position=Vector2(535.5,688)
	scene.player.sprite.flip_h=false
	scene.camera.position=Vector2(800,450)
	scene.camera.force_update_scroll()
	scene.presentation.sync_party()
	var small := root.size.x==1120
	var stream := FileAccess.open(folder.path_join("walk.rgba"),FileAccess.WRITE) if not small else null
	var ok := small or (stream!=null and root.size==Vector2i(1600,900))
	var phases := [{},{}]
	for k in (50 if small else 480):
		if not ok: break
		if k in [30,330]: key(KEY_D,true)
		if k in [150,440]: key(KEY_D,false)
		if k==185: key(KEY_A,true)
		if k==305: key(KEY_A,false)
		if k==356: key(KEY_SHIFT,true)
		if k==407: key(KEY_SHIFT,false)
		await process_frame
		await RenderingServer.frame_post_draw
		var sprite: Sprite2D = scene.player.sprite
		var region: Rect2 = sprite.texture.region
		var row := int(region.position.y/136)-7
		if row==1: phases[int(sprite.flip_h)][int(region.position.x/128)%16]=true
		if k in [20,85,170,235,320,380,428,475]:
			print("frame=",k," x=",scene.player.position.x," row=",row," left=",sprite.flip_h)
			var expected := 3 if k==380 else (1 if k in [85,235,428] else 0)
			ok=ok and row==expected and sprite.flip_h==(k in [235,320])
		var shot := root.get_texture().get_image()
		if small:
			if k==49: ok=ok and shot.save_png(folder.path_join("small.png"))==OK
		else:
			shot.convert(Image.FORMAT_RGBA8)
			stream.store_buffer(shot.get_data())
	if not small:
		if stream: stream.close()
		ok=ok and phases[0].size()==16 and phases[1].size()==16
	for code in [KEY_A,KEY_D,KEY_SHIFT]: key(code,false)
	for voice in scene.presentation.voices: voice.stop()
	scene.queue_free()
	for i in 12: await process_frame
	print("size=",root.size," phases=",phases[0].size(),"/",phases[1].size()," ok=",ok)
	quit(0 if ok else 1)
