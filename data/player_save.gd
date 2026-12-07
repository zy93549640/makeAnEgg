extends RefCounted

const PATH := "user://appearance.json"
const HERO_ID := "unit_001"
const CATALOG: JSON = preload("res://data/appearance.json")
const Generator = preload("res://data/unit_generator.gd")
const BattleReplay = preload("res://data/battle_replay.gd")
const VERSION := 3

static func read() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return parsed if parsed is Dictionary else {}

static func hero(record: Dictionary) -> Dictionary:
	var units = record.get("units", {})
	if units is Dictionary:
		var unit = units.get(record.get("player_unit_id", ""), {})
		if unit is Dictionary and not str(unit.get("name", "")).strip_edges().is_empty():
			return unit
	return {}

static func appearance(entries: Dictionary) -> Dictionary:
	var result := {}
	for part in CATALOG.data:
		var group: Dictionary = CATALOG.data[part]
		var entry = entries.get(part, {})
		if not entry is Dictionary: entry = {}
		var style := find_style(part, str(entry.get("id", group.default_id)))
		var color = entry.get("color", group.get("default_color", ""))
		var tint := ""
		if color is String and Color.html_is_valid(color):
			tint = Color.html(color).to_html(false)
		result[part] = {"id":style.id, "color":tint}
	return result

static func find_style(part: StringName, id: String) -> Dictionary:
	var group: Dictionary = CATALOG.data[part]
	var fallback: Dictionary = {}
	for style in group.styles:
		if style.id == id: return style
		if style.id == group.default_id: fallback = style
	return fallback

static func tone(entry: Dictionary, style: Dictionary) -> Color:
	return Color.from_string(style.tone if entry.color.is_empty() else entry.color, Color.WHITE)

static func random_appearance(rng: RandomNumberGenerator) -> Dictionary:
	var choices := {}
	for part in CATALOG.data:
		var group: Dictionary = CATALOG.data[part]
		var style: Dictionary = group.styles[rng.randi_range(0, group.styles.size() - 1)]
		var color: String
		if group.has("fixed_random_color"):
			color = Color.html(group.fixed_random_color).to_html(false)
		else:
			color = "%06x" % rng.randi_range(0, 0xffffff)
		choices[part] = {"id": style.id, "color": color}
	var colors := _random_skin_colors()
	# Share skin rules while preserving the random stream for all other parts.
	var skin_rng := RandomNumberGenerator.new()
	skin_rng.seed = rng.seed
	skin_rng.state = rng.state
	choices.body.color = colors[skin_rng.randi_range(0, colors.size() - 1)]
	return choices

static func _random_skin_colors() -> PackedStringArray:
	# Ten equally likely opaque sRGB #RRGGBB values; saves store the color, not its index.
	var configured = CATALOG.data.body.get("random_colors")
	var colors := PackedStringArray()
	if configured is Array and configured.size() == 10:
		for value in configured:
			if not value is String or value.length() != 7 or not value.begins_with("#") or not Color.html_is_valid(value):
				break
			var color := Color.html(value).to_html(false)
			if colors.has(color): break
			colors.append(color)
	if colors.size() == 10:
		return colors
	push_error("无效的随机肤色配置：body.random_colors 必须包含 10 个不同的 #RRGGBB 色号")
	var style := find_style(&"body", CATALOG.data.body.default_id)
	return PackedStringArray([Color.html(style.tone).to_html(false)])

static func _first_queue(player: Dictionary) -> Array:
	# Stable across an interrupted migration or a retry of the same creation.
	var rng := RandomNumberGenerator.new()
	rng.seed = ("encounters-v1/" + str(player.seed)).sha256_text().left(15).hex_to_int()
	var looks := RandomNumberGenerator.new()
	looks.seed = rng.randi()
	var queue := []
	for index in range(2):
		queue.append(_queue_enemy(index + 1, rng, looks))
	return queue

static func _queue_enemy(number: int, rng: RandomNumberGenerator, looks: RandomNumberGenerator) -> Dictionary:
	var enemy := Generator.generate(rng.randi())
	enemy.id = "enemy_%03d" % number
	enemy.appearance = random_appearance(looks)
	enemy.growth_seed = str(rng.randi())
	return enemy

static func create_hero(unit_name: String, choices: Dictionary, draft: Dictionary) -> Error:
	return _write(new_record(unit_name, choices, draft))

static func new_record(unit_name: String, choices: Dictionary, draft: Dictionary) -> Dictionary:
	var unit := draft.duplicate(true)
	unit["id"] = HERO_ID
	unit["name"] = unit_name
	unit["appearance"] = choices
	return {"version": VERSION, "player_unit_id": HERO_ID, "units": {HERO_ID: unit},
			"enemy_queue": _first_queue(unit)}

static func prepare_encounters(record: Dictionary) -> Error:
	var version := int(record.get("version", 0))
	if version == VERSION:
		var queue = record.get("enemy_queue")
		return OK if queue is Array and queue.size() == 2 else ERR_INVALID_DATA
	if version != 2 or hero(record).is_empty():
		return ERR_INVALID_DATA
	var upgraded := record.duplicate(true)
	for unit in upgraded.units.values():
		unit.level = maxi(0, int(unit.level) - 1)
	upgraded.version = VERSION
	upgraded.enemy_queue = _first_queue(hero(upgraded))
	var error := _write(upgraded)
	if error == OK:
		record.assign(upgraded)
	return error

static func lock_encounter(record: Dictionary, persist := true) -> Error:
	var enemy: Dictionary = record.enemy_queue[0]
	if persist and not enemy.has("battle_replay") and FileAccess.file_exists(PATH):
		# A second window may have locked or completed this encounter during the walk.
		var saved := read()
		var queue: Array = saved.get("enemy_queue", [])
		if queue.size() != 2 or hero(saved).get("seed") != hero(record).seed:
			return ERR_INVALID_DATA
		if queue[0].id != enemy.id or queue[0].has("battle_replay"):
			record.assign(saved)
			enemy = record.enemy_queue[0]
	if enemy.has("battle_replay"):
		return OK if BattleReplay.is_readable(enemy.battle_replay, record.player_unit_id, enemy.id) else ERR_INVALID_DATA
	var player := hero(record)
	var locked := enemy.duplicate()
	if not locked.get("encounter_locked", false):
		locked.level = int(player.level)
		locked.base = Generator.encounter_stats(enemy, locked.level)
		locked.current_hp = locked.base.hp
		locked.encounter_locked = true
	locked.battle_replay = BattleReplay.generate(player, locked)
	if locked.battle_replay.is_empty(): return ERR_INVALID_DATA
	var updated := record.duplicate()
	updated.enemy_queue = record.enemy_queue.duplicate()
	updated.enemy_queue[0] = locked
	var error := _write(updated) if persist else OK
	if error == OK:
		record.enemy_queue = updated.enemy_queue
	return error

static func finish_encounter(record: Dictionary, enemy_id: String, persist := true) -> Error:
	var queue: Array = record.enemy_queue
	if queue.size() != 2 or queue[0].id != enemy_id or not queue[0].has("battle_replay"):
		return ERR_INVALID_DATA
	if persist:
		var saved := read()
		var saved_queue: Array = saved.get("enemy_queue", [])
		if saved_queue.size() != 2 or hero(saved).get("seed") != hero(record).seed:
			return ERR_INVALID_DATA
		if saved_queue[0].id != enemy_id:
			# Another instance already committed this fight. Adopt its queue.
			record.assign(saved)
			return OK
	var tail: String = queue[1].id
	var serial := tail.trim_prefix("enemy_")
	if not tail.begins_with("enemy_") or not serial.is_valid_int(): return ERR_INVALID_DATA
	var next := serial.to_int() + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = ("encounter/%s/%d" % [hero(record).seed, next]).sha256_text().left(15).hex_to_int()
	var looks := RandomNumberGenerator.new()
	looks.seed = rng.randi()
	var updated := record.duplicate(true)
	var player := hero(updated)
	player.current_hp = player.base.hp
	updated.enemy_queue = [queue[1], _queue_enemy(next, rng, looks)]
	var error := _write(updated) if persist else OK
	if error == OK: record.assign(updated)
	return error

static func _write(record: Dictionary) -> Error:
	var temp := PATH + ".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file: return FileAccess.get_open_error()
	var stored := file.store_string(JSON.stringify(record))
	file.flush()
	var error := file.get_error() if stored else ERR_FILE_CANT_WRITE
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(PATH))
	if error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
	return error
