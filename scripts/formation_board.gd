extends Control

signal cell_chosen(cell: int)
signal cell_inspected(cell: int)

const Art = preload("res://scripts/formation_art.gd")
const Result = preload("res://scenes/floating_result.tscn")
const GOLD := Color("#e8b96c")
const CYAN := Color("#91d6cc")
const RED := Color("#e57765")
const STONE := Color("#a49d90")
const INK := Color("#15171d")

var model
var targets: Array = []
var hovered := 0
var animated := {}
var motion := 0.0
var clock := 0.0
var windup_id := ""
var windup_kind := ""
var windup_until := 0.0
var action_target := 0
var camera_x := -1.0
var camera_target := 0.0
var manual_until := 0.0
var _previous_actor := ""
var _pointer := Vector2(-1,-1)
var _hits: Dictionary = {}
var _result_nodes: Array[Node2D] = []
var _fallen: Array[Dictionary] = []

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	mouse_exited.connect(_clear_hover)
	resized.connect(queue_redraw)

func reset_presentation() -> void:
	animated.clear()
	_hits.clear()
	_fallen.clear()
	for node in _result_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_result_nodes.clear()
	camera_x = -1.0
	manual_until = 0.0
	_previous_actor = ""
	windup_id = ""
	windup_kind = ""
	windup_until = 0.0
	action_target = 0
	_pointer = Vector2(-1,-1)
	targets.clear()
	motion = 0.0
	hovered = 0
	if model != null:
		camera_target = _party_center()
		camera_x = _clamp_camera(camera_target)
	queue_redraw()

func _pitch() -> float:
	return maxf(94.0, size.x/12.0)

func _ground() -> float:
	return size.y * 0.77

func _clamp_camera(value: float) -> float:
	var extent := float(model.width)*_pitch()
	return clampf(value,size.x*0.5,maxf(size.x*0.5,extent-size.x*0.5))

func _party_center() -> float:
	var left := float(model.width)
	var right := 1.0
	var found := false
	for unit in model.units:
		if unit.hp > 0 and unit.team == "player":
			left = minf(left,float(unit.pos))
			right = maxf(right,float(unit.pos)+float(unit.size)-1.0)
			found = true
	return (left+right-1.0)*0.5*_pitch() if found else float(model.width)*_pitch()*0.5

func focus_cell(cell: int, immediate := false) -> void:
	if model == null:
		return
	camera_target = _clamp_camera((cell-0.5)*_pitch())
	manual_until = clock + 1.0
	if immediate or camera_x < 0.0:
		camera_x = camera_target

func pan(amount: float) -> void:
	if model == null:
		return
	camera_target = _clamp_camera(camera_target+amount*_pitch())
	manual_until = clock + 5.0

func show_windup(unit_id: String, kind: String) -> void:
	windup_id = unit_id
	windup_kind = kind
	windup_until = clock + 0.9
	if model != null:
		var actor: Dictionary = model.unit_by_id(unit_id)
		if not actor.is_empty():
			_ensure_visible(int(actor.pos))

func show_result(entry: Dictionary) -> void:
	var node: Node2D = Result.instantiate()
	node.configure(entry)
	var cell := int(entry.get("cell",entry.get("pos",1)))
	var unit: Dictionary = model.unit_by_id(str(entry.get("id",""))) if model != null else {}
	var height := 140.0
	if not unit.is_empty():
		height = _render_size(unit).y
		_hits[str(unit.id)] = {"until":clock+0.38,"kind":entry.get("kind","damage")}
		if unit.hp <= 0 and entry.get("kind","") == "damage":
			_fallen.append({"unit":unit.duplicate(),"until":clock+0.55})
	node.set_meta("cell",cell)
	node.set_meta("span",int(unit.get("size",1)))
	node.set_meta("height",height+30.0)
	node.set_meta("offset",Vector2.ZERO)
	add_child(node)
	# Prefer the space above the target, then find a separate readable lane.
	var offsets := [Vector2.ZERO,Vector2(0,-64),Vector2(0,64),Vector2(108,0),Vector2(-108,0),Vector2(108,64),Vector2(-108,64)]
	for offset in offsets:
		node.set_meta("offset",offset)
		node.position = _result_position(node)
		var area: Rect2 = node.visual_rect()
		area.position += node.position
		var overlaps := false
		for other in _result_nodes:
			if not is_instance_valid(other) or other.is_queued_for_deletion():
				continue
			var other_area: Rect2 = other.visual_rect()
			other_area.position += other.position
			if area.intersects(other_area):
				overlaps = true
				break
		if not overlaps:
			break
	_result_nodes.append(node)
	node.position = _result_position(node)
	_ensure_visible(cell)

func _result_position(node: Node2D) -> Vector2:
	var span := float(node.get_meta("span",1))
	var point := cell_center(int(node.get_meta("cell"))) + Vector2((span-1.0)*_pitch()*.5,-float(node.get_meta("height")))
	point += Vector2(node.get_meta("offset",Vector2.ZERO))
	var bounds: Rect2 = node.visual_rect()
	point.x = clampf(point.x,bounds.size.x*.5+4.0,size.x-bounds.size.x*.5-4.0)
	# Leave room for both the rise and the top line while the board clips children.
	point.y = clampf(point.y,88.0,size.y-78.0)
	return point

func _ensure_visible(cell: int) -> void:
	var world_x := (cell-0.5)*_pitch()
	var margin := size.x*0.32
	if world_x < camera_target-margin:
		camera_target = _clamp_camera(world_x+margin)
	elif world_x > camera_target+margin:
		camera_target = _clamp_camera(world_x-margin)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or model == null:
		return
	clock += delta
	if camera_x < 0.0:
		camera_target = _clamp_camera(_party_center())
		camera_x = camera_target
	if str(model.active_id) != _previous_actor:
		_previous_actor = str(model.active_id)
		if clock >= manual_until:
			camera_target = _clamp_camera(_party_center())
			var actor: Dictionary = model.active_unit()
			if not actor.is_empty():
				_ensure_visible(int(actor.pos))
	if not animated.is_empty() and clock >= manual_until:
		_ensure_visible(int(animated.get("to",1)))
	if mouse_filter != Control.MOUSE_FILTER_IGNORE and _pointer.y >= 0.0 and _pointer.y < size.y-48:
		if _pointer.x >= 0.0 and _pointer.x < 34.0:
			pan(-delta*5.0)
		elif _pointer.x > size.x-34.0 and _pointer.x <= size.x:
			pan(delta*5.0)
	camera_x = lerpf(camera_x,camera_target,1.0-exp(-delta*7.0))
	for index in range(_fallen.size()-1,-1,-1):
		if clock >= float(_fallen[index].until):
			_fallen.remove_at(index)
	for index in range(_result_nodes.size()-1,-1,-1):
		var node := _result_nodes[index]
		if not is_instance_valid(node):
			_result_nodes.remove_at(index)
		else:
			node.position = _result_position(node)
	queue_redraw()

func cell_center(cell: int) -> Vector2:
	var camera := camera_x if camera_x >= 0 else _clamp_camera(_party_center())
	return Vector2((cell-0.5)*_pitch()-camera+size.x*0.5,_ground())

func _gui_input(event: InputEvent) -> void:
	if model == null:
		return
	if event is InputEventMouse:
		_pointer = event.position
		if event is InputEventMouseButton and event.pressed:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				pan(-1.5 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.5)
				accept_event()
				return
			if event.button_index == MOUSE_BUTTON_LEFT and event.position.y > size.y-37:
				var ratio := clampf((event.position.x-32.0)/(size.x-64.0),0.0,0.999)
				focus_cell(1+floori(ratio*float(model.width)),true)
				accept_event()
				return
		var camera := camera_x if camera_x >= 0 else _clamp_camera(_party_center())
		var world_x: float = event.position.x+camera-size.x*0.5
		var cell := clampi(1+floori(world_x/_pitch()),1,model.width)
		if event is InputEventMouseMotion and hovered != cell:
			hovered = cell
			cell_inspected.emit(cell)
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			cell_chosen.emit(cell)
			accept_event()

func _clear_hover() -> void:
	hovered = 0
	_pointer = Vector2(-1,-1)
	cell_inspected.emit(0)

func _draw() -> void:
	if model == null or model.width < 1:
		return
	var pitch := _pitch()
	_draw_track(pitch)
	for cell in range(1,model.width+1):
		_draw_cell(cell,pitch)
	if not str(model.wave_notice).is_empty():
		var arrivals: Dictionary = {}
		for arrival in model.pending_wave_entries():
			var pos := int(arrival.pos)
			arrivals[pos] = int(arrivals.get(pos,0))+1
		for pos in arrivals:
			_caption(cell_center(int(pos))+Vector2(-pitch*0.5,-28),"ВХОД ×%d" % int(arrivals[pos]),pitch,RED,13)
	for unit in model.units:
		if unit.hp <= 0:
			continue
		if unit.jump > 0:
			_draw_intent(unit,pitch)
		if unit.guard > 0:
			_draw_guard(unit,pitch)
	for fallen in _fallen:
		_draw_unit(fallen.unit,pitch,clampf((float(fallen.until)-clock)/0.55,0.0,1.0))
	for unit in model.units:
		if unit.hp > 0:
			_draw_unit(unit,pitch)
	_draw_impact()
	_draw_overview()

func _draw_track(pitch: float) -> void:
	var start := cell_center(1)-Vector2(pitch*0.5,0)
	var end := cell_center(model.width)+Vector2(pitch*0.5,0)
	var rect := Rect2(start-Vector2(0,5),Vector2(end.x-start.x,30))
	draw_rect(rect,Color("#252733"))
	draw_rect(Rect2(rect.position+Vector2(0,4),Vector2(rect.size.x,11)),Color("#4d4a52"))
	draw_line(start+Vector2(0,-5),end+Vector2(0,-5),Color("#8b7b71"),3)
	draw_line(start+Vector2(0,23),end+Vector2(0,23),Color("#11141d"),5)
	for cell in range(1,model.width+1):
		var point := cell_center(cell)
		draw_line(point+Vector2(-pitch*.5,4),point+Vector2(-pitch*.5,25),Color("#151720"),3)
		draw_line(point+Vector2(-pitch*.5,-5),point+Vector2(-pitch*.5,4),Color("#b2a09a"),2)
		draw_rect(Rect2(point+Vector2(-pitch*.38,25),Vector2(pitch*.22,4)),Color("#423d45"))

func _draw_cell(cell: int,pitch: float) -> void:
	var point := cell_center(cell)
	if point.x < -pitch or point.x > size.x+pitch:
		return
	var unit: Dictionary = model.unit_at(cell)
	var active := not unit.is_empty() and str(unit.id) == str(model.active_id)
	var legal := targets.has(cell)
	var color := CYAN if legal else (GOLD if active else STONE.darkened(.36))
	if hovered == cell:
		color = color.lightened(.23)
	if active or legal or hovered == cell:
		draw_rect(Rect2(point+Vector2(-pitch*.5,-5),Vector2(pitch,23)),Color(color,.17))
		draw_line(point+Vector2(-pitch*.48,-5),point+Vector2(pitch*.48,-5),color,3)
	var tab := Rect2(point+Vector2(-15,31),Vector2(30,21))
	draw_rect(tab,Color(INK,.94))
	draw_rect(tab,color,false,1)
	draw_string(ThemeDB.fallback_font,tab.position+Vector2(0,16),str(cell),HORIZONTAL_ALIGNMENT_CENTER,30,13,color)

func _draw_overview() -> void:
	var y := size.y-24.0
	var bar := Rect2(32,y,size.x-64,17)
	draw_rect(bar,Color(INK,.90))
	var step := bar.size.x/float(model.width)
	for cell in range(1,model.width+1):
		var unit: Dictionary = model.unit_at(cell)
		var color := Color("#3d404c")
		if not unit.is_empty():
			color = CYAN if unit.team == "player" else RED
		if targets.has(cell):
			color = GOLD
		draw_rect(Rect2(bar.position+Vector2((cell-1)*step+2,3),Vector2(step-4,9)),color)
	var left := (camera_x-size.x*.5)/(float(model.width)*_pitch())
	var fraction := size.x/(float(model.width)*_pitch())
	draw_rect(Rect2(bar.position+Vector2(left*bar.size.x,-2),Vector2(fraction*bar.size.x,21)),GOLD,false,1)
	_caption(Vector2(32,y-8),"ПОЛЕ 1-20   ·   колёсико или края экрана - обзор",size.x-64,STONE,11)

func _draw_intent(unit: Dictionary,pitch: float) -> void:
	var color := RED if unit.team == "enemy" else GOLD
	var start := cell_center(unit.pos)
	var end := cell_center(unit.jump)
	var height := minf(160.0,absf(end.x-start.x)*.46)
	for index in range(0,32,2):
		var a := float(index)/32.0
		var b := float(index+1)/32.0
		draw_line(start.lerp(end,a)-Vector2(0,sin(a*PI)*height+18),start.lerp(end,b)-Vector2(0,sin(b*PI)*height+18),color,3)
	var tip := end+Vector2(0,-12)
	draw_colored_polygon(PackedVector2Array([tip,tip+Vector2(-7,-12),tip+Vector2(7,-12)]),color)
	_caption(end+Vector2(-pitch*.5,-42),"ПРЫЖОК",pitch,color,13)

func _draw_guard(unit: Dictionary,pitch: float) -> void:
	var point := cell_center(unit.guard)+Vector2(0,16)
	var source := cell_center(unit.pos)+Vector2(0,16)
	draw_line(source,point,CYAN,2)
	draw_colored_polygon(PackedVector2Array([point+Vector2(-9,-7),point+Vector2(9,-7),point+Vector2(8,3),point+Vector2(0,10),point+Vector2(-8,3)]),CYAN)
	_caption(point+Vector2(-pitch*.5,-31),"ПЕРЕХВАТ",pitch,CYAN,12)

func _render_size(unit: Dictionary) -> Vector2:
	var sprite: Texture2D = Art.sprite(str(unit.kind))
	if sprite == null:
		return Vector2(100,160)
	var height := minf(float(Art.HEIGHT.get(unit.kind,235.0)),size.y*.57)
	var frame := sprite.get_size()
	var width_cells := 2.0 if str(unit.kind) == "support" else maxf(1.35,float(unit.size)*1.30)
	var factor := minf(height/frame.y,_pitch()*width_cells/frame.x)
	return (frame*factor).round()

func _facing(unit: Dictionary) -> int:
	var nearest := 99999
	var face := 1 if unit.team == "player" else -1
	for foe in model.units:
		if foe.hp > 0 and foe.team != unit.team:
			var distance := absi(int(foe.pos)-int(unit.pos))
			if distance < nearest:
				nearest = distance
				face = signi(int(foe.pos)-int(unit.pos))
	return face

func _presentation_facing(unit: Dictionary) -> int:
	if str(unit.id) == str(animated.get("id","")):
		var direction := signi(int(animated.get("to",unit.pos))-int(animated.get("from",unit.pos)))
		if direction != 0:
			return direction
	if str(unit.id) == str(animated.get("defender_id","")):
		var direction := signi(int(animated.get("to",unit.pos))-int(unit.pos))
		if direction != 0:
			return direction
	if windup_id == str(unit.id) and clock < windup_until and windup_kind in ["attack","defense"] and action_target > 0:
		var direction := signi(action_target-int(unit.pos))
		if direction != 0:
			return direction
	if unit.jump > 0:
		return signi(int(unit.jump)-int(unit.pos))
	if unit.guard > 0:
		return signi(int(unit.guard)-int(unit.pos))
	return _facing(unit)

func _draw_unit(unit: Dictionary,pitch: float,fade := 1.0) -> void:
	var sprite: Texture2D = Art.sprite(str(unit.kind))
	if sprite == null:
		return
	var feet := cell_center(unit.pos)+Vector2((int(unit.size)-1)*pitch*.5,-6)
	var render_size := _render_size(unit)
	var pose := 1.0
	var facing := _presentation_facing(unit)
	if unit.guard > 0:
		pose = .95
	if unit.jump > 0:
		pose = .91
	if str(unit.id) == str(animated.get("id","")):
		var source := cell_center(int(animated.from))+Vector2((int(unit.size)-1)*pitch*.5,-6)
		var dest := cell_center(int(animated.to))+Vector2((int(unit.size)-1)*pitch*.5,-6)
		match animated.type:
			"jump":
				feet = source.lerp(dest,motion)-Vector2(0,sin(PI*motion)*130)
			"step", "swap", "rush":
				feet = source.lerp(dest,motion)-Vector2(0,sin(PI*motion)*(4 if animated.type != "rush" else 9))
			"intercept":
				var flight := minf(motion/.55,(1-motion)/.45)
				feet = source.lerp(dest,.84*flight)-Vector2(0,sin(PI*flight*.84)*112)
			"attack":
				feet = source+Vector2(signf(dest.x-source.x)*23*sin(PI*motion),0)
	elif animated.get("defender_id","") == unit.id:
		feet.x += facing*pitch*.3*sin(PI*motion)
		pose = .87
	elif animated.get("swap_id","") == unit.id:
		feet.x = lerpf(cell_center(int(animated.to)).x,cell_center(int(animated.from)).x,motion)
	if windup_id == str(unit.id) and clock < windup_until:
		if windup_kind == "duck_success":
			pose *= .66
		elif windup_kind != "duck":
			feet.x -= facing*4.0*sin((1.0-(windup_until-clock)/.9)*PI)
	if animated.get("id","") != unit.id:
		feet.y -= floor(sin(clock*2.1+float(unit.pos))*.8)
	var tint := Color.WHITE
	if _hits.has(str(unit.id)):
		var hit: Dictionary = _hits[str(unit.id)]
		var remaining := float(hit.until)-clock
		if remaining > 0:
			if hit.kind == "damage":
				feet.x += sin(clock*58.0)*remaining*9.0
				tint = Color(1.0,.62+remaining,.58+remaining)
			else:
				tint = Color(.8+remaining*.4,1.0,.83+remaining*.3)
	tint.a = fade
	if fade < 1.0:
		feet.y += (1.0-fade)*18.0
	render_size.y = round(render_size.y*pose)
	var rect := Rect2(Vector2(-render_size.x*.5,-render_size.y).round(),render_size)
	var color := GOLD if str(unit.id) == str(model.active_id) else (CYAN if unit.team == "player" else RED)
	draw_set_transform(feet.round(),0.0,Vector2(-1 if facing != int(Art.FACING.get(unit.kind,1)) else 1,1))
	draw_texture_rect(sprite,rect,false,tint)
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
	if unit.hp <= 0:
		return
	var bar_width := minf(pitch*.64,68.0)
	var bar := Rect2(feet+Vector2(-bar_width*.5,-render_size.y-13),Vector2(bar_width,5))
	draw_rect(bar.grow(2),INK)
	draw_rect(bar,Color("#503a36"))
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*float(unit.hp)/maxi(1,int(unit.max_hp)),5)),color)
	if str(unit.id) == str(model.active_id):
		var top := bar.get_center()+Vector2(0,-11)
		draw_colored_polygon(PackedVector2Array([top+Vector2(-5,-4),top+Vector2(5,-4),top+Vector2(0,3)]),GOLD)

func _draw_impact() -> void:
	if animated.is_empty() or animated.type not in ["attack","intercept","jump"]:
		return
	var strength := sin(PI*motion) if animated.type != "jump" else maxf(0,(motion-.65)/.35)
	var point := cell_center(int(animated.to))
	if animated.type == "intercept":
		point = cell_center(int(animated.from)).lerp(point,.84)-Vector2(0,95)
		strength = maxf(0,1.0-absf(motion-.55)*6.0)
	elif animated.type != "jump":
		point.y -= 90
	for index in 7:
		var direction := Vector2.from_angle(-PI*float(index)/6.0)
		draw_rect(Rect2((point+direction*strength*33).round(),Vector2(4,4)),Color(GOLD,strength))

func _caption(origin: Vector2,value: String,width: float,color: Color,font_size: int) -> void:
	draw_string_outline(ThemeDB.fallback_font,origin.round(),value,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,4,INK)
	draw_string(ThemeDB.fallback_font,origin.round(),value,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,color)

