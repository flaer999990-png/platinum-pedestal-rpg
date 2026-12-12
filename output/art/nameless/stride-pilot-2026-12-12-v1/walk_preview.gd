extends SceneTree

const OUT := "res://output/art/nameless/stride-pilot-2026-12-12-v1/"
const SCRATCH := "res://.tmp/nameless-walk-v1/"
const Walker := preload(OUT+"walker.gd")
const Parts := preload(OUT+"parts.gd")
const ROOM := preload("res://scenes/prologue_illyria_chamber.tscn")
const PLAYER := preload("res://scripts/prologue_player.gd")
const COUNT := 16
const SPEED := PLAYER.SPEED
const RATE := 60
const RUN_LENGTH := COUNT*Walker.STEP
const HOLD := 18
var failure_count := 0
var peak := 0.0
var drift := 0.0
var checks := 0
var frames := 0
var cached: Array[Node2D] = []

func _initialize() -> void:
	start.call_deferred()

func check(ok: bool, why: String) -> void:
	checks+=1
	if not ok:
		failure_count+=1
		if failure_count<=6: push_error(why)

func create_view(dim: Vector2i, alpha: bool) -> SubViewport:
	var v := SubViewport.new()
	v.size = dim
	v.transparent_bg = alpha
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(v)
	return v

func measure(rig: Node2D, direction: int) -> void:
	for steps in [4,8,12,16]:
		var previous := [Vector2.ZERO,Vector2.ZERO]
		var locked := [false,false]
		for k in range(steps*60+1):
			var distance := Walker.STEP*k/60.0
			peak=maxf(peak,rig.pose(distance,steps))
			for i in 2:
				var p: Vector2 = (rig.bones.to_global(rig.contacts[i])-rig.global_position)*Walker.SCALE+Vector2(direction*distance,0)
				if rig.active[i]:
					if locked[i]: drift=maxf(drift,previous[i].distance_to(p))
					else: previous[i]=p
				locked[i]=rig.active[i]
	check(peak<0.001,"Погрешность IK")
	check(drift<0.001,"Дрейф опоры")
	for node in rig.joints.values():
		check(is_instance_valid(node) and node is Bone2D,"Связность скелета")

func disconnected(img: Image) -> int:
	var points := {}
	var area := img.get_used_rect()
	for x in range(area.position.x,area.end.x):
		for y in range(area.position.y,area.end.y):
			if img.get_pixel(x,y).a>0.5: points[Vector2i(x,y)] = true
	var total := points.size()
	var largest := 0
	while not points.is_empty():
		var first: Vector2i = points.keys()[0]
		points.erase(first)
		var pending: Array[Vector2i] = [first]
		var size := 0
		while not pending.is_empty():
			var p: Vector2i = pending.pop_back()
			size+=1
			for dx in range(-1,2):
				for dy in range(-1,2):
					var next := p+Vector2i(dx,dy)
					if points.erase(next): pending.append(next)
		largest = maxi(largest,size)
	return total-largest

func test_limbs(stage: SubViewport, rig: Node2D) -> void:
	var sprites := rig.find_children("*","Sprite2D",true,false)
	for sprite in sprites: sprite.hide()
	var isolated := 0
	var contact_error := 0.0
	for key in rig.meshes:
		for part in rig.meshes: rig.meshes[part].visible=part==key
		var leg: bool = key.begins_with("Leg")
		var side := int(key.ends_with("Near"))
		for frame in 24:
			rig.pose((2.0+frame/12.0)*Walker.STEP,COUNT)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			var extra := disconnected(img)
			isolated=maxi(isolated,extra)
			var box := img.get_used_rect()
			check(extra<=2 and box.size.y>=(48 if leg else 33),"%s %d разрыв %d"%[key,frame,extra])
			if leg and rig.active[side]:
				var sole: Vector2 = rig.bones.to_global(rig.contacts[side])
				contact_error=maxf(contact_error,absf(box.end.y-sole.y))
				check(absf(box.end.y-sole.y)<=1.0,"Подошва выше метки")
	print("Ракурс ",rig.side," отдельных пикселей максимум ",isolated," погрешность подошвы ",contact_error)
	for sprite in sprites: sprite.show()
	for mesh in rig.meshes.values(): mesh.show()

func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))
	var quick := "--sheet" in OS.get_cmdline_user_args()
	var parts := Parts.new()
	var stage := create_view(Vector2i(128,136),true)
	for i in 2:
		var actor := Walker.new()
		stage.add_child(actor)
		actor.position = Vector2(64,122)
		actor.build(i,parts.extract(i))
		actor.hide()
		cached.append(actor)
		measure(actor,2*i-1)
	print("IK ",peak," опора ",drift," шаг ",Walker.STEP," скорость ",SPEED," ритм ",SPEED/Walker.STEP)
	var sheet := Image.create_empty(8*62,4*112,false,Image.FORMAT_RGBA8)
	for side in 2:
		var rig = cached[side]
		rig.show()
		if not quick: await test_limbs(stage,rig)
		for j in 16:
			rig.pose((2.0+j/8.0)*Walker.STEP,COUNT)
			await RenderingServer.frame_post_draw
			var img := stage.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			var box := img.get_used_rect()
			check(box.size.y>=98 and box.end.y<=123 and box.position.x>28 and box.end.x<100,"Границы "+str(box))
			sheet.blit_rect(img,Rect2i(33,14,62,112),Vector2i((j%8)*62,(2*side+int(j/8))*112))
		rig.hide()
	sheet.resize(1488,1344,Image.INTERPOLATE_NEAREST)
	check(sheet.save_png(OUT+"cycle.png")==OK,"Лист")
	if not quick and failure_count==0: await capture(stage)
	stage.queue_free()
	await process_frame
	await process_frame
	print("Проверки ",checks,", ошибки ",failure_count,", кадров ",frames)
	quit(1 if failure_count else 0)

func capture(stage: SubViewport) -> void:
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
	var actor := Sprite2D.new()
	actor.centered=false
	actor.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	actor.offset=Vector2(-64,-122)
	actor.z_index=30
	actor.scale=Vector2.ONE*Walker.SCALE
	scene.add_child(actor)
	var marks := []
	for i in 4:
		var stripe := ColorRect.new()
		stripe.size=Vector2(5,3)
		stripe.z_index=40
		scene.add_child(stripe)
		marks.append(stripe)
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
			actor.position = Vector2(1092+dir*(dist-0.5*RUN_LENGTH),688)
			for stripe in marks: stripe.hide()
			await RenderingServer.frame_post_draw
			var img := view.get_texture().get_image()
			var normal := img.get_region(Rect2i(400,409,800,328))
			check(normal.save_png(SCRATCH+"base-%04d.png"%frames)==OK,"Сцена")
			for i in 2:
				var boot: Bone2D = rig.limbs[i].ankle
				for j in 2:
					var mark: ColorRect = marks[i*2+j]
					var at: Vector2 = boot.to_global(Vector2(2 if j==0 else -6,6))-rig.global_position
					mark.position=actor.position+at*Walker.SCALE+Vector2(-2,4+4*i)
					mark.color=Color("69ecbb") if rig.active[i] else Color("c9a1f1")
					mark.show()
			await RenderingServer.frame_post_draw
			var detail := view.get_texture().get_image().get_region(Rect2i(roundi(actor.position.x)-292-130,546,260,164))
			check(detail.save_png(SCRATCH+"foot-%04d.png"%frames)==OK,"Опора")
			frames+=1
		rig.hide()
	view.queue_free()
