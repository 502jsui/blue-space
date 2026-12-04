class_name BattleWorld
extends Node2D

signal stats_changed(stats: Dictionary)
signal inventory_changed(items: Dictionary)
signal selection_changed(selection: Dictionary)
signal toast_requested(text: String)
signal event_requested(title: String, text: String)
signal game_finished(victory: bool, completeness: float, best: float)

enum Phase {
	PREPARE,
	SPAWNING,
	WAIT_CLEAR,
	FINAL_CLEAR,
	REWARD,
	VICTORY,
	DEFEAT,
}

enum SlotState { READY, BUILDING, DEPLOYED }

const MAP_SIZE := Vector2i(64, 64)
const CELL_SIZE := 32
const MIN_CAMERA_ZOOM := 0.75
const MAX_CAMERA_ZOOM := 3.0
const WATER_FOG := Vector2i(1, 0)
const STAGE_TILES := preload("res://scripts/battle/stage_atlas.gd")
const WATER_SURFACE := preload("res://scripts/battle/water_surface.gd")
const ROSTER := preload("res://scripts/battle/operator_roster.gd")

var level_id := 1
var level: Dictionary = {}
var grid: Array[String] = []
var map_model := BattleMapModel.new()
var route_codes: Dictionary = {}
var camera: Camera2D

var ground_layer: TileMapLayer
var _water_surface: WATER_SURFACE
var fog_layer: TileMapLayer
var marker_layer: TileMapLayer
var entities: Node2D
var militia_layer: Node2D
var build_overlay: Node2D
var fog_source_id := -1

var hp := 12
var max_hp := 12
var gold := 0
var phase := Phase.PREPARE
var wave_index := 0
var section_index := 0
var prepare_remaining := 5.0
var wave_elapsed := 0.0
var section_end_time := 0.0
var _warned := false
var reward_remaining := 0.0
var pending_spawns: Array[Dictionary] = []
var _spawned_per_group: Dictionary = {}
var game_over := false

var tower_inventory: Dictionary[int, Dictionary] = {}
var _next_slot_id := 1
var active_towers: Array[Dictionary] = []
var neutral_sites: Dictionary[Vector2i, Dictionary] = {}
var visible_houses := 0
var constructions: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var shots: Array[Dictionary] = []
var effects: Array[Dictionary] = []
var fogged_cells: Dictionary = {}

var selected_slot_id := 0
var selected_tower: Dictionary = {}
var inspected_cell := Vector2i(-1, -1)
var hover_cell := Vector2i(-1, -1)
var fortress_cell := Vector2i.ZERO
var gate_cell := Vector2i.ZERO
var spawn_cells: Dictionary = {}
var _next_enemy_uid := 1
var _fog_timer := 0.0
var _hud_timer := 0.0
var _attack_sound_timer := 0.0


func initialize(new_level_id: int, level_camera: Camera2D) -> void:
	level_id = clampi(new_level_id, 1, 4)
	level = GameData.get_level(level_id)
	grid = GameData.get_grid(level_id)
	camera = level_camera
	max_hp = int(level.get("max_hp", 12))
	hp = max_hp
	gold = int(level.get("initial_gold", 0))
	_build_render_layers()
	_load_map()
	_build_routes()
	_build_inventory()
	_create_fixed_fortress()
	_create_neutral_sites()
	_configure_camera()
	_refresh_fog()
	_begin_wave(0)
	_emit_stats()
	inventory_changed.emit(tower_inventory.duplicate(true))


func _process(delta: float) -> void:
	if game_over:
		return
	_fog_timer -= delta
	if _fog_timer <= 0.0:
		_fog_timer = float(GameData.rules.fog_interval)
		_refresh_fog()

	_update_constructions(delta)
	_update_mines(delta)
	_update_towers(delta)
	_update_enemies(delta)
	_update_shots(delta)
	_update_effects(delta)
	_update_phase(delta)

	_attack_sound_timer = maxf(0.0, _attack_sound_timer - delta)
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.1
		_emit_stats()
	if entities != null:
		entities.queue_redraw()
		militia_layer.queue_redraw()
	if build_overlay != null:
		build_overlay.queue_redraw()


func _update_phase(delta: float) -> void:
	match phase:
		Phase.PREPARE:
			prepare_remaining = maxf(0.0, prepare_remaining - delta)
			if not _warned and section_index == 0 and prepare_remaining <= 1.6:
				_warned = true
				AudioManager.play_sfx("warning")
			if prepare_remaining <= 0.0:
				_start_spawning()
		Phase.SPAWNING:
			wave_elapsed += delta
			var spawned := false
			while not pending_spawns.is_empty() and wave_elapsed >= float(pending_spawns.back().due):
				var spawn: Dictionary = pending_spawns.pop_back()
				_spawn_enemy(str(spawn.enemy_id), str(spawn.route_id), spawn.stats)
				_spawned_per_group[spawn.group] = int(_spawned_per_group.get(spawn.group, 0)) + 1
				spawned = true
			if spawned:
				AudioManager.play_sfx("spawn")
			if pending_spawns.is_empty():
				var section := _current_section()
				if not bool(section.timed):
					phase = Phase.WAIT_CLEAR
				elif wave_elapsed >= section_end_time or (wave_elapsed >= float(section.duration_base) and enemies.is_empty()):
					_end_section()
		Phase.WAIT_CLEAR:
			if enemies.is_empty():
				_end_section()
		Phase.FINAL_CLEAR:
			if enemies.is_empty():
				_finish_game(true)
		Phase.REWARD:
			reward_remaining -= delta
			if reward_remaining <= 0.0:
				_begin_wave(wave_index + 1)


func _begin_wave(index: int) -> void:
	wave_index = index
	_begin_section(0)


func _begin_section(index: int) -> void:
	section_index = index
	phase = Phase.PREPARE
	prepare_remaining = float(_current_section().start_time)
	wave_elapsed = 0.0
	_warned = false
	pending_spawns.clear()
	_spawned_per_group.clear()
	_emit_stats()


func _current_section() -> Dictionary:
	return level.waves[wave_index].sections[section_index]


func _start_spawning() -> void:
	phase = Phase.SPAWNING
	wave_elapsed = 0.0
	_schedule_pending_spawns()
	if section_index == 0:
		for site in neutral_sites.values():
			if site.id == "mine":
				site.reserve += int(GameData.rules.mine_wave_limit)
	AudioManager.play_music("battle", true)
	_emit_stats()


func _schedule_pending_spawns() -> void:
	pending_spawns.clear()
	var section := _current_section()
	section_end_time = float(section.duration_base) + float(section.duration_grace)
	var groups: Array = section.enemies
	for group_index in groups.size():
		var group: Dictionary = groups[group_index]
		var route_id := GameData.route_for_group(level, section, group)
		var delay := float(group.get("delay", 0.0))
		var interval := float(group.get("interval", 1.0))
		for index in range(int(_spawned_per_group.get(group_index, 0)), int(group.get("count", 0))):
			pending_spawns.append({
				"due": delay + index * interval,
				"enemy_id": str(group.get("id", "bandit")),
				"route_id": route_id,
				"group": group_index,
				"stats": group,
			})
	pending_spawns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.group > b.group if a.due == b.due else a.due > b.due
	)
	if not pending_spawns.is_empty():
		section_end_time = maxf(section_end_time, float(pending_spawns.front().due))


func _end_section() -> void:
	var wave: Dictionary = level.waves[wave_index]
	if section_index + 1 < wave.sections.size():
		_begin_section(section_index + 1)
		return
	var gold_reward := int(wave.get("reward_gold", 0))
	var grants: Array = wave.get("reward_towers", [])
	var timed := bool(_current_section().timed)
	phase = Phase.FINAL_CLEAR if wave_index + 1 == level.waves.size() else Phase.REWARD
	reward_remaining = 0.0 if timed else float(GameData.rules.reward_delay)
	if phase == Phase.REWARD:
		AudioManager.play_music("intermission", true)
	gold += gold_reward
	_grant_towers(grants)
	_emit_stats()
	var lines: Array[String] = ["金币奖励  %d 金" % gold_reward]
	var reinforcements := {}
	for reference in grants:
		var grant := GameData.tower_grant(reference)
		if not grant.is_empty() and ROSTER.SLOTS.has(grant.tower_id):
			var name := str(GameData.get_tower(grant.tower_id).name)
			reinforcements[name] = int(reinforcements.get(name, 0)) + 1
	if not reinforcements.is_empty():
		var names: Array[String] = []
		for name in reinforcements:
			names.append("%s ×%d" % [name, reinforcements[name]])
		lines.append("增援  " + "、".join(names))
	var text := GameData.event_text(wave.get("event_text", ""))
	if not text.is_empty():
		lines.append(text)
	if phase == Phase.FINAL_CLEAR:
		lines.append("继续查看关卡结算。" if enemies.is_empty() else "场上还有 %d 名敌人，清理后进入关卡结算。" % enemies.size())
	event_requested.emit("第 %d 波结算" % (wave_index + 1), "\n\n".join(lines))


func _finish_game(victory: bool) -> void:
	if game_over:
		return
	game_over = true
	phase = Phase.VICTORY if victory else Phase.DEFEAT
	pending_spawns.clear()
	enemies.clear()
	shots.clear()
	var completeness := completeness_percent()
	ProgressStore.save_result(level_id, victory, completeness)
	var best := ProgressStore.best_completeness(level_id)
	if victory:
		AudioManager.play_music("ending")
		AudioManager.play_sfx("win")
	else:
		AudioManager.play_music("defeat")
		AudioManager.play_sfx("lose")
	game_finished.emit(victory, completeness, best)
	_emit_stats()


func handle_map_click(cell: Vector2i) -> void:
	if game_over or not map_model.is_inside(cell):
		return
	var clicked_tower := tower_at(cell)
	if is_tower_visible(clicked_tower):
		select_tower(clicked_tower)
		return
	var state := selected_slot()
	if not state.is_empty() and state.status == SlotState.READY:
		if build_blocker(cell).is_empty():
			attempt_build(cell)
		else:
			inspected_cell = cell
			selection_changed.emit(selection_snapshot())
		return
	clear_selection(cell)


func has_inspected_cell() -> bool:
	return map_model.is_inside(inspected_cell)


func build_blocker(cell: Vector2i) -> String:
	if not map_model.is_buildable(cell):
		return "只有裸地或地标可建"
	if is_fogged(cell):
		return "迷雾中不能建造"
	if map_model.is_occupied(cell):
		return "该格已被占用"
	return ""


func attempt_build(cell: Vector2i) -> bool:
	var state := selected_slot()
	if game_over or state.is_empty():
		return false
	if state.status != SlotState.READY:
		toast_requested.emit("该防御位正在使用")
		return false
	var blocker := build_blocker(cell)
	if not blocker.is_empty():
		toast_requested.emit(blocker)
		return false

	inspected_cell = Vector2i(-1, -1)
	map_model.set_occupied(cell, true)
	_refresh_beacon(cell)
	state.status = SlotState.BUILDING
	var data := GameData.get_tower_stats(state.tower_id, state.level)
	var duration := float(data.build_time)
	var construction := {
		"slot_id": selected_slot_id,
		"tower_id": state.tower_id,
		"cell": cell,
		"level": state.level,
		"remaining": duration,
		"total": duration,
	}
	state.construction = construction
	constructions.append(construction)
	AudioManager.play_sfx("place")
	inventory_changed.emit(tower_inventory.duplicate(true))
	selection_changed.emit(selection_snapshot())
	return true


func selected_slot() -> Dictionary:
	return tower_inventory.get(selected_slot_id, {})


func selected_tower_type() -> String:
	return str(selected_tower.get("tower_id", selected_slot().get("tower_id", "")))


func select_item(slot_id: int) -> void:
	if not tower_inventory.has(slot_id):
		return
	inspected_cell = Vector2i(-1, -1)
	selected_slot_id = slot_id
	selected_tower = selected_slot().get("tower", {})
	selection_changed.emit(selection_snapshot())
	if build_overlay != null:
		build_overlay.queue_redraw()


func select_tower(tower: Dictionary) -> void:
	inspected_cell = tower.cell
	selected_tower = tower
	selected_slot_id = int(tower.get("slot_id", 0))
	selection_changed.emit(selection_snapshot())
	if build_overlay != null:
		build_overlay.queue_redraw()


func clear_selection(cell := Vector2i(-1, -1)) -> void:
	inspected_cell = cell
	selected_slot_id = 0
	selected_tower = {}
	selection_changed.emit(selection_snapshot())
	if build_overlay != null:
		build_overlay.queue_redraw()


func upgrade_selected() -> void:
	var state := selected_slot()
	if game_over or state.is_empty() or state.status != SlotState.DEPLOYED:
		return
	var level_now := int(selected_tower.level)
	var data := GameData.get_tower(str(selected_tower.tower_id))
	var costs: Array = data.get("upgrade_costs", [])
	if level_now >= costs.size() + 1:
		toast_requested.emit("已满级")
		return
	var cost := int(costs[level_now - 1])
	if cost < 0:
		return
	if gold < cost:
		toast_requested.emit("金不足")
		return
	gold -= cost
	selected_tower.level = level_now + 1
	state.level = selected_tower.level
	AudioManager.play_sfx("button")
	_refresh_fog()
	_emit_stats()
	inventory_changed.emit(tower_inventory.duplicate(true))
	selection_changed.emit(selection_snapshot())


func recover_selected() -> void:
	var state := selected_slot()
	if game_over or state.is_empty() or state.status != SlotState.DEPLOYED:
		return
	var tower: Dictionary = state.tower
	map_model.set_occupied(tower.cell, false)
	_refresh_beacon(tower.cell)
	active_towers.erase(tower)
	state.status = SlotState.READY
	state.erase("tower")
	selected_tower = {}
	AudioManager.play_sfx("recover")
	_refresh_fog()
	inventory_changed.emit(tower_inventory.duplicate(true))
	selection_changed.emit(selection_snapshot())


func set_hover_cell(cell: Vector2i) -> void:
	hover_cell = cell
	if build_overlay != null:
		build_overlay.queue_redraw()


func tower_at(cell: Vector2i) -> Dictionary:
	for tower in active_towers:
		if tower.cell == cell:
			return tower
	return {}


func construction_at(cell: Vector2i) -> Dictionary:
	for construction in constructions:
		if construction.cell == cell:
			return construction
	return {}


func is_fogged(cell: Vector2i) -> bool:
	return bool(fogged_cells.get(cell, false))


func is_tower_visible(tower: Dictionary) -> bool:
	return not tower.is_empty() and (bool(tower.get("militia", false)) or not is_fogged(tower.cell))


func completeness_percent() -> float:
	return clampf(float(hp) / float(max_hp) * 100.0, 0.0, 100.0)


func apply_balance(draft: Dictionary, live: Dictionary) -> Error:
	if game_over:
		return ERR_UNAVAILABLE
	var previous_level := level
	var previous_towers := GameData.towers
	var previous_rules := GameData.rules
	var save_status := GameData.save_balance(draft)
	level = GameData.get_level(level_id)

	var health_ratio := float(hp) / float(max_hp)
	max_hp = int(level.max_hp)
	var preserved_hp := maxi(1, roundi(health_ratio * max_hp))
	hp = clampi(int(live.get("hp", preserved_hp)), 0, max_hp)
	gold = maxi(0, int(live.get("gold", gold)))
	if hp == 0:
		_finish_game(false)
		return save_status

	_retune_constructions(previous_towers)
	_retune_enemies()
	_retune_wave(previous_level, previous_rules)
	_fog_timer = float(GameData.rules.fog_interval)
	_refresh_fog()
	entities.queue_redraw()
	militia_layer.queue_redraw()
	build_overlay.queue_redraw()
	selection_changed.emit(selection_snapshot())
	_emit_stats()
	return save_status


func _retune_constructions(previous: Dictionary) -> void:
	for construction in constructions:
		var old_time := float(GameData.tower_stats(previous[construction.tower_id], construction.level).build_time)
		var new_time := float(GameData.get_tower_stats(construction.tower_id, construction.level).build_time)
		if old_time != new_time:
			construction.remaining = _scaled_timer(float(construction.remaining), old_time, new_time)
			construction.total = new_time
	_update_constructions(0.0)


func _scaled_timer(remaining: float, before: float, after: float) -> float:
	if before <= 0.0 or after <= 0.0:
		return 0.0
	return clampf(remaining / before, 0.0, 1.0) * after


func _retune_enemies() -> void:
	for enemy in enemies:
		_apply_enemy_stats(enemy)


func _apply_enemy_stats(enemy: Dictionary) -> void:
	var data := GameData.get_enemy(enemy.id)
	var boosts: Dictionary = enemy.boosts
	var rules := GameData.rules
	var health_scale := 1.0 + float(rules.enemy_health_boost) * int(boosts.get("health_boost", 0))
	var speed_scale := 1.0 + float(rules.enemy_speed_boost) * int(boosts.get("speed_boost", 0))
	var new_hp := float(data.hp) * health_scale
	enemy.hp = new_hp * (float(enemy.hp) / float(enemy.max_hp))
	enemy.max_hp = new_hp
	enemy.armor = float(data.armor) + float(rules.enemy_armor_boost) * int(boosts.get("armor_boost", 0))
	enemy.speed = float(data.speed) * speed_scale
	enemy.home_damage = int(data.home_damage)


func _retune_wave(previous: Dictionary, old_rules: Dictionary) -> void:
	var old_section: Dictionary = previous.waves[wave_index].sections[section_index]
	var new_section := _current_section()
	match phase:
		Phase.PREPARE:
			prepare_remaining = maxf(0.0, prepare_remaining + float(new_section.start_time) - float(old_section.start_time))
		Phase.SPAWNING, Phase.WAIT_CLEAR:
			if old_section != new_section:
				_schedule_pending_spawns()
				phase = Phase.SPAWNING if bool(new_section.timed) or not pending_spawns.is_empty() else Phase.WAIT_CLEAR
		Phase.REWARD:
			if not bool(new_section.timed):
				reward_remaining = maxf(0.0, reward_remaining + float(GameData.rules.reward_delay) - float(old_rules.reward_delay))


func selection_snapshot() -> Dictionary:
	var info := {}
	var tower_id := selected_tower_type()
	if tower_id.is_empty():
		return info
	var state := selected_slot()
	var rank := int(selected_tower.get("level", state.get("level", 1)))
	info = GameData.get_tower_stats(tower_id, rank).duplicate()
	info["tower_id"] = tower_id
	info["level"] = rank
	info["status"] = state.get("status", SlotState.READY)
	info["slot_id"] = selected_slot_id
	if not selected_tower.is_empty():
		info["active_cell"] = selected_tower.cell
		info["active_level"] = int(selected_tower.level)
		info["fixed"] = bool(selected_tower.get("fixed", false))
		info["militia"] = bool(selected_tower.get("militia", false))
		info["watch_layers"] = int(selected_tower.get("watch_layers", 0))
		info["current_cooldown"] = _tower_cooldown(selected_tower)
		info["current_range"] = tower_range(selected_tower)
		info["current_vision"] = tower_vision(selected_tower)
		info["current_damage"] = tower_damage(selected_tower)
	return info


func stats_snapshot() -> Dictionary:
	var wave_total: int = level.get("waves", []).size()
	var next_wait := -1
	var remaining := -1
	var next_section := false
	if phase == Phase.PREPARE:
		next_wait = ceili(prepare_remaining)
		next_section = section_index > 0
	elif phase == Phase.SPAWNING and bool(_current_section().timed):
		var sections: Array = level.waves[wave_index].sections
		next_section = section_index + 1 < sections.size()
		if next_section:
			next_wait = ceili(float(sections[section_index + 1].start_time))
		elif wave_index + 1 < wave_total:
			next_wait = ceili(float(level.waves[wave_index + 1].sections[0].start_time))
		if next_wait >= 0:
			remaining = ceili(maxf(0.0, section_end_time - wave_elapsed))
	return {
		"hp": maxi(hp, 0),
		"max_hp": max_hp,
		"completeness": completeness_percent(),
		"gold": gold,
		"wave": mini(wave_index + 1, wave_total),
		"wave_total": wave_total,
		"section": section_index + 1 if level.waves[wave_index].sections.size() > 1 else 0,
		"next_wait": next_wait,
		"remaining": remaining,
		"next_section": next_section,
		"phase": phase_label(),
		"game_over": game_over,
	}


func phase_label() -> String:
	match phase:
		Phase.PREPARE:
			return "准备"
		Phase.SPAWNING:
			return "出兵"
		Phase.WAIT_CLEAR, Phase.FINAL_CLEAR:
			return "清场"
		Phase.REWARD:
			return "结算"
		Phase.VICTORY:
			return "胜利"
		Phase.DEFEAT:
			return "失败"
	return ""


func tower_range(tower: Dictionary) -> float:
	return _tower_radius(tower, "range")


func tower_vision(tower: Dictionary) -> float:
	return _tower_radius(tower, "vision_range")


func _tower_radius(tower: Dictionary, field: String) -> float:
	if bool(tower.get("militia", false)) and int(tower.get("watch_layers", 0)) == 0:
		return 0.0
	var data := _tower_stats(tower)
	var base := maxf(0.1, float(data[field]))
	if data.type == "function" and not bool(tower.get("fixed", false)):
		base *= 1.0 + float(GameData.rules.watch_vision_bonus) * int(tower.get("watch_layers", 0))
	return base


func tower_damage(tower: Dictionary) -> float:
	var data := _tower_stats(tower)
	return float(data.damage) * _damage_multiplier(tower, data)


func _damage_multiplier(tower: Dictionary, data: Dictionary) -> float:
	if data.type == "attack" and not bool(tower.get("militia", false)):
		return 1.0 + float(GameData.rules.villager_damage_bonus) * visible_houses
	return 1.0


func _tower_stats(tower: Dictionary) -> Dictionary:
	return GameData.get_tower_stats(str(tower.tower_id), int(tower.level))


func _tower_cooldown(tower: Dictionary) -> float:
	var layers := int(tower.get("watch_layers", 0))
	if bool(tower.get("militia", false)) and layers == 0:
		return -1.0
	var data := _tower_stats(tower)
	var base := float(data.cooldown)
	if base >= 0.0 and data.type == "attack":
		base *= maxf(0.0, 1.0 - float(GameData.rules.watch_attack_bonus) * layers)
	return base


func camera_bounds_world() -> Rect2:
	var bounds: Array = level.get("camera_bounds", [0, 0, 64, 64])
	return Rect2(
		Vector2(bounds[0], bounds[1]) * CELL_SIZE,
		Vector2(bounds[2] - bounds[0], bounds[3] - bounds[1]) * CELL_SIZE
	)


func camera_gate_position() -> Vector2:
	return cell_center(gate_cell)


func _emit_stats() -> void:
	stats_changed.emit(stats_snapshot())


func _load_map() -> void:
	STAGE_TILES.paint(grid, Rect2i(Vector2i.ZERO, MAP_SIZE), ground_layer, marker_layer)
	var water_cells := ground_layer.get_used_cells_by_id(STAGE_TILES.GROUND, STAGE_TILES.WATER)
	if not water_cells.is_empty():
		_water_surface = WATER_SURFACE.new()
		_water_surface.name = "WaterSurface"
		_water_surface.z_index = 1
		add_child(_water_surface)
		_water_surface.configure(water_cells, MAP_SIZE, CELL_SIZE)
	map_model.load_from_tilemap(ground_layer, MAP_SIZE)
	spawn_cells.clear()
	for cell: Vector2i in map_model.cells:
		var tile := map_model.tile(cell)
		if tile.spawn:
			spawn_cells[cell] = true
		elif tile.gate:
			gate_cell = cell


func _refresh_beacon(cell: Vector2i) -> void:
	if not bool(map_model.tile(cell).get("landmark", false)):
		return
	if map_model.is_occupied(cell):
		marker_layer.erase_cell(cell)
	else:
		marker_layer.set_cell(cell, STAGE_TILES.FEATURE, STAGE_TILES.LANDMARK_FLAG)


func _build_routes() -> void:
	route_codes.clear()
	for route_id in level.get("routes", {}):
		var route: Dictionary = level.routes[route_id]
		var start: Array = route.start
		var parsed := RouteCode.new()
		parsed.setup(Vector2i(start[0], start[1]), str(route.code))
		route_codes[route_id] = parsed


func _build_inventory() -> void:
	tower_inventory.clear()
	_grant_towers(level.get("initial_towers", ROSTER.SLOTS.keys()), false)


func _grant_towers(references: Array, notify := true) -> void:
	for reference in references:
		var grant := GameData.tower_grant(reference)
		if grant.is_empty() or not ROSTER.SLOTS.has(grant.tower_id):
			continue
		grant.status = SlotState.READY
		tower_inventory[_next_slot_id] = grant
		_next_slot_id += 1
	if notify and not references.is_empty():
		inventory_changed.emit(tower_inventory.duplicate(true))


func _create_fixed_fortress() -> void:
	fortress_cell = gate_cell
	var fortress := {
		"tower_id": "fortress",
		"cell": fortress_cell,
		"level": 1,
		"cooldown": 0.0,
		"fixed": true,
	}
	active_towers.append(fortress)
	map_model.set_occupied(fortress_cell, true)


func _create_neutral_sites() -> void:
	for record: Dictionary in level.get("sites", []):
		var cell := Vector2i(record.cell[0], record.cell[1])
		map_model.set_occupied(cell, true)
		_refresh_beacon(cell)
		if record.id in ["mine", "house"]:
			neutral_sites[cell] = {"id": record.id, "reserve": int(GameData.rules.mine_initial_limit), "elapsed": 0.0}
		else:
			active_towers.append({"tower_id": record.id, "cell": cell, "level": 1,
				"militia": true, "fixed": true, "cooldown": 0.0})


func _update_mines(delta: float) -> void:
	var interval := float(GameData.rules.mine_interval)
	var income := int(GameData.rules.mine_income)
	for cell in neutral_sites:
		var site := neutral_sites[cell]
		if site.id != "mine" or is_fogged(cell) or int(site.reserve) <= 0 or income <= 0:
			site.elapsed = 0.0
			continue
		site.elapsed = float(site.elapsed) + delta
		var ticks := floori(float(site.elapsed) / interval)
		if ticks <= 0:
			continue
		var payouts := mini(int(site.reserve), ticks)
		gold += payouts * income
		site.reserve -= payouts
		site.elapsed -= ticks * interval
		_emit_stats()


func _configure_camera() -> void:
	if camera == null:
		return
	var start: Array = level.get("camera_start", [32, 32])
	camera.position = cell_center(Vector2i(start[0], start[1]))
	camera.zoom = Vector2.ONE * clampf(float(level.get("camera_zoom", 1.0)), MIN_CAMERA_ZOOM, MAX_CAMERA_ZOOM)
	camera.enabled = true


func _refresh_fog() -> void:
	_refresh_watch()
	var clear_cells: Dictionary = {}
	var observers: Array[Vector2i] = []
	var ranges_squared: Array[float] = []
	for tower in active_towers:
		var radius := tower_vision(tower)
		if radius <= 0.0:
			continue
		observers.append(tower.cell)
		ranges_squared.append(radius * radius)
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			var cell := Vector2i(x, y)
			if map_model.is_no_fog(cell):
				clear_cells[cell] = true
				continue
			for index in observers.size():
				# Distance to the closest point on the square, in grid units.
				var offset := Vector2(cell - observers[index]).abs()
				var nearest := (offset - Vector2(0.5, 0.5)).max(Vector2.ZERO)
				if nearest.length_squared() <= ranges_squared[index]:
					clear_cells[cell] = true
					break
			if not bool(clear_cells.get(cell, false)):
				fogged_cells[cell] = true
			else:
				fogged_cells.erase(cell)

	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			var cell := Vector2i(x, y)
			# Keep the entrance ground visible while units still follow the scouting rules.
			if is_fogged(cell) and not spawn_cells.has(cell):
				var over_water := ground_layer.get_cell_atlas_coords(cell) == STAGE_TILES.WATER
				fog_layer.set_cell(cell, fog_source_id, WATER_FOG if over_water else Vector2i.ZERO)
			else:
				fog_layer.erase_cell(cell)
	for enemy in enemies:
		enemy.visible = not is_fogged(world_to_cell(enemy.position))
	visible_houses = 0
	for cell in neutral_sites:
		if neutral_sites[cell].id == "house" and not is_fogged(cell):
			visible_houses += 1


func _refresh_watch() -> void:
	for tower in active_towers:
		tower.watch_layers = 0
	# Recalculate from base range so a scout loses bonuses when the supporting buildings are removed.
	var changed := true
	while changed:
		changed = false
		for receiver in active_towers:
			var layers := 0
			for source in active_towers:
				if source.cell == receiver.cell or bool(source.get("militia", false)):
					continue
				var radius := tower_vision(source)
				if Vector2(receiver.cell - source.cell).length_squared() <= radius * radius:
					layers += int(_tower_stats(source).watch_strength)
			if layers != int(receiver.watch_layers):
				receiver.watch_layers = layers
				changed = true
	for tower in active_towers:
		var interval := _tower_cooldown(tower)
		var previous := float(tower.get("attack_interval", -1.0))
		if interval != previous:
			tower.cooldown = maxf(0.0, interval) if previous < 0.0 else _scaled_timer(float(tower.cooldown), previous, interval)
			tower.attack_interval = interval


func _update_constructions(delta: float) -> void:
	for construction in constructions.duplicate():
		construction.remaining = maxf(0.0, float(construction.remaining) - delta)
		if construction.remaining > 0.0:
			continue
		var tower := {
			"slot_id": construction.slot_id,
			"tower_id": construction.tower_id,
			"cell": construction.cell,
			"level": construction.level,
			"cooldown": 0.0,
			"fixed": false,
		}
		active_towers.append(tower)
		var state := tower_inventory[int(construction.slot_id)]
		state.erase("construction")
		state.tower = tower
		state.status = SlotState.DEPLOYED
		if selected_slot_id == int(construction.slot_id):
			selected_tower = tower
		constructions.erase(construction)
		AudioManager.play_sfx("built")
		_refresh_fog()
		inventory_changed.emit(tower_inventory.duplicate(true))
		selection_changed.emit(selection_snapshot())


func _update_towers(delta: float) -> void:
	for tower in active_towers:
		var cooldown := _tower_cooldown(tower)
		if cooldown < 0.0:
			continue
		tower.cooldown = float(tower.cooldown) - delta
		if tower.cooldown > 0.0:
			continue
		var target := _find_target(tower)
		if target.is_empty():
			continue
		_fire_tower(tower, target)
		tower.cooldown = cooldown


func _find_target(tower: Dictionary) -> Dictionary:
	var candidates: Array[Dictionary] = []
	var range_pixels := tower_range(tower) * CELL_SIZE
	var tower_position := cell_center(tower.cell)
	for enemy in enemies:
		if not bool(enemy.visible):
			continue
		if tower_position.distance_to(enemy.position) > range_pixels:
			continue
		candidates.append(enemy)
	if candidates.is_empty():
		return {}
	candidates.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.progress) > float(b.progress)
	)
	return candidates[0]


func _fire_tower(tower: Dictionary, target: Dictionary) -> void:
	var data := _tower_stats(tower)
	var origin := cell_center(tower.cell)
	tower.attack_started_msec = Time.get_ticks_msec()
	tower.facing_left = Vector2(target.position).x < origin.x
	var splash := int(data.area_damage) == 1
	var damage := tower_damage(tower)
	var flight_time := float(data.projectile_time)
	var kind := str(tower.tower_id)
	if kind == "cannon":
		origin += Vector2(-21 if tower.facing_left else 21, -12)
	shots.append({
		"from": origin,
		"target_uid": target.uid,
		"damage": damage,
		"area_damage": splash,
		"splash_damage": float(data.splash_damage) * _damage_multiplier(tower, data),
		"damage_range": maxf(0.1, float(data.damage_range)),
		"slow_ratio": float(data.slow_ratio),
		"slow_duration": float(data.slow_duration),
		"remaining": flight_time,
		"total": flight_time,
		"kind": kind,
		"fixed_position": target.position,
	})
	if _attack_sound_timer <= 0.0:
		_attack_sound_timer = 0.08
		var sounds := {"musket": "musket", "cannon": "blast", "slinger": "sling"}
		AudioManager.play_sfx(sounds.get(kind, "shoot"))


func _update_shots(delta: float) -> void:
	for shot in shots.duplicate():
		shot.remaining = float(shot.remaining) - delta
		var target := _enemy_by_uid(int(shot.target_uid))
		if not target.is_empty():
			shot.fixed_position = target.position
		if shot.remaining > 0.0:
			continue
		var impact_position := Vector2(shot.fixed_position)
		if not target.is_empty():
			_hit_enemy(target, float(shot.damage), shot)
		if bool(shot.area_damage):
			var radius := float(shot.damage_range) * CELL_SIZE
			for enemy in enemies.duplicate():
				if enemy.uid != shot.target_uid and enemy.position.distance_to(impact_position) <= radius:
					_hit_enemy(enemy, float(shot.splash_damage), shot)
			effects.append({"kind": "burst", "position": impact_position, "radius": radius, "remaining": 0.32, "total": 0.32})
		shots.erase(shot)


func _hit_enemy(enemy: Dictionary, damage: float, shot: Dictionary) -> void:
	if damage > 0.0:
		damage_enemy(enemy, damage)
	if float(enemy.hp) > 0.0 and float(shot.slow_ratio) > 0.0 and float(shot.slow_duration) > 0.0:
		enemy.slow_ratio = float(shot.slow_ratio)
		enemy.slow_remaining = float(shot.slow_duration)


func _update_enemies(delta: float) -> void:
	for enemy in enemies.duplicate():
		var route: RouteCode = route_codes[enemy.route_id]
		var slowed_time := minf(delta, float(enemy.slow_remaining))
		var previous_x := Vector2(enemy.position).x
		enemy.distance = float(enemy.distance) + float(enemy.speed) * (delta - slowed_time * float(enemy.slow_ratio))
		enemy.slow_remaining = float(enemy.slow_remaining) - slowed_time
		enemy.progress = route.progress_at(enemy.distance)
		enemy.position = route.world_position_at(enemy.distance)
		if not is_equal_approx(previous_x, Vector2(enemy.position).x):
			enemy.facing_left = Vector2(enemy.position).x < previous_x
		enemy.visible = not is_fogged(world_to_cell(enemy.position))
		if enemy.distance >= route.get_length():
			hp -= int(enemy.home_damage)
			enemies.erase(enemy)
			AudioManager.play_sfx("hurt")
			toast_requested.emit("敌人进入永昌堡，损失 %d 点耐久" % int(enemy.home_damage))
			if hp <= 0:
				hp = 0
				_finish_game(false)
				return
	_emit_stats()


func damage_enemy(enemy: Dictionary, damage: float) -> void:
	if not enemies.has(enemy):
		return
	var actual := maxf(float(GameData.rules.minimum_damage), damage - float(enemy.armor))
	enemy.hp = float(enemy.hp) - actual
	enemy.hit_started_msec = Time.get_ticks_msec()
	if bool(enemy.visible):
		effects.append({"kind": "text", "position": enemy.position + Vector2(-10, -22),
			"text": "-%d" % roundi(actual), "remaining": 0.55, "total": 0.55})
	if enemy.hp <= 0.0:
		enemies.erase(enemy)
		if bool(enemy.visible):
			effects.append({"kind": "death", "id": enemy.id, "position": enemy.position,
				"facing_left": bool(enemy.get("facing_left", false)), "remaining": 0.65, "total": 0.65})
			AudioManager.play_sfx("death")


func _update_effects(delta: float) -> void:
	for index in range(effects.size() - 1, -1, -1):
		effects[index].remaining = float(effects[index].remaining) - delta
		if effects[index].remaining <= 0.0:
			effects.remove_at(index)


func _spawn_enemy(enemy_id: String, route_id: String, group: Dictionary = {}) -> void:
	var route: RouteCode = route_codes[route_id]
	var enemy := {
		"uid": _next_enemy_uid,
		"id": enemy_id,
		"hp": 1.0,
		"max_hp": 1.0,
		"boosts": group.duplicate(),
		"slow_ratio": 0.0,
		"slow_remaining": 0.0,
		"route_id": route_id,
		"distance": 0.0,
		"progress": 0.0,
		"position": route.world_position_at(0.0),
		"visible": false,
	}
	_apply_enemy_stats(enemy)
	_next_enemy_uid += 1
	enemies.append(enemy)


func _enemy_by_uid(uid: int) -> Dictionary:
	for enemy in enemies:
		if int(enemy.uid) == uid:
			return enemy
	return {}


func world_to_cell(world_position: Vector2) -> Vector2i:
	return ground_layer.local_to_map(ground_layer.to_local(world_position))


func ripple_water_at(cell: Vector2i, world_position: Vector2) -> void:
	if _water_surface != null and ground_layer.get_cell_atlas_coords(cell) == STAGE_TILES.WATER:
		_water_surface.ripple_at(world_position)


func cell_center(cell: Vector2i) -> Vector2:
	return ground_layer.to_global(ground_layer.map_to_local(cell))


func _build_render_layers() -> void:
	ground_layer = STAGE_TILES.add_layer(self, "GroundLayer", 0, CELL_SIZE)
	entities = _create_actor_layer("Actors", 2, false)

	fog_layer = _create_fog_layer()
	marker_layer = STAGE_TILES.add_layer(self, "StageFeatures", 4, CELL_SIZE)
	militia_layer = _create_actor_layer("Militia", 4, true)

	build_overlay = Node2D.new()
	build_overlay.name = "BuildOverlay"
	build_overlay.z_index = 5
	build_overlay.set_script(load("res://scripts/battle/build_overlay.gd"))
	add_child(build_overlay)
	build_overlay.set("world", self)


func _create_actor_layer(layer_name: String, z: int, militia_only: bool) -> Node2D:
	var layer := Node2D.new()
	layer.name = layer_name
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.z_index = z
	layer.set_script(load("res://scripts/battle/entity_draw.gd"))
	layer.set("world", self)
	layer.set("militia_only", militia_only)
	add_child(layer)
	return layer


func _create_fog_layer() -> TileMapLayer:
	var tile_size := Vector2i(CELL_SIZE, CELL_SIZE)
	var image := Image.create(CELL_SIZE * 2, CELL_SIZE, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(Vector2i.ZERO, tile_size), Color("#101721aa"))
	image.fill_rect(Rect2i(WATER_FOG * tile_size, tile_size), Color("#11232e45"))
	var tile_set := TileSet.new()
	tile_set.tile_size = tile_size
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = tile_size
	fog_source_id = tile_set.add_source(source)
	source.create_tile(Vector2i.ZERO)
	source.create_tile(WATER_FOG)
	var layer := TileMapLayer.new()
	layer.name = "FogLayer"
	layer.tile_set = tile_set
	layer.z_index = 3
	add_child(layer)
	return layer
