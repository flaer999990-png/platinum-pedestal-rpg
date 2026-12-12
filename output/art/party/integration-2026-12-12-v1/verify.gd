extends "res://output/art/party/integration-2026-12-12-v1/bake.gd"

const GameGait := preload("res://scripts/hero_locomotion.gd")

func start() -> void:
	var atlas := GameGait.ATLAS.get_image()
	var reference := Image.load_from_file(V3+"walk.png")
	var source := Image.load_from_file(ATLAS_PATH)
	var args := OS.get_cmdline_user_args()
	var before := Image.load_from_file(args[0]) if args.size() else null
	var count := 0
	var unchanged := 0
	for side in 2:
		for variant in 4:
			for row in GameGait.ROWS:
				for frame in (8 if row==0 else GameGait.PHASES):
					var tag := str([side,variant,row,frame])
					var pos := Vector2i(frame+side*GameGait.PHASES,row+variant*GameGait.ROWS)
					var tile := Rect2i(pos*CELL,CELL)
					var pic := atlas.get_region(tile)
					if row not in ROWS and before:
						check(source.get_region(tile).get_data()==before.get_region(tile).get_data(),"Shift "+tag)
						unchanged+=1
					if side==0: pic.flip_x()
					if row in ROWS:
						check(shoulder_gaps(pic,side)==0,"Плечо "+tag)
						check(disconnected(pic)==0,"Силуэт "+tag)
					if row==0 or (row==1 and variant==1):
						var ref := idle(side,variant,frame) if row==0 else reference.get_region(Rect2i(Vector2i(frame,side)*CELL,CELL))
						# При импорте Godot заполняет RGB прозрачных пикселей цветом края.
						ref.convert(Image.FORMAT_RGBA8)
						ref.premultiply_alpha()
						pic.premultiply_alpha()
						check(pic.get_data()==ref.get_data(),"Импорт "+tag)
					count+=1
	print("cells=",count," unchanged=",unchanged," checks=",checks," errors=",failure_count)
	quit(1 if failure_count else 0)
