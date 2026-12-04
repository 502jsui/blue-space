extends Control

signal resumed

const SETTINGS_PANEL_SCENE := preload("res://ui/components/settings_panel.tscn")

@onready var continue_button: Button = %ContinueButton
@onready var restart_button: Button = %RestartButton
@onready var settings_button: Button = %PauseSettingsButton
@onready var exit_button: Button = %ExitButton
@onready var help_button: Button = %HelpButton
@onready var help_back_button: Button = %HelpBackButton
@onready var pause_card: PanelContainer = %PauseCard
@onready var help_card: PanelContainer = %HelpCard

var _settings_open := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	continue_button.pressed.connect(close)
	restart_button.pressed.connect(UIRouter.restart_current_level)
	settings_button.pressed.connect(_on_settings_pressed)
	exit_button.pressed.connect(UIRouter.goto_main_menu)
	help_button.pressed.connect(_open_help)
	help_back_button.pressed.connect(_close_help)


func open() -> void:
	help_card.hide()
	pause_card.show()
	visible = true
	get_tree().paused = true
	continue_button.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	resumed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _settings_open or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if help_card.visible:
		_close_help()
	else:
		close()


func _on_settings_pressed() -> void:
	if _settings_open:
		return

	_settings_open = true
	var settings_panel := SETTINGS_PANEL_SCENE.instantiate()
	add_child(settings_panel)
	settings_panel.closed.connect(_on_settings_closed)


func _on_settings_closed() -> void:
	_settings_open = false
	settings_button.grab_focus()


func _open_help() -> void:
	pause_card.hide()
	help_card.show()
	help_back_button.grab_focus()


func _close_help() -> void:
	help_card.hide()
	pause_card.show()
	help_button.grab_focus()
