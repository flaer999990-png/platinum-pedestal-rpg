extends "res://output/art/nameless/run-pilot-2026-12-12-v1/review.gd"

const Trial := preload("res://output/art/party/run-2026-12-12-v1/run.gd")
const HERE := "res://output/art/party/run-2026-12-12-v1/"
const ROWS := [2,3,6]
const CELL := Vector2i(128,136)
const TILE := Rect2i(Vector2i.ZERO,CELL)
var metrics := PackedStringArray(["side,row,frame,shoulder_lead,head_lead,near_elbow_deg,far_elbow_deg"])
var rendered := 0

func gap_count(pic: Image, side: int, y_shift: int) -> int:
	var result := 0
	for y in range(34+y_shift,48+y_shift):
		var state := 0
		for x in range(60,89):
			if pic.get_pixel(127-x if side else x,y).a>0.5:
				if state==2:
					if OS.get_cmdline_user_args().has("--trace"): print("seam ",x," ",y," line ",y-y_shift)
					result+=1
					break
				state=1
			elif state==1: state=2
	return result

func start() -> void:
	var stage := create_view(CELL,true)
	var sheet := Image.create_empty(4096,136*12,false,Image.FORMAT_RGBA8)
	var poses := Image.create_empty(72*8,116*4,false,Image.FORMAT_RGBA8)
	poses.fill(Color("776c67"))
	for side in 2:
		var actor := Trial.new()
		stage.add_child(actor)
		actor.position=Vector2(64,122)
		actor.setup(side)
		verify_cycle(actor)
		await test_run(stage,actor)
		for row in ROWS:
			var head_range := []
			for j in 16:
				actor.sample_row(row,j)
				var mid: Vector2=(actor.limbs[1].upper.global_position+actor.limbs[0].upper.global_position)*0.5
				var advance := (mid.x-actor.hips.global_position.x)*(2*side-1)
				var head_lead := (actor.head.global_position.x-actor.hips.global_position.x)*(2*side-1)
				head_range.append(head_lead)
				check(advance>1.0,"Завал назад")
				metrics.append("%d,%d,%d,%.3f,%.3f,%.3f,%.3f"%[side,row,j,advance,head_lead,rad_to_deg(actor.limbs[1].elbow.rotation),rad_to_deg(actor.limbs[0].elbow.rotation)])
				actor.sample_row(6 if row==3 else 3,(j+7)%16)
				actor.sample_row(row,j)
				var repeat_mid: Vector2=(actor.limbs[1].upper.global_position+actor.limbs[0].upper.global_position)*0.5
				check(mid.distance_to(repeat_mid)<0.001,"Смещение плеча")
				var variants := []
				var base := PackedByteArray()
				for variant in 4:
					actor.journal.visible=bool(variant&1)
					actor.gear.visible=not bool(variant&2)
					await RenderingServer.frame_post_draw
					var pic := stage.get_texture().get_image()
					pic.convert(Image.FORMAT_RGBA8)
					var bounds := pic.get_used_rect()
					var tag := str([side,row,j,variant])
					check(bounds.size.y>85 and Rect2i(1,1,126,134).encloses(bounds),"Граница "+tag)
					var gaps := gap_count(pic,side,roundi(actor.hips.position.y-49.1))
					var loose := disconnected(pic)
					if (gaps or loose) and variant==1: print("шов=",gaps," контур=",loose," ",tag)
					check(gaps==0 and loose==0,"Плечо и контур "+tag)
					if row==3:
						if j%8<=5: check(absi(bounds.end.y-122)<=1,"Опора "+tag)
						if j%8==7: check(122-bounds.end.y>=2,"Полёт "+tag)
					var legs := pic.get_region(Rect2i(0,83,128,53)).get_data()
					if variant==0: base=legs
					else: check(base==legs,"Снаряжение меняет ноги "+tag)
					check(not pic.get_data() in variants,"Комплект "+tag)
					variants.append(pic.get_data())
					if row==3 and variant==1:
						poses.blend_rect(pic,Rect2i(28,11,72,116),Vector2i((j%8)*72,(2*side+int(j/8))*116))
					if side==0: pic.flip_x()
					sheet.blit_rect(pic,TILE,Vector2i(side*16+j,variant*3+ROWS.find(row))*CELL)
					rendered+=1
			check(head_range.max()-head_range.min()<=1.05,"Рывок головы")
		actor.free()
	stage.free()
	poses.resize(1152,928,Image.INTERPOLATE_NEAREST)
	check(poses.save_png(HERE+"phases.png")==OK,"Лист")
	check(sheet.detect_alpha()==Image.ALPHA_BIT and rendered==384,"Прозрачность и число ячеек")
	for file in ["contacts","motion"]:
		var data := contact_log if file=="contacts" else metrics
		var handle := FileAccess.open(HERE+file+".csv",FileAccess.WRITE)
		handle.store_string("\n".join(data)+"\n")
		handle.close()
	check(FileAccess.get_file_as_bytes(HERE+"contacts.csv")==FileAccess.get_file_as_bytes(DEST+"contacts.csv"),"Опоры и колени принятого бега")
	print("cells=",rendered," samples=",sample_count," IK=",peak," drift=",max_delta," contact=",max_gap," hits=",real_hits)
	if failure_count==0: check(sheet.save_png(HERE+"run.png")==OK,"Запись атласа")
	print("checks=",checks," errors=",failure_count)
	quit(1 if failure_count else 0)
