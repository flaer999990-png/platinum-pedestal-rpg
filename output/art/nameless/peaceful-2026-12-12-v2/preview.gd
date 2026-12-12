extends "res://output/art/nameless/peaceful-2026-12-12-v1/preview.gd"

# Тот же стенд и камера, принятый силуэт v1, новый мастер цвета.
const DEST := "res://output/art/nameless/peaceful-2026-12-12-v2/"
const SOURCE := DEST + "master.png"
const NAMES := ["left","right","left-diary","right-diary"]
var corner := Color("19141a")
var phase := [Vector2(0,0),Vector2(0,0),Vector2(0,0)]

func reference_frames() -> Array[Image]:
	var result: Array[Image] = []
	for name in NAMES:
		result.append(Image.load_from_file(OUT+name+".png"))
	return result

func save(img: Image, file: String) -> void:
	verify(img.save_png(DEST + file + ".png") == OK,file)
	if file == "comparison":
		comparison()

func comparison() -> void:
	var pair := Image.create_empty(1080,350,false,Image.FORMAT_RGBA8)
	var region := Rect2i(620,395,360,330)
	var index := 0
	for path in [DEST+"reference-2.png",DEST+"cave-left-diary.png",DEST+"cave-right-diary.png"]:
		var frame := Image.load_from_file(path)
		frame.convert(pair.get_format())
		pair.blit_rect(frame,region,Vector2i(index*360,10))
		index += 1
	save(pair.get_region(Rect2i(0,10,1080,330)),"review")
	var close := Image.create_empty(4*48,114,false,Image.FORMAT_RGBA8)
	index = 0
	for n in [2,3]:
		for base in [OUT,DEST]:
			var sample := Image.load_from_file(base+NAMES[n]+".png")
			close.blit_rect(sample,Rect2i(40,14,48,114),Vector2i(index*48,0))
			index += 1
	close.resize(1344,798,Image.INTERPOLATE_NEAREST)
	save(close,"detail")
	for n in 4:
		var frame := Image.load_from_file(DEST+"cave-"+NAMES[n]+".png")
		var v1 := Image.load_from_file(DEST+"reference-"+str(n)+".png")
		verify(frame.get_size()==Vector2i(1600,900),"Размер сцены")
		var first := 900
		var last := 0
		var same := true
		var changed := 0
		for y in range(400,730):
			for x in range(620,980):
				if frame.get_pixel(x,y) != v1.get_pixel(x,y):
					if x < 684 or x >= 780 or y < 458 or y > 687:
						same = false
					changed += 1
					first = mini(first,y)
					last = maxi(last,y)
		verify(same and changed > 0,"Изменения за границами фигуры")
		verify(first == 458 and last == 687,"Положение верхней и нижней границ")
		print(NAMES[n]," изменено пикселей на экране ",changed)

func pose(body: Image, book: Image, right: bool, journal: bool) -> Image:
	var result := super.pose(body,book,right,journal)
	var idx := int(right) + 2 * int(journal)
	var old := Image.load_from_file(OUT + NAMES[idx] + ".png")
	var diff := 0
	for y in CELL.y:
		for x in CELL.x:
			if result.get_pixel(x,y).a != old.get_pixel(x,y).a:
				diff += 1
	print(NAMES[idx]," разница масок ",diff)
	verify(diff == 0,"Изменение силуэта")
	if journal:
		var no_book := Image.load_from_file(DEST+NAMES[int(right)]+".png")
		var delta := 0
		var patch := Rect2i(Vector2i(63 if right else 57,41),book.get_size())
		for x in CELL.x:
			for y in CELL.y:
				if no_book.get_pixel(x,y) != result.get_pixel(x,y):
					verify(patch.has_point(Vector2i(x,y)),"Различие за границами дневника")
					delta += 1
		verify(delta>0,"Дневник не наложен")
	return result

func crop_art(_source: Image, region: Rect2i, height: int) -> Image:
	var color_source := Image.load_from_file(SOURCE)
	var idx := 2 if height==10 else int(region.position.x>0)
	var mask: Image
	if idx == 2:
		mask = Image.load_from_file(OUT+"diary.png")
	else:
		var cell := Image.load_from_file(OUT+NAMES[idx]+".png")
		mask = cell.get_region(cell.get_used_rect())
	var art := color_source.get_region(region)
	var solid := art.duplicate() as Image
	for y in solid.get_height():
		for x in solid.get_width():
			if solid.get_pixel(x,y).a < 0.6:
				solid.set_pixel(x,y,Color.TRANSPARENT)
	var bounds := solid.get_used_rect()
	verify(absf(float(bounds.size.x)/mask.get_width() - float(bounds.size.y)/height)<1.5,"Несоответствие масштаба по осям")
	var pitch := Vector2(bounds.size) / Vector2(mask.get_size())
	var best := -INF
	# Сдвиг сетки выбирается по совпадению силуэта с первым рисунком
	# и по контрасту исходного рисунка, попадающему в центр ячейки.
	for i in range(-4,5):
		for j in range(-4,5):
			var score := 0.0
			for y in mask.get_height():
				for x in mask.get_width():
					var at := Vector2i(Vector2(bounds.position)+(Vector2(x,y)+Vector2(0.5,0.5))*pitch)+Vector2i(i,j)
					var c := art.get_pixelv(at)
					var ref := mask.get_pixel(x,y)
					score -= absf(c.a-ref.a)*2.0
					if ref.a>0 and c.a>0.5:
						score -= absf(c.get_luminance()-ref.get_luminance())*0.55
						score += absf(c.get_luminance()-0.28)*0.20
			if score > best:
				best = score
				phase[idx] = Vector2(i,j)
	print("Сетка ",idx," ",bounds," шаг ",pitch," фаза ",phase[idx])
	var out := Image.create_empty(mask.get_width(),height,false,Image.FORMAT_RGBA8)
	for y in height:
		for x in mask.get_width():
			var ref := mask.get_pixel(x,y)
			if ref.a < 0.5: continue
			var center := Vector2i(Vector2(bounds.position)+(Vector2(x,y)+Vector2(0.5,0.5))*pitch + phase[idx])
			var px := art.get_pixelv(center)
			var c := px if px.a > 0.65 else ref
			# Используем исходные краски, сохраняя светлую ткань до кончиков пальцев.
			if idx < 2 and y >= 52 and y <= 62 and x>=20 and c.r - c.g > 0.12:
				c = Color("e7d5c9") if c.r>0.8 else ref
			if idx<2 and c.get_luminance()<0.142: c = corner
			c.a = 1.0
			out.set_pixel(x,y,c)
	return out
