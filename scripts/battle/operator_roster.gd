extends RefCounted

const SLOTS := {
	"watchtower": {"name": "桃金娘", "accent": Color("#89c5df"), "idle": preload("res://resources/operators/sheets/watchtower_idle.png")},
	"archer": {"name": "巡林者", "accent": Color("#afcea1"), "idle": preload("res://resources/operators/sheets/archer_idle.png"), "attack": preload("res://resources/operators/sheets/archer_attack.png")},
	"musket": {"name": "能天使", "accent": Color("#efb996"), "idle": preload("res://resources/operators/sheets/musket_idle.png"), "attack": preload("res://resources/operators/sheets/musket_attack.png")},
	"cannon": {"name": "伊芙利特", "accent": Color("#ef9c9e"), "idle": preload("res://resources/operators/sheets/cannon_idle.png"), "attack": preload("res://resources/operators/sheets/cannon_attack.png")},
	"crossbow": {"name": "克洛丝", "accent": Color("#d7cbef"), "idle": preload("res://resources/operators/sheets/crossbow_idle.png"), "attack": preload("res://resources/operators/sheets/crossbow_attack.png")},
	"slinger": {"name": "阿米娅", "accent": Color("#e0cb8d"), "idle": preload("res://resources/operators/sheets/slinger_idle.png"), "attack": preload("res://resources/operators/sheets/slinger_attack.png")},
}
const SUPPLIED := [
	preload("res://resources/operators/supplied/01.png"),
	preload("res://resources/operators/supplied/02.png"),
	preload("res://resources/operators/supplied/03.png"),
	preload("res://resources/operators/supplied/04.png"),
	preload("res://resources/operators/supplied/05.png"),
	preload("res://resources/operators/supplied/06.png"),
]

static var _keyed_portraits: Dictionary[int, Texture2D] = {}
static var _icons: Dictionary[String, Texture2D] = {}


static func supplied_portrait(number: int) -> Texture2D:
	if _keyed_portraits.has(number):
		return _keyed_portraits[number]
	var source: Texture2D = SUPPLIED[number - 1]
	var pixels := source.get_image()
	pixels.convert(Image.FORMAT_RGBA8)
	pixels.resize(40, 40, Image.INTERPOLATE_NEAREST)
	var key := pixels.get_pixel(0, 0)
	for y in pixels.get_height():
		for x in pixels.get_width():
			var color := pixels.get_pixel(x, y)
			var difference := Vector3(color.r - key.r, color.g - key.g, color.b - key.b)
			if difference.length_squared() < 0.002:
				pixels.set_pixel(x, y, Color.TRANSPARENT)
	var texture := ImageTexture.create_from_image(pixels)
	_keyed_portraits[number] = texture
	return texture


static func portrait(id: String) -> Texture2D:
	if not _icons.has(id):
		var icon := AtlasTexture.new()
		icon.atlas = SLOTS[id].idle
		icon.region = Rect2(0, 0, 64, 64)
		icon.filter_clip = true
		_icons[id] = icon
	return _icons[id]
