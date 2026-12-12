extends SceneTree

const DIR := "res://output/art/party/stances-2026-12-12-v1/"
const OLD := "res://output/art/nameless/peaceful-2026-12-12-v2/"
const ROOM = preload("res://scenes/prologue_key_chamber.tscn")
const LABELS := ["hero-left","hero-right"]
const FLOOR := 688
var failed := false
var frames: Array[Image] = []

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, msg: String) -> void:
	if not ok:
		failed = true
		push_error(msg)

func save(pic: Image, label: String) -> void:
	verify(pic.save_png(DIR + label + ".png") == OK, label)

func sample_at(src: Image, p: Vector2i) -> Color:
	var total := Color(0,0,0,0)
	var n := 0
	for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var px := src.get_pixelv(p+d)
		if px.a >= 0.62:
			total += px
			n += 1
	if n < 3: return Color(0,0,0,0)
	total /= float(n)
	total.a = 1.0
	return total

func sprite(src: Image, idx: int) -> Image:
	var cut := src.get_region(Rect2i(idx*543,0,543,724))
	var bounds := Rect2i()
	var first := true
	var crown := 724
	for x in 543:
		for y in 724:
			if cut.get_pixel(x,y).a < 0.67: continue
			if first:
				bounds = Rect2i(x,y,1,1)
				first = false
			bounds = bounds.expand(Vector2i(x,y))
			crown = mini(crown,y)
	bounds.size += Vector2i.ONE
	var pitch := (bounds.end.y - crown)/102.0
	var dims := Vector2i(roundi(bounds.size.x/pitch),102+roundi((crown-bounds.position.y)/pitch))
	var step := Vector2(bounds.size)/Vector2(dims)
	var best := -INF
	var phase := Vector2i.ZERO
	for dx in range(-2,3):
		for dy in range(-2,3):
			var score := 0.0
			for y in dims.y:
				for x in dims.x:
					var p := bounds.position+Vector2i((Vector2(x,y)+Vector2(0.5,0.5))*step)+Vector2i(dx,dy)
					var c := cut.get_pixelv(p)
					if c.a<0.6: continue
					var lum := c.get_luminance()
					score += absf(lum-0.26) * (2 if y<24 else 1)
					score -= absf(lum-cut.get_pixelv(p+Vector2i.RIGHT).get_luminance())*0.25
			if score > best:
				best=score
				phase=Vector2i(dx,dy)
	var cell := Image.create_empty(128,136,false,Image.FORMAT_RGBA8)
	var offset := Vector2i(64-roundi(dims.x*0.5),122-dims.y)
	# Подбор по глазам и линии подбородка из 49 сдвигов при том же шаге сетки.
	var face_phase := Vector2i(-1,0) if idx==0 else Vector2i.ZERO
	for y in dims.y:
		for x in dims.x:
			var p := bounds.position+Vector2i((Vector2(x,y)+Vector2(0.5,0.5))*step)+phase
			var c := sample_at(cut,p)
			if y<18:
				var raw := cut.get_pixelv(p-phase+face_phase)
				if raw.a>0.62: c=Color(raw.r,raw.g,raw.b,1)
				else: c=Color(0,0,0,0)
			cell.set_pixelv(offset+Vector2i(x,y),c)
	print(LABELS[idx]," исходник ", bounds," сетка ",step," фаза ",phase," макушка ",crown," рамка ",cell.get_used_rect())
	return cell

func run() -> void:
	var src := Image.load_from_file(DIR+"master.png")
	var cloth := Image.load_from_file(DIR+"cloth.png")
	print("Размеры ",src.get_size()," ",cloth.get_size())
	var strip := Image.create_empty(52*2,114,false,Image.FORMAT_RGBA8)
	strip.fill(Color("746963"))
	var check := Image.create_empty(208,114,false,Image.FORMAT_RGBA8)
	check.fill(Color("252028"))
	check.fill_rect(Rect2i(104,0,104,114),Color("e5dac9"))
	for i in 2:
		var frame := sprite(src,i)
		frames.append(frame)
		verify(frame.get_used_rect().size.y==102 and frame.get_used_rect().end.y==122,"Рост и подошвы")
		for x in 128:
			for y in 136: verify(frame.get_pixel(x,y).a in [0.0,1.0],"Альфа")
		strip.blend_rect(frame,Rect2i(38,12,52,114),Vector2i(i*52,0))
		for panel in 2:
			check.blend_rect(frame,Rect2i(38,12,52,114),Vector2i(i*52+panel*104,0))
		for region in [Rect2i(46,114,18,8),Rect2i(64,114,18,8)]:
			var boot := frame.get_region(region)
			verify(boot.get_used_rect().end.y==8,"Касание стопы")
	check.resize(832,456,Image.INTERPOLATE_NEAREST)
	save(check,"edges")
	strip.resize(624,684,Image.INTERPOLATE_NEAREST)
	save(strip,"detail")
	equipment(cloth)
	await chamber()
	quit(int(failed))

func equipment(cloth: Image) -> void:
	var book := Image.load_from_file(OLD+"diary.png")
	var sheet := Image.create_empty(4*46,2*110,false,Image.FORMAT_RGBA8)
	for i in 2:
		var under := sprite(cloth,i)
		var base := frames[i]
		var empty := base.duplicate() as Image
		var zones := [Rect2i(57,58,5,14),Rect2i(67,58,6,14)] if i==0 else [Rect2i(57,58,6,14),Rect2i(69,58,4,14)]
		for zone in zones:
			for y in range(zone.position.y,zone.end.y):
				for x in range(zone.position.x,zone.end.x):
					var c := under.get_pixel(x-1 if i==0 else x,y)
					if c.a>0 and base.get_pixel(x,y).a>0: empty.set_pixel(x,y,c)
		var bp := Vector2i(59 if i==0 else 65,44)
		for variant in 4:
			var pic := (base if variant<2 else empty).duplicate() as Image
			if variant%2: pic.blend_rect(book,book.get_used_rect(),bp)
			if variant==1: frames[i]=pic
			var diff := 0
			for y in 136:
				for x in 128:
					var c := pic.get_pixel(x,y)
					var old := base.get_pixel(x,y)
					verify(c.a==old.a,"Изменение силуэта")
					if c!=old: diff+=1
			verify(variant==0 or diff>0,"Вариант совпал с исходником")
			save(pic,LABELS[i]+["","-diary","-empty","-empty-diary"][variant])
			sheet.blit_rect(pic,Rect2i(41,16,46,110),Vector2i(46*variant,110*i))
	sheet.resize(736,880,Image.INTERPOLATE_NEAREST)
	save(sheet,"equipment")

func chamber() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1600,900)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(view)
	var scene = ROOM.instantiate()
	scene.state.encounters_completed.upper_guard=true
	scene.state.take_diary()
	verify(scene.state.recruit_illyria(),"Спутница")
	view.add_child(scene)
	await process_frame
	await process_frame
	scene.set_process(false)
	scene.presentation.set_process(false)
	scene.presentation.music.stop()
	scene.player.set_process(false)
	scene.player.position=Vector2(580,FLOOR)
	scene.actors.illyria.position=Vector2(465,FLOOR)
	scene.camera.position=Vector2(800,450)
	scene.camera.force_update_scroll()
	scene.hud.hide()
	var hero: Sprite2D = scene.player.sprite
	var ally: Sprite2D = scene.actors.illyria.get_node("Sprite")
	hero.hide()
	ally.hide()
	await RenderingServer.frame_post_draw
	var bg := view.get_texture().get_image()
	var strip := Image.create_empty(640,600,false,bg.get_format())
	var last: Image
	for i in 4:
		var right := i<2
		var side := int(right)
		hero.show()
		ally.show()
		if i%2==0:
			hero.flip_h=not right
			ally.flip_h=right
			scene.presentation.clock=0
			scene.presentation.sync_party()
		else:
			hero.flip_h=false
			hero.texture=ImageTexture.create_from_image(frames[side])

		await RenderingServer.frame_post_draw
		var picture := view.get_texture().get_image()
		var label: String = ["old-right","new-right","old-left","new-left"][i]
		save(picture,label)
		if i%2==0:
			last=picture
		else:
			verify(last.get_region(Rect2i(400,425,120,300)).get_data()==picture.get_region(Rect2i(400,425,120,300)).get_data(),"Иллирия изменилась")
		strip.blit_rect(picture,Rect2i(360,425,320,300),Vector2i((i%2)*320,300*int(i>=2)))
		for j in 2:
			var top := 900
			var bottom := 0
			for x in range([448,530][j],[479,634][j]):
				for y in range(425,720):
					if picture.get_pixel(x,y)!=bg.get_pixel(x,y):
						top=mini(top,y)
						bottom=maxi(bottom,y)
			print(label," ",j," верх ",top," низ ",bottom," рост ",bottom-top+1)
			verify(bottom==687 and top==[470,458][j],"Смещение при отрисовке")
	save(strip,"comparison")
	view.queue_free()
	await process_frame
