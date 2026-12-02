class_name BattleMapModel
extends RefCounted

var width := 64
var height := 64
var occupied: Dictionary = {}
var cells: Dictionary = {}


func load_from_tilemap(layer: TileMapLayer, map_size: Vector2i) -> void:
	width = map_size.x
	height = map_size.y
	cells.clear()
	occupied.clear()
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			var tile_data := layer.get_cell_tile_data(cell)
			if tile_data == null:
				cells[cell] = {
					"tile_type": "void",
					"buildable": false,
					"no_fog": false,
					"road": false,
					"spawn": false,
					"gate": false,
					"landmark": false,
				}
				continue
			cells[cell] = {
				"tile_type": str(tile_data.get_custom_data("tile_type")),
				"buildable": bool(tile_data.get_custom_data("buildable")),
				"no_fog": bool(tile_data.get_custom_data("no_fog")),
				"road": bool(tile_data.get_custom_data("is_road")),
				"spawn": bool(tile_data.get_custom_data("is_spawn")),
				"gate": bool(tile_data.get_custom_data("is_gate")),
				"landmark": bool(tile_data.get_custom_data("is_landmark")),
			}


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < width and cell.y >= 0 and cell.y < height


func tile(cell: Vector2i) -> Dictionary:
	return cells.get(cell, {})


func is_buildable(cell: Vector2i) -> bool:
	return is_inside(cell) and bool(tile(cell).get("buildable", false))


func is_no_fog(cell: Vector2i) -> bool:
	return is_inside(cell) and bool(tile(cell).get("no_fog", false))


func is_road(cell: Vector2i) -> bool:
	return is_inside(cell) and bool(tile(cell).get("road", false))


func is_occupied(cell: Vector2i) -> bool:
	return bool(occupied.get(cell, false))


func set_occupied(cell: Vector2i, value: bool) -> void:
	if value:
		occupied[cell] = true
	else:
		occupied.erase(cell)


func find_cells(predicate: Callable) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			if predicate.call(cell):
				result.append(cell)
	return result
