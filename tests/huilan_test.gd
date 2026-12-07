extends "res://tests/attack_playback_test.gd"

func run() -> void:
	scene = load("res://ui/battle/battle.tscn")
	var appearance: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/huilan_source/preview_appearance.json"))
	var record := Save.new_record("回澜回归", appearance.player, Save.Generator.generate(47))
	record.enemy_queue[0].appearance = appearance.player.duplicate(true)
	record.enemy_queue[0].appearance.hair.color = "d577d7"
	Save.lock_encounter(record,false)
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	var hero: String = record.player_unit_id
	var foe: String = record.enemy_queue[0].id
	for entry: Dictionary in replay.opening.values():
		entry.current_hp = 40
		entry.max_hp = 40
	replay.outcome = "draw"
	for right in [false,true]:
		for hit in [false,true]:
			for damage in [0,6]:
				if not hit and damage > 0: continue
				replay.attacks = [attack(foe if right else hero,hero if right else foe,hit,false,damage,40,40-damage)]
				enter(record)
				var fx = battle.playback
				var intro: float = battle._entry_duration+battle._encounter.walk_distance_px/battle._walk.speed_px_per_second+battle._encounter.camera_seconds
				var target = battle.portrait if right else battle.enemy
				var actor = battle.enemy if right else battle.portrait
				var panel = battle.player_info if right else battle.enemy_info
				at(intro+0.719)
				check(fx._move.move_id == "huilan" and fx._move.duration == 1.6,"normal selects the approved 1.6s move")
				check(hp(panel) == 40 and not fx.floating.visible and not fx.receiver.impact.visible,"no result feedback before contact")
				var rig = actor.get_node("InkPose")
				check(rig.part_clips.size() == 5,"current character uses all five independent deformation tracks")
				for i in rig._sources.size():
					check(rig._layers[i].texture == rig._sources[i].texture and rig._layers[i].material == rig._sources[i].material,"live costume and dye are preserved")
				var hair = actor.get_node("Avatar/hair")
				var other_hair = target.get_node("Avatar/hair")
				check(hair.material != other_hair.material,"same hairstyle has independent material instances")
				check(hair.material.get_shader_parameter("pigment") != other_hair.material.get_shader_parameter("pigment"),"same hairstyle retains distinct colors")
				normal_fx.hide()
				at(intro+0.72)
				check(hp(panel) == 40-damage and fx.floating.visible,"hidden attacker still triggers one result at 0.72")
				check(fx.receiver.impact.is_visible_in_tree() == hit,"only a hit emits the diagonal cut")
				var first_bounds: Rect2 = fx.receiver.impact.region_rect
				at(intro+0.80)
				if hit: check(fx.receiver.impact.region_rect.size.y > first_bounds.size.y,"cut grows upward over its first 80ms")
				at(intro+1.26)
				check(not target.get_node("InkPose").visible,"receiver releases at its original 0.54s age")
				at(intro+1.48)
				check(rig.body.position.is_equal_approx(rig._rest),"return lands at the approved 1.48s mark")
				at(intro+1.6)
				check(not rig.visible and not normal_fx.visible and fx.receiver == null,"body and effects fully release at 1.6s")
				check(fx.camera.offset == Vector2.ZERO and fx.battlefield.position == Vector2.ZERO,"no camera drift after any result")
				check(not target.get_node("HitReaction").impact.visible,"no residual cut")
				battle.free()
	print("Huilan test failures: ",failures)
	quit(1 if failures else 0)
