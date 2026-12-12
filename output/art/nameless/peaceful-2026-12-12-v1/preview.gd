extends SceneTree

# Временная примерка на отдельном экземпляре сцены. Игровое состояние не записывается.
const ROOM = preload("res://scenes/prologue_illyria_chamber.tscn")
const OUT := "res://output/art/nameless/peaceful-2026-12-12-v1/"
const ZOOM := 235.0 / 104.0
const CELL := Vector2i(128,136)
const ANCHOR := Vector2i(64,122)
const BASELINE := 688
var failed := false

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)

func save(img: Image, file: String) -> void:
	verify(img.save_png(OUT + file + ".png") == OK, file)

func crop_art(source: Image, region: Rect2i, height: int) -> Image:
	var cut := source.get_region(region)
	var solid := cut.duplicate() as Image
	for y in solid.get_height():
		for x in solid.get_width():
			if solid.get_pixel(x,y).a < 0.6:
				solid.set_pixel(x,y,Color.TRANSPARENT)
	var bounds := solid.get_used_rect()
	var pitch := float(bounds.size.y) / height
	var width := roundi(bounds.size.x / pitch)
	var img := Image.create_empty(width,height,false,Image.FORMAT_RGBA8)
	# Сэмплируем середину группы. Цвет краёв берём только с самой фигуры.
	for y in height:
		for x in width:
			var center := Vector2(bounds.position) + Vector2(x+0.5,y+0.5) * Vector2(bounds.size) / Vector2(width,height)
			var color := Color(0,0,0,0)
			var samples := 0
			for dx in range(-3,4):
				for dy in range(-3,4):
					var c := cut.get_pixel(int(center.x)+dx,int(center.y)+dy)
					if c.a >= 0.5:
						color += c
						samples += 1
			if samples >= 25:
				color /= float(samples)
				color.a = 1.0
				img.set_pixel(x,y,color)
	print("Source ",bounds," => ",img.get_used_rect()," pitch ",pitch)
	return img

func pose(body: Image, book: Image, right: bool, journal: bool) -> Image:
	var frame := Image.create_empty(CELL.x,CELL.y,false,Image.FORMAT_RGBA8)
	var origin := ANCHOR - Vector2i(17 if right else 16,body.get_height())
	frame.blit_rect(body,Rect2i(Vector2i.ZERO,body.get_size()),origin)
	if journal:
		var pos := origin + (Vector2i(16,21) if right else Vector2i(9,21))
		frame.blend_rect(book,Rect2i(Vector2i.ZERO,book.get_size()),pos)
	var bounds := frame.get_used_rect()
	verify(bounds.end.y == ANCHOR.y and bounds.size.y == 102, "Высота или опора")
	verify(bounds.position.x > 0 and bounds.end.x < CELL.x,"Обрезан силуэт")
	for x in CELL.x:
		for y in CELL.y:
			var a := frame.get_pixel(x,y).a
			verify(a == 0 or a == 1,"Полупрозрачная точка")
	return frame

func reference_frames() -> Array[Image]:
	return []

func run() -> void:
	var source := Image.load_from_file(OUT + "master.png")
	var left := crop_art(source,Rect2i(0,0,520,1254),102)
	var right := crop_art(source,Rect2i(720,0,534,1254),102)
	var book := crop_art(source,Rect2i(525,300,190,250),10)
	save(book,"diary")
	var sheet := Image.create_empty(4*56,118,false,Image.FORMAT_RGBA8)
	var frames: Array[Image] = []
	for n in 4:
		var is_right := n%2 == 1
		var frame := pose(right if is_right else left,book,is_right,n >= 2)
		frames.append(frame)
		save(frame,["left","right","left-diary","right-diary"][n])
		sheet.blit_rect(frame,Rect2i(36,12,56,118),Vector2i(56*n,0))
	sheet.resize(1344,708,Image.INTERPOLATE_NEAREST)
	save(sheet,"stances")
	var view := SubViewport.new()
	view.size = Vector2i(1600,900)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(view)
	var scene = ROOM.instantiate()
	scene.state.encounters_completed["upper_guard"] = true
	scene.state.has_diary = true
	verify(scene.state.recruit_illyria(),"Спутница")
	view.add_child(scene)
	await process_frame
	await process_frame
	scene.set_process(false)
	scene.player.set_process(false)
	scene.presentation.set_process(false)
	scene.presentation.music.stop()
	scene.presentation.music.stream = null
	scene.player.position = Vector2(1024,BASELINE)
	scene.actors.illyria.position = Vector2(1160,BASELINE)
	scene.camera.position = Vector2(1092,450)
	scene.camera.force_update_scroll()
	scene.hud.hide()
	var hero: Sprite2D = scene.player.sprite
	var ally: Sprite2D = scene.actors.illyria.get_node("Sprite")
	hero.flip_h = true
	ally.flip_h = false
	scene.presentation.apply_frame(hero,AtlasTexture.new(),"hero","idle",0)
	scene.presentation.apply_illyria_gait(scene.presentation.records.illyria,Vector2.ZERO,1.0,false)
	await RenderingServer.frame_post_draw
	var old := view.get_texture().get_image()
	save(old,"before")
	var strip := Image.create_empty(1080,330,false,old.get_format())
	var region := Rect2i(620,395,360,330)
	strip.blit_rect(old,region,Vector2i.ZERO)
	hero.flip_h = false
	hero.offset = -Vector2(ANCHOR)
	hero.scale = Vector2.ONE * ZOOM
	ally.scale = Vector2.ONE * ZOOM * 17.0/18.0
	# Обе версии снимаются одним рендерером и в одном запуске.
	var reference := reference_frames()
	for i in reference.size():
		hero.texture = ImageTexture.create_from_image(reference[i])
		await RenderingServer.frame_post_draw
		save(view.get_texture().get_image(),"reference-" + str(i))
	var active: Image
	for n in 4:
		hero.texture = ImageTexture.create_from_image(frames[n])
		await RenderingServer.frame_post_draw
		var picture := view.get_texture().get_image()
		if n == 2:
			active = picture
		save(picture,["cave-left","cave-right","cave-left-diary","cave-right-diary"][n])
		if n >= 2:
			strip.blit_rect(picture,region,Vector2i((n-1)*360,0))
	# Измеряем видимые пиксели на разности с тем же кадром без персонажей.
	hero.hide()
	ally.hide()
	await RenderingServer.frame_post_draw
	var backdrop := view.get_texture().get_image()
	var heights: Array[int] = []
	for range_x in [Vector2i(665,790),Vector2i(842,930)]:
		var top := 900
		var bottom := 0
		for x in range(range_x.x,range_x.y):
			for y in range(400,730):
				if active.get_pixel(x,y) != backdrop.get_pixel(x,y):
					top = mini(top,y)
					bottom = maxi(bottom,y)
		print("Range ",range_x," top ",top," bottom ",bottom," height ",bottom-top+1)
		heights.append(bottom-top+1)
		verify(bottom == BASELINE - 1,"Стопы в сцене")
	verify(absf(heights[0]*17.0/18.0-heights[1]) <= 1.0,"Соотношение роста")
	save(strip,"comparison")
	view.queue_free()
	await process_frame
	await process_frame
	print("Проверка стоек завершена, ошибки: ",failed)
	quit(1 if failed else 0)
