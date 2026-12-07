extends "res://tests/attack_playback_test.gd"

func run() -> void:
	scene = load("res://ui/battle/battle.tscn")
	var record := new_record()
	record.enemy_queue[0].appearance = record.units[record.player_unit_id].appearance.duplicate(true)
	record.enemy_queue[0].appearance.hair.color = "d577d7"
	var hero: String = record.player_unit_id
	var foe: String = record.enemy_queue[0].id
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	replay.outcome = "draw"
	replay.attacks = [attack(hero,foe,true,true,6,40,34),attack(foe,hero,true,true,6,40,34)]
	enter(record)
	var intro := intro_seconds()
	for side in 2:
		var start := intro+side*3.2
		var actor = battle.portrait if side == 0 else battle.enemy
		at(start+0.50)
		var rig = actor.get_node("InkPose")
		check(rig.part_clips.size() == 5,"current appearance uses five independent body tracks")
		for i in rig._sources.size():
			check(rig._layers[i].texture == rig._sources[i].texture and rig._layers[i].material == rig._sources[i].material,"body preserves live textures and instance dye")
		var clones = sword_fx.get_node("Clones")
		check(clones.get_child_count() == 6,"six editable clone groups")
		check(clones.get_child(0).visible,"first clone appears on each attack")
		for layer in clones.get_child(0).get_children():
			check(layer.texture == actor.get_node("Avatar").get_node(NodePath(layer.name)).texture,"clone uses the current attacking unit's appearance")
		check(clones.get_child(0).get_child(0).material != clones.get_child(1).get_child(0).material,"clone dissolve state is independent")
		check(sword_fx.CLIP.frames[50].clones.size() == 6,"shared baked frames survive finish/restart")
		at(start+3.2)
		for clone in clones.get_children(): check(not clone.visible,"all clone nodes release at end")
		check(sword_fx.CLIP.frames[50].clones.size() == 6,"finish never mutates shared source keys")
	var first = battle.portrait.get_node("Avatar/hair").material
	var second = battle.enemy.get_node("Avatar/hair").material
	check(first != second and first.get_shader_parameter("pigment") != second.get_shader_parameter("pigment"),"same hairstyle keeps two independent dyes through mirrored criticals")
	battle.free()
	print("Wuying test failures: ",failures)
	quit(1 if failures else 0)
