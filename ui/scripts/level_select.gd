extends Control

const SETTINGS_PANEL_SCENE := preload("res://ui/components/settings_panel.tscn")

@onready var back_button: Button = %BackButton
@onready var settings_button: Button = %SettingsButton
@onready var level_1: Button = %Level1
@onready var level_2: Button = %Level2
@onready var level_3: Button = %Level3
@onready var level_4: Button = %Level4


func _ready() -> void:
	get_tree().paused = false
	back_button.pressed.connect(UIRouter.goto_main_menu)
	settings_button.pressed.connect(_on_settings_pressed)

	level_1.pressed.connect(_on_level_pressed.bind(1))
	level_2.pressed.connect(_on_level_pressed.bind(2))
	level_3.pressed.connect(_on_level_pressed.bind(3))
	level_4.pressed.connect(_on_level_pressed.bind(4))

	_update_level_cards()
	AudioManager.play_music("selection")
	level_1.grab_focus()


func _on_level_pressed(level_number: int) -> void:
	if not ProgressStore.is_unlocked(level_number):
		return
	AudioManager.play_sfx("button", true)
	UIRouter.launch_level(level_number)


func _on_settings_pressed() -> void:
	var settings_panel := SETTINGS_PANEL_SCENE.instantiate()
	add_child(settings_panel)
	if settings_panel.has_signal("closed"):
		settings_panel.closed.connect(settings_button.grab_focus)


func _update_level_cards() -> void:
	var buttons := [level_1, level_2, level_3, level_4]
	for index in buttons.size():
		var level_id := index + 1
		var level := GameData.get_level(level_id)
		var button: Button = buttons[index]
		var unlocked := ProgressStore.is_unlocked(level_id)
		button.disabled = not unlocked
		var best := ProgressStore.best_completeness(level_id)
		var record := "最高纪录：%d%%" % roundi(best) if best >= 0.0 else "最高纪录：无"
		button.text = "关卡 %d\n%s\n%s" % [level_id, level.get("name", ""), record]
		if not unlocked:
			button.text = "关卡 %d\n%s\n未解锁" % [level_id, level.get("name", "")]
		elif ProgressStore.is_cleared(level_id):
			button.text += "\n已通关"
		button.tooltip_text = str(level.get("name", ""))
