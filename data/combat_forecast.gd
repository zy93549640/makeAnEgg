extends RefCounted

const WEAPONS: JSON = preload("res://data/weapons.json")
const FAMILIES: JSON = preload("res://data/weapon_families.json")
const IRON_SWORD := "weapon_001"

static func iron_sword() -> Dictionary:
	return weapon_by_id(IRON_SWORD)

static func weapon_by_id(id: String) -> Dictionary:
	var weapon = WEAPONS.data.get(id) if WEAPONS.data is Dictionary else null
	if not weapon is Dictionary or not weapon.get("attack_type") is String:
		push_error("缺少武器配置或攻击类型：" + id)
		return {}
	var defaults = FAMILIES.data.get(weapon.get("family")) if FAMILIES.data is Dictionary else null
	if not _valid_moves(defaults) or not _valid_moves(weapon.get("move_overrides", {})):
		push_error("无效的武器系或招式配置：" + id)
		return {}
	if str(weapon.get("name", "")).is_empty() or not ResourceLoader.exists(str(weapon.get("icon", "")), "Texture2D"):
		push_error("无效的武器名称或图标：" + id)
		return {}
	for field in ["power", "hit", "critical", "avoid", "critical_resist"]:
		var value = weapon.get(field)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or value != floor(value):
			push_error("武器参数必须为整数：%s.%s" % [id, field])
			return {}
	if weapon.power < 0:
		push_error("武器威力必须大于等于零：" + id)
		return {}
	for field in ["debug_only", "guaranteed_critical"]:
		if not weapon.get(field, false) is bool:
			push_error("武器开关必须为布尔值：%s.%s" % [id, field])
			return {}
	return weapon

static func _valid_moves(moves: Variant) -> bool:
	if not moves is Dictionary: return false
	for slot in moves:
		if slot not in ["normal", "critical"] or not moves[slot] is String or moves[slot].is_empty():
			return false
	return true

## Both stat dictionaries are the current, post-growth base stats for this encounter.
static func physical(attacker: Dictionary, defender: Dictionary, weapon: Dictionary, defending_weapon: Dictionary) -> Dictionary:
	var hit := floori(weapon.hit + (attacker.technique * 3 + attacker.fortune) / 2.0)
	var avoid := floori((defender.agility * 3 + defender.fortune) / 2.0 + defending_weapon.avoid)
	var critical := floori(weapon.critical + (attacker.technique - 4) / 2.0)
	var resist := floori(defender.fortune / 2.0 + defending_weapon.critical_resist)
	return {
		"hit": clampi(hit - avoid, 0, 100),
		"damage": physical_damage(attacker, defender, weapon),
		"critical": 100 if weapon.get("guaranteed_critical", false) else clampi(critical - resist, 0, 100),
	}

static func physical_damage(attacker: Dictionary, defender: Dictionary, weapon: Dictionary, critical := false) -> int:
	var power := int(weapon.power) * (2 if critical else 1)
	return maxi(0, int(attacker.strength) + power - int(defender.defense))
