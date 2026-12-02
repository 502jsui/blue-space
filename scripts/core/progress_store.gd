extends Node

const SAVE_PATH := "user://progress.json"
const TEMP_PATH := "user://progress.tmp"
const BACKUP_PATH := "user://progress.json.bak"

var data := _default_data()


func _ready() -> void:
	load_progress()


func _default_data() -> Dictionary:
	return {
		"version": 1,
		"unlocked": 1,
		"levels": {
			"1": {"cleared": false, "best_completeness": -1.0},
			"2": {"cleared": false, "best_completeness": -1.0},
			"3": {"cleared": false, "best_completeness": -1.0},
			"4": {"cleared": false, "best_completeness": -1.0},
		},
	}


func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary and parsed.has("levels") and parsed.has("unlocked"):
		data = parsed
	else:
		_backup_bad_file()
		data = _default_data()


func is_unlocked(level_id: int) -> bool:
	return level_id <= int(data.get("unlocked", 1))


func is_cleared(level_id: int) -> bool:
	return bool(_level_data(level_id).get("cleared", false))


func best_completeness(level_id: int) -> float:
	return float(_level_data(level_id).get("best_completeness", -1.0))


func save_result(level_id: int, victory: bool, completeness: float) -> void:
	data.levels[str(level_id)] = data.levels.get(str(level_id), {})
	var level_data: Dictionary = data.levels[str(level_id)]
	level_data.cleared = bool(level_data.get("cleared", false)) or victory
	var old_best := float(level_data.get("best_completeness", -1.0))
	level_data.best_completeness = maxf(old_best, completeness)
	if victory and level_id < 4:
		data.unlocked = maxi(int(data.get("unlocked", 1)), level_id + 1)
	save_progress()


func save_progress() -> void:
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var absolute := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(absolute, ProjectSettings.globalize_path(BACKUP_PATH))
	DirAccess.remove_absolute(absolute)
	DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), absolute)


func reset_progress() -> void:
	data = _default_data()
	save_progress()


func _level_data(level_id: int) -> Dictionary:
	return data.get("levels", {}).get(str(level_id), {})


func _backup_bad_file() -> void:
	var absolute := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(absolute, ProjectSettings.globalize_path(BACKUP_PATH))
