extends "res://output/art/party/stances-2026-12-12-v1/review.gd"

const DEST := "res://output/art/party/stances-2026-12-12-v2/"
const SUFFIXES := ["","-diary","-empty","-empty-diary"]

func save(pic: Image, label: String) -> void:
	verify(pic.save_png(DEST+label+".png")==OK,label)

func in_head(x: int,y: int) -> bool:
	# Маска правой головы заканчивается под подбородком. Капюшон и шея остаются из v1.
	return (x>=53 and x<=75 and y>=20 and y<=32) or (y==33 and x>=58 and x<=69) or (y==34 and x>=65 and x<=69)

func run() -> void:
	var strip := Image.create_empty(104,114,false,Image.FORMAT_RGBA8)
	strip.fill(Color("746963"))
	var close := Image.create_empty(64,28,false,Image.FORMAT_RGBA8)
	close.fill(Color("746963"))
	var variants := Image.create_empty(184,220,false,Image.FORMAT_RGBA8)
	var head := Image.create_empty(128,136,false,Image.FORMAT_RGBA8)
	var ref := Image.load_from_file(DIR+"hero-left.png")
	ref.convert(Image.FORMAT_RGBA8)
	for y in range(20,35):
		for x in range(53,76):
			if in_head(x,y):
				head.set_pixel(x,y,ref.get_pixel(128-x,y))
	save(head,"head-right")
	for s in 2:
		for v in 4:
			var label: String=LABELS[s]+SUFFIXES[v]
			var src := Image.load_from_file(DIR+label+".png")
			src.convert(Image.FORMAT_RGBA8)
			var pic := src.duplicate() as Image
			if s==1:
				for y in range(20,35):
					for x in range(53,76):
						if in_head(x,y): pic.set_pixel(x,y,head.get_pixel(x,y))
			save(pic,label)
			var baked := Image.load_from_file(DEST+label+".png")
			baked.convert(Image.FORMAT_RGBA8)
			var changes := 0
			for y in 136:
				for x in 128:
					var c := baked.get_pixel(x,y)
					verify(c.a==0 or c.a==1,"Альфа "+label)
					if s==1 and in_head(x,y):
						verify(c==ref.get_pixel(128-x,y),"Эталон "+label)
					if c!=src.get_pixel(x,y):
						changes+=1
						verify(s==1 and in_head(x,y),"Вне головы "+label)
			verify((changes>0)==(s==1),label)
			print(label," изменено ",changes)
			verify(baked.get_used_rect()==src.get_used_rect(),"Границы "+label)
			variants.blit_rect(baked,Rect2i(41,16,46,110),Vector2i(v*46,s*110))
			if v==1: frames.append(baked)
			if v==0:
				strip.blend_rect(baked,Rect2i(38,12,52,114),Vector2i(s*52,0))
				close.blend_rect(baked,Rect2i(48,16,32,28),Vector2i(s*32,0))
	strip.resize(624,684,Image.INTERPOLATE_NEAREST)
	save(strip,"detail")
	close.resize(768,336,Image.INTERPOLATE_NEAREST)
	save(close,"faces")
	variants.resize(736,880,Image.INTERPOLATE_NEAREST)
	save(variants,"equipment")
	await chamber()
	var pair := Image.create_empty(640,300,false,Image.FORMAT_RGBA8)
	for n in 2:
		var file: String=["new-left.png","new-right.png"][n]
		var pic := Image.load_from_file(DEST+file)
		var prev := Image.load_from_file(DIR+file)
		var changed := 0
		for x in range(400,645):
			for y in range(425,720):
				if pic.get_pixel(x,y)!=prev.get_pixel(x,y):
					changed+=1
					verify(n==1 and Rect2i(554,457,54,36).has_point(Vector2i(x,y)),"Сдвиг на экране")
		print(file," изменено на экране ",changed)
		verify((changed>0)==(n==1),"Сравнение с v1")
		pic.convert(Image.FORMAT_RGBA8)
		pair.blit_rect(pic,Rect2i(360,425,320,300),Vector2i(n*320,0))
	save(pair,"pair")
	quit(int(failed))
