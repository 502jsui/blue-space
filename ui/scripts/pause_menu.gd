extends Control

signal resumed

const SETTINGS_PANEL_SCENE := preload("res://ui/components/settings_panel.tscn")

@onready var continue_button: Button = %ContinueButton
@onready var restart_button: Button = %RestartButton
@onready var settings_button: Button = %PauseSettingsButton
@onready var exit_button: Button = %ExitButton

var _settings_open := false
var _help_open := false
var _help_button: Button
var _help_overlay: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	continue_button.pressed.connect(close)
	restart_button.pressed.connect(UIRouter.restart_current_level)
	settings_button.pressed.connect(_on_settings_pressed)
	exit_button.pressed.connect(UIRouter.goto_main_menu)
	_create_help_button()


func open() -> void:
	visible = true
	get_tree().paused = true
	continue_button.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	resumed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _help_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_help()
		return
	if visible and not _settings_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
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


func _create_help_button() -> void:
	_help_button = Button.new()
	_help_button.text = "帮助"
	_help_button.custom_minimum_size = Vector2(94, 36)
	_help_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_help_button.position = Vector2(-112, 12)
	_help_button.size = Vector2(94, 36)
	_help_button.pressed.connect(_open_help)
	add_child(_help_button)


func _open_help() -> void:
	if _help_open:
		return
	_help_open = true
	_help_overlay = Control.new()
	_help_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_help_overlay)
	var dim := ColorRect.new()
	dim.color = Color("#08100ed8")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 360)
	panel.theme_type_variation = &"WoodPanel"
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	var title := Label.new()
	title.text = "帮助"
	title.add_theme_font_size_override("font_size", 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var body := Label.new()
	body.text = "侦察范围揭开被覆盖的迷雾地块，我方建筑互相覆盖可获得守望。\n\n可在亮起的裸地和地标部署，倒计时结束后生效。回收立即完成并保留等级。民兵进入我方守望范围后激活。\n\n波次结束后可能获得金币和增援。揭开金矿和村民房屋，可获得额外金币和攻击加成。\n\nWASD/方向键移动，中键拖动，滚轮缩放，Home 回到门口。"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 18)
	column.add_child(body)
	var close_button := Button.new()
	close_button.text = "关闭"
	close_button.custom_minimum_size = Vector2(0, 48)
	close_button.pressed.connect(_close_help)
	column.add_child(close_button)
	close_button.grab_focus()


func _close_help() -> void:
	_help_open = false
	if _help_overlay != null:
		_help_overlay.queue_free()
		_help_overlay = null
	_help_button.grab_focus()
