extends Node2D

const WATER_SHADER := preload("res://resources/art/fenghuo_gpt_trial/coastal_water.gdshader")
const SEABED := preload("res://resources/art/fenghuo_gpt_trial/tiles/road.png")
const SAMPLES_PER_TILE := 8
const SHALLOW_DISTANCE := 84.0
const RIPPLE_DURATION := 1.4

var _mask: ImageTexture
var _map_pixel_size: Vector2
var _water_material: ShaderMaterial
var _ripple := Vector3(0.0, 0.0, RIPPLE_DURATION)


func configure(water_cells: Array[Vector2i], map_size: Vector2i, cell_size: int) -> void:
	set_process(false)
	_map_pixel_size = Vector2(map_size * cell_size)
	if water_cells.is_empty():
		return

	_mask = _build_shore_mask(water_cells, map_size, float(cell_size) / SAMPLES_PER_TILE)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_water_material = ShaderMaterial.new()
	_water_material.shader = WATER_SHADER
	_water_material.set_shader_parameter(&"map_pixel_size", _map_pixel_size)
	_water_material.set_shader_parameter(&"shallow_distance", SHALLOW_DISTANCE)
	_water_material.set_shader_parameter(&"seabed", SEABED)
	_water_material.set_shader_parameter(&"ripple", _ripple)
	material = _water_material
	queue_redraw()


func ripple_at(world_position: Vector2) -> void:
	var local_position := to_local(world_position)
	_ripple = Vector3(local_position.x, local_position.y, 0.0)
	_water_material.set_shader_parameter(&"ripple", _ripple)
	set_process(true)


func _process(delta: float) -> void:
	_ripple.z = minf(_ripple.z + delta, RIPPLE_DURATION)
	_water_material.set_shader_parameter(&"ripple", _ripple)
	if _ripple.z >= RIPPLE_DURATION:
		set_process(false)


func _draw() -> void:
	if _mask != null:
		draw_texture_rect(_mask, Rect2(Vector2.ZERO, _map_pixel_size), false)


func _build_shore_mask(water_cells: Array[Vector2i], map_size: Vector2i, sample_size: float) -> ImageTexture:
	var size := map_size * SAMPLES_PER_TILE
	var stride := size.x + 2
	var max_cost := ceili(SHALLOW_DISTANCE / sample_size * 3.0 + 2.0)
	var distance := PackedInt32Array()
	distance.resize(stride * (size.y + 2))

	# Padding continues the ocean at the map edge. Only real land starts at zero.
	for x in stride:
		distance[x] = max_cost
		distance[(size.y + 1) * stride + x] = max_cost
	for y in range(1, size.y + 1):
		distance[y * stride] = max_cost
		distance[y * stride + stride - 1] = max_cost

	for cell: Vector2i in water_cells:
		var origin := cell * SAMPLES_PER_TILE + Vector2i.ONE
		for y in range(origin.y, origin.y + SAMPLES_PER_TILE):
			var first := y * stride + origin.x
			for i in range(first, first + SAMPLES_PER_TILE):
				distance[i] = max_cost

	# Two sweeps approximate the nearest shore. Orthogonal steps cost 3 and diagonals cost 4.
	for y in range(1, size.y + 1):
		for i in range(y * stride + 1, y * stride + size.x + 1):
			if distance[i] != 0:
				distance[i] = mini(distance[i], min(
					distance[i - 1] + 3, distance[i - stride] + 3,
					distance[i - stride - 1] + 4, distance[i - stride + 1] + 4))

	var samples := PackedByteArray()
	samples.resize(size.x * size.y)
	var to_mask_byte := 254.0 * sample_size / (3.0 * SHALLOW_DISTANCE)
	for y in range(size.y, 0, -1):
		for x in range(size.x, 0, -1):
			var i := y * stride + x
			if distance[i] == 0:
				continue
			distance[i] = mini(distance[i], min(
				distance[i + 1] + 3, distance[i + stride] + 3,
				distance[i + stride - 1] + 4, distance[i + stride + 1] + 4))
			# Zero is reserved for land. The first water sample is half a sample from the edge.
			samples[(y - 1) * size.x + x - 1] = 1 + clampi(roundi((distance[i] - 1.5) * to_mask_byte), 0, 254)

	return ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, samples))
