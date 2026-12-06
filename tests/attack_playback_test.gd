extends SceneTree

const Save = preload("res://data/player_save.gd")
const Combat = preload("res://data/combat_forecast.gd")
var failures := 0
var scene: PackedScene
var battle
var sword_fx
var clock := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		printerr("FAIL ", message)
		failures += 1

func attack(actor: String, target: String, hit: bool, critical: bool, damage: int, before: int, after: int) -> Dictionary:
	return {"attacker_id": actor, "target_id": target, "hit": hit, "critical": critical,
			"damage": damage, "hp_before": before, "hp_after": after}

func enter(record: Dictionary, extra_presentation: Node2D = null) -> void:
	battle = scene.instantiate()
	if extra_presentation:
		battle.get_node("Battlefield/AttackPlayback").add_child(extra_presentation)
	battle.record = JSON.parse_string(JSON.stringify(record))
	battle._preview = true
	root.add_child(battle)
	sword_fx = battle.playback.get_node("IronSword")
	battle.set_process(false)
	clock = 0.0

func at(time: float) -> void:
	battle._process(time - clock)
	clock = time

func hp(panel: Control) -> int:
	return int(panel.get_node("%CurrentHP").text)

func gauge(panel: Control) -> float:
	return panel.get_node("%Gauge").value

func trails_behind(sword: Node2D) -> bool:
	var blade: Sprite2D = sword.get_node("Blade")
	var hand_side := blade.global_transform * (blade.region_rect.size * 0.5)
	var actor: Vector2 = sword._fighter.body.get_global_transform() * Vector2(145, 289)
	return blade.visible and (hand_side.x - actor.x) * sword.transform.x.x < -30.0

func passed_target(sword: Node2D, defender: Control) -> bool:
	var actor: Vector2 = sword._fighter.body.get_global_transform() * Vector2(145, 289)
	var target: Vector2 = defender.get_global_transform() * defender.pivot_offset
	return (actor.x - target.x) * sword.transform.x.x > 55.0

func check_move_markers(record: Dictionary, intro: float) -> void:
	# Replay the right opener with a different authored point, angle and hold.
	enter(record)
	var fx = battle.playback
	var move = sword_fx.normal_motion.duplicate()
	move.contact_time = 0.40
	move.hitstop = 0.18
	move.contact_offset = Vector2(-20, 6)
	move.strike_degrees = 30.0
	sword_fx.normal_motion = move
	at(intro + 0.399)
	var pivot: Vector2 = battle.portrait.get_global_transform() * battle.portrait.pivot_offset
	check(not fx.floating.visible, "retimed strike waits for its contact")
	at(intro + 0.40)
	var ink: Sprite2D = fx.receiver.impact
	var point := pivot + Vector2(20, 6)
	check(fx.receiver.contact_ink.global_position.is_equal_approx(point), "right opener mirrors the edited contact about the receiver")
	var cut := Vector2(-cos(PI / 6), sin(PI / 6))
	check(fx.receiver.spark.global_transform.x.is_equal_approx(cut), "right opener mirrors the cut's X and preserves Y")
	var clip = sword_fx.CLIP
	var mark: Array = clip.frames[clip.contact_frame].impact
	var stamp_pose: Transform2D = mark[1]
	var registered := stamp_pose.origin.rotated(deg_to_rad(30.0 - clip.ink_angle_degrees))
	check(ink.global_position.is_equal_approx(point + registered * Vector2(-1, 1)), "custom ink is registered to the edited cut")
	var attacker: Node2D = battle.enemy.get_node("InkPose")
	var defender: Node2D = battle.portrait.get_node("InkPose")
	var attacker_pose: int = attacker._pose
	var defender_pose: int = defender._pose
	var first_stamp: Rect2 = ink.region_rect
	at(intro + 0.57)
	check(attacker._pose == attacker_pose and defender._pose == defender_pose and ink.region_rect != first_stamp, "extended hold freezes both poses while ink advances")
	at(intro + 0.64)
	check(attacker._pose != attacker_pose and defender._pose != defender_pose, "both fighters release on the shared recovery clock")
	at(intro + 1.0)
	check(sword_fx.critical and not ink.visible, "edited hold stays inside the original attack slot")
	battle.free()

func check_weapon_families(intro: float) -> void:
	var catalog: Dictionary = Combat.WEAPONS.data
	var families: Dictionary = Combat.FAMILIES.data
	var sibling := Combat.iron_sword().duplicate(true)
	sibling.name = "试剑甲"
	catalog["test_sibling"] = sibling
	var unique := sibling.duplicate(true)
	unique.name = "试剑乙"
	unique.power += 7
	unique.avoid += 5
	unique.move_overrides = {"critical": "test_special"}
	catalog["test_unique"] = unique
	var record := Save.new_record("选招测试", Save.appearance({}), Save.Generator.generate(47))
	var player := Save.hero(record)
	var enemy: Dictionary = record.enemy_queue[0]
	player.weapon_id = "test_sibling"
	enemy.weapon_id = "test_unique"
	check(Save.lock_encounter(record, false) == OK, "lock a battle with two distinct weapons")
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	check(replay.opening[player.id].weapon_id == "test_sibling" and replay.opening[enemy.id].weapon_id == "test_unique", "both weapon IDs are locked in the opening")
	var foe_base: Dictionary = record.enemy_queue[0].base
	check(replay.opening[player.id].forecast == Combat.physical(player.base, foe_base, sibling, unique)
			and replay.opening[enemy.id].forecast == Combat.physical(foe_base, player.base, unique, sibling), "forecasts use the two actual weapons")
	replay.attacks = [attack(player.id, enemy.id, true, false, 1, 10, 9),
			attack(enemy.id, player.id, true, true, 1, 10, 9),
			attack(player.id, enemy.id, true, true, 1, 9, 8),
			attack(enemy.id, player.id, true, false, 1, 9, 8)]
	for side: Dictionary in replay.opening.values():
		side.current_hp = 10
	replay.outcome = "draw"
	var special = preload("res://ui/battle/iron_sword.tscn").instantiate()
	special.name = "TestPresentation"
	special.normal_motion = null
	special.critical_motion = special.critical_motion.duplicate()
	special.critical_motion.move_id = "test_special"
	special.critical_motion.duration = 1.60
	enter(record, special)
	var fx = battle.playback
	at(intro + 0.28)
	check(battle.player_info.get_node("%WeaponName").text == "试剑甲" and battle.enemy_info.get_node("%WeaponName").text == "试剑乙", "cards use the recorded weapon on each side")
	check(fx.presentation == sword_fx and fx._move.move_id == "rising_cut" and fx._move.duration == 1.0, "new sword inherits the family normal")
	at(intro + 1.28)
	check(fx.presentation == special and fx._move.duration == 1.60 and special.transform.x.x < 0, "right side uses its own critical scene and timing")
	at(intro + 2.88)
	check(fx.presentation == sword_fx and fx._move.move_id == "five_shadow_moon" and fx._move.duration == 2.0 and not special.visible, "left side inherits the family critical after the override ends")
	at(intro + 4.88)
	check(fx.presentation == sword_fx and fx._move.move_id == "rising_cut" and sword_fx.transform.x.x < 0, "right side still inherits its normal")
	battle.free()

	# Another family can set just one slot and use the generic timing for the other.
	families["test_family"] = {"normal": "five_shadow_moon"}
	sibling.family = "test_family"
	unique.erase("move_overrides")
	replay.attacks = [replay.attacks[0], replay.attacks[2]]
	enter(record)
	at(intro + 0.28)
	check(battle.playback.presentation == sword_fx and sword_fx.critical, "another family selects its own authored movement")
	at(intro + 1.10)
	check(battle.playback._shock_remaining <= 0.0, "a normal hit using that movement still gets normal battlefield feedback")
	at(intro + 2.28)
	check(battle.playback.presentation == null and battle.playback._move == battle.playback.default_critical, "an unconfigured slot uses the generic critical")
	battle.free()
	families.erase("test_family")
	catalog.erase("test_sibling")
	catalog.erase("test_unique")

func run() -> void:
	scene = load("res://ui/battle/battle.tscn")
	var record := Save.new_record("演出测试", Save.appearance({}), Save.Generator.generate(47))
	check(Save.lock_encounter(record, false) == OK, "create opening")
	var rival: Dictionary = record.enemy_queue[0]
	var replay: Dictionary = rival.battle_replay
	# Exercise saved shared-weapon openings through the ordinary battle scene.
	replay.weapon_id = Combat.IRON_SWORD
	for side: Dictionary in replay.opening.values():
		side.erase("weapon_id")
	var hero: String = record.player_unit_id
	var foe: String = rival.id
	replay.opening[hero].merge({"current_hp": 22, "max_hp": 24}, true)
	replay.opening[foe].merge({"current_hp": 20, "max_hp": 25}, true)
	replay.first_id = foe
	replay.attacks = [attack(foe, hero, true, false, 6, 22, 16),
			attack(hero, foe, true, true, 11, 20, 9), attack(foe, hero, true, false, 0, 16, 16),
			attack(hero, foe, false, false, 0, 9, 9), attack(hero, foe, true, false, 12, 9, 0)]
	replay.attacks.back().follow_up = true
	replay.outcome = "player_win"
	enter(record)
	var fx = battle.playback
	var intro: float = battle._entry_duration + battle._encounter.walk_distance_px / battle._walk.speed_px_per_second + battle._encounter.camera_seconds
	var blade = sword_fx.get_node("Blade")
	var short_trail = sword_fx.get_node("Trail")
	var base_ink = sword_fx.normal_reaction.impact_atlas
	check(sword_fx.critical_reaction.impact_atlas == base_ink, "both reactions share the same contact ink resource")
	at(intro - 0.03)
	check(battle.battle_info.visible and gauge(battle.player_info) < 22 and not fx.floating.visible, "no impact during HP fill")
	at(intro + 0.001)
	check(gauge(battle.enemy_info) == 20 and gauge(battle.player_info) == 22 and not fx.floating.visible, "opening displayed")
	var actors_rest: Vector2 = battle.actors.global_position
	var extra_effect := Node2D.new()
	fx.battlefield.add_child(extra_effect)
	extra_effect.position = Vector2(40, 50)
	var effect_rest := extra_effect.global_position
	var ground_rest: Vector2 = battle.get_node("Battlefield/Terrain").global_position
	var player_rest: Vector2 = battle.portrait.position
	var enemy_rest: Vector2 = battle.enemy.position
	var hud_rest: Vector2 = battle.battle_info.global_position
	at(intro + 0.37)
	check(sword_fx.visible and sword_fx.transform.x.x < 0 and sword_fx.get_node("Blade").visible, "right attacker plants facing left")
	check(not sword_fx.get_node("Slash").visible and not fx.floating.visible and hp(battle.player_info) == 22, "sword hit waits for its contact frame")
	at(intro + 0.461)
	check(battle.actors.global_position == actors_rest and battle.get_node("Battlefield/Terrain").global_position == ground_rest, "normal sword impact keeps the stage steady")
	check(sword_fx.get_node("Slash").visible and fx.receiver.impact.visible, "slash and ink present at contact")
	check(fx.receiver.impact.texture == base_ink.texture and not fx.receiver.flecks.visible, "normal contact plays base ink alone")
	check(fx.receiver.get_parent() == battle.portrait, "right strike puts its contact ink on the left fighter")
	var left_ink: Sprite2D = fx.receiver.impact
	var left_mark: Vector2 = left_ink.global_transform * (left_ink.region_rect.size * 0.5)
	check(absf(left_mark.x - (battle.portrait.get_global_transform() * battle.portrait.pivot_offset).x) < 75.0 and left_ink.global_transform.x.x < 0 and left_ink.global_transform.y.y > 0, "right attack mirrors horizontally at the left target")
	at(intro + 0.535)
	check(fx.label.text == "−6" and fx.floating.position.x < battle.size.x / 2.0 and hp(battle.player_info) == 16, "enemy opens on the left")
	check(is_equal_approx(gauge(battle.player_info), 19.0), "150ms HP drain")
	var normal_crest := 0.46 + 0.44 * (0.5 + 8.0 / (8.0 * 39.0))
	at(intro + normal_crest)
	var crest_scale: Vector2 = fx.floating.scale
	var crest_position: Vector2 = fx.floating.position
	at(intro + 0.905)
	check(fx.floating.scale.is_equal_approx(crest_scale * 0.70), "normal descent shrinks 30 percent")
	at(intro + 1.28)
	check(sword_fx.critical and sword_fx.transform.x.x > 0 and trails_behind(sword_fx), "left critical drags its blade behind")
	check(blade.is_visible_in_tree() and short_trail.is_visible_in_tree(), "critical dash uses the same blade and short trail nodes")
	at(intro + 1.72)
	check(sword_fx.get_node("Critical/Echoes/Fourth").visible and sword_fx.get_node("Critical/Moon").visible, "fourth echo completes the moon")
	for echo_blade in sword_fx.get_node("Critical/EchoBlades").get_children():
		check(echo_blade.is_visible_in_tree() and echo_blade.atlas == blade.atlas, "each echo draws the shared sword")
	at(intro + 1.88)
	check(sword_fx.get_node("Critical/InkThreads").visible and sword_fx.get_node("Critical/SwordCharge").visible, "ink gathers on the blade before crossing")
	at(intro + 1.99)
	check(not sword_fx.get_node("Critical/Echoes/Fourth").visible and not fx.floating.visible, "echoes disappear into the blade before the cut")
	at(intro + 2.099)
	check(hp(battle.enemy_info) == 20, "critical waits for 1.10 seconds")
	var sword_origin: Vector2 = sword_fx.global_position
	check(battle.actors.global_position == actors_rest, "the moon stays steady until contact")
	at(intro + 2.10)
	var shock := Vector2(18, -7)
	check(extra_effect.global_position == effect_rest + shock and fx.floating.global_position == fx.floating.position + shock, "new world effects and floating damage inherit the same shake")
	check(battle.actors.global_position == actors_rest + shock and battle.get_node("Battlefield/Terrain").global_position == ground_rest + shock and sword_fx.global_position == sword_origin + shock, "left critical moves fighters, terrain and sword ink together on contact")
	check(fx.label.text == "−11" and hp(battle.enemy_info) == 9 and passed_target(sword_fx, battle.enemy), "left critical cuts through the right target")
	check(fx.receiver.impact.visible and not fx.receiver.spark.visible and battle.battle_info.global_position == hud_rest, "ink impact leaves the HUD steady")
	var critical_text_position: Vector2 = fx.floating.position
	at(intro + 2.115625)
	check(battle.actors.global_position.is_equal_approx(actors_rest), "the first quarter-cycle crosses center")
	at(intro + 2.13125)
	check(sword_fx.get_node("Critical/PassThrough").visible and sword_fx.get_node("Critical/DiagonalCut").visible, "crossing streak and final cut play independently")
	check(fx.receiver.impact.texture == base_ink.texture and fx.receiver.flecks.visible, "critical hit adds flecks to the same base ink")
	check(battle.actors.global_position.x < actors_rest.x - 17.0, "the first half-cycle reaches the opposite side at 31.25 ms")
	at(intro + 2.1625)
	check(battle.actors.global_position.x > actors_rest.x + 17.0, "the first full cycle returns to the impact side at 62.5 ms")
	at(intro + 2.4125)
	check(battle.actors.global_position.x > actors_rest.x + 10.0, "shake still has a visible positive peak at 312.5 ms")
	at(intro + 2.44375)
	check(battle.actors.global_position.x < actors_rest.x - 9.0, "shake still has a visible negative peak at 343.75 ms")
	at(intro + 2.5375)
	check(battle.actors.global_position.x > actors_rest.x + 4.0, "shake gradually decays through the last cycles")
	at(intro + 2.599)
	check(battle.actors.global_position.x > actors_rest.x and battle.actors.global_position.x < actors_rest.x + 0.1, "the shake tapers toward zero before 500 ms")
	at(intro + 2.60)
	check(extra_effect.global_position == effect_rest, "unregistered scene child settles with the battlefield")
	check(battle.actors.global_position == actors_rest and battle.get_node("Battlefield/Terrain").global_position == ground_rest, "critical settles after 500 ms with no drift")
	at(intro + 3.000 + normal_crest)
	check(fx.label.text == "0" and fx.floating.position.is_equal_approx(crest_position), "zero follows normal throw")
	check(hp(battle.player_info) == 16 and gauge(battle.player_info) == 16 and battle.portrait.position.is_equal_approx(player_rest), "zero leaves target steady")
	at(intro + 4.465)
	check(sword_fx.get_node("Slash").visible and not fx.receiver.impact.visible and not fx.receiver.flecks.visible, "miss swings without either contact layer")
	check(fx.label.text == "闪避" and hp(battle.enemy_info) == 9 and battle.enemy.position.is_equal_approx(enemy_rest), "miss has no HP loss or recoil")
	check(battle.actors.global_position.is_equal_approx(actors_rest) and battle.get_node("Battlefield/Terrain").global_position.is_equal_approx(ground_rest), "stage restored")
	at(intro + 5.480)
	check(fx.label.text == "−12" and hp(battle.enemy_info) == 0, "follow-up shows rolled damage even on overkill")
	var right_ink: Sprite2D = fx.receiver.impact
	check(right_ink.visible and right_ink.global_transform.x.x > 0 and right_ink.global_transform.y.y > 0, "left attacker throws ink up and right on a follow-up")
	var body: Control = battle.enemy_avatar
	var shadow: Control = battle.enemy.get_node("Shadow")
	check(body.position.y < 0 and body.scale == Vector2.ONE, "lethal hit launches the target with its floating text")
	at(intro + 6.060)
	check(is_equal_approx(body.position.y, -body.size.y) and is_equal_approx(cos(body.rotation), -1.0), "upside down at one body height")
	check(is_equal_approx(shadow.self_modulate.a, 0.20) and is_equal_approx(shadow.scale.x, 1.20), "ground shadow spreads as the target rises")
	at(intro + 6.185)
	check(is_equal_approx(body.position.y, -0.75 * body.size.y) and fx.pose_changed, "accelerating fall still updates the desktop region after text fades")
	at(intro + 6.410)
	check(is_equal_approx(body.scale.x, 0.5) and is_equal_approx(body.position.y, body.size.y * 0.25), "landed target shrinks around its feet")
	check(hp(battle.enemy_info) == 0 and fx.defeat.is_playing(), "defeat finishes beyond the normal attack slot")
	check(not battle.result.visible and battle.record.enemy_queue[0].id == foe, "no settlement before defeat finishes")
	at(intro + 7.460)
	check(not battle.enemy.visible and battle.portrait.visible and fx.pose_changed, "only the defeated enemy and its shadow disappear")
	check(not fx.floating.visible and fx.receiver == null and battle.result.title.text == "我方胜利" and battle.result.visible, "victory follows final impact")
	check(gauge(battle.enemy_info) == 0 and hp(battle.player_info) == 16, "lethal hit holds final HP")
	check(battle.record.enemy_queue.size() == 2 and battle.record.enemy_queue[0] == JSON.parse_string(JSON.stringify(record.enemy_queue[1])), "consume exactly the locked fight")
	at(intro + 8.510)
	check(not battle.result.visible and is_equal_approx(battle.actors.global_position.x, -112.5) and battle._walked == 0.0, "victory recenters without walking")
	at(intro + 9.260)
	check(is_equal_approx(battle._walked, 50) and battle.notice.text == "寻找对手中", "victory walks only after recenter")
	at(intro + 12.020)
	check(battle.record.enemy_queue[0].id == "enemy_002" and battle.record.enemy_queue[0].encounter_locked, "victory meets the queued opponent")
	battle.free()

	check_move_markers(record, intro)

	enter(record)
	at(intro + 0.50)
	check(hp(battle.player_info) == 16 and hp(battle.enemy_info) == 20, "reentry replays the same opener")
	at(intro + 8.500)
	check(gauge(battle.enemy_info) == 0 and gauge(battle.player_info) == 16 and not battle.enemy.visible, "long frame settles attacks and defeat")
	battle.free()

	enter(record)
	fx = battle.playback
	at(intro + 2.09)
	sword_fx.hide()
	at(intro + 2.10)
	check(not sword_fx.visible and fx.receiver.impact.is_visible_in_tree() and battle.enemy.get_node("InkPose").visible, "target plays pose and ink independently of attacker visibility")
	check(fx.label.text == "−11" and fx.floating.position.is_equal_approx(critical_text_position) and battle.actors.global_position == actors_rest + shock, "battle text and shock depend on the result")
	battle.free()

	enter(record)
	fx = battle.playback
	sword_fx.critical_reaction = sword_fx.critical_reaction.duplicate()
	sword_fx.critical_reaction.impact_atlas = null
	at(intro + 2.10)
	check(fx.receiver.spark.is_visible_in_tree() and not fx.receiver.impact.visible and battle.enemy.get_node("InkPose").visible, "default contact spark can accompany a custom target pose")
	battle.free()

	enter(record)
	fx = battle.playback
	sword_fx.critical_reaction = sword_fx.critical_reaction.duplicate()
	sword_fx.critical_reaction.use_defender_pose = false
	sword_fx.critical_reaction.fleck_atlas = null
	at(intro + 2.10)
	check(fx.receiver.impact.is_visible_in_tree() and not battle.enemy.get_node("InkPose").visible and battle.enemy.position.x > enemy_rest.x, "custom ink can accompany default target recoil")
	at(intro + 2.14)
	check(fx.receiver.impact.visible and not fx.receiver.flecks.visible, "switching off critical flecks keeps the base splash")
	at(intro + 3.00)
	check(battle.enemy.position.is_equal_approx(enemy_rest), "default recoil releases before the next attack")
	battle.free()

	replay.outcome = "enemy_win"
	replay.attacks = [attack(foe, hero, true, true, 24, 22, 0)]
	enter(record)
	at(intro + 0.28)
	check(sword_fx.transform.x.x < 0 and trails_behind(sword_fx), "right critical drags its blade to the right")
	at(intro + 1.10)
	check(battle.actors.global_position == actors_rest + Vector2(-18, -7) and battle.battle_info.global_position == hud_rest, "lethal right critical mirrors only the horizontal shake")
	at(intro + 1.105)
	check(passed_target(sword_fx, battle.portrait) and battle.avatar.position.y < 0 and hp(battle.player_info) == 0, "lethal critical passes the left target as defeat starts")
	at(intro + 1.70)
	check(is_equal_approx(battle.avatar.position.y, -battle.avatar.size.y), "critical defeat follows the same clock on the left")
	at(intro + 2.01)
	check(battle.portrait.visible and not sword_fx.visible and battle.playback.defeat.is_playing(), "sword releases at 2.00 seconds while the lethal reaction finishes")
	at(intro + 2.16)
	check(battle.result.visible and battle.result.title.text == "我方败北", "defeat result follows critical recovery")
	at(intro + 3.80)
	check(battle.blackout.visible and is_equal_approx(battle.blackout.color.a, 0.5), "battle area fades to black")
	at(intro + 3.95)
	check(is_equal_approx(battle.blackout.color.a, 1.0) and not battle.enemy.visible and not battle.portrait.visible, "empty road reset under black")
	at(intro + 4.15)
	check(not battle.portrait.visible and battle.blackout.color.a > 0.0 and battle.blackout.color.a < 1.0, "empty road during reveal")
	at(intro + 4.45)
	check(battle.portrait.visible and not battle.blackout.visible and battle.avatar.scale == Vector2.ONE and battle._walked == 0.0, "healthy actor reenters after reveal")
	at(intro + 8.44)
	check(battle._walked < 600 and not battle.enemy.visible, "entry distance does not count")
	at(intro + 8.46)
	check(battle.enemy.visible and battle.record.enemy_queue[0].encounter_locked, "next encounter after landing and 600 units")
	battle.free()

	replay.outcome = "draw"
	replay.attacks = [attack(foe, hero, true, false, 6, 22, 16)]
	enter(record)
	at(intro + 2.0)
	check(battle.result.visible and battle.result.title.text == "平手" and battle.enemy.visible and battle.portrait.visible, "both units stay on a draw")
	at(intro + 3.50)
	check(is_equal_approx(battle._walked, 200) and is_zero_approx(battle.actors.global_position.x), "draw counts the first step during recenter")
	at(intro + 3.625)
	check(is_equal_approx(battle.portrait.position.x, battle.enemy.position.x) and battle.enemy.get_index() < battle.portrait.get_index(), "pass at 225 units with hero in front")
	at(intro + 5.495)
	check(battle._walked < 600 and not battle.enemy.visible and not battle.record.enemy_queue[0].has("battle_replay"), "old enemy walks off before next lock")
	at(intro + 5.51)
	check(battle.enemy.visible and battle.record.enemy_queue[0].id == "enemy_002" and battle.record.enemy_queue[0].encounter_locked, "draw meets next enemy after exactly 600 units")
	battle.free()

	replay.attacks = [attack(hero, foe, true, true, 11, 20, 9)]
	enter(record)
	var short_move = sword_fx.critical_motion.duplicate()
	short_move.duration = 1.52
	sword_fx.critical_motion = short_move
	at(intro + 1.56875)
	check(not sword_fx.visible and battle.playback.receiver == null and not battle.result.visible, "the final attack releases while the shake finishes")
	check(battle.actors.global_position.x < actors_rest.x - 1.0 and battle.playback.pose_changed, "a late frame still samples shake after the attack ends")
	at(intro + 1.60)
	check(battle.actors.global_position == actors_rest and battle.result.visible, "the result follows the final shake without drift")
	battle.free()

	replay.attacks = []
	replay.first_id = ""
	replay.rounds = 0
	replay.outcome = "enemy_win"
	replay.opening[hero].current_hp = 0
	enter(record)
	at(intro + 0.01)
	check(battle.playback.defeat.is_playing() and not battle.playback.floating.visible and hp(battle.player_info) == 0, "already defeated at opening without a fabricated strike")
	at(intro + 1.06)
	check(not battle.portrait.visible and battle.result.visible, "empty replay completes defeat and settles")
	battle.free()
	check_weapon_families(intro)
	print("Attack playback test failures: ", failures)
	quit(1 if failures else 0)
