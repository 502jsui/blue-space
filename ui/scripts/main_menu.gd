extends Control

const SETTINGS_PANEL_SCENE := preload("res://ui/components/settings_panel.tscn")

@onready var start_button: Button = %StartButton
@onready var settings_button: Button = %SettingsButton
@onready var exit_button: Button = %ExitButton


func _ready() -> void:
	get_tree().paused = false
	start_button.pressed.connect(_on_start_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	exit_button.pressed.connect(UIRouter.quit_game)
	AudioManager.play_music("menu")
	start_button.grab_focus()


func _on_start_pressed() -> void:
	AudioManager.play_sfx("button", true)
	UIRouter.goto_level_select()


func _on_settings_pressed() -> void:
	AudioManager.play_music("selection", true)
	var settings_panel := SETTINGS_PANEL_SCENE.instantiate()
	add_child(settings_panel)
	if settings_panel.has_signal("closed"):
		settings_panel.closed.connect(settings_button.grab_focus)
		settings_panel.closed.connect(func() -> void: AudioManager.play_music("menu", true))
