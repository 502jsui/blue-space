extends RefCounted

const SLOTS := {
	"watchtower": {"name": "侦察兵", "accent": Color("#89c5df"), "frames": preload("res://resources/art/fenghuo_units/allies/watchtower.tres")},
	"archer": {"name": "弓箭手", "accent": Color("#afcea1"), "frames": preload("res://resources/art/fenghuo_units/allies/archer.tres")},
	"musket": {"name": "火铳手", "accent": Color("#efb996"), "frames": preload("res://resources/art/fenghuo_units/allies/musket.tres")},
	"cannon": {"name": "火炮兵", "accent": Color("#ef9c9e"), "frames": preload("res://resources/art/fenghuo_units/allies/cannon.tres")},
	"crossbow": {"name": "弩箭兵", "accent": Color("#d7cbef"), "frames": preload("res://resources/art/fenghuo_units/allies/crossbow.tres")},
	"slinger": {"name": "投石兵", "accent": Color("#e0cb8d"), "frames": preload("res://resources/art/fenghuo_units/allies/slinger.tres")},
}


static func portrait(id: String) -> Texture2D:
	var frames: SpriteFrames = SLOTS[id].frames
	return frames.get_frame_texture(&"idle", 0)
