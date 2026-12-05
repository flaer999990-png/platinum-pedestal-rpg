extends Node2D

var elapsed := 0.0
var text := ""
var detail := ""
var tint := Color.WHITE
var lifetime := 1.65

func configure(entry: Dictionary) -> void:
	var amount := int(entry.get("amount",0))
	var kind := str(entry.get("kind","damage"))
	var grade := int(entry.get("grade_index",1))
	tint = [Color("#ffe18a"),Color("#fff3dc"),Color("#ff625e")][clampi(grade,0,2)]
	if kind == "heal":
		text = "+%d" % absi(amount)
		tint = Color("#9ce5a4")
	elif kind == "buff":
		text = "УСИЛЕНИЕ"
		tint = Color("#a4d6ef")
	elif kind == "miss" or amount == 0:
		text = "УКЛОНЕНИЕ" if kind == "miss" else "0"
	else:
		text = str(absi(amount))
	var percent := float(entry.get("percent",100.0))
	detail = "%d%%" % roundi(percent) if kind != "buff" else ""

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= lifetime:
		queue_free()
		return
	queue_redraw()

func visual_rect() -> Rect2:
	var font := ThemeDB.fallback_font
	var width := minf(220.0,maxf(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x,
		font.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x))+12.0
	return Rect2(Vector2(-width*.5,-35.0-54.0*minf(elapsed/lifetime,1.0)),
		Vector2(width,61.0 if not detail.is_empty() else 40.0))

func _draw() -> void:
	var rise := -54.0 * minf(elapsed/lifetime,1.0)
	var opacity := 1.0 - smoothstep(0.9,lifetime,elapsed)
	var color := Color(tint,opacity)
	var outline := Color(0.035,0.04,0.05,opacity)
	var point := Vector2(-110,rise)
	draw_string_outline(ThemeDB.fallback_font,point,text,HORIZONTAL_ALIGNMENT_CENTER,220,30,6,outline)
	draw_string(ThemeDB.fallback_font,point,text,HORIZONTAL_ALIGNMENT_CENTER,220,30,color)
	if not detail.is_empty():
		point.y += 21
		draw_string_outline(ThemeDB.fallback_font,point,detail,HORIZONTAL_ALIGNMENT_CENTER,220,16,5,outline)
		draw_string(ThemeDB.fallback_font,point,detail,HORIZONTAL_ALIGNMENT_CENTER,220,16,color)
