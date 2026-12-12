extends RefCounted

# Единая система координат для разметки. Правый вид взят из своей стойки.
const INPUT := "res://output/art/nameless/peaceful-2026-12-12-v2/"
const FOLDER := "res://output/art/nameless/stride-pilot-2026-12-12-v1/layers/"
var faces: Array[Image] = []
var book: Image

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	for side in ["left","right"]:
		var original := Image.load_from_file(INPUT+side+".png")
		var body := original.get_region(original.get_used_rect())
		if side=="right": body.flip_x()
		faces.append(body)
	book = Image.load_from_file(INPUT+"diary.png")

func blank() -> Image:
	return Image.create_empty(32,102,false,Image.FORMAT_RGBA8)

func interval(y: int, cuts: Array) -> Vector2i:
	for line in cuts:
		if y<=line[0]:
			return Vector2i(line[1],line[2])
	return Vector2i(-1,-1)

func arm_range(side: int,y: int) -> Vector2i:
	if y<22: return Vector2i(-1,-1)
	if side==0:
		return interval(y,[[24,21,28],[26,20,30],[28,21,29],[32,20,30],
			[36,19,30],[39,21,30],[43,23,29],[48,23,28],[51,23,27],
			[53,21,27],[56,20,27],[58,21,27],[60,22,26]])
	return interval(y,[[24,18,26],[28,18,28],[31,19,27],[36,19,28],
		[39,20,27],[42,21,27],[46,20,26],[49,20,26],[51,19,25],
		[54,18,25],[57,17,25],[59,18,25],[60,20,24]])

func arm(side: int) -> Image:
	var result := blank()
	for y in range(22,61):
		var span := arm_range(side,y)
		for x in range(span.x,span.y+1):
			result.set_pixel(x,y,faces[side].get_pixel(x,y))
	return result

func trouser(far: bool) -> Image:
	# Продлить материал брюк под подолом до бедра. Обе стопы в профиль.
	var leg := blank()
	var src := faces[0]
	for y in range(45,102):
		var row := y if y>=74 else 75+posmod(y,4)
		var left := 8 if y<74 else (7 if y<95 else 3)
		var right := 16 if y<96 else 15
		for x in range(left,right+1):
			var c := src.get_pixel(x,row)
			if c.a<0.5: continue
			if far: c = c.darkened(0.25)
			leg.set_pixel(x,y,c)
	return leg

func extract(side: int) -> Dictionary:
	var source := faces[side]
	var layers := {}
	for label in ["hair","head","hood","torso","shoulder","belt","gear","front","back","diary"]:
		layers[label] = blank()
	var n := side==1
	for y in range(75):
		var span := arm_range(side,y)
		for x in 32:
			var c := source.get_pixel(x,y)
			if y<14:
				var skin := (y>7 and x<20) or (y>3 and x<16)
				layers["head" if skin else "hair"].set_pixel(x,y,c)
				continue
			# Разделяем ближний рукав, дальнюю руку и скрытую часть туники.
			var edge := (interval(y,[[25,0,0],[32,9,0],[38,10,0],[43,9,0],[50,8,0],[60,7,0],[74,0,0]]).x)
			if y>=26 and y<61 and x<edge: continue
			if y>=35 and x>(25 if n else 26) and y<50: continue
			if y>=50 and y<61 and x>(27 if n else 29): continue
			if span.x>=0 and x>=span.x and x<=span.y:
				if y<28:
					layers.shoulder.set_pixel(x,y,c)
				if y<26 or x>26: continue
				# Закрытые сгибы заполняются образцами ткани из того же ряда.
				var sample_x := 16 - ((x-span.x)%5)
				if y<40: sample_x = 18 - ((x-span.x)%3)
				if y>=40 and y<=43: sample_x = 11 + ((x-span.x)%3)
				if y>44: sample_x = 16 - ((x-span.x)%4)
				c = source.get_pixel(sample_x,y).darkened(0.2)
			if c.a < 0.5: continue
			var key := "torso"
			if y<=22 and x>=20:
				key="hood"
			elif y>=40 and y<=43:
				key="belt"
			elif y>=44:
				key="front" if x<17 else "back"
			if y>=63:
				var bottom := [0,0,0,0,0,73,71,70,69,68,67,66,65,66,65,64,63,64,65,66,66,66,66,67,67,68,68,69,70,71,68,66]
				if n: bottom=[0,0,0,0,65,67,69,70,71,70,69,68,68,67,66,65,66,67,66,66,66,66,67,68,68,69,70,70,70,68,68,67]
				if y>bottom[x]: continue
			layers[key].set_pixel(x,y,c)
	# Снаряжение отдельно от ткани, запас за поясом.
	var gear_x := 9 if n else 18
	for y in range(39,53):
		var dx := roundi((y-39)*0.20)
		for x in range(gear_x+dx,gear_x+dx+4):
			var a := arm_range(side,y)
			if x>=a.x and x<=a.y: continue
			if n and x<9: continue
			var original := source.get_pixel(x,y)
			if original.a==0: continue
			layers.gear.set_pixel(x,y,original)
			var key := "torso" if y<40 else ("belt" if y<44 else ("front" if x<17 else "back"))
			layers[key].set_pixel(x,y,source.get_pixel(14 if n else 16,y))
	var journal := book.duplicate() as Image
	if n: journal.flip_x()
	layers.diary.blit_rect(journal,Rect2i(Vector2i.ZERO,journal.get_size()),Vector2i(7 if n else 9,21))
	layers.arm_near = arm(side)
	layers.arm_far = arm(1-side)
	layers.leg_near = trouser(false)
	layers.leg_far = trouser(true)
	var prefix := "right-" if n else "left-"
	for key in layers:
		var file: String = FOLDER + prefix + key + ".png"
		if not FileAccess.file_exists(file):
			var status: Error = layers[key].save_png(file)
			assert(status == OK)
		else:
			layers[key] = Image.load_from_file(file)
	return layers
