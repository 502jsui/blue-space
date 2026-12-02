extends Node

const MAIN_MENU_SCENE := "res://ui/screens/main_menu.tscn"
const LEVEL_SELECT_SCENE := "res://ui/screens/level_select.tscn"
const BATTLE_SCENE := "res://scenes/battle.tscn"

var selected_level: int = 1


func goto_main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func goto_level_select() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(LEVEL_SELECT_SCENE)


func launch_level(level_number: int) -> void:
	selected_level = clampi(level_number, 1, 4)
	if not ProgressStore.is_unlocked(selected_level):
		selected_level = int(ProgressStore.data.get("unlocked", 1))
	get_tree().paused = false
	get_tree().change_scene_to_file(BATTLE_SCENE)


func restart_current_level() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func quit_game() -> void:
	get_tree().quit()
