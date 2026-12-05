extends Button

const CAPTIONS = {"attack": "Удар", "pierce2": "Пробить 2", "pierce3": "Сквозной", "heal": "Лечение", "buff": "Усиление", "move": "Обмен", "potion": "Зелье", "bandage": "Повязка", "tonic": "Тоник"}

func configure(number: int, icon_key: String, data: Dictionary, enabled: bool, selected: bool, help: String) -> void:
	$Icon.texture = BattleArt.ICONS.get(icon_key)
	$Key.text = str(number)
	$Cost.text = str(data.get("cost", "")) + (" ОД" if not data.is_empty() else "")
	$Caption.text = CAPTIONS.get(icon_key, "Пусто")
	disabled = not enabled
	tooltip_text = help
	$Icon.modulate = Color.WHITE if enabled else Color(0.65, 0.65, 0.65, 0.9)
	self_modulate = Color("ffe6af") if selected else Color.WHITE
	if selected:
		var style = get_theme_stylebox("hover").duplicate()
		style.border_color = Color("ffcb69")
		style.set_border_width_all(2)
		add_theme_stylebox_override("normal", style)
	else:
		remove_theme_stylebox_override("normal")
