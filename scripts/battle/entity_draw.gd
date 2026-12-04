extends Node2D

const ROSTER := preload("res://scripts/battle/operator_roster.gd")
const BLAST := preload("res://resources/texture/爆炸特效.png")
const ENEMY_MOVE_ANIMATION_RATE := 0.65
const ENEMIES := {
	"bandit": preload("res://resources/art/fenghuo_units/enemies/bandit.tres"),
	"armored_bandit": preload("res://resources/art/fenghuo_units/enemies/armored_bandit.tres"),
	"samurai": preload("res://resources/art/fenghuo_units/enemies/samurai.tres"),
	"armored_samurai": preload("res://resources/art/fenghuo_units/enemies/armored_samurai.tres"),
	"raider": preload("res://resources/art/fenghuo_units/enemies/raider.tres"),
	"armored_raider": preload("res://resources/art/fenghuo_units/enemies/armored_raider.tres"),
	"raider_samurai": preload("res://resources/art/fenghuo_units/enemies/raider_samurai.tres"),
	"raider_armored": preload("res://resources/art/fenghuo_units/enemies/raider_armored.tres"),
}
const SITES := {
	"mine": preload("res://resources/art/fenghuo_units/sites/mine.tres"),
	"house": preload("res://resources/art/fenghuo_units/sites/house.tres"),
}
const FORTRESS := preload("res://resources/art/fenghuo_units/sites/fortress.tres")
const GATE_MARKER := preload("res://resources/art/fenghuo_gpt_trial/tiles/gate_marker_yellow.png")
const SPAWN_MARKER := preload("res://resources/art/fenghuo_gpt_trial/tiles/spawn_marker_red.png")

var world: BattleWorld
var militia_only := false


func _draw() -> void:
	if world == null:
		return
	if militia_only:
		_draw_fortress()
		for cell: Vector2i in world.spawn_cells:
			var center := world.cell_center(cell)
			draw_texture_rect(SPAWN_MARKER, Rect2(center + Vector2(-9, -32), Vector2(18, 18)), false)
		_draw_operators()
		return
	_draw_neutral_sites()
	_draw_operators()
	_draw_enemies()
	_draw_shots()
	_draw_effects()


func _draw_operators() -> void:
	var clock := Time.get_ticks_msec()
	for tower in world.active_towers:
		var is_militia := bool(tower.get("militia", false))
		if is_militia != militia_only or tower.tower_id == "fortress" or not world.is_tower_visible(tower):
			continue
		var center := world.cell_center(tower.cell).round()
		var role: Dictionary = ROSTER.SLOTS[tower.tower_id]
		var tint: Color = role.accent
		var foot := center + Vector2(0, 9)
		draw_rect(Rect2(foot - Vector2(12, 2), Vector2(24, 5)), Color("#111721ba"))
		var frames: SpriteFrames = role.frames
		var animation := &"idle"
		var frame := _loop_frame(frames, animation, clock + int(tower.cell.x) * 71)
		if frames.has_animation(&"scan"):
			var scan_frame := _animation_frame(frames, &"scan", clock % 2900)
			if scan_frame < frames.get_frame_count(&"scan"):
				animation = &"scan"
				frame = scan_frame
		if frames.has_animation(&"attack") and tower.has("attack_started_msec"):
			var attack_frame := _animation_frame(frames, &"attack", clock - int(tower.attack_started_msec))
			if attack_frame < frames.get_frame_count(&"attack"):
				animation = &"attack"
				frame = attack_frame
		var color := Color.WHITE
		var caption := "Lv%d" % int(tower.level)
		if is_militia:
			caption = "民兵"
			tint = Color("#8fdd9c")
			if int(tower.get("watch_layers", 0)) == 0:
				color = Color("#8193a5")
		_draw_frame(frames.get_frame_texture(animation, frame), foot, 47.0,
			bool(tower.get("facing_left", false)), color)
		draw_rect(Rect2(center + Vector2(-13, 13), Vector2(26, 11)), Color("#141b23ea"))
		draw_string(ThemeDB.fallback_font, center + Vector2(-10, 22), caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, tint)


func _draw_neutral_sites() -> void:
	var clock := Time.get_ticks_msec()
	for cell in world.neutral_sites:
		var center := world.cell_center(cell)
		var id := str(world.neutral_sites[cell].id)
		var mine := id == "mine"
		var tint := Color("#e9c775") if mine else Color("#b0d4a1")
		var frames: SpriteFrames = SITES[id]
		var frame := _loop_frame(frames, &"idle", clock + cell.x * 79)
		_draw_frame(frames.get_frame_texture(&"idle", frame), center + Vector2(0, 11), 43.0, false, Color.WHITE)
		var sign := Rect2(center + Vector2(-14, 12), Vector2(28, 12))
		draw_rect(sign, Color("#172129"))
		draw_rect(sign, tint, false, 1.0)
		draw_string(ThemeDB.fallback_font, center + Vector2(-10, 22), "金矿" if mine else "民居",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tint)


func _draw_fortress() -> void:
	var center := world.cell_center(world.fortress_cell)
	var texture := FORTRESS.get_frame_texture(&"idle", 0)
	_draw_frame(texture, center + Vector2(0, 12), 47.0, false, Color.WHITE)
	draw_texture_rect(GATE_MARKER, Rect2(center + Vector2(-9, -39), Vector2(18, 18)), false)


func _draw_enemies() -> void:
	var clock := Time.get_ticks_msec()
	var move_clock := roundi(clock * ENEMY_MOVE_ANIMATION_RATE)
	for enemy in world.enemies:
		if not bool(enemy.visible):
			continue
		var position := Vector2(enemy.position).round()
		var frames: SpriteFrames = ENEMIES[enemy.id]
		var height := 42.0
		var frame := _loop_frame(frames, &"move", move_clock + int(enemy.uid) * 67)
		var texture := frames.get_frame_texture(&"move", frame)
		if clock - int(enemy.get("hit_started_msec", -1000)) < 90:
			texture = frames.get_frame_texture(&"hit", 0)
		var tint := Color("#b2dcff") if float(enemy.slow_remaining) > 0.0 else Color.WHITE
		_draw_frame(texture, position + Vector2(0, 8), height, bool(enemy.get("facing_left", false)), tint)
		var ratio := clampf(float(enemy.hp) / float(enemy.max_hp), 0.0, 1.0)
		var bar := position + Vector2(-9, 6.0 - height)
		draw_rect(Rect2(bar, Vector2(18, 3)), Color("#201a21"))
		draw_rect(Rect2(bar, Vector2(18 * ratio, 3)), Color("#ef726a"))


func _animation_frame(frames: SpriteFrames, animation: StringName, elapsed_msec: int) -> int:
	return floori(elapsed_msec * frames.get_animation_speed(animation) / 1000.0)


func _loop_frame(frames: SpriteFrames, animation: StringName, elapsed_msec: int) -> int:
	return posmod(_animation_frame(frames, animation, elapsed_msec), frames.get_frame_count(animation))


func _draw_frame(texture: Texture2D, foot: Vector2, height: float, flipped: bool, tint: Color) -> void:
	draw_set_transform(foot.round(), 0.0, Vector2(-1, 1) if flipped else Vector2.ONE)
	var rect := Rect2(Vector2(-height * 0.5, -height * 57.0 / 64.0), Vector2.ONE * height)
	draw_texture_rect(texture, rect, false, tint)
	draw_set_transform(Vector2.ZERO)


func _draw_shots() -> void:
	for shot in world.shots:
		var progress := 1.0 - float(shot.remaining) / maxf(float(shot.total), 0.001)
		var target := Vector2(shot.fixed_position)
		for enemy in world.enemies:
			if int(enemy.uid) == int(shot.target_uid) and bool(enemy.visible):
				target = enemy.position
				break
		var current := Vector2(shot.from).lerp(target, progress)
		if shot.kind == "cannon":
			var ball := current.round()
			draw_circle(ball, 4.0, Color("#211d19"))
			draw_circle(ball, 3.0, Color("#514a40"))
			draw_rect(Rect2(ball - Vector2(2, 2), Vector2(2, 1)), Color("#b79b73"))
		elif shot.kind == "musket":
			if progress < 0.4:
				draw_line(shot.from, target, Color("#ffcc8c"), 1.5)
		elif shot.kind == "slinger":
			var arc := Vector2(0, -sin(progress * PI) * 14.0)
			draw_rect(Rect2((current + arc).round() - Vector2(2, 2), Vector2(4, 4)), Color("#cfb79c"))
		else:
			var tail := current - (target - Vector2(shot.from)).normalized() * 9.0
			draw_line(tail, current, Color("#f4d38c"), 2.0)


func _draw_effects() -> void:
	for effect in world.effects:
		var alpha := clampf(float(effect.remaining) / maxf(float(effect.total), 0.001), 0.0, 1.0)
		match str(effect.kind):
			"burst":
				var frame := clampi(floori((1.0 - alpha) * 5.0), 0, 4)
				var size := Vector2.ONE * clampf(float(effect.radius) * 1.5, 44.0, 86.0)
				draw_texture_rect_region(BLAST, Rect2(Vector2(effect.position) - size * 0.5, size),
					Rect2(frame * 48, 0, 48, 48))
			"text":
				draw_string(ThemeDB.fallback_font, effect.position, effect.text, HORIZONTAL_ALIGNMENT_LEFT,
					-1, 13, Color(1.0, 0.85, 0.58, alpha))
			"death":
				var frames: SpriteFrames = ENEMIES[effect.id]
				var count := frames.get_frame_count(&"die")
				var index := mini(count - 1, floori((1.0 - alpha) * count))
				_draw_frame(frames.get_frame_texture(&"die", index), Vector2(effect.position) + Vector2(0, 8),
					42.0, bool(effect.facing_left), Color(Color.WHITE, minf(1.0, alpha * 4.0)))
