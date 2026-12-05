extends RefCounted

const State = preload("res://scripts/prologue_state.gd")
var path: String
var last_error := ""

func _init(save_path := "") -> void:
	path = save_path
	if path.is_empty():
		path = ProjectSettings.globalize_path("res://user-data/prologue-autosave.json") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join("saves/prologue-autosave.json")

func exists() -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".previous")

func write_state(state: RefCounted) -> bool:
	last_error = ""
	if not State.new().restore(state.snapshot()):
		last_error = "Некорректное состояние прохождения."
		return false
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		last_error = "Не удалось создать папку сохранения."
		return false
	var temporary := path + ".pending"
	var previous := path + ".previous"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		last_error = "Не удалось записать автосохранение."
		return false
	file.store_string(JSON.stringify(state.snapshot(), "\t"))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temporary)
		last_error = "Не удалось завершить запись автосохранения."
		return false
	# A transactional previous file is removed after successful replacement.
	if FileAccess.file_exists(previous) and FileAccess.file_exists(path): DirAccess.remove_absolute(previous)
	if FileAccess.file_exists(path) and DirAccess.rename_absolute(path, previous) != OK:
		DirAccess.remove_absolute(temporary)
		last_error = "Не удалось заменить автосохранение."
		return false
	if DirAccess.rename_absolute(temporary, path) != OK:
		if FileAccess.file_exists(previous): DirAccess.rename_absolute(previous, path)
		last_error = "Не удалось заменить автосохранение."
		return false
	if FileAccess.file_exists(previous): DirAccess.remove_absolute(previous)
	return true

func read_state() -> RefCounted:
	last_error = ""
	var source := path if FileAccess.file_exists(path) else path + ".previous"
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null:
		last_error = "Автосохранение не найдено или недоступно."
		return null
	var parser := JSON.new()
	var parse_error := parser.parse(file.get_as_text())
	file.close()
	var state = State.new()
	if parse_error != OK or not parser.data is Dictionary or not state.restore(parser.data):
		last_error = "Автосохранение повреждено или имеет неподдерживаемый формат."
		return null
	return state
