extends Node2D

var world: BattleWorld


func _draw() -> void:
	if world == null:
		return
	_draw_fortress_name()
	_draw_buildable_cells()
	_draw_construction_progress()
	_draw_inspected_cell()
	_draw_selection_ranges()
	_draw_hover_preview()


func _draw_fortress_name() -> void:
	var center := world.cell_center(world.gate_cell)
	var title := str(GameData.get_tower("fortress").name)
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var baseline := (center + Vector2(-width * 0.5, -44)).round()
	draw_string_outline(font, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 5, Color("#1b1918"))
	draw_string(font, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f0d6a0"))


func _draw_buildable_cells() -> void:
	for y in world.MAP_SIZE.y:
		for x in world.MAP_SIZE.x:
			var cell := Vector2i(x, y)
			if world.map_model.is_buildable(cell) and not world.is_fogged(cell) and not world.map_model.is_occupied(cell):
				var rect := Rect2(Vector2(cell * world.CELL_SIZE) + Vector2(3, 3), Vector2(26, 26))
				draw_rect(rect, Color("#77c99c88"), false, 1.0)


func _draw_construction_progress() -> void:
	for construction in world.constructions:
		var progress := 1.0 - float(construction.remaining) / maxf(float(construction.total), 0.01)
		_draw_progress(world.cell_center(construction.cell), progress, Color("#e6b85e"))


func _draw_progress(center: Vector2, progress: float, color: Color) -> void:
	draw_arc(center, 16.0, -PI / 2.0, -PI / 2.0 + TAU * progress, 24, color, 3.0, true)
	draw_rect(Rect2(center + Vector2(-16, 19), Vector2(32, 5)), Color("#201b16cc"))
	draw_rect(Rect2(center + Vector2(-16, 19), Vector2(32 * progress, 5)), color)


func _draw_selection_ranges() -> void:
	if not world.selected_tower.is_empty():
		_draw_unit_ranges(world.cell_center(world.selected_tower.cell), world.selected_tower)


func _draw_inspected_cell() -> void:
	if world.has_inspected_cell():
		var center := world.cell_center(world.inspected_cell)
		draw_rect(Rect2(center - Vector2(15, 15), Vector2(30, 30)), Color("#ace0fb"), false, 1.5)


func _draw_unit_ranges(center: Vector2, tower: Dictionary) -> void:
	var attack_radius := world.tower_range(tower) * world.CELL_SIZE
	var vision_radius := world.tower_vision(tower) * world.CELL_SIZE
	var attacks := float(GameData.get_tower_stats(tower.tower_id, tower.level).cooldown) >= 0.0 and attack_radius > 0.0
	if attacks:
		draw_arc(center, attack_radius, 0.0, TAU, 96, Color(0.95, 0.62, 0.27, 0.8), 2.0, true)
	if vision_radius > 0.0:
		var offset := 1.0 if attacks and is_equal_approx(attack_radius, vision_radius) else 0.0
		draw_arc(center, vision_radius + offset, 0.0, TAU, 96, Color(0.37, 0.74, 0.73, 0.65), 1.0, true)


func _draw_hover_preview() -> void:
	var state := world.selected_slot()
	if state.is_empty() or state.status != BattleWorld.SlotState.READY:
		return
	var cell := world.hover_cell
	if not world.map_model.is_inside(cell):
		return
	var valid := world.build_blocker(cell).is_empty()
	var color := Color("#5ed88f") if valid else Color("#dc6259")
	var rect := Rect2(Vector2(cell * world.CELL_SIZE) + Vector2(2, 2), Vector2(28, 28))
	draw_rect(rect, Color(color, 0.18))
	draw_rect(rect, color, false, 2.0)
	_draw_unit_ranges(world.cell_center(cell), state)
