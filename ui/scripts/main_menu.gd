extends Control

const SETTINGS_PANEL_SCENE := preload("res://ui/components/settings_panel.tscn")
const ROSTER := preload("res://scripts/battle/operator_roster.gd")

@onready var start_button: Button = %StartButton
@onready var settings_button: Button = %SettingsButton
@onready var exit_button: Button = %ExitButton


func _ready() -> void:
	get_tree().paused = false
	start_button.pressed.connect(_on_start_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	exit_button.pressed.connect(UIRouter.quit_game)
	_build_roster()
	AudioManager.play_music("menu")
	start_button.grab_focus()


func _on_start_pressed() -> void:
	AudioManager.play_sfx("button", true)
	UIRouter.goto_level_select()


func _on_settings_pressed() -> void:
	AudioManager.play_music("selection")
	var settings_panel := SETTINGS_PANEL_SCENE.instantiate()
	add_child(settings_panel)
	if settings_panel.has_signal("closed"):
		settings_panel.closed.connect(settings_button.grab_focus)
		settings_panel.closed.connect(func() -> void: AudioManager.play_music("menu"))


func _build_roster() -> void:
	for id: String in ROSTER.SLOTS:
		var slot: Dictionary = ROSTER.SLOTS[id]
		var label_text := str(slot.name)
		var portrait := ROSTER.portrait(id)
		%ActiveRoster.add_child(_portrait_card(portrait, label_text, slot.accent))
	for index in [4, 5]:
		var portrait := ROSTER.supplied_portrait(index)
		%ReserveRoster.add_child(_portrait_card(portrait, "候补 %02d" % (index - 3), Color("#8799a9")))


func _portrait_card(portrait: Texture2D, title: String, accent: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 104
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#111a23")
	frame.border_color = accent.darkened(0.55)
	frame.set_border_width_all(1)
	frame.border_width_top = 3
	card.add_theme_stylebox_override("panel", frame)

	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 2)
	card.add_child(contents)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(96, 95)
	icon.texture = portrait
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	contents.add_child(icon)

	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", accent)
	contents.add_child(label)
	return card
