extends RefCounted

# Координаты в системе стойки, носки направлены влево. Правый вид приводится
# к рабочим координатам только до установки на свой скелет.
const INPUT := "res://output/art/party/stances-2026-12-12-v2/"
const DIR := "res://output/art/party/walk-2026-12-12-v1/layers/"

func art(side: int, suffix := "") -> Image:
	var pic := Image.load_from_file(INPUT+("hero-left" if side==0 else "hero-right")+suffix+".png")
	var body := pic.get_region(Rect2i(47,20,34,102))
	if side: body.flip_x()
	return body

func blank() -> Image:
	return Image.create_empty(34,102,false,Image.FORMAT_RGBA8)

func edge(y: int, limits: Array) -> int:
	for pair in limits:
		if y<=pair[0]: return pair[1]
	return -1

func leg(far: bool) -> Image:
	# Профильный сапог из левого вида. Бедро продолжается под подолом.
	var src := art(0)
	var img := blank()
	for y in range(46,102):
		var row := y if y>73 else 74+posmod(y,4)
		var x0 := 8 if y<95 else 2
		# Запас под подолом до сгиба колена. Кромки взяты со складок тех же брюк.
		var taper := clampi(floori((y-64)/3.0),0,3)
		for x in range(7+taper if y<74 else x0,18-mini(taper,2) if y<74 else 17):
			var c := src.get_pixel(clampi(x,10,15) if y<74 else x,row)
			if c.a==0: continue
			img.set_pixel(x,y,c.darkened(0.23) if far else c)
	return img

func extract(side: int, other := false) -> Dictionary:
	var src := art(side,"-empty")
	var outfit := art(side)
	var book := art(side,"-diary")
	var layers := {}
	for label in ["hair","head","hood","torso","shoulder","belt","gear","front","back","diary","arm_near","arm_far"]:
		layers[label] = blank()
	var rim := [0,0,0,0,66,65,66,73,72,71,70,69,68,67,66,65,65,65,66,67,67,67,68,69,70,71,71,72,70,68,67,66,65,64]
	if side: rim=[0,0,0,0,70,69,68,68,67,66,66,65,64,64,65,66,67,67,67,68,68,69,69,70,70,71,72,73,72,70,69,67,66,65]
	for y in range(74):
		var near := edge(y,[[20,50],[24,22],[27,21],[32,22],[36,21],[39,24],[50,25],[53,24],[58,23],[61,24]]) if not side else edge(y,[[20,50],[25,21],[28,20],[36,20],[41,23],[48,24],[52,23],[58,21],[60,22]])
		var far := edge(y,[[23,-1],[27,8],[32,9],[39,9],[44,8],[48,7],[54,7],[60,6]]) if not side else edge(y,[[23,-1],[30,9],[36,9],[42,8],[48,6],[54,6],[61,5]])
		for x in 34:
			var c := src.get_pixel(x,y)
			if y<=14:
				var skin := (y>7 and x<21) or (y>3 and x<16)
				layers["head" if skin else "hair"].set_pixel(x,y,c)
				continue
			if y>=63 and y>rim[x]: continue
			if x<=far and y>=28: continue
			if near>=0 and x>=near:
				var limit := edge(y,[[36,33],[43,31],[51,30],[56,31],[58,30],[61,28]]) if not side else edge(y,[[38,33],[46,30],[51,29],[56,29],[60,27]])
				if x<=limit:
					layers.arm_near.set_pixel(x,y,c)
					if y<28: layers.shoulder.set_pixel(x,y,c)
				if y<26 or x>(29 if y>=52 else 27): continue
				var sample_x := (18 if y<40 else 15)-posmod(x-near,3)
				if y>=40 and y<=44: sample_x=18+posmod(x-near,2)
				c=src.get_pixel(sample_x,y).darkened(0.18)
			elif near<0 and y<=62 and x>29:
				continue
			var key := "torso"
			if y>=45: key = "front" if x<17 else "back"
			elif y>=40: key = "belt"
			elif y<=20 and x>=20: key = "hood"
			layers[key].set_pixel(x,y,c)
			if outfit.get_pixel(x,y)!=src.get_pixel(x,y): layers.gear.set_pixel(x,y,outfit.get_pixel(x,y))
			if book.get_pixel(x,y)!=outfit.get_pixel(x,y): layers.diary.set_pixel(x,y,book.get_pixel(x,y))
	if other: return layers
	# Невидимую часть дальней руки берём из ракурса с открытой рукой.
	layers.arm_far=extract(1-side,true).arm_near
	layers.arm_far.fill_rect(Rect2i(0,0,34,25),Color(0,0,0,0))
	layers.leg_near=leg(false)
	layers.leg_far=leg(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for key in layers:
		var file: String=DIR+("left-" if not side else "right-")+key+".png"
		var status: Error=layers[key].save_png(file)
		assert(status==OK)
	return layers
