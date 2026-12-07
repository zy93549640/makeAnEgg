extends SceneTree
const Save = preload("res://data/player_save.gd")
const Combat = preload("res://data/combat_forecast.gd")
var failures := 0
var scene: PackedScene
var battle
var sword_fx
var normal_fx
var clock := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		printerr("FAIL ",message)
		failures += 1

func attack(actor: String, target: String, hit: bool, critical: bool, damage: int, before: int, after: int) -> Dictionary:
	return {"attacker_id":actor,"target_id":target,"hit":hit,"critical":critical,"damage":damage,"hp_before":before,"hp_after":after}

func enter(record: Dictionary, extra_presentation: Node2D = null) -> void:
	battle = scene.instantiate()
	if extra_presentation: battle.get_node("Battlefield/AttackPlayback").add_child(extra_presentation)
	battle.record = JSON.parse_string(JSON.stringify(record))
	battle._preview = true
	root.add_child(battle)
	sword_fx = battle.playback.get_node("Wuying")
	normal_fx = battle.playback.get_node("Huilan")
	battle.set_process(false)
	clock = 0.0

func at(time: float) -> void:
	battle._process(time-clock)
	clock = time

func intro_seconds() -> float:
	return battle._entry_duration+battle._encounter.walk_distance_px/battle._walk.speed_px_per_second+battle._encounter.camera_seconds

func hp(panel: Control) -> int:
	return int(panel.get_node("%CurrentHP").text)

func gauge(panel: Control) -> float:
	return panel.get_node("%Gauge").value

func without_camera(item: CanvasItem) -> Vector2:
	return item.global_position-battle.playback.camera.offset

func new_record() -> Dictionary:
	var appearance: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/huilan_source/preview_appearance.json"))
	var record := Save.new_record("演出回归",appearance.player,Save.Generator.generate(47))
	record.enemy_queue[0].appearance = appearance.enemy
	Save.lock_encounter(record,false)
	for side: Dictionary in record.enemy_queue[0].battle_replay.opening.values():
		side.current_hp = 40
		side.max_hp = 40
	return record

func check_results() -> void:
	for critical in [false,true]:
		for right in [false,true]:
			for outcome in [[true,6],[true,0],[false,0],[true,40]]:
				# The replay contract cannot produce a critical miss.
				if critical and not outcome[0]: continue
				var record := new_record()
				var hero: String = record.player_unit_id
				var foe: String = record.enemy_queue[0].id
				var hit: bool = outcome[0]
				var damage: int = outcome[1]
				var replay: Dictionary = record.enemy_queue[0].battle_replay
				replay.attacks = [attack(foe if right else hero,hero if right else foe,hit,critical,damage,40,40-damage)]
				replay.outcome = ("enemy_win" if right else "player_win") if damage == 40 else "draw"
				enter(record)
				var intro := intro_seconds()
				var fx = battle.playback
				var presenter = sword_fx if critical else normal_fx
				var move = presenter.critical_motion if critical else presenter.normal_motion
				var target = battle.portrait if right else battle.enemy
				var actor = battle.enemy if right else battle.portrait
				var panel = battle.player_info if right else battle.enemy_info
				var contact: float = move.contact_time
				at(intro+contact-0.001)
				check(fx._move.move_id == ("wuying" if critical else "huilan"),"family selects the correct slot")
				check(move.duration == (3.2 if critical else 1.6),"approved duration")
				check(hp(panel) == 40 and not fx.floating.visible,"no early HP or text")
				check(not fx.receiver.impact.visible,"no result ink before contact")
				check(fx._shock_shift == Vector2.ZERO,"no shock before contact")
				var hud: Vector2 = battle.battle_info.global_position
				presenter.hide()
				at(intro+contact)
				check(hp(panel) == 40-damage and fx.label.text == ("闪避" if not hit else ("0" if damage == 0 else "−%d"%damage)),"one result even when attacker hidden")
				var expected_shock := Vector2(-26 if right else 26,-10) * (1.0 if critical else 0.25) if damage > 0 else Vector2.ZERO
				check(fx._shock_shift.is_equal_approx(expected_shock),"damage-gated shock uses attack kind and mirrors direction")
				check(battle.battle_info.global_position == hud,"HUD is fixed")
				check(target.get_node("InkPose").visible == (hit and damage > 0 and damage < 40),"receiver pose depends on nonlethal damage")
				var held: int = actor.get_node("InkPose")._pose
				at(intro+contact+0.04)
				check(fx.receiver.impact.visible == hit,"hit ink remains independent of hidden attacker; miss has none")
				if hit: check(actor.get_node("InkPose")._pose == held,"attacker pose holds while ink advances")
				check(not fx.receiver.spark.visible,"custom ink does not add the generic colored spark")
				at(intro+contact+0.075)
				check(is_equal_approx(gauge(panel),40-damage*0.5),"150ms HP drain")
				check(fx.receiver._owns_body == (hit and damage > 0 and damage < 40),"only nonlethal damage owns the launch; defeat stays independent")
				if critical and damage > 0:
					at(intro+contact+0.625)
					check(absf(fx._shock_shift.x) > 9,"strong shake persists at 625ms")
					at(intro+contact+0.8)
					check(fx._shock_shift == Vector2.ZERO,"shock ends at 800ms")
				elif damage > 0:
					at(intro+contact+0.125)
					check(fx._shock_shift.is_equal_approx(expected_shock * 0.609375),"normal shock keeps 16Hz and decays over 200ms")
					at(intro+contact+0.2)
					check(fx._shock_shift == Vector2.ZERO,"normal shock ends at 200ms")
				at(intro+contact+(0.90 if critical else 0.54))
				check(not target.get_node("InkPose").visible,"receiver recovery ends independently of the longer attack")
				at(intro+move.duration)
				check(fx.presentation == null and fx.receiver == null and not presenter.visible,"presentation and receiver finish")
				check(not actor.get_node("InkPose").visible,"attacker mesh releases")
				check(fx.camera.offset == Vector2.ZERO and fx.battlefield.position == Vector2.ZERO,"camera and shake do not drift")
				if damage == 40:
					at(intro+maxf(move.duration,contact+1.06)+0.01)
					check(not target.visible and battle.result.visible,"lethal reaction settles once after move and fall")
				battle.free()

func check_move_markers() -> void:
	var record := new_record()
	var hero: String = record.player_unit_id
	var foe: String = record.enemy_queue[0].id
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	replay.outcome = "draw"
	replay.attacks = [attack(foe,hero,true,false,6,40,34)]
	enter(record)
	var intro := intro_seconds()
	var move = normal_fx.normal_motion.duplicate()
	move.contact_time = 0.40
	move.hitstop = 0.18
	move.contact_offset = Vector2(-20,6)
	move.strike_degrees = 30
	normal_fx.normal_motion = move
	at(intro+0.399)
	check(not battle.playback.floating.visible,"retimed contact waits")
	at(intro+0.4)
	var fx = battle.playback
	var pivot: Vector2 = battle.portrait.get_global_transform()*battle.portrait.pivot_offset
	check(fx.receiver.contact_ink.global_position.is_equal_approx(pivot+Vector2(20,6)),"edited contact mirrors around receiver")
	check(fx.receiver.spark.global_transform.x.is_equal_approx(Vector2(-cos(PI/6),sin(PI/6))),"edited strike mirrors horizontal component")
	var held: int = battle.enemy.get_node("InkPose")._pose
	var first_stamp: Rect2 = fx.receiver.impact.region_rect
	at(intro+0.57)
	check(battle.enemy.get_node("InkPose")._pose == held and fx.receiver.impact.region_rect != first_stamp,"retimed hold freezes body but advances ink")
	at(intro+0.64)
	check(battle.enemy.get_node("InkPose")._pose != held,"retimed body releases")
	battle.free()

func check_weapon_families() -> void:
	var catalog: Dictionary = Combat.WEAPONS.data
	var families: Dictionary = Combat.FAMILIES.data
	catalog.test_sibling = Combat.iron_sword().duplicate(true)
	catalog.test_unique = Combat.iron_sword().duplicate(true)
	catalog.test_unique.move_overrides = {"critical":"test_special"}
	for swap in [false,true]:
		var record := new_record()
		var hero: String = record.player_unit_id
		var foe: String = record.enemy_queue[0].id
		var replay: Dictionary = record.enemy_queue[0].battle_replay
		replay.opening[hero].weapon_id = "test_unique" if swap else "test_sibling"
		replay.opening[foe].weapon_id = "test_sibling" if swap else "test_unique"
		var unique: String = hero if swap else foe
		var sibling: String = foe if swap else hero
		replay.outcome = "draw"
		replay.attacks = [attack(sibling,unique,true,false,1,40,39),attack(unique,sibling,true,true,1,40,39),attack(sibling,unique,true,true,1,39,38),attack(unique,sibling,true,false,1,39,38)]
		var special = load("res://ui/battle/wuying.tscn").instantiate()
		special.name = "TestPresentation"
		special.critical_motion = special.critical_motion.duplicate()
		special.critical_motion.move_id = "test_special"
		special.critical_motion.duration = 2.8
		enter(record,special)
		var intro := intro_seconds()
		at(intro+0.1)
		check(battle.playback.presentation == normal_fx,"new sword inherits normal")
		at(intro+1.7)
		check(battle.playback.presentation == special,"only unique holder uses critical override")
		at(intro+4.5)
		check(battle.playback.presentation == sword_fx and battle.playback._move.move_id == "wuying","sibling inherits Wuying")
		at(intro+7.7)
		check(battle.playback.presentation == normal_fx,"critical override leaves normal inherited")
		battle.free()
	families.test_family = {"normal":"wuying"}
	catalog.test_sibling.family = "test_family"
	var record := new_record()
	var hero: String = record.player_unit_id
	var foe: String = record.enemy_queue[0].id
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	replay.opening[hero].weapon_id = "test_sibling"
	replay.outcome = "draw"
	replay.attacks = [attack(hero,foe,true,false,1,40,39),attack(hero,foe,true,true,1,39,38)]
	enter(record)
	var intro := intro_seconds()
	at(intro+1.78)
	check(battle.playback.presentation == sword_fx and battle.playback._shock_shift.is_equal_approx(Vector2(6.5,-2.5)),"another family's normal uses light shock even with a critical move")
	at(intro+3.21)
	check(battle.playback.presentation == null and battle.playback._move == battle.playback.default_critical,"missing slot uses generic timing")
	battle.free()
	families.erase("test_family")
	catalog.erase("test_sibling")
	catalog.erase("test_unique")

func check_long_frames() -> void:
	var record := new_record()
	var hero: String = record.player_unit_id
	var foe: String = record.enemy_queue[0].id
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	replay.outcome = "draw"
	replay.attacks = [attack(hero,foe,true,false,6,40,34),attack(foe,hero,true,true,6,40,34)]
	enter(record)
	var intro := intro_seconds()
	at(intro+0.845)
	check(battle.playback._shock_shift.is_equal_approx(Vector2(6.5,-2.5)*0.609375),"long frame samples normal shock from contact age")
	at(intro+0.93)
	check(battle.playback._shock_shift == Vector2.ZERO,"long frame expires normal shock")
	at(intro+1.6+1.78)
	check(hp(battle.player_info) == 34 and hp(battle.enemy_info) == 34,"long frame resolves attacks in order")
	check(battle.playback._shock_shift == Vector2(-26,-10),"long frame reaches mirrored critical contact")
	at(intro+4.8)
	check(battle.playback.presentation == null and battle.result.visible and battle.playback.battlefield.position == Vector2.ZERO,"long frame settles without accumulated offsets")
	battle.free()
	replay.attacks = []
	replay.opening[hero].current_hp = 0
	replay.outcome = "enemy_win"
	enter(record)
	intro = intro_seconds()
	at(intro+0.01)
	check(battle.playback.defeat.is_playing() and not battle.playback.floating.visible,"already defeated opening has no fabricated hit")
	at(intro+1.06)
	check(not battle.portrait.visible and battle.result.visible,"empty replay settles defeat")
	battle.free()

func run() -> void:
	scene = load("res://ui/battle/battle.tscn")
	check_results()
	check_move_markers()
	check_weapon_families()
	check_long_frames()
	print("Attack playback test failures: ",failures)
	quit(1 if failures else 0)
