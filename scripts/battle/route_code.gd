class_name RouteCode
extends RefCounted

const CELL_SIZE := 32
const DIRECTION := {
	"1": Vector2i(0, -1),
	"2": Vector2i(-1, 0),
	"3": Vector2i(0, 1),
	"4": Vector2i(1, 0),
	"0": Vector2i.ZERO,
}

var start: Vector2i
var code := ""
var cells: Array[Vector2i] = []


func setup(start_cell: Vector2i, route_code: String) -> void:
	start = start_cell
	code = route_code
	cells.clear()
	cells.append(start)
	var current := start
	for index in code.length():
		var token := code[index]
		if not DIRECTION.has(token):
			break
		var delta: Vector2i = DIRECTION[token]
		if delta == Vector2i.ZERO:
			break
		current += delta
		cells.append(current)


func get_length() -> float:
	return maxf(0.0, float(cells.size() - 1))


func progress_at(distance: float) -> float:
	return clampf(distance / maxf(get_length(), 0.001), 0.0, 1.0)


func world_position_at(distance: float) -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	var clamped_distance := clampf(distance, 0.0, get_length())
	var index := mini(floori(clamped_distance), cells.size() - 2)
	if index < 0:
		return _cell_center(cells[0])
	var start_position := _cell_center(cells[index])
	var end_position := _cell_center(cells[index + 1])
	return start_position.lerp(end_position, clamped_distance - float(index))


func _cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell * CELL_SIZE) + Vector2(CELL_SIZE, CELL_SIZE) * 0.5
