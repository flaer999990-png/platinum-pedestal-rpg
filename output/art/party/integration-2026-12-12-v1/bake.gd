extends "res://output/art/party/walk-2026-12-12-v3/review.gd"

const ATLAS_PATH := "res://assets/prologue/animation/hero_locomotion.png"
const CANDIDATE := "res://.tmp/nm-candidate.png"
const CELL := Vector2i(128,136)
const TILE := Rect2i(Vector2i.ZERO,CELL)
const SUFFIX := ["","-diary","-empty","-empty-diary"]
const ROWS := [0,1,4,5]

func idle(side: int, variant: int, frame: int) -> Image:
	var label := "hero-right" if side else "hero-left"
	var pic := Image.load_from_file(Body.INPUT+label+SUFFIX[variant]+".png")
	pic.convert(Image.FORMAT_RGBA8)
	# Вдох на одну строку между шеей и поясом. Лицо и подошвы неподвижны.
	if frame in [3,4,5]:
		pic.blit_rect(pic.get_region(Rect2i(0,36,128,24)),Rect2i(0,0,128,24),Vector2i(0,35))
	return pic

func set_gait(rig: Lean, row: int, frame: int) -> void:
	var travel := (2.0+frame/8.0)*Walker.STEP
	if row==1:
		rig.pose(travel,COUNT)
		return
	# Начало и остановка сохраняют фазу ног. Ткань и шея следуют за позвоночником.
	var strength := 0.27 if row==4 else 0.65
	var parts := rig.joints.values()
	parts.append_array([rig.spine.get_node("Shirt"),rig.journal,rig.hips.get_node("Belt")])
	rig.pose(0.0,COUNT)
	var rest := {}
	for part in parts: rest[part]=part.transform
	rig.pose(travel,COUNT)
	for part in parts:
		part.transform=rest[part].interpolate_with(part.transform,strength)
	for i in 2:
		var limb: Dictionary = rig.limbs[i]
		var boot: Bone2D = limb.ankle
		var bottom := maxf(boot.to_global(Roll.HEEL).y,boot.to_global(Roll.TOE).y)
		var floor_y := 102.0-(0.8 if i==0 else 0.0)
		var lift: float = (floor_y-rig.soles[i].y)*strength
		limb.hip.position.y+=rig.global_position.y+floor_y-102.0-lift-bottom
		limb.hip.position.x+=(6.0 if i else -6.0)*(1.0-strength)

func start() -> void:
	var stage := create_view(CELL,true)
	var sheet := Image.load_from_file(ATLAS_PATH)
	var ref := Image.load_from_file(V3+"walk.png")
	ref.convert(Image.FORMAT_RGBA8)
	if sheet.get_size()!=Vector2i(4096,3808):
		quit(1)
		return
	var count := 0
	for side in 2:
		var rig := Lean.new()
		stage.add_child(rig)
		rig.position=Vector2(64,122)
		rig.build(side,layers_for(side))
		for row in ROWS:
			for frame in (8 if row==0 else PHASES):
				if row: set_gait(rig,row,frame)
				var feet := PackedByteArray()
				for variant in 4:
					var tag := "side=%d row=%d frame=%d variant=%d"%[side,row,frame,variant]
					var pic: Image
					if row==0:
						pic=idle(side,variant,frame)
					else:
						rig.journal.visible=bool(variant&1)
						rig.gear.visible=not bool(variant&2)
						await RenderingServer.frame_post_draw
						pic=stage.get_texture().get_image()
						pic.convert(Image.FORMAT_RGBA8)
					var bounds := pic.get_used_rect()
					check(bounds.size.y>=88 and Rect2i(1,1,126,134).encloses(bounds),"Граница "+tag)
					if row==1 and variant==1:
						var expected := ref.get_region(Rect2i(Vector2i(frame,side)*CELL,CELL))
						check(pic.get_data()==expected.get_data(),"Эталон v3 "+tag)
					check(shoulder_gaps(pic,side)==0,"Плечо "+tag)
					check(disconnected(pic)==0,"Контур "+tag)
					if row==1 or row==0:
						check(absi(bounds.end.y-122)<=1,"Пол "+tag)
					var legs := pic.get_region(Rect2i(0,83,128,53)).get_data()
					if variant==0: feet=legs
					else: check(feet==legs,"Снаряжение меняет ноги "+tag)
					if side==0: pic.flip_x()
					sheet.blit_rect(pic,TILE,Vector2i(frame+side*PHASES,row+variant*7)*CELL)
					count+=1
		rig.free()
	stage.free()
	check(sheet.detect_alpha()==Image.ALPHA_BIT,"Альфа")
	if failure_count==0: check(sheet.save_png(CANDIDATE)==OK,"Запись атласа")
	print("cells=",count," checks=",checks," errors=",failure_count)
	quit(1 if failure_count else 0)
