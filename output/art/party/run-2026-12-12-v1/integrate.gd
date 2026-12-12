extends SceneTree

const Gait := preload("res://scripts/hero_locomotion.gd")
const TRIAL := "res://output/art/party/run-2026-12-12-v1/run.png"
const TARGET := "res://assets/prologue/animation/hero_locomotion.png"
const STAGED := "res://.tmp/nm-run-atlas.png"
const ROWS := [2,3,6]
const CELL := Vector2i(128,136)

static func merge(dst: Image, src: Image) -> bool:
	if dst.get_size()!=Vector2i(4096,3808) or src.get_size()!=Vector2i(4096,1632): return false
	if src.detect_alpha()!=Image.ALPHA_BIT or src.get_format()!=dst.get_format(): return false
	for variant in 4:
		for i in ROWS.size():
			var strip := Rect2i(0,(variant*3+i)*CELL.y,4096,CELL.y)
			dst.blit_rect(src,strip,Vector2i(0,(variant*Gait.ROWS+ROWS[i])*CELL.y))
	return true

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var src := Image.load_from_file(TRIAL)
	var atlas := Image.load_from_file(TARGET)
	if args.size()==1 and args[0]=="--stage":
		if merge(atlas,src) and atlas.save_png(STAGED)==OK:
			print("384 кадра подготовлены в ",STAGED)
			quit()
		else: quit(1)
		return
	if args.size()!=1:
		printerr("Нужен путь к исходному атласу или --stage")
		quit(1)
		return
	var before := Image.load_from_file(args[0])
	var game := Gait.ATLAS.get_image()
	var errors := 0
	var kept := 0
	var placed := 0
	if not merge(before,src) or before.get_data()!=atlas.get_data():
		printerr("Нарушена разметка атласа или изменены другие строки")
		quit(1)
		return
	for variant in 4:
		for row in Gait.ROWS:
			for side in 2:
				for phase in (8 if row==0 else Gait.PHASES):
					var col := side*Gait.PHASES+phase
					var rect := Rect2i(Vector2i(col,variant*Gait.ROWS+row)*CELL,CELL)
					var pic := game.get_region(rect)
					var expected: Image
					if row in ROWS:
						var y := 3*variant+ROWS.find(row)
						expected=src.get_region(Rect2i(Vector2i(col,y)*CELL,CELL))
						placed+=1
					else:
						expected=before.get_region(rect)
						kept+=1
					# Импорт Godot заполняет RGB прозрачных полей для фильтрации.
					pic.premultiply_alpha()
					expected.premultiply_alpha()
					if pic.get_data()!=expected.get_data():
						if errors<4: printerr("Импорт ",variant," ",row," ",side," ",phase)
						errors+=1
	print("Shift=",placed," unchanged=",kept," errors=",errors)
	quit(0 if placed==384 and kept==448 and errors==0 else 1)
