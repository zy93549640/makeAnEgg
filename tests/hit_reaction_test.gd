extends "res://tests/attack_playback_test.gd"

const Reaction = preload("res://ui/battle/hit_reaction.gd")

func check_config() -> void:
	var reaction := Reaction.new()
	check(reaction.configure_launch(Reaction.LAUNCH_CONFIG.data).is_empty(), "launch config loads")
	for field in ["backward_px", "shadow_height_px", "landing_fraction"]:
		var data: Dictionary = Reaction.LAUNCH_CONFIG.data.duplicate(true)
		data[field] = -1
		check(not reaction.configure_launch(data).is_empty(), "invalid shared launch value rejected")
	for value in [0, -1, INF, "20"]:
		var data: Dictionary = Reaction.LAUNCH_CONFIG.data.duplicate(true)
		data.normal.flight_seconds = value
		check(not reaction.configure_launch(data).is_empty(), "invalid flight time rejected")
	reaction.free()

func launch_record(right: bool, critical: bool, generic := false) -> Dictionary:
	var record := new_record()
	var hero: String = record.player_unit_id
	var foe: String = record.enemy_queue[0].id
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	replay.outcome = "draw"
	replay.attacks = [attack(foe if right else hero, hero if right else foe, true, critical, 6, 40, 34)]
	if generic:
		for unit: Dictionary in replay.opening.values(): unit.weapon_id = "test_launch_generic"
	return record

func check_trajectory() -> void:
	for generic in [false, true]:
		for critical in [false, true]:
			for right in [false, true]:
				enter(launch_record(right, critical, generic))
				var intro := intro_seconds()
				at(intro + 0.001)
				var fx = battle.playback
				var move = fx._move
				var contact: float = intro + move.contact_time
				var target: Control = battle.portrait if right else battle.enemy
				var body: Control = target.get_node("Avatar")
				var shade: Control = target.get_node("Shadow")
				var rest: Vector2 = body.position
				var shade_rest: Vector2 = shade.position
				var shade_scale: Vector2 = shade.scale
				var shade_alpha := shade.self_modulate.a
				var root_rest: Vector2 = target.position
				var direction := -1.0 if right else 1.0
				var height := 40.0 if critical else 20.0
				var flight := 0.40 if critical else 0.28
				var settle := 0.36 if critical else 0.18
				at(contact - 0.001)
				check(body.position == rest, "no launch before contact")
				if fx.presentation: fx.presentation.hide()
				at(contact)
				var held: Transform2D = body.get_transform()
				var ink: Vector2 = fx.receiver.contact_ink.position
				if move.hitstop > 0:
					at(contact + move.hitstop * 0.5)
					check(body.get_transform().is_equal_approx(held), "body holds throughout hitstop")
				at(contact + move.hitstop + flight * 0.5)
				var offset := target.get_transform().basis_xform(body.position - rest)
				check(offset.is_equal_approx(Vector2(10 * direction, -height)), "world-space apex height and mirrored half-distance")
				check(target.position == root_rest, "launch does not displace fighter root")
				check(is_equal_approx(shade.position.y, shade_rest.y), "shadow stays on ground")
				check(shade.scale.x < shade_scale.x and shade.self_modulate.a < shade_alpha, "shadow shrinks and fades in flight")
				check(fx.receiver.contact_ink.position == ink, "ink remains at contact while body flies")
				check(fx.pose_changed, "launch invalidates native hit region even without presentation")
				at(contact + move.hitstop + flight)
				offset = target.get_transform().basis_xform(body.position - rest)
				check(offset.is_equal_approx(Vector2(20 * direction, 0)), "both kinds land at the same backward distance")
				at(contact + move.hitstop + flight + settle * 0.2)
				check(body.scale.y < 1.0 and body.scale.x > 1.0, "landing compresses body with volume compensation")
				at(contact + move.hitstop + flight + settle)
				check(body.position.is_equal_approx(rest) and body.scale.is_equal_approx(Vector2.ONE), "body returns to exact rest")
				check(shade.position.is_equal_approx(shade_rest) and shade.scale.is_equal_approx(shade_scale) and is_equal_approx(shade.self_modulate.a, shade_alpha), "shadow fully restores")
				check(not fx.receiver._owns_body, "completed launch releases body ownership")
				at(intro + move.duration)
				check(target.position == root_rest and not target.get_node("InkPose").visible, "next attack starts clean")
				battle.free()

func check_interruptions() -> void:
	for cleanup in ["restart", "remove"]:
		var record := launch_record(false, true)
		enter(record)
		var intro := intro_seconds()
		at(intro + 0.001)
		var body: Control = battle.enemy.get_node("Avatar")
		var rest: Transform2D = body.get_transform()
		at(intro + 2.12)
		check(not body.get_transform().is_equal_approx(rest), "critical launch is active before cleanup")
		if cleanup == "restart":
			battle.playback.start(record.enemy_queue[0].battle_replay, record.player_unit_id)
		else:
			var playback: Node = battle.playback
			playback.get_parent().remove_child(playback)
			playback.free()
		check(body.get_transform().is_equal_approx(rest), "restart/removal restores airborne body")
		check(not battle.enemy.get_node("InkPose").visible, "restart/removal releases mesh")
		battle.free()

func check_short_move() -> void:
	enter(launch_record(false, false))
	var intro := intro_seconds()
	var move = normal_fx.normal_motion.duplicate()
	move.duration = 0.92
	normal_fx.normal_motion = move
	at(intro + 0.001)
	var body: Control = battle.enemy.get_node("Avatar")
	var rest: Vector2 = body.position
	var flight := 0.28 * (0.92 - 0.72 - 0.08) / (0.28 + 0.18)
	at(intro + 0.80 + flight * 0.5)
	check(battle.enemy.get_transform().basis_xform(body.position - rest).is_equal_approx(Vector2(10, -20)), "short move compresses time while preserving launch height")
	at(intro + move.duration + 0.01)
	check(body.position.is_equal_approx(rest) and body.scale == Vector2.ONE, "large step past short move leaves no launch")
	battle.free()

func run() -> void:
	scene = load("res://ui/battle/battle.tscn")
	var families: Dictionary = Combat.FAMILIES.data
	var weapons: Dictionary = Combat.WEAPONS.data
	families.test_launch_generic = {}
	weapons.test_launch_generic = Combat.iron_sword().duplicate(true)
	weapons.test_launch_generic.family = "test_launch_generic"
	check_config()
	check_trajectory()
	check_interruptions()
	check_short_move()
	Combat.FAMILIES.data.erase("test_launch_generic")
	Combat.WEAPONS.data.erase("test_launch_generic")
	print("Hit reaction test failures: ", failures)
	quit(1 if failures else 0)
