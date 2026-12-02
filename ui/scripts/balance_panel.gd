extends Control

signal closed

const FIELDS := preload("res://scripts/core/balance_fields.gd")
const CATEGORIES := ["防御位", "敌人", "关卡与本局", "波次", "战斗规则"]

var _world: BattleWorld
var _draft: Dictionary
var _defaults: Dictionary
var _live: Dictionary = {}
var _chosen := [0, 0, 0, 0, 0]
var _category := 0
var _options: Array[String] = []
var _unsubmitted: Dictionary[SpinBox, bool] = {}

var _tabs: TabBar
var _selector: OptionButton
var _scroll: ScrollContainer
var _form: VBoxContainer
var _message: Label


func open(world: BattleWorld) -> void:
	_world = world
	_defaults = GameData.balance_defaults()
	_draft = GameData.balance_snapshot()
	var tower_id := world.selected_tower_type()
	_chosen[0] = maxi(0, _draft.towers.keys().find(tower_id))
	_chosen[2] = _draft.levels.keys().find(str(world.level_id))
	_chosen[3] = _chosen[2]
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_panel()
	_refresh_selector()
	_selector.grab_focus()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE or event.keycode == KEY_F6:
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	closed.emit()


func _build_panel() -> void:
	var dim := ColorRect.new()
	dim.color = Color("#0b1722db")
	dim.mouse_force_pass_scroll_events = false
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(940, 600)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var title := _label("数值修改器", 27, Color("#edf4fb"))
	column.add_child(title)
	column.add_child(_label("战斗已暂停。点「应用」更新数值，F6 或 Esc 返回战场。", 14, Color("#a5bbcc")))
	_tabs = TabBar.new()
	for category in CATEGORIES:
		_tabs.add_tab(category)
	_tabs.tab_changed.connect(_on_tab_changed)
	column.add_child(_tabs)

	_selector = OptionButton.new()
	_selector.custom_minimum_size.y = 36
	_selector.item_selected.connect(_on_record_selected)
	column.add_child(_selector)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 6)
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_form)

	_message = _label("关卡、单位和规则参数会保存到本机。", 13, Color("#a5bbcc"))
	column.add_child(_message)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	_add_button(buttons, "恢复默认", _restore_defaults)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	_add_button(buttons, "关闭", close)
	_add_button(buttons, "应用", _apply).theme_type_variation = &"DispatchButton"


func _on_tab_changed(index: int) -> void:
	_flush_editors()
	_category = index
	_refresh_selector()


func _on_record_selected(index: int) -> void:
	_flush_editors()
	_chosen[_category] = index
	_build_fields()


func _refresh_selector() -> void:
	_options.clear()
	_selector.clear()
	var entries: Dictionary
	match _category:
		0: entries = _draft.towers
		1: entries = _draft.enemies
		2, 3: entries = _draft.levels
		_: entries = {}
	for key: String in entries:
		_options.append(key)
		var title := str(entries[key].name)
		if _category == 2 or _category == 3:
			title = "关卡 %s · %s" % [key, title]
		_selector.add_item(title)
	_selector.visible = not _options.is_empty()
	if _selector.visible:
		_chosen[_category] = clampi(_chosen[_category], 0, _options.size() - 1)
		_selector.select(_chosen[_category])
	_build_fields()


func _build_fields() -> void:
	_unsubmitted.clear()
	for child in _form.get_children():
		_form.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	if _category == 4:
		_add_fields(FIELDS.RULES, _draft.rules, _defaults.rules)
		return

	var key: String = _options[_chosen[_category]]
	match _category:
		0:
			var tower: Dictionary = _draft.towers[key]
			var original: Dictionary = _defaults.towers[key]
			_section("Lv1")
			_add_fields(FIELDS.TOWER, tower, original)
			for index in tower.tiers.size():
				_section("Lv%d" % (index + 2))
				_add_fields(FIELDS.TOWER, tower.tiers[index], original.tiers[index])
			var costs: Array = tower.upgrade_costs
			if not costs.is_empty():
				_section("升级费用")
			for index in costs.size():
				var field := ["upgrade_costs_%d" % (index + 2), "升到 Lv%d（金，-1 禁用）" % (index + 2), -1, 1000000, 1]
				_add_number(field, costs[index], _defaults.towers[key].upgrade_costs[index],
					func(value: float) -> void: costs[index] = roundi(value))
		1:
			_add_fields(FIELDS.ENEMY, _draft.enemies[key], _defaults.enemies[key])
		2:
			_add_fields(FIELDS.LEVEL, _draft.levels[key], _defaults.levels[key])
			if int(key) == _world.level_id:
				_section("当前战斗 · 立即生效")
				for field in FIELDS.LIVE:
					var stat: String = field[0]
					var value := _world.hp if stat == "hp" else _world.gold
					_add_number(field, _live.get(stat, value), null,
						func(next: float) -> void: _live[stat] = roundi(next))
		3:
			var waves: Array = _draft.levels[key].waves
			for index in waves.size():
				var wave: Dictionary = waves[index]
				var original: Dictionary = _defaults.levels[key].waves[index]
				var marker := " · 当前波" if int(key) == _world.level_id and index == _world.wave_index else ""
				_section("第 %d 波%s" % [index + 1, marker])
				_add_fields(FIELDS.WAVE, wave, original)
				for section_index in wave.sections.size():
					var section: Dictionary = wave.sections[section_index]
					var original_section: Dictionary = original.sections[section_index]
					if wave.sections.size() > 1:
						_section("第 %d 节" % (section_index + 1))
					_add_fields(FIELDS.SECTION, section, original_section)
					if bool(section.timed):
						_add_fields(FIELDS.TIMED_SECTION, section, original_section)
					for group_index in section.enemies.size():
						var group: Dictionary = section.enemies[group_index]
						_section("出兵组 %d · %s" % [group_index + 1, _draft.enemies[group.id].name])
						_add_fields(FIELDS.SPAWN, group, original_section.enemies[group_index])


func _add_fields(fields: Array, record: Dictionary, original: Dictionary) -> void:
	for field in fields:
		var key: String = field[0]
		_add_number(field, record[key], original[key], func(value: float) -> void:
			record[key] = roundi(value) if field[4] == 1 else value
		)


func _add_number(field: Array, value: float, original: Variant, changed: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_form.add_child(row)
	var name_label := _label(field[1], 15, Color("#d4e3eb"))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)

	var number := SpinBox.new()
	number.custom_minimum_size = Vector2(178, 34)
	number.min_value = field[2]
	number.max_value = field[3]
	number.step = field[4]
	number.custom_arrow_step = 1.0 if field[4] == 1 else 0.1
	number.select_all_on_focus = true
	number.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.value = value
	number.set_meta("balance_field", field[0])
	number.get_line_edit().text_changed.connect(func(_text: String) -> void: _unsubmitted[number] = true)
	number.value_changed.connect(func(next: float) -> void:
		_unsubmitted.erase(number)
		changed.call(next)
	)
	row.add_child(number)

	var baseline := _label("仅本局" if original == null else "默认 %s" % String.num(float(original), 2), 13, Color("#a5bbcc"))
	baseline.custom_minimum_size.x = 110
	row.add_child(baseline)


func _section(title: String) -> void:
	_form.add_child(HSeparator.new())
	_form.add_child(_label(title, 15, Color("#b4e5ff")))


func _flush_editors() -> void:
	for number: SpinBox in _unsubmitted.keys():
		number.apply()
	_unsubmitted.clear()


func _apply() -> void:
	_flush_editors()
	_commit("已应用并保存数值。", _live)


func _restore_defaults() -> void:
	_draft = _defaults.duplicate(true)
	_commit("已恢复并保存默认数值。", {})


func _commit(success: String, live: Dictionary) -> void:
	var status := _world.apply_balance(_draft, live)
	_draft = GameData.balance_snapshot()
	_live.clear()
	if is_queued_for_deletion():
		return
	_build_fields()
	_message.text = success if status == OK else "数值已应用到游戏，本机保存失败。"


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _add_button(row: HBoxContainer, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(116, 42)
	button.pressed.connect(action)
	row.add_child(button)
	return button
