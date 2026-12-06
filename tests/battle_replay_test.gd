extends SceneTree

const Replay = preload("res://data/battle_replay.gd")
const Save = preload("res://data/player_save.gd")

var failures := 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", label)

func fighter(id: String, hp: int, fortune: int, technique: int, defense: int) -> Dictionary:
	return {"id": id, "seed": "11", "growth_seed": "22", "current_hp": hp,
			"base": {"hp": hp, "fortune": fortune, "technique": technique,
					"agility": 0, "strength": 1, "defense": defense}}

func _initialize() -> void:
	# The player always opens and deals zero damage. The enemy hits for exactly one.
	var player := fighter("unit_001", 10, 50, 4, 5)
	var enemy := fighter("enemy_001", 21, 0, 25, 20)
	var replay := Replay.generate(player, enemy)
	check(replay.first_id == player.id and replay.rounds == 10, "one initiative roll for the whole battle")
	check(replay.outcome == "enemy_win" and replay.attacks.size() == 20, "round ten final counterattack wins")
	check(replay.attacks.back().hp_before == 1 and replay.attacks.back().hp_after == 0, "last HP deducted")

	enemy.base.agility = 5
	player.base.hp = 21
	player.current_hp = 20
	replay = Replay.generate(player, enemy)
	check(replay.outcome == "enemy_win" and replay.attacks.size() == 30, "round ten final follow-up wins")
	var hp := {player.id: 20, enemy.id: 21}
	for i in replay.attacks.size():
		var action: Dictionary = replay.attacks[i]
		var expected_id: String = player.id if i % 3 == 0 else enemy.id
		check(action.attacker_id == expected_id and action.follow_up == (i % 3 == 2), "faster defender follows up last")
		check(action.round == floori(i / 3.0) + 1 and action.hit and not action.critical, "round and rolls")
		check(action.target_id != expected_id and action.hp_before == hp[action.target_id], "HP continuity")
		hp[action.target_id] = maxi(0, hp[action.target_id] - int(action.damage))
		check(action.hp_after == hp[action.target_id], "stored HP can be played back")
	check(player.current_hp == 20 and enemy.current_hp == 21, "simulation preserves live HP")
	check(replay == Replay.generate(player, enemy), "retry reproduces every attack")
	check(Replay.generate(enemy, player).outcome == "player_win", "win uses player/enemy roles")

	player.current_hp = 21
	replay = Replay.generate(player, enemy)
	check(replay.outcome == "draw" and replay.rounds == 10 and replay.attacks.size() == 30, "one HP left after last follow-up draws")
	enemy.base.agility = 4
	replay = Replay.generate(player, enemy)
	check(replay.outcome == "draw" and replay.attacks.size() == 20, "no follow-up below the threshold")

	player.current_hp = 2
	player.base.defense = 6
	enemy.base.technique = 300
	enemy.base.agility = 5
	replay = Replay.generate(player, enemy)
	var last: Dictionary = replay.attacks.back()
	check(replay.opening[enemy.id].forecast.damage == 0 and last.critical and last.damage == 5, "critical doubles weapon power before defense")
	check(last.hp_before == 2 and last.hp_after == 0 and replay.attacks.size() == 2, "overkill cancels pending follow-up")

	player.base.agility = 1000
	enemy.base.agility = 1000
	replay = Replay.generate(player, enemy)
	check(replay.outcome == "draw" and replay.attacks.size() == 20, "no-hit stalemate plays all ten rounds")
	for attack in replay.attacks:
		check(not attack.hit and not attack.critical and attack.damage == 0 and attack.hp_before == attack.hp_after, "miss cannot crit or damage")
	check_saved_replay()
	check_queue_advancement()
	print("Battle replay test failures: ", failures)
	quit(1 if failures else 0)

func check_saved_replay() -> void:
	var record := Save.new_record("测试", Save.appearance({}), Save.Generator.generate(47))
	check(Save.lock_encounter(record, false) == OK, "lock encounter")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(record))
	var stored := JSON.stringify(loaded.enemy_queue[0].battle_replay)
	Save.hero(loaded).current_hp = 0
	check(Save.lock_encounter(loaded, false) == OK, "read existing replay")
	check(JSON.stringify(loaded.enemy_queue[0].battle_replay) == stored, "reuse exact recorded opening, attacks and outcome")
	var old: Dictionary = loaded.enemy_queue[0].battle_replay
	for side: Dictionary in old.opening.values():
		side.erase("weapon_id")
	old.weapon_id = Replay.Combat.IRON_SWORD
	check(Save.lock_encounter(loaded, false) == OK and Replay.weapon_id_for(old, loaded.player_unit_id) == Replay.Combat.IRON_SWORD, "read the original v1 shared iron sword")
	old.weapon_id = "missing_weapon"
	check(Save.lock_encounter(loaded, false) == ERR_INVALID_DATA, "a missing weapon cannot reroll a locked encounter")
	old.weapon_id = Replay.Combat.IRON_SWORD
	loaded.enemy_queue[0].battle_replay.version = 999
	check(Save.lock_encounter(loaded, false) == ERR_INVALID_DATA, "unknown replay version cannot reroll")

func check_queue_advancement() -> void:
	var record := Save.new_record("连续遇敌", Save.appearance({}), Save.Generator.generate(47))
	Save.hero(record).current_hp = 1
	check(Save.finish_encounter(record, "enemy_001", false) == ERR_INVALID_DATA, "a queued opponent without a fight cannot settle")
	for i in range(1, 5):
		var id := "enemy_%03d" % i
		check(Save.lock_encounter(record, false) == OK, "lock next opponent")
		var precommit := record.duplicate(true)
		var next: Dictionary = record.enemy_queue[1].duplicate(true)
		check(Save.finish_encounter(record, id, false) == OK, "consume completed encounter")
		check(record.enemy_queue.size() == 2 and record.enemy_queue[0] == next, "queued opponent keeps every birth field")
		check(record.enemy_queue[1].id == "enemy_%03d" % (i + 2) and not record.enemy_queue[1].has("encounter_locked"), "fresh unique tail awaits encounter-level growth")
		check(Save.hero(record).current_hp == Save.hero(record).base.hp, "settlement restores full health")
		check(Save.finish_encounter(record, id, false) == ERR_INVALID_DATA and record.enemy_queue[0] == next, "same id cannot consume the next enemy")
		check(Save.finish_encounter(precommit, id, false) == OK and record == precommit, "a retried commit produces the same new tail")
