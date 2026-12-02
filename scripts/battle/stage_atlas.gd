extends RefCounted

const SOURCE_PIXELS := 16
const GROUND := 0
const FEATURE := 1
const ENTRY := Vector2i(0, 0)
const BLUE_GATE := Vector2i(0, 4)
const BEACON := Vector2i(0, 5)
const ATLAS := preload("res://resources/texture/stage_atlas.tres")
const TERRAIN := {
	".": Vector2i(0, 0), "~": Vector2i(1, 0), "*": Vector2i(0, 1),
	"=": Vector2i(1, 1), ",": Vector2i(2, 1), "^": Vector2i(0, 2),
	"T": Vector2i(1, 2), "S": Vector2i(2, 2), "D": Vector2i(2, 3),
}


static func add_layer(parent: Node, layer_name: String, z: int, cell_pixels: int) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.tile_set = ATLAS
	layer.z_index = z
	layer.scale = Vector2.ONE * (float(cell_pixels) / SOURCE_PIXELS)
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(layer)
	return layer


static func paint(rows: Array[String], area: Rect2i, ground: TileMapLayer, features: TileMapLayer) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var glyph := rows[y][x]
			if TERRAIN.has(glyph):
				ground.set_cell(cell, GROUND, TERRAIN[glyph])
			match glyph:
				"S":
					features.set_cell(cell, FEATURE, ENTRY)
				"D":
					features.set_cell(cell, FEATURE, BLUE_GATE)
				"*":
					features.set_cell(cell, FEATURE, BEACON)
