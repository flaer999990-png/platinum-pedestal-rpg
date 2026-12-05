extends Button

func configure(caption: String, icon: Texture2D, hotkey: String, cost: int, available: bool, chosen: bool) -> void:
	$Icon.texture = icon
	$Caption.text = caption
	$Key.text = hotkey
	$Cost.text = "%d ОД" % cost
	disabled = not available
	$Icon.modulate = Color.WHITE if available else Color(0.35,0.38,0.42,0.85)
	$Caption.modulate = Color.WHITE if available else Color(0.52,0.54,0.56)
	if chosen:
		add_theme_stylebox_override("normal", get_theme_stylebox("pressed").duplicate())
	else:
		remove_theme_stylebox_override("normal")
