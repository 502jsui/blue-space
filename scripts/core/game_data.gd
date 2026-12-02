extends Node

const DATA_ROOT := "res://data/"
const LEVEL_ROOT := DATA_ROOT + "levels/"
const BALANCE_FIELDS := preload("res://scripts/core/balance_fields.gd")
const BALANCE_PATH := "user://balance_overrides_v3.cfg"
const BALANCE_DEFAULTS_REVISION := 1

var towers: Dictionary = {}
var enemies: Dictionary = {}
var levels: Dictionary = {}
var rules: Dictionary = {}
var strings: Dictionary = {}
var errors: Array[String] = []
var _balance_defaults: Dictionary = {}


func _ready() -> void:
	load_all()


func load_all() -> void:
	errors.clear()
	towers = _index_array(_load_json_array(DATA_ROOT + "towers.json"))
	enemies = _index_array(_load_json_array(DATA_ROOT + "enemies.json"))
	strings = _load_json(DATA_ROOT + "strings.json")
	levels.clear()
	for level_id in range(1, 5):
		var level_path := LEVEL_ROOT + "level_%02d.json" % level_id
		var level := _load_json(level_path)
		if level.is_empty():
			errors.append("Missing or invalid level: " + level_path)
			continue
		levels[str(level_id)] = level
	_capture_balance_defaults()
	var custom := ConfigFile.new()
	if custom.load(BALANCE_PATH) == OK:
		var saved: Variant = custom.get_value("balance", "values", {})
		if saved is Dictionary:
			var revision: Variant = custom.get_value("balance", "defaults_revision", 0)
			if not revision is int or revision < BALANCE_DEFAULTS_REVISION:
				_update_saved_deployment_defaults(saved)
			_set_balance(BALANCE_FIELDS.merge(_balance_defaults, saved))
	validate_all()
	if not errors.is_empty():
		for message in errors:
			push_error("[GameData] " + message)


func balance_snapshot() -> Dictionary:
	return {
		"towers": towers.duplicate(true), "enemies": enemies.duplicate(true),
		"levels": levels.duplicate(true), "rules": rules.duplicate(true),
	}


func balance_defaults() -> Dictionary:
	return _balance_defaults.duplicate(true)


func save_balance(draft: Dictionary) -> Error:
	var values := BALANCE_FIELDS.merge(_balance_defaults, draft)
	_set_balance(values)
	var config := ConfigFile.new()
	config.set_value("balance", "values", values)
	config.set_value("balance", "defaults_revision", BALANCE_DEFAULTS_REVISION)
	var pending := BALANCE_PATH + ".tmp"
	var status := config.save(pending)
	if status != OK:
		return status
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(pending), ProjectSettings.globalize_path(BALANCE_PATH))


func _update_saved_deployment_defaults(saved: Dictionary) -> void:
	var saved_towers: Variant = saved.get("towers")
	if not saved_towers is Dictionary:
		return
	# Older modifier saves included placeholder deployment times even for unedited towers.
	var previous_defaults := {"watchtower": 1.0, "archer": 1.5, "musket": 2.0,
		"cannon": 2.5, "crossbow": 2.0, "slinger": 2.0}
	for tower_id in previous_defaults:
		var tower: Variant = saved_towers.get(tower_id)
		if not tower is Dictionary or not tower.has("recover_time"):
			continue
		var previous: float = previous_defaults[tower_id]
		if tower.get("build_time") == previous:
			tower.erase("build_time")
		var tiers: Variant = tower.get("tiers")
		if tiers is Array:
			for tier: Variant in tiers:
				if tier is Dictionary and tier.get("build_time") == previous:
					tier.erase("build_time")

	# The first deployment-time release saved 3.7 seconds as the archer's Lv2 default.
	var archer: Variant = saved_towers.get("archer")
	if not archer is Dictionary or archer.has("recover_time"):
		return
	var archer_tiers: Variant = archer.get("tiers")
	if archer_tiers is Array and not archer_tiers.is_empty() and archer_tiers[0] is Dictionary:
		var second_rank: Dictionary = archer_tiers[0]
		var saved_time: Variant = second_rank.get("build_time")
		if (saved_time is float or saved_time is int) and is_equal_approx(saved_time, 3.7):
			second_rank.erase("build_time")


func _capture_balance_defaults() -> void:
	for tower: Dictionary in towers.values():
		tower["vision_range"] = float(tower.get("range", 0.1))
		tower["watch_strength"] = 1
		tower["projectile_time"] = 0.28 if bool(tower.get("area_damage", false)) else 0.16
		tower["slow_ratio"] = float(tower.get("slow_ratio", 0.0))
		tower["slow_duration"] = float(tower.get("slow_duration", 0.0))
		var inherited := tower.duplicate()
		inherited.erase("tiers")
		for index in tower.tiers.size():
			var overrides: Dictionary = tower.tiers[index]
			var tier := inherited.duplicate()
			tier.erase("design_id")
			tier.merge(overrides, true)
			tier.vision_range = float(tier.range)
			tower.tiers[index] = tier
			inherited = tier
	for level: Dictionary in levels.values():
		for wave: Dictionary in level.get("waves", []):
			if not wave.has("sections"):
				wave["sections"] = [{"start_time": wave.get("start_time", 5.0),
					"spawn": wave.get("spawn", "S1"), "enemies": wave.get("enemies", [])}]
				for key in ["start_time", "spawn", "enemies"]:
					wave.erase(key)
			for section: Dictionary in wave.sections:
				section["timed"] = section.has("duration_base")
				section["duration_base"] = float(section.get("duration_base", 0.0))
				section["duration_grace"] = float(section.get("duration_grace", 0.0))
				for group: Dictionary in section.get("enemies", []):
					group["id"] = _enemy_design_id(group.id)
					group["delay"] = float(group.get("delay", 0.0))
					for key in ["armor_boost", "health_boost", "speed_boost"]:
						group[key] = int(group.get(key, 0))
	rules = {
		"minimum_damage": 1.0, "fog_interval": 1.0, "reward_delay": 0.7,
		"mine_initial_limit": 2, "mine_wave_limit": 2, "mine_income": 10, "mine_interval": 3.0,
		"villager_damage_bonus": 0.10, "watch_attack_bonus": 0.10, "watch_vision_bonus": 0.10,
		"enemy_armor_boost": 5.0, "enemy_health_boost": 0.20, "enemy_speed_boost": 0.20,
	}
	_balance_defaults = balance_snapshot()


func _set_balance(values: Dictionary) -> void:
	towers = values.towers
	enemies = values.enemies
	levels = values.levels
	rules = values.rules


func get_tower(tower_id: String) -> Dictionary:
	return towers.get(tower_id, {})


func get_tower_stats(tower_id: String, rank: int) -> Dictionary:
	return tower_stats(get_tower(tower_id), rank)


func tower_stats(record: Dictionary, rank: int) -> Dictionary:
	var tiers: Array = record.get("tiers", [])
	return tiers[rank - 2] if rank > 1 and rank - 2 < tiers.size() else record


func tower_grant(reference: Variant) -> Dictionary:
	var key := str(reference)
	if towers.has(key):
		return {"tower_id": key, "level": 1}
	var code := int(reference) if reference is float or reference is int else key.trim_prefix("#").trim_prefix("B").to_int()
	if code > 0:
		for id: String in towers:
			var record: Dictionary = towers[id]
			if int(record.design_id) == code:
				return {"tower_id": id, "level": 1}
			for index in record.tiers.size():
				if int(record.tiers[index].get("design_id", 0)) == code:
					return {"tower_id": id, "level": index + 2}
	return {}


func _enemy_design_id(reference: Variant) -> String:
	var key := str(reference)
	var code := int(reference) if reference is float or reference is int else key.trim_prefix("#").trim_prefix("E").to_int()
	if code > 0:
		for id: String in enemies:
			if int(enemies[id].design_id) == code:
				return id
	return key


func get_enemy(enemy_id: String) -> Dictionary:
	return enemies.get(enemy_id, {})


func get_level(level_id: int) -> Dictionary:
	return levels.get(str(level_id), {})


func get_grid(level_id: int) -> Array[String]:
	var path := LEVEL_ROOT + "level_%02d.grid" % level_id
	var rows: Array[String] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("Cannot open grid: " + path)
		return rows
	while not file.eof_reached():
		var row := file.get_line()
		if not row.is_empty():
			rows.append(row)
	return rows


func text(key: String) -> String:
	return str(strings.get(key, key))


func event_text(reference: Variant) -> String:
	var key := str(reference).strip_edges()
	if key.is_empty() or key == "*" or key == "0000":
		return ""
	if key.begins_with("#W"):
		return str(strings.get(key.trim_prefix("#W"), ""))
	return text(key)


func validate_all() -> void:
	if towers.size() != 7:
		errors.append("Expected 7 towers, found %d" % towers.size())
	if enemies.size() != 8:
		errors.append("Expected 8 enemies, found %d" % enemies.size())
	if levels.size() != 4:
		errors.append("Expected 4 levels, found %d" % levels.size())

	for tower_id in towers:
		var tower: Dictionary = towers[tower_id]
		for field in ["id", "name", "range", "damage", "cooldown", "build_time", "area_damage", "splash_damage", "damage_range", "upgrade_costs"]:
			if not tower.has(field):
				errors.append("Tower %s missing field %s" % [tower_id, field])

	for enemy_id in enemies:
		var enemy: Dictionary = enemies[enemy_id]
		for field in ["id", "name", "hp", "speed", "armor", "home_damage"]:
			if not enemy.has(field):
				errors.append("Enemy %s missing field %s" % [enemy_id, field])

	for level_id in levels:
		_validate_level(int(level_id), levels[level_id])


func _validate_level(level_id: int, level: Dictionary) -> void:
	var grid := get_grid(level_id)
	if grid.size() != 64:
		errors.append("Level %d grid rows expected 64, got %d" % [level_id, grid.size()])
		return
	for row_index in grid.size():
		if grid[row_index].length() != 64:
			errors.append("Level %d grid row %d has length %d" % [level_id, row_index + 1, grid[row_index].length()])

	var bounds: Array = level.get("camera_bounds", [])
	if bounds.size() != 4 or bounds[0] < 0 or bounds[1] < 0 or bounds[2] > 64 or bounds[3] > 64 or bounds[0] >= bounds[2] or bounds[1] >= bounds[3]:
		errors.append("Level %d has invalid camera_bounds" % level_id)
	var start: Array = level.get("camera_start", [])
	if start.size() != 2 or start[0] < bounds[0] or start[0] >= bounds[2] or start[1] < bounds[1] or start[1] >= bounds[3]:
		errors.append("Level %d camera_start is outside camera_bounds" % level_id)

	var buildable_count := 0
	var spawn_count := 0
	var gate_count := 0
	for row in grid:
		buildable_count += row.count(",") + row.count("*")
		spawn_count += row.count("S")
		gate_count += row.count("D")
	if buildable_count < 8:
		errors.append("Level %d has only %d buildable cells" % [level_id, buildable_count])
	if spawn_count < 1:
		errors.append("Level %d has no spawn cells" % level_id)
	if gate_count < 1:
		errors.append("Level %d has no gate cell" % level_id)

	for route_id in level.get("routes", {}):
		_validate_route(level_id, level, route_id, grid)
	for spawn_id in level.get("spawns", {}):
		if not level.routes.has(level.spawns[spawn_id]):
			errors.append("Level %d spawn %s points to missing route" % [level_id, spawn_id])
	_validate_grants(level_id, level.get("initial_towers", []))
	for wave: Dictionary in level.get("waves", []):
		_validate_grants(level_id, wave.get("reward_towers", []))
		for section: Dictionary in wave.sections:
			for group: Dictionary in section.get("enemies", []):
				if not enemies.has(group.id):
					errors.append("Level %d wave contains unknown enemy %s" % [level_id, group.id])
				if not level.routes.has(route_for_group(level, section, group)):
					errors.append("Level %d wave contains a missing spawn or route" % level_id)
	var occupied := {}
	for site: Dictionary in level.get("sites", []):
		var cell := Vector2i(site.cell[0], site.cell[1])
		if not Rect2i(0, 0, 64, 64).has_point(cell) or grid[cell.y][cell.x] not in [",", "*"] or occupied.has(cell):
			errors.append("Level %d site %s has invalid location %s" % [level_id, site.id, cell])
		if site.id not in ["mine", "house"] and (not towers.has(site.id) or towers[site.id].type != "attack"):
			errors.append("Level %d has unknown neutral site %s" % [level_id, site.id])
		occupied[cell] = true


func route_for_group(level: Dictionary, section: Dictionary, group: Dictionary) -> String:
	var spawn_id := str(group.get("spawn", section.get("spawn", "S1")))
	return str(group.get("route", level.spawns.get(spawn_id, "")))


func _validate_grants(level_id: int, grants: Array) -> void:
	for reference in grants:
		if tower_grant(reference).is_empty():
			errors.append("Level %d event grants an unknown tower %s" % [level_id, reference])


func _validate_route(level_id: int, level: Dictionary, route_id: String, grid: Array[String]) -> void:
	var route: Dictionary = level.routes[route_id]
	var code := str(route.get("code", ""))
	var start: Array = route.get("start", [])
	if start.size() != 2:
		errors.append("Level %d route %s has invalid start" % [level_id, route_id])
		return
	var cell := Vector2i(start[0], start[1])
	var directions := {
		"1": Vector2i(0, -1),
		"2": Vector2i(-1, 0),
		"3": Vector2i(0, 1),
		"4": Vector2i(1, 0),
		"0": Vector2i.ZERO,
	}
	for index in code.length():
		var token := code[index]
		if not directions.has(token):
			errors.append("Level %d route %s invalid code token %s" % [level_id, route_id, token])
			return
		cell += directions[token]
		if index < code.length() - 1:
			if cell.x < 0 or cell.x >= 64 or cell.y < 0 or cell.y >= 64:
				errors.append("Level %d route %s leaves map at step %d" % [level_id, route_id, index + 1])
				return
			var tile_char := grid[cell.y][cell.x]
			if tile_char not in ["=", "D"]:
				errors.append("Level %d route %s step %d is not road: %s at %s" % [level_id, route_id, index + 1, tile_char, cell])
				return
	var expected_length := maxi(0, code.length() - 1)
	if int(route.get("length", -1)) != expected_length:
		errors.append("Level %d route %s length mismatch" % [level_id, route_id])
	if cell.x < 0 or cell.x >= 64 or cell.y < 0 or cell.y >= 64 or grid[cell.y][cell.x] != "D":
		errors.append("Level %d route %s does not end at gate" % [level_id, route_id])


func _load_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("Cannot open " + path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	errors.append("Invalid JSON object: " + path)
	return {}


func _load_json_array(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("Cannot open " + path)
		return []
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Array:
		return parsed
	errors.append("Invalid JSON array: " + path)
	return []


func _index_array(records: Array) -> Dictionary:
	var indexed := {}
	for record in records:
		if record is Dictionary and record.has("id"):
			indexed[str(record.id)] = record
	return indexed
