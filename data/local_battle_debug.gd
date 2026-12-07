extends RefCounted

## Session-only overrides. The first applied edit forks the encounter queue in memory.
const Save = preload("res://data/player_save.gd")
const Combat = preload("res://data/combat_forecast.gd")
const SETTINGS: JSON = preload("res://data/debug_panel.json")

var active := false
var pending: Dictionary = {}

static func available() -> bool:
	# Editor binaries also run 启动游戏.cmd. Neither debug nor release exports qualify.
	return OS.has_feature("editor") and OS.has_feature("pc") and not OS.has_feature("template")

static func settings_error() -> String:
	var config = SETTINGS.data
	if not config is Dictionary or not config.has_all(["minimum", "maximum", "minimum_overrides"]):
		return "调试输入范围配置不完整"
	if not config.minimum_overrides is Dictionary: return "调试属性下限配置无效"
	var limits: Array = [config.minimum, config.maximum]
	limits.append_array(config.minimum_overrides.values())
	for value in limits:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or value != floor(value):
			return "调试输入范围必须为整数"
		if value < 0 or value > 999999999: return "调试输入范围超出安全整数范围"
	if config.minimum > config.maximum or minimum("hp") < 1: return "调试气血下限必须大于零"
	for id in config.minimum_overrides:
		if config.minimum_overrides[id] > config.maximum: return "调试属性下限不能大于上限"
	return ""

static func minimum(stat_id: String) -> int:
	return int(SETTINGS.data.minimum_overrides.get(stat_id, SETTINGS.data.minimum))

static func maximum() -> int:
	return int(SETTINGS.data.maximum)

static func weapon_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in Combat.WEAPONS.data:
		var weapon := Combat.weapon_by_id(id)
		# The simulator currently supports physical weapons only.
		if not weapon.is_empty() and weapon.attack_type == "physical": ids.append(id)
	return ids

static func validate(base: Dictionary, weapon_id: String) -> String:
	var error := settings_error()
	if not error.is_empty(): return error
	for stat: Dictionary in Save.Generator.RULES.data.attributes:
		var value = base.get(stat.id)
		if (typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value)
				or value != floor(value) or value < minimum(stat.id) or value > maximum()):
			return "%s请输入 %d～%d 的整数" % [stat.label, minimum(stat.id), maximum()]
	if not weapon_ids().has(weapon_id): return "请选择可用于战斗的武器"
	return ""

func queue_changes(base: Dictionary, weapon_id: String) -> String:
	if not available(): return "调试面板仅限本地项目运行"
	var error := validate(base, weapon_id)
	if not error.is_empty(): return error
	pending = {"base": base.duplicate(true), "weapon_id": weapon_id}
	return ""

func draft(player: Dictionary) -> Dictionary:
	if not pending.is_empty(): return pending.duplicate(true)
	return {"base": player.base.duplicate(true), "weapon_id": player.get("weapon_id", Combat.IRON_SWORD)}

func lock_encounter(record: Dictionary, persist: bool) -> Error:
	if not available(): return Save.lock_encounter(record, persist)
	# A resumed, already locked encounter must finish with its original snapshot.
	if pending.is_empty() or record.enemy_queue[0].has("battle_replay"):
		return Save.lock_encounter(record, persist and not active)
	if not validate(pending.base, pending.weapon_id).is_empty(): return ERR_INVALID_DATA
	var candidate := record.duplicate(true)
	var player := Save.hero(candidate)
	player.base = pending.base.duplicate(true)
	player.current_hp = player.base.hp
	player.weapon_id = pending.weapon_id
	var error := Save.lock_encounter(candidate, false)
	if error == OK:
		record.assign(candidate)
		pending.clear()
		active = true
	return error
