extends SceneTree

const Save = preload("res://data/player_save.gd")
const DebugSession = preload("res://data/local_battle_debug.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", message)

func key(battle: Control, code: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.echo = echo
	battle._input(event)

func run() -> void:
	check(DebugSession.available(), "local project binary enables debug")
	check(DebugSession.settings_error().is_empty(), "input limits are valid")
	var record := Save.new_record("调试测试", Save.appearance({}), Save.Generator.generate(47))
	var original := record.duplicate(true)
	var values: Dictionary = Save.hero(record).base.duplicate(true)
	for stat: Dictionary in Save.Generator.RULES.data.attributes:
		values[stat.id] = 800 if stat.id == "hp" else 30
	for invalid in [-1, 0.5, NAN, INF, true, "10", 100000]:
		var bad := values.duplicate()
		bad.strength = invalid
		check(not DebugSession.validate(bad, "weapon_001").is_empty(), "reject invalid stat " + str(invalid))
	var bad_hp := values.duplicate()
	bad_hp.hp = 0
	check(not DebugSession.validate(bad_hp, "weapon_001").is_empty(), "HP cannot be zero")
	check(not DebugSession.validate({}, "weapon_001").is_empty(), "all eight attributes are required")
	check(not DebugSession.validate(values, "missing").is_empty(), "unknown weapon rejected")
	# Catalog-driven selection and replay snapshots are exercised with two different weapons.
	var catalog: Dictionary = DebugSession.Combat.WEAPONS.data
	var test_sword := DebugSession.Combat.weapon_by_id("weapon_002")
	check(DebugSession.weapon_ids().has("weapon_002") and test_sword.debug_only, "test sword is available in debug catalog")
	check(test_sword.power == 1 and test_sword.critical == 100 and test_sword.family == "physical_sword", "test sword parameters")
	var weak := values.duplicate(true)
	weak.technique = 0
	var lucky := values.duplicate(true)
	lucky.fortune = 9999
	check(DebugSession.Combat.physical(weak, lucky, test_sword, catalog.weapon_001).critical == 100, "test sword guarantees critical despite resistance")
	var test_record := original.duplicate(true)
	var test_session := DebugSession.new()
	check(test_session.queue_changes(values, "weapon_002").is_empty(), "grant test sword through debug")
	check(test_session.lock_encounter(test_record, false) == OK, "equip test sword next battle")
	check(Save.hero(test_record).weapon_id == "weapon_002", "debug equips test sword")
	check(not Save.hero(original).has("weapon_id"), "normal hero never receives test sword")
	for attack: Dictionary in test_record.enemy_queue[0].battle_replay.attacks:
		if attack.attacker_id == test_record.player_unit_id and attack.hit:
			check(attack.critical, "every landed test sword attack is critical")
	var sword: Dictionary = catalog.weapon_001.duplicate(true)
	sword.name = "测试木剑"
	sword.power = 1
	catalog["debug_test_sword"] = sword
	check(DebugSession.weapon_ids().has("debug_test_sword"), "new supported weapons appear automatically")
	var session := DebugSession.new()
	check(session.queue_changes(values, "debug_test_sword").is_empty(), "confirm edit")
	check(record == original, "confirmation does not mutate the live hero or enemy queue")
	values.strength = 41
	check(session.pending.base.strength == 30, "queued values do not share draft references")
	check(Save.lock_encounter(record, false) == OK, "existing battle is locked")
	var replay: Dictionary = record.enemy_queue[0].battle_replay.duplicate(true)
	check(session.lock_encounter(record, false) == OK, "resume a locked battle with pending edits")
	check(record.enemy_queue[0].battle_replay == replay and not session.pending.is_empty(), "current replay is unchanged and edit stays queued")
	check(Save.finish_encounter(record, record.enemy_queue[0].id, false) == OK, "finish current battle")
	var normal_record := record.duplicate(true)
	# This test never writes user://. Even persist=true must remain read-only once debug applies.
	var disk_before := FileAccess.get_file_as_string(Save.PATH) if FileAccess.file_exists(Save.PATH) else ""
	check(session.lock_encounter(record, true) == OK, "apply queued changes at the next opening")
	check(session.active and session.pending.is_empty(), "applied edit enters a local session")
	check(Save.hero(record).base.hp == 800 and Save.hero(record).current_hp == 800, "new HP starts full")
	check(Save.hero(record).weapon_id == "debug_test_sword", "selected stable weapon ID is equipped")
	check(record.enemy_queue[0].battle_replay.opening[record.player_unit_id].weapon_id == "debug_test_sword", "replay captures the equipped weapon")
	check(record.enemy_queue[0].battle_replay.opening[record.enemy_queue[0].id].weapon_id == "weapon_001", "enemy weapon is unchanged")
	check(Save.hero(normal_record).base == Save.hero(original).base, "original record remains isolated")
	var disk_after := FileAccess.get_file_as_string(Save.PATH) if FileAccess.file_exists(Save.PATH) else ""
	check(disk_before == disk_after, "debug lock never writes the formal save")
	check(DebugSession.new().draft(Save.hero(original)).base == Save.hero(original).base, "new sessions use original values")

	var battle = load("res://ui/battle/battle.tscn").instantiate()
	battle.record = original.duplicate(true)
	battle._preview = true
	root.add_child(battle)
	battle.set_process(false)
	check(battle._debug_panel == null, "panel is loaded only on demand")
	key(battle, KEY_F12)
	await process_frame
	var panel: Control = battle._debug_panel
	check(panel.visible and panel._inputs.size() == 8, "F12 opens all eight fields")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		battle.set_process(false)
		await process_frame
		check_native_panel(panel)
	key(battle, KEY_F12, true)
	check(panel.visible, "key repeat does not toggle the panel")
	panel._inputs.hp.text = "123"
	key(battle, KEY_ESCAPE)
	check(not panel.visible and battle._debug_session.pending.is_empty(), "closing without confirm discards draft")
	key(battle, KEY_F12)
	check(int(panel._inputs.hp.text) == Save.hero(original).base.hp, "reopening restores committed values")
	panel._inputs.hp.text = ""
	panel.get_node("%Apply").pressed.emit()
	check(battle._debug_session.pending.is_empty(), "empty input cannot submit")
	panel._inputs.hp.text = "123"
	panel._inputs.strength.text = "51"
	panel._weapon_index = panel._weapon_ids.find("debug_test_sword")
	panel.get_node("%Apply").pressed.emit()
	check(battle._debug_session.pending.base.hp == 123, "confirm button queues edits")
	panel._inputs.hp.text = "456"
	key(battle, KEY_F12)
	key(battle, KEY_F12)
	check(panel._inputs.hp.text == "123", "unconfirmed later edits do not replace confirmed values")
	battle._begin_encounter()
	check(Save.hero(battle.record).base.hp == 123 and Save.hero(battle.record).base.strength == 51, "battle coordinator applies the next opening")
	check(battle.record.enemy_queue[0].battle_replay.opening[battle.record.player_unit_id].max_hp == 123, "HUD uses the new opening HP")
	var current_replay: Dictionary = battle.record.enemy_queue[0].battle_replay.duplicate(true)
	panel._inputs.hp.text = "234"
	panel.get_node("%Apply").pressed.emit()
	check(battle.record.enemy_queue[0].battle_replay == current_replay, "confirm during battle cannot rewrite current replay")
	# active debug must also disable persistence in the battle settlement path.
	battle._preview = false
	battle._settle_encounter()
	check(battle._stage == battle.Stage.RESULT, "debug settlement completes without writing a save")
	battle._begin_encounter()
	check(Save.hero(battle.record).base.hp == 234, "second confirmation applies to following battle")
	check((FileAccess.get_file_as_string(Save.PATH) if FileAccess.file_exists(Save.PATH) else "") == disk_before, "whole debug battle leaves formal save unchanged")
	battle.free()
	catalog.erase("debug_test_sword")
	print("Local debug test failures: ", failures)
	quit(1 if failures else 0)

func check_native_panel(panel: Control) -> void:
	if OS.get_name() != "Windows" or OS.get_cmdline_args().has("--wid"): return
	var card: Control = panel.card
	var polygon := root.mouse_passthrough_polygon
	var covered := true
	for x in range(10, int(card.size.x), 20):
		for y in range(10, int(card.size.y), 20):
			var point := card.get_viewport_transform() * card.get_global_transform() * Vector2(x, y)
			covered = covered and Geometry2D.is_point_in_polygon(point, polygon)
	check(covered, "opening a panel in a stationary scene updates its entire native hit region")
