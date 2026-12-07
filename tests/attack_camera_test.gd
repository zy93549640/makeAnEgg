extends "res://tests/attack_playback_test.gd"

const Camera = preload("res://ui/battle/attack_camera.gd")

func camera_x(expected: float, message: String) -> void:
	check(absf(battle.playback.camera.offset.x - expected) < 0.001, message)
	check(battle.battle_info.global_position.is_equal_approx(Vector2(battle.size.x * 0.5 - 360, battle.size.y * 0.5 + 84)), "HUD stays fixed during " + message)

func check_config() -> void:
	var camera := Camera.new()
	check(camera.configure(Camera.CONFIG.data).is_empty(), "valid camera catalog")
	camera.begin("unknown", false, 1)
	camera.sample(1)
	check(camera.offset == Vector2(-100, 0), "unknown normal uses default")
	camera.begin("unknown", true, -1)
	camera.sample(0.655)
	check(camera.offset == Vector2(25, 0), "unknown critical uses default")
	camera.begin("five_shadow_moon", false, 1)
	camera.sample(0.655)
	check(camera.offset == Vector2(-25, 0), "actual move takes precedence over attack kind")
	for broken in [[[0, 0], [1, 1], [0.5, 0], [3, 0]], [[0, 0], [1, 1.1], [3, 0]],
		[[0, 0.1], [3, 0]], [[0, 0], [3, 0.1]], [[0, 0], [1, 1], [2, 0], [3, 0]],
		[[0, 0], [NAN, 1], [3, 0]], [[0, 0], [1, true], [3, 0]]]:
		var data: Dictionary = Camera.CONFIG.data.duplicate(true)
		data.profiles.rising_cut = broken
		check(not camera.configure(data).is_empty(), "reject malformed camera track")
		camera.begin("rising_cut", false, 1)
		camera.sample(1)
		check(camera.offset == Vector2.ZERO, "invalid explicit track is disabled")
		camera.begin("five_shadow_moon", true, 1)
		camera.sample(1)
		check(camera.offset == Vector2(-100, 0), "other valid track remains usable")
	check(not camera.configure({"distance_px": INF}).is_empty(), "reject nonfinite distance")
	camera.free()

func check_road() -> void:
	# All road phases, both camera directions and maximum horizontal shake.
	var terrain: Control = battle.get_node("Battlefield/Terrain")
	for road_phase in [0.0, 59.0, 179.0]:
		battle._road_start = road_phase
		battle._walked = 0.0
		battle._place_camera(180.0)
		var start: float = terrain.position.x + battle.strip.position.x
		check(is_zero_approx(fposmod(start + road_phase + 180, 180)), "padding preserves the road pattern")
		for shift in [-146.0, 146.0]:
			check(start + shift <= 0 and start + shift + battle.strip.size.x >= battle.size.x, "road covers both window edges")

func check_pulses() -> void:
	var camera := Camera.new()
	camera.configure(Camera.CONFIG.data)
	var move = load("res://assets/battle/wuying/wuying_motion_001.tres")
	check(move.camera_impulses.size() == 6,"six clone camera impulses")
	for facing in [-1.0,1.0]:
		camera.begin("wuying",true,facing,move)
		for key: Vector4 in move.camera_impulses:
			camera.sample(key.x)
			var direction := -Vector2.from_angle(deg_to_rad(key.w))*Vector2(facing,1)
			check(absf(camera.impulse_offset.length()-20) < 0.001,"every clone peak is exactly 20 logical pixels")
			check(camera.impulse_offset.normalized().is_equal_approx(direction),"clone pulse follows the mirrored cut direction")
			check(camera.offset.is_equal_approx(Vector2(-facing*100,0)+direction*20),"pulse adds to the early attack pan")
		camera.sample(1)
		check(camera.impulse_offset == Vector2.ZERO,"clone pulses end before final hit")
		camera.sample(3)
		check(camera.offset == Vector2.ZERO,"pulses and pan leave no accumulated drift")
	var data: Dictionary = Camera.CONFIG.data.duplicate(true)
	data.impulses.wuying = 12
	camera.configure(data)
	camera.begin("wuying",true,1,move)
	camera.sample(move.camera_impulses[0].x)
	check(absf(camera.impulse_offset.length()-12) < 0.001,"JSON is the unique amplitude source")
	data.impulses.wuying = -1
	check(not camera.configure(data).is_empty(),"negative pulse amplitude rejected")
	camera.free()

func run() -> void:
	check_config()
	check_pulses()
	scene = load("res://ui/battle/battle.tscn")
	var record := new_record()
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	var hero: String = record.player_unit_id
	var foe: String = record.enemy_queue[0].id
	replay.outcome = "draw"
	replay.attacks = [attack(hero,foe,true,false,6,40,34),attack(foe,hero,true,false,6,40,34),
		attack(hero,foe,true,true,11,34,23),attack(foe,hero,true,true,11,34,23)]
	enter(record)
	var intro := intro_seconds()
	at(intro+0.10)
	camera_x(0,"normal anticipation")
	at(intro+0.6264)
	camera_x(-85,"normal follows dash")
	at(intro+0.72)
	camera_x(-100,"left normal contact")
	check(battle.playback.battlefield.position.is_equal_approx(Vector2(-93.5,-2.5)),"normal contact combines pan and light shock")
	at(intro+0.795)
	camera_x(-100,"normal hitstop")
	at(intro+1.35)
	camera_x(0,"normal recovery")
	at(intro+2.32)
	camera_x(100,"right normal mirrors")
	for attack_index in 2:
		var start := intro+3.2+attack_index*3.2
		var facing := 1.0 if attack_index == 0 else -1.0
		at(start+0.18)
		camera_x(0,"critical pan begins with forward dash")
		at(start+0.27)
		camera_x(-50*facing,"critical camera halfway through initial dash")
		at(start+0.36)
		camera_x(-100*facing,"critical pan arrives before clone cuts")
		for key: Vector4 in sword_fx.critical_motion.camera_impulses:
			at(start+key.x*1.78)
			check(absf(battle.playback.camera.impulse_offset.length()-20) < 0.001,"real playback reaches every 20px peak")
		at(start+1.78)
		camera_x(-100*facing,"final vertical critical contact")
		check(battle.playback.battlefield.position.is_equal_approx(Vector2(-74*facing,-10)),"contact combines pan and common shock")
		at(start+1.88)
		camera_x(-100*facing,"critical hitstop")
		at(start+2.65)
		check(absf(battle.playback.camera.offset.x) > 0 and absf(battle.playback.camera.offset.x) < 100,"camera returns during rolling recovery")
		at(start+3.2)
		camera_x(0,"critical returns by 3.2 seconds")
		check(battle.playback.battlefield.position == Vector2.ZERO,"no shake or camera drift")
	check_road()
	battle.free()
	enter(record)
	at(intro+4.98)
	check(battle.playback.battlefield.position.is_equal_approx(Vector2(-74,-10)),"large step crosses previous attacks without accumulating offset")
	battle.playback.start(replay,hero)
	check(battle.playback.battlefield.position == Vector2.ZERO,"restart clears pan and shake")
	battle.playback.advance(0.72)
	var playback: Node2D = battle.playback
	var field: Control = playback.get_parent()
	field.remove_child(playback)
	check(field.position == Vector2.ZERO and playback.camera.offset == Vector2.ZERO,"removing playback cancels pan and shake")
	playback.free()
	battle.free()
	for hit in [true]:
		replay.attacks = [attack(hero,foe,hit,true,0,40,40),attack(hero,foe,true,false,0,40,40)]
		enter(record)
		at(intro+0.4)
		sword_fx.hide()
		var key: Vector4 = sword_fx.critical_motion.camera_impulses[0]
		at(intro+key.x*1.78)
		check(absf(battle.playback.camera.impulse_offset.length()-20) < 0.001,"hidden attacker and miss/zero still play directional camera")
		at(intro+1.78)
		check(battle.playback.battlefield.position == Vector2(-100,0),"zero damage never invents critical shake")
		at(intro+3.2)
		camera_x(0,"same-side follow-up starts centered")
		at(intro+3.92)
		camera_x(-100,"following normal retains its original camera")
		at(intro+4.8)
		camera_x(0,"follow-up fully returns")
		battle.free()
	print("Attack camera test failures: ",failures)
	quit(1 if failures else 0)
