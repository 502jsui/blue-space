extends Control

signal closed

@onready var volume_slider: HSlider = %VolumeSlider
@onready var volume_value: Label = %VolumeValue
@onready var music_slider: HSlider = %MusicSlider
@onready var music_value: Label = %MusicValue
@onready var sfx_slider: HSlider = %SfxSlider
@onready var sfx_value: Label = %SfxValue
@onready var fullscreen_toggle: CheckButton = %FullscreenToggle
@onready var close_button: Button = %CloseButton
@onready var reset_button: Button = %ResetButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	volume_slider.value = AppSettings.master_volume * 100.0
	_update_volume_label(volume_slider.value)
	music_slider.value = AppSettings.music_volume * 100.0
	_update_music_label(music_slider.value)
	sfx_slider.value = AppSettings.sfx_volume * 100.0
	_update_sfx_label(sfx_slider.value)
	fullscreen_toggle.button_pressed = AppSettings.fullscreen

	volume_slider.value_changed.connect(_on_volume_changed)
	music_slider.value_changed.connect(_on_music_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	close_button.pressed.connect(close)
	reset_button.pressed.connect(_on_reset_pressed)

	volume_slider.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	closed.emit()
	queue_free()


func _on_volume_changed(value: float) -> void:
	_update_volume_label(value)
	AppSettings.set_master_volume(value / 100.0)


func _on_music_changed(value: float) -> void:
	_update_music_label(value)
	AppSettings.set_music_volume(value / 100.0)


func _on_sfx_changed(value: float) -> void:
	_update_sfx_label(value)
	AppSettings.set_sfx_volume(value / 100.0)


func _on_fullscreen_toggled(enabled: bool) -> void:
	AppSettings.set_fullscreen(enabled)


func _on_reset_pressed() -> void:
	AppSettings.reset_defaults()
	volume_slider.set_value_no_signal(AppSettings.master_volume * 100.0)
	_update_volume_label(volume_slider.value)
	music_slider.set_value_no_signal(AppSettings.music_volume * 100.0)
	_update_music_label(music_slider.value)
	sfx_slider.set_value_no_signal(AppSettings.sfx_volume * 100.0)
	_update_sfx_label(sfx_slider.value)
	fullscreen_toggle.set_pressed_no_signal(AppSettings.fullscreen)


func _update_volume_label(value: float) -> void:
	volume_value.text = "%d%%" % roundi(value)


func _update_music_label(value: float) -> void:
	music_value.text = "%d%%" % roundi(value)


func _update_sfx_label(value: float) -> void:
	sfx_value.text = "%d%%" % roundi(value)


