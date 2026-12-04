extends RefCounted

# Each field contains its key, label, minimum, maximum, and step.
const TOWER := [
	["cooldown", "攻速 · 攻击间隔（秒，负值关闭）", -1.0, 600.0, 0.01],
	["damage", "基础攻击力", 0.0, 100000.0, 0.01],
	["range", "攻击范围（格）", 0.0, 100.0, 0.01],
	["vision_range", "侦察范围（格）", 0.0, 100.0, 0.01],
	["build_time", "部署时间（秒）", 0.0, 600.0, 0.01],
	["watch_strength", "每座塔向其他塔提供的守望层数", 0, 10, 1],
	["area_damage", "范围伤害（0 关 / 1 开）", 0, 1, 1],
	["splash_damage", "基础溅射伤害", 0.0, 100000.0, 0.01],
	["damage_range", "溅射范围（格）", 0.0, 100.0, 0.01],
	["slow_ratio", "减速比例（0.2 = 20%）", 0.0, 1.0, 0.01],
	["slow_duration", "减速持续时间（秒）", 0.0, 600.0, 0.01],
	["projectile_time", "弹道飞行时间（秒）", 0.0, 60.0, 0.01],
]
const ENEMY := [
	["hp", "生命上限", 0.01, 1000000.0, 0.01],
	["armor", "护甲", 0.0, 100000.0, 0.01],
	["speed", "移速（格 / 秒）", 0.0, 128.0, 0.01],
	["home_damage", "进入永昌堡时的伤害", 0, 1000000, 1],
]
const LEVEL := [
	["max_hp", "永昌堡耐久上限", 1, 1000000, 1],
	["initial_gold", "开局金币（下次进关生效）", 0, 1000000, 1],
]
const WAVE := [
	["reward_gold", "波次结束奖励（金）", 0, 1000000, 1],
]
const SECTION := [
	["start_time", "准备时间（秒）", 0.0, 3600.0, 0.01],
]
const TIMED_SECTION := [
	["duration_base", "基础持续时间（秒）", 0.0, 3600.0, 0.01],
	["duration_grace", "保底持续时间（秒）", 0.0, 3600.0, 0.01],
]
const SPAWN := [
	["count", "出兵数量", 0, 500, 1],
	["interval", "出兵间隔（秒）", 0.1, 3600.0, 0.01],
	["delay", "组内首敌延时（秒）", 0.0, 3600.0, 0.01],
	["armor_boost", "重甲强化（0 关 / 1 开）", 0, 1, 1],
	["health_boost", "生命强化（0 关 / 1 开）", 0, 1, 1],
	["speed_boost", "速度强化（0 关 / 1 开）", 0, 1, 1],
]
const RULES := [
	["minimum_damage", "受击最低伤害", 0.0, 100000.0, 0.01],
	["fog_interval", "迷雾刷新间隔（秒）", 0.01, 20.0, 0.01],
	["reward_delay", "清场后进入下一波的时间（秒）", 0.0, 60.0, 0.01],
	["mine_initial_limit", "金矿初始可产金次数（下次进关生效）", 0, 1000000, 1],
	["mine_wave_limit", "每波开始时补充产金次数", 0, 1000000, 1],
	["mine_income", "金矿每次产金", 0, 1000000, 1],
	["mine_interval", "金矿产金间隔（秒）", 0.01, 600.0, 0.01],
	["villager_damage_bonus", "每座民居攻击加成（0.1 = 10%）", 0.0, 10.0, 0.01],
	["watch_attack_bonus", "每层守望冷却缩减（0.1 = 10%）", 0.0, 1.0, 0.01],
	["watch_vision_bonus", "每层守望侦察加成（0.1 = 10%）", 0.0, 10.0, 0.01],
	["enemy_armor_boost", "重甲强化额外护甲", 0.0, 1000000.0, 0.01],
	["enemy_health_boost", "生命强化比例（0.2 = 20%）", 0.0, 10.0, 0.01],
	["enemy_speed_boost", "速度强化比例（0.2 = 20%）", 0.0, 10.0, 0.01],
]
const LIVE := [
	["hp", "当前永昌堡耐久", 0, 1000000, 1],
	["gold", "当前金币", 0, 1000000, 1],
]


static func merge(base: Dictionary, edits: Dictionary) -> Dictionary:
	var result := base.duplicate(true)
	var towers := _dict(edits.get("towers"))
	for key in result.towers:
		var target: Dictionary = result.towers[key]
		var source := _dict(towers.get(key))
		_copy_fields(TOWER, target, source)
		var tiers := _array(source.get("tiers"))
		for index in mini(target.tiers.size(), tiers.size()):
			_copy_fields(TOWER, target.tiers[index], _dict(tiers[index]))
		var costs: Array = target.upgrade_costs
		var proposed := _array(source.get("upgrade_costs"))
		for index in mini(costs.size(), proposed.size()):
			costs[index] = _normalized(proposed[index], costs[index], -1.0, 1000000.0, true)

	var enemies := _dict(edits.get("enemies"))
	for key in result.enemies:
		_copy_fields(ENEMY, result.enemies[key], _dict(enemies.get(key)))

	var levels := _dict(edits.get("levels"))
	for key in result.levels:
		var target: Dictionary = result.levels[key]
		var source := _dict(levels.get(key))
		_copy_fields(LEVEL, target, source)
		var waves := _array(source.get("waves"))
		for index in mini(target.waves.size(), waves.size()):
			var target_wave: Dictionary = target.waves[index]
			var source_wave := _dict(waves[index])
			_copy_fields(WAVE, target_wave, source_wave)
			var sections := _array(source_wave.get("sections"))
			for section_index in mini(target_wave.sections.size(), sections.size()):
				var section: Dictionary = target_wave.sections[section_index]
				var proposed_section := _dict(sections[section_index])
				_copy_fields(SECTION, section, proposed_section)
				_copy_fields(TIMED_SECTION, section, proposed_section)
				var groups := _array(proposed_section.get("enemies"))
				for group in mini(section.enemies.size(), groups.size()):
					_copy_fields(SPAWN, section.enemies[group], _dict(groups[group]))

	_copy_fields(RULES, result.rules, _dict(edits.get("rules")))
	return result


static func _copy_fields(fields: Array, target: Dictionary, source: Dictionary) -> void:
	for field in fields:
		var key: String = field[0]
		if source.has(key) and target.has(key):
			target[key] = _normalized(source[key], target[key], field[2], field[3], field[4] == 1)


static func _normalized(value: Variant, fallback: Variant, low: float, high: float, whole: bool) -> Variant:
	if not (value is int or value is float) or not is_finite(float(value)):
		return fallback
	var bounded := clampf(float(value), low, high)
	return roundi(bounded) if whole else bounded


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []
