extends RefCounted

const Combat = preload("res://data/combat_forecast.gd")
const RULES: JSON = preload("res://data/battle_rules.json")
const VERSION := 1

## Early v1 replays recorded a single weapon for both sides.
static func weapon_id_for(replay: Dictionary, unit_id: String) -> String:
	var id = replay.opening[unit_id].get("weapon_id", replay.get("weapon_id"))
	return id if id is String else ""

static func is_readable(replay: Variant, player_id: String, enemy_id: String) -> bool:
	if not replay is Dictionary or replay.get("version") != VERSION:
		return false
	if not replay.get("attacks") is Array or not replay.get("opening") is Dictionary:
		return false
	var hp := {}
	for id in [player_id, enemy_id]:
		var side = replay.opening.get(id)
		if not side is Dictionary or not side.has_all(["current_hp", "max_hp"]):
			return false
		if not Combat.WEAPONS.data.has(weapon_id_for(replay, id)):
			return false
		if not _is_hp(side.current_hp) or not _is_hp(side.max_hp) or side.current_hp > side.max_hp:
			return false
		hp[id] = int(side.current_hp)
		var forecast = side.get("forecast")
		if not forecast is Dictionary or not forecast.has_all(["hit", "damage", "critical"]):
			return false
	for attack in replay.attacks:
		if not attack is Dictionary or not attack.has_all(["attacker_id", "target_id", "hit", "critical", "damage", "hp_before", "hp_after"]):
			return false
		if not hp.has(attack.attacker_id) or not hp.has(attack.target_id) or attack.attacker_id == attack.target_id:
			return false
		if not attack.hit is bool or not attack.critical is bool or not _is_hp(attack.damage):
			return false
		if not attack.hit and (attack.critical or attack.damage != 0):
			return false
		if not _is_hp(attack.hp_before) or not _is_hp(attack.hp_after) or attack.hp_before != hp[attack.target_id]:
			return false
		if attack.hp_after != maxi(0, int(attack.hp_before) - int(attack.damage)):
			return false
		hp[attack.target_id] = int(attack.hp_after)
	return replay.has_all(["first_id", "rounds"]) and replay.get("outcome") in ["player_win", "enemy_win", "draw"]

static func _is_hp(value: Variant) -> bool:
	# JSON.parse_string reads stored integers as floats.
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(value) and value >= 0 and value == floor(value)

static func _valid_rules(rules: Variant) -> bool:
	if not rules is Dictionary: return false
	for field in ["max_rounds", "base_first_chance", "follow_up_agility_gap"]:
		var n = rules.get(field)
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(n) or n != floor(n):
			return false
	return (rules.max_rounds > 0 and rules.follow_up_agility_gap > 0
			and rules.base_first_chance >= 0 and rules.base_first_chance <= 100)

static func generate(player: Dictionary, enemy: Dictionary) -> Dictionary:
	var rules = RULES.data
	if not _valid_rules(rules):
		push_error("无效的战斗预演配置：" + RULES.resource_path)
		return {}
	# A retry after an interrupted save uses the same rolls as the first attempt.
	var rng := RandomNumberGenerator.new()
	var key := "battle-v1/%s/%s/%s" % [player.seed, enemy.id, enemy.growth_seed]
	rng.seed = key.sha256_text().left(15).hex_to_int()
	return _simulate(player, enemy, rules, rng)

static func _simulate(player: Dictionary, enemy: Dictionary, rules: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var units := [player, enemy]
	var weapons: Array[Dictionary] = []
	for unit: Dictionary in units:
		var id = unit.get("weapon_id", Combat.IRON_SWORD)
		if not id is String: return {}
		var weapon := Combat.weapon_by_id(id)
		if weapon.is_empty(): return {}
		if weapon.attack_type != "physical":
			push_error("战斗预演尚未支持该攻击类型：" + str(weapon.attack_type))
			return {}
		weapons.append(weapon)
	var opening := {}
	var hp: Array[int] = []
	var critical_damage: Array[int] = []
	for side in units.size():
		var unit: Dictionary = units[side]
		var target: Dictionary = units[1 - side]
		var max_hp := int(unit.base.hp)
		hp.append(clampi(int(unit.current_hp), 0, max_hp))
		opening[unit.id] = {"current_hp": hp[side], "max_hp": max_hp,
				"weapon_id": unit.get("weapon_id", Combat.IRON_SWORD),
				"forecast": Combat.physical(unit.base, target.base, weapons[side], weapons[1 - side])}
		critical_damage.append(Combat.physical_damage(unit.base, target.base, weapons[side], true))

	var replay := {"version": VERSION, "opening": opening,
			"first_id": "", "rounds": 0, "attacks": [], "outcome": "draw"}
	if hp[0] == 0 or hp[1] == 0:
		if hp[0] != hp[1]:
			replay.outcome = "player_win" if hp[0] > 0 else "enemy_win"
		return replay

	var first_chance := clampi(int(rules.base_first_chance + player.base.fortune - enemy.base.fortune), 0, 100)
	var first := 0 if rng.randi_range(0, 99) < first_chance else 1
	replay.first_id = units[first].id
	var order: Array[int] = [first, 1 - first]
	var gap := int(player.base.agility - enemy.base.agility)
	if absi(gap) >= rules.follow_up_agility_gap:
		order.append(0 if gap > 0 else 1)

	for turn in range(1, int(rules.max_rounds) + 1):
		replay.rounds = turn
		for slot in order.size():
			var actor := order[slot]
			var target := 1 - actor
			var actor_id: String = units[actor].id
			var stats: Dictionary = opening[actor_id].forecast
			var hit := rng.randi_range(0, 99) < int(stats.hit)
			var critical := hit and rng.randi_range(0, 99) < int(stats.critical)
			var damage := 0
			if hit:
				damage = critical_damage[actor] if critical else int(stats.damage)
			var before := hp[target]
			hp[target] = maxi(0, before - damage)
			replay.attacks.append({"round": turn, "attacker_id": actor_id, "target_id": units[target].id,
					"follow_up": slot == 2, "hit": hit, "critical": critical, "damage": damage,
					"hp_before": before, "hp_after": hp[target]})
			if hp[target] == 0:
				replay.outcome = "player_win" if actor == 0 else "enemy_win"
				return replay
	return replay
