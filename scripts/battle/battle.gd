extends Control

const STATUS_HEIGHT := 56.0
const SIDEBAR_WIDTH := 224.0
const MAP_RECT := Rect2(SIDEBAR_WIDTH, STATUS_HEIGHT, 1280.0 - SIDEBAR_WIDTH, 720.0 - STATUS_HEIGHT)
const UI_THEME := preload("res://ui/themes/operations_theme.tres")
const ROSTER := preload("res://scripts/battle/operator_roster.gd")
const PAUSE_SCENE := preload("res://ui/components/pause_menu.tscn")
const BALANCE_PANEL := preload("res://ui/scripts/balance_panel.gd")
const PLAY_ICON := preload("res://resources/art/fenghuo_gpt_trial/ui/play.png")
const EXIT_ICON := preload("res://resources/art/fenghuo_gpt_trial/ui/exit.png")
const RESTART_ICON := preload("res://resources/art/fenghuo_gpt_trial/ui/restart.png")
const NEXT_ICON := preload("res://resources/art/fenghuo_gpt_trial/ui/next.png")
const TILE_INFO := {
	"grass": ["普通地面", ""],
	"water": ["水地", ""],
	"mountain": ["山地", ""],
	"tree": ["树林", ""],
	"void": ["空白地块", ""],
	"road": ["道路", "敌人沿道路行进。"],
	"bare": ["裸地", "可用作防御位。"],
	"landmark": ["地标", "始终可见，可用作防御位。"],
	"spawn": ["红门", "敌人从这里进入地图。"],
	"gate": ["永昌堡", "敌人抵达这里会扣除永昌堡的耐久。"],
	"mine": ["金矿", ""],
	"house": ["民居", ""],
}

var level_id := 1
var world: BattleWorld
var camera: Camera2D
var sub_viewport: SubViewport
var map_view: TextureRect
var map_hit_area: Control
var pause_menu: Control
var balance_panel: Control
var event_dialog: Control

var hp_label: Label
var completeness_label: Label
var wave_label: Label
var next_wave_label: Label
var gold_label: Label
var info_label: Label
var intro_toggle: Button
var intro_panel: PanelContainer
var action_button: Button
var recover_button: Button
var tower_buttons: Dictionary = {}
var tower_grid: GridContainer
var result_overlay: Control
var toast_panel: PanelContainer
var _dragging_camera := false
var _last_drag_position := Vector2.ZERO
var _toast_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UI_THEME
	level_id = clampi(UIRouter.selected_level, 1, 4)
	_build_map_view()
	_build_hud()
	_build_pause_menu()
	AudioManager.play_music("prepare")
	_show_toast("先在亮起的地标部署侦察，再让干员拦住敌人。", 6.0)
	var opening_text := GameData.event_text(world.level.get("opening_text", ""))
	if not opening_text.is_empty():
		_show_battle_event("关卡说明", opening_text)


func _process(delta: float) -> void:
	if world == null or camera == null or get_tree().paused or world.game_over:
		return
	var direction := Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
	if direction.length_squared() > 0.001:
		var speed := 900.0
		if Input.is_key_pressed(KEY_SHIFT):
			speed *= 1.8
		camera.position += direction * speed * delta / camera.zoom.x
		_clamp_camera()


func _unhandled_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		get_viewport().set_input_as_handled()
		_open_balance_panel()
		return
	if event.is_action_pressed("cancel") and (world.has_inspected_cell() or not world.selected_tower_type().is_empty()):
		world.clear_selection()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause") and not world.game_over:
		get_viewport().set_input_as_handled()
		pause_menu.open()
		return
	if event.is_action_pressed("camera_reset"):
		camera.position = world.camera_gate_position()
		_clamp_camera()
		get_viewport().set_input_as_handled()
		return
	var slots := world.tower_inventory.keys()
	for index in mini(6, slots.size()):
		if event.is_action_pressed("build_%d" % (index + 1)):
			world.select_item(slots[index])
			get_viewport().set_input_as_handled()
			return


func _build_map_view() -> void:
	map_view = TextureRect.new()
	map_view.name = "MapView"
	map_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_view.stretch_mode = TextureRect.STRETCH_SCALE
	map_view.position = MAP_RECT.position
	map_view.size = MAP_RECT.size
	map_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(map_view)

	sub_viewport = SubViewport.new()
	sub_viewport.name = "MapViewport"
	# Keep the camera and mouse in HUD coordinates while drawing at the window's pixel density.
	sub_viewport.size_2d_override = Vector2i(MAP_RECT.size)
	sub_viewport.size_2d_override_stretch = true
	sub_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub_viewport.gui_disable_input = true
	map_view.add_child(sub_viewport)
	map_view.texture = sub_viewport.get_texture()

	camera = Camera2D.new()
	camera.name = "Camera2D"
	camera.enabled = true
	sub_viewport.add_child(camera)

	world = BattleWorld.new()
	world.name = "WorldRoot"
	sub_viewport.add_child(world)
	world.initialize(level_id, camera)
	world.stats_changed.connect(_on_stats_changed)
	world.inventory_changed.connect(_on_inventory_changed)
	world.selection_changed.connect(_on_selection_changed)
	world.toast_requested.connect(_show_toast)
	world.event_requested.connect(_show_battle_event)
	world.game_finished.connect(_on_game_finished)

	map_hit_area = Control.new()
	map_hit_area.name = "MapInput"
	map_hit_area.position = MAP_RECT.position
	map_hit_area.size = MAP_RECT.size
	map_hit_area.mouse_filter = Control.MOUSE_FILTER_STOP
	map_hit_area.mouse_default_cursor_shape = Control.CURSOR_CROSS
	map_hit_area.gui_input.connect(_on_map_gui_input)
	add_child(map_hit_area)

	var border := Panel.new()
	border.position = MAP_RECT.position - Vector2(1, 1)
	border.size = MAP_RECT.size + Vector2(2, 2)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border_style := StyleBoxFlat.new()
	border_style.bg_color = Color.TRANSPARENT
	border_style.border_color = Color("#586b79")
	border_style.set_border_width_all(1)
	border.add_theme_stylebox_override("panel", border_style)
	add_child(border)
	move_child(border, map_hit_area.get_index() - 1)
	_clamp_camera()
	_resize_map_render_target()
	get_viewport().size_changed.connect(_resize_map_render_target)


func _resize_map_render_target() -> void:
	var window_scale := get_viewport().get_stretch_transform().get_scale()
	var render_size := Vector2i((MAP_RECT.size * window_scale).round()).max(Vector2i(2, 2))
	if sub_viewport.size != render_size:
		sub_viewport.size = render_size
		camera.force_update_scroll()


func _build_hud() -> void:
	_build_status_bar()
	_build_deployment_sidebar()
	_build_intro_panel()
	_build_toast_panel()

	_update_inventory_ui()
	_on_selection_changed(world.selection_snapshot())
	_on_stats_changed(world.stats_snapshot())


func _build_status_bar() -> void:
	var top_row := HBoxContainer.new()
	top_row.name = "StatusBar"
	top_row.size = Vector2(MAP_RECT.end.x, STATUS_HEIGHT)
	top_row.add_theme_constant_override("separation", 0)
	add_child(top_row)

	var commands := HBoxContainer.new()
	commands.custom_minimum_size = Vector2(SIDEBAR_WIDTH, STATUS_HEIGHT)
	commands.add_theme_constant_override("separation", 0)
	top_row.add_child(commands)
	var pause_button := _make_button("暂停", Vector2(SIDEBAR_WIDTH / 2.0, STATUS_HEIGHT), 15)
	pause_button.pressed.connect(_on_pause_pressed)
	commands.add_child(pause_button)
	var tune_button := _make_button("数值  F6", Vector2(SIDEBAR_WIDTH / 2.0, STATUS_HEIGHT), 15)
	tune_button.pressed.connect(_open_balance_panel)
	commands.add_child(tune_button)

	var level_label := _make_label("关卡 %d：%s" % [level_id, world.level.name], 16, Color("#edf4fb"))
	_add_status_cell(top_row, SIDEBAR_WIDTH).add_child(level_label)

	var durability := _add_status_cell(top_row, 380.0)
	hp_label = _make_label("永昌堡耐久", 16, Color("#f3dfbb"))
	durability.add_child(hp_label)
	completeness_label = _make_label("完整度", 16, Color("#ced8e4"))
	durability.add_child(completeness_label)

	wave_label = _make_label("波次", 16, Color("#ced8e4"))
	_add_status_cell(top_row, 226.0).add_child(wave_label)
	next_wave_label = _make_label("下一波", 16, Color("#f4ce97"))
	_add_status_cell(top_row, 226.0).add_child(next_wave_label)


func _add_status_cell(row: HBoxContainer, width: float) -> HBoxContainer:
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(width, STATUS_HEIGHT)
	_set_panel_padding(cell, 12.0, 6.0)
	row.add_child(cell)
	var content := HBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 28)
	cell.add_child(content)
	return content


func _build_deployment_sidebar() -> void:
	var sidebar := PanelContainer.new()
	sidebar.name = "DeploymentSidebar"
	sidebar.position = Vector2(0, STATUS_HEIGHT)
	sidebar.size = Vector2(SIDEBAR_WIDTH, MAP_RECT.size.y)
	_set_panel_padding(sidebar, 10.0, 10.0)
	add_child(sidebar)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	sidebar.add_child(column)
	column.add_child(_make_label("建筑栏", 21, Color("#f3f7fc")))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	column.add_child(scroll)
	tower_grid = GridContainer.new()
	tower_grid.name = "TowerGrid"
	tower_grid.columns = 2
	tower_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tower_grid.add_theme_constant_override("h_separation", 6)
	tower_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(tower_grid)

	column.add_child(HSeparator.new())
	var operations_header := HBoxContainer.new()
	column.add_child(operations_header)
	operations_header.add_child(_make_label("操作", 18, Color("#f3f7fc")))
	gold_label = _make_label("0 金", 19, Color("#f4ce97"))
	gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	operations_header.add_child(gold_label)

	action_button = _make_button("建造", Vector2(0, 40), 15)
	action_button.pressed.connect(_on_action_pressed)
	column.add_child(action_button)
	recover_button = _make_button("回收", Vector2(0, 40), 15)
	recover_button.disabled = true
	recover_button.pressed.connect(_on_recover_pressed)
	column.add_child(recover_button)
	var help := _make_label("1–6 选干员 · 右键取消\nHome 回永昌堡 · P 暂停", 12, Color("#b1c2d0"))
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(help)


func _build_intro_panel() -> void:
	var intro := VBoxContainer.new()
	intro.name = "Introduction"
	intro.position = MAP_RECT.position
	intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro.add_theme_constant_override("separation", 0)
	add_child(intro)

	intro_toggle = _make_button("简介", Vector2(SIDEBAR_WIDTH, 36), 15)
	intro_toggle.toggle_mode = true
	intro_toggle.toggled.connect(_set_intro_expanded)
	intro.add_child(intro_toggle)

	intro_panel = PanelContainer.new()
	intro_panel.custom_minimum_size = Vector2(SIDEBAR_WIDTH, 294)
	intro_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_panel.mouse_force_pass_scroll_events = false
	_set_panel_padding(intro_panel, 14.0, 12.0)
	intro.add_child(intro_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	intro_panel.add_child(content)

	info_label = _make_label("", 14, Color("#d4e3eb"))
	info_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(info_label)
	var collapse := _make_button("收起", Vector2(0, 36), 14)
	collapse.pressed.connect(func() -> void:
		_set_intro_expanded(false)
		intro_toggle.grab_focus()
	)
	content.add_child(collapse)
	_set_intro_expanded(true)


func _set_intro_expanded(expanded: bool) -> void:
	intro_panel.visible = expanded
	intro_toggle.set_pressed_no_signal(expanded)
	intro_toggle.text = "简介  ▾" if expanded else "简介  ▸"


func _set_panel_padding(panel: PanelContainer, horizontal: float, vertical: float) -> void:
	var style := UI_THEME.get_stylebox("panel", "PanelContainer").duplicate() as StyleBox
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	panel.add_theme_stylebox_override("panel", style)


func _build_toast_panel() -> void:
	toast_panel = PanelContainer.new()
	toast_panel.position = Vector2(MAP_RECT.get_center().x - 295.0, 655.0)
	toast_panel.size = Vector2(590, 47)
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.theme_type_variation = &"BannerPanel"
	var toast_label := _make_label("", 14, Color("#f4e5cc"))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.name = "ToastLabel"
	toast_panel.add_child(toast_label)
	toast_panel.visible = false
	add_child(toast_panel)


func _build_pause_menu() -> void:
	pause_menu = PAUSE_SCENE.instantiate()
	add_child(pause_menu)


func _on_map_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		world.set_hover_cell(_screen_to_cell(event.position))
		if _dragging_camera:
			camera.position -= (event.position - _last_drag_position) / camera.zoom.x
			_last_drag_position = event.position
			_clamp_camera()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(event.position, 1.12)
			map_hit_area.accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(event.position, 1.0 / 1.12)
			map_hit_area.accept_event()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_camera = event.pressed
			_last_drag_position = event.position
			map_hit_area.accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not world.game_over:
			var world_position := _screen_to_world(event.position)
			var cell := world.world_to_cell(world_position)
			world.ripple_water_at(cell, world_position)
			world.handle_map_click(cell)
			if world.has_inspected_cell() and world.inspected_cell == cell:
				_set_intro_expanded(true)
			map_hit_area.accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			world.clear_selection()
			map_hit_area.accept_event()


func _screen_to_world(local_position: Vector2) -> Vector2:
	return camera.get_canvas_transform().affine_inverse() * local_position


func _screen_to_cell(local_position: Vector2) -> Vector2i:
	return world.world_to_cell(_screen_to_world(local_position))


func _zoom_at(local_position: Vector2, factor: float) -> void:
	var zoom_value := clampf(camera.zoom.x * factor, BattleWorld.MIN_CAMERA_ZOOM, BattleWorld.MAX_CAMERA_ZOOM)
	if is_equal_approx(zoom_value, camera.zoom.x):
		return
	var before := _screen_to_world(local_position)
	camera.zoom = Vector2.ONE * zoom_value
	camera.force_update_scroll()
	camera.position += before - _screen_to_world(local_position)
	_clamp_camera()
	camera.force_update_scroll()


func _clamp_camera() -> void:
	if camera == null or world == null:
		return
	var bounds := world.camera_bounds_world()
	var viewport_half := MAP_RECT.size / (2.0 * camera.zoom.x)
	var min_position := bounds.position + viewport_half
	var max_position := bounds.end - viewport_half
	var center := bounds.get_center()
	camera.position.x = center.x if min_position.x > max_position.x else clampf(camera.position.x, min_position.x, max_position.x)
	camera.position.y = center.y if min_position.y > max_position.y else clampf(camera.position.y, min_position.y, max_position.y)


func _on_tower_button_pressed(slot_id: int) -> void:
	AudioManager.play_sfx("button", true)
	world.select_item(slot_id)


func _on_action_pressed() -> void:
	AudioManager.play_sfx("button", true)
	if not world.selected_tower.is_empty():
		world.upgrade_selected()
	elif world.selected_slot_id != 0:
		if world.map_model.is_inside(world.hover_cell):
			world.attempt_build(world.hover_cell)
		else:
			_show_toast("把鼠标移到地图中的裸地或地标上再建造")


func _on_recover_pressed() -> void:
	AudioManager.play_sfx("button", true)
	world.recover_selected()


func _on_pause_pressed() -> void:
	AudioManager.play_sfx("button", true)
	pause_menu.open()


func _open_balance_panel() -> void:
	if world.game_over or get_tree().paused or balance_panel != null:
		return
	_dragging_camera = false
	balance_panel = BALANCE_PANEL.new()
	balance_panel.name = "BalancePanel"
	add_child(balance_panel)
	balance_panel.closed.connect(_on_balance_closed)
	get_tree().paused = true
	balance_panel.open(world)


func _on_balance_closed() -> void:
	balance_panel = null
	get_tree().paused = false


func _show_battle_event(title: String, text: String) -> void:
	if event_dialog != null:
		return
	_dragging_camera = false
	event_dialog = Control.new()
	event_dialog.name = "BattleEvent"
	var column := _build_settlement_panel(event_dialog, Vector2(560, 240))
	var heading := _make_label(title, 30, Color("#f1f6fa"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var details := _make_label(text, 17, Color("#d4e3eb"))
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(details)
	var continue_button := _make_button("继续", Vector2(150, 48), 16, PLAY_ICON)
	continue_button.theme_type_variation = &"DispatchButton"
	continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	continue_button.shortcut = Shortcut.new()
	continue_button.shortcut.events = [cancel]
	continue_button.pressed.connect(_close_battle_event)
	column.add_child(continue_button)
	get_tree().paused = true
	continue_button.grab_focus()


func _close_battle_event() -> void:
	if event_dialog == null:
		return
	event_dialog.hide()
	event_dialog.queue_free()
	event_dialog = null
	get_tree().paused = false


func _on_stats_changed(stats: Dictionary) -> void:
	if hp_label == null:
		return
	hp_label.text = "永昌堡耐久 %d/%d" % [stats.hp, stats.max_hp]
	completeness_label.text = "完整度 %d%%" % roundi(stats.completeness)
	var wave_tag := str(stats.wave)
	if int(stats.section) > 0:
		wave_tag += "-%d" % int(stats.section)
	wave_label.text = "波次 %s/%d" % [wave_tag, stats.wave_total]
	if int(stats.next_wait) >= 0:
		var countdown := "%d 秒" % int(stats.next_wait)
		if int(stats.remaining) >= 0:
			countdown = "%d + %s" % [stats.remaining, countdown]
		next_wave_label.text = ("下节 " if stats.next_section else "下一波 ") + countdown
	else:
		next_wave_label.text = str(stats.phase)
	gold_label.text = "%d 金" % stats.gold
	if intro_panel.visible and world.has_inspected_cell():
		_update_info(world.selection_snapshot())
	_refresh_action_state()


func _on_inventory_changed(_items: Dictionary) -> void:
	_update_inventory_ui()
	_refresh_action_state()


func _on_selection_changed(selection: Dictionary) -> void:
	for slot_id in tower_buttons:
		var button: Button = tower_buttons[slot_id]
		button.modulate = Color("#ace0fb") if slot_id == world.selected_slot_id else Color.WHITE
	_update_info(selection)
	_refresh_action_state()


func _update_info(selection: Dictionary) -> void:
	var inspecting := world.has_inspected_cell()
	if inspecting and selection.get("active_cell") != world.inspected_cell:
		info_label.text = "\n".join(_tile_details(world.inspected_cell))
		return
	if selection.is_empty():
		info_label.text = "点击地块查看详情。选中干员后，点击亮起的裸地或地标可部署。"
		var briefing := str(world.level.get("briefing", ""))
		if not briefing.is_empty():
			info_label.text += "\n\n" + briefing
		return

	var slot := " #%d" % selection.slot_id if int(selection.slot_id) > 0 else ""
	var lines: Array[String] = ["%s%s  Lv%d" % [selection.name, slot, selection.level], selection.description]
	var preview := {"tower_id": selection.tower_id, "level": selection.level}
	if selection.has("active_cell"):
		lines.append("攻击 %s  范围 %s 格" % [String.num(selection.current_damage, 2), String.num(selection.current_range, 2)])
		lines.append("侦察范围 %s 格" % String.num(selection.current_vision, 2))
		if int(selection.watch_layers) > 0:
			lines.append("守望 %d 层" % int(selection.watch_layers))
	else:
		lines.append("攻击 %s  范围 %s 格" % [String.num(world.tower_damage(preview), 2), String.num(world.tower_range(preview), 2)])
		lines.append("侦察 %s 格" % String.num(world.tower_vision(preview), 2))
	if bool(selection.get("militia", false)):
		lines.append("民兵 · 已激活" if int(selection.watch_layers) > 0 else "民兵 · 进入我方守望范围后激活")
	elif bool(selection.get("fixed", false)):
		lines.append("固定建筑")
	else:
		lines.append("%s · 部署时间 %s 秒" % [_slot_status(selection.status), String.num(selection.build_time, 2)])
	if inspecting:
		lines.append("")
		lines.append_array(_tile_details(world.inspected_cell))
	info_label.text = "\n".join(lines)


func _tile_details(cell: Vector2i) -> Array[String]:
	var tile := world.map_model.tile(cell)
	var site: Dictionary = world.neutral_sites.get(cell, {})
	var tile_type: String = site.get("id", tile.tile_type)
	var terrain: Array = TILE_INFO.get(tile_type, TILE_INFO["void"])
	var lines: Array[String] = [str(terrain[0])]
	if not str(terrain[1]).is_empty():
		lines.append(str(terrain[1]))
	if world.is_fogged(cell):
		lines.append("视野 · 迷雾中")
		return lines

	if tile_type == "mine":
		lines.append("每 %s 秒产 %d 金" % [String.num(float(GameData.rules.mine_interval), 2), int(GameData.rules.mine_income)])
		lines.append("还可产金 %d 次" % int(site.reserve))
	elif tile_type == "house":
		lines.append("当前为我方攻击塔提供 +%s%% 攻击力" % String.num(float(GameData.rules.villager_damage_bonus) * 100.0, 2))
	elif world.map_model.is_buildable(cell):
		var construction := world.construction_at(cell)
		if not construction.is_empty():
			lines.append("部署中 · %s  %.1f 秒" % [GameData.get_tower(construction.tower_id).name, construction.remaining])
		else:
			var blocker := world.build_blocker(cell)
			lines.append("状态 · 可部署" if blocker.is_empty() else "状态 · " + blocker)
	else:
		lines.append("状态 · 不可部署")
	return lines


func _update_inventory_ui() -> void:
	for slot_id in world.tower_inventory:
		var state := world.tower_inventory[slot_id]
		var data := GameData.get_tower(state.tower_id)
		if not tower_buttons.has(slot_id):
			var new_button := _make_button("", Vector2(90, 94), 12)
			new_button.icon = ROSTER.portrait(state.tower_id)
			new_button.expand_icon = true
			new_button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			new_button.add_theme_constant_override("icon_max_width", 32)
			new_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			new_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			new_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			new_button.pressed.connect(_on_tower_button_pressed.bind(slot_id))
			tower_grid.add_child(new_button)
			tower_buttons[slot_id] = new_button
		var button: Button = tower_buttons[slot_id]
		button.text = "%s #%d\nLv%d · %s" % [data.name, slot_id, state.level, _slot_status(state.status)]
		button.tooltip_text = "%s\n%s" % [data.name, data.description]


func _slot_status(status: int) -> String:
	return ["未放置", "部署中", "已放置"][status]


func _refresh_action_state() -> void:
	if world == null or action_button == null:
		return
	var state := world.selected_slot()
	recover_button.text = "回收"
	recover_button.disabled = state.is_empty() or state.status != BattleWorld.SlotState.DEPLOYED
	if state.is_empty():
		action_button.text = "建造" if world.selected_tower.is_empty() else "固定建筑"
		action_button.disabled = true
		return
	var can_act := false
	match state.status:
		BattleWorld.SlotState.READY:
			action_button.text = "建造"
			can_act = true
		BattleWorld.SlotState.BUILDING:
			action_button.text = "部署中 %.1f 秒" % float(state.construction.remaining)
		BattleWorld.SlotState.DEPLOYED:
			var costs: Array = GameData.get_tower(state.tower_id).upgrade_costs
			var index := int(state.level) - 1
			if index >= costs.size() or int(costs[index]) < 0:
				action_button.text = "已满级"
			else:
				var cost := int(costs[index])
				action_button.text = "升级 %d 金" % cost
				can_act = world.gold >= cost
	action_button.disabled = not can_act


func _on_game_finished(victory: bool, completeness: float, best: float) -> void:
	if result_overlay != null:
		return
	if balance_panel != null:
		balance_panel.close()
	_close_battle_event()
	result_overlay = Control.new()
	var column := _build_settlement_panel(result_overlay, Vector2(620, 348))
	var title := _make_label(GameData.text("victory") if victory else GameData.text("defeat"), 40, Color("#f1f6fa"), 540)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	if victory:
		var score := _make_label("完整度 %d%%    最高纪录 %d%%" % [roundi(completeness), roundi(best)], 19, Color("#a4d6f5"), 540)
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(score)
	var info := _make_label("最后一波已完成。" if victory else "永昌堡耐久归零。", 16, Color("#bccedc"), 540)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(info)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	var exit_button := _make_button("退出", Vector2(150, 48), 16, EXIT_ICON)
	exit_button.pressed.connect(UIRouter.goto_level_select)
	actions.add_child(exit_button)
	var retry_button := _make_button("重来", Vector2(150, 48), 16, RESTART_ICON)
	retry_button.pressed.connect(UIRouter.restart_current_level)
	actions.add_child(retry_button)
	if victory and not GameData.get_level(level_id + 1).is_empty() and ProgressStore.is_unlocked(level_id + 1):
		var next_button := _make_button("下一关", Vector2(150, 48), 16, NEXT_ICON)
		next_button.theme_type_variation = &"DispatchButton"
		next_button.pressed.connect(func() -> void: UIRouter.launch_level(level_id + 1))
		actions.add_child(next_button)
	retry_button.grab_focus()


func _build_settlement_panel(overlay: Control, minimum_size: Vector2) -> VBoxContainer:
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color("#10100cbd")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = minimum_size
	panel.theme_type_variation = &"WoodPanel"
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)
	return column


func _show_toast(text: String, duration := 4.0) -> void:
	if toast_panel == null:
		return
	var label: Label = toast_panel.get_node("ToastLabel")
	label.text = text
	toast_panel.visible = true
	toast_panel.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(duration)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.finished.connect(func() -> void: toast_panel.visible = false)


func _make_label(text: String, font_size: int, color: Color, minimum_width := 0.0) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = minimum_width
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text: String, minimum: Vector2, font_size := 14, icon: Texture2D = null) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = minimum
	button.add_theme_font_size_override("font_size", font_size)
	button.icon = icon
	button.expand_icon = true
	return button
