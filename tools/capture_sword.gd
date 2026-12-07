extends SceneTree
## Deterministic capture of the ordinary battle scene, with no presentation replacement.
const Save = preload("res://data/player_save.gd")
var destination := ""
var critical := false
var right := false
var measure := false
var hide_effects := false
var window_check := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): destination = arg.trim_prefix("--out=")
		if arg == "--critical": critical = true
		if arg == "--right": right = true
		if arg == "--measure": measure = true
		if arg == "--effects-off": hide_effects = true
		if arg == "--window-check": window_check = true
	assert(not destination.is_empty())
	DirAccess.make_dir_recursive_absolute(destination)
	root.size = Vector2i(720,1280)
	root.content_scale_size = Vector2i(720,1280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.transparent_bg = true
	if measure: RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	OS.low_processor_usage_mode = false
	var appearance: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/huilan_source/preview_appearance.json"))
	var record := Save.new_record("实战演出验收",appearance.player,Save.Generator.generate(47))
	record.enemy_queue[0].appearance = appearance.enemy
	Save.lock_encounter(record,false)
	var hero: String = record.player_unit_id
	var foe: String = record.enemy_queue[0].id
	var replay: Dictionary = record.enemy_queue[0].battle_replay
	for entry: Dictionary in replay.opening.values():
		entry.current_hp = 40
		entry.max_hp = 40
	replay.attacks = [{"attacker_id":foe if right else hero,"target_id":hero if right else foe,"hit":true,"critical":critical,"damage":6,"hp_before":40,"hp_after":34}]
	replay.outcome = "draw"
	var battle = load("res://ui/battle/battle.tscn").instantiate()
	battle.record = record
	battle._preview = true
	root.add_child(battle)
	battle.set_process(false)
	await RenderingServer.frame_post_draw
	battle.set_process(false)
	var intro: float = battle._entry_duration+battle._encounter.walk_distance_px/battle._walk.speed_px_per_second+battle._encounter.camera_seconds
	battle._process(intro)
	battle.set_process(false)
	await RenderingServer.frame_post_draw
	battle.playback._finish_attack()
	battle._reset_pose(battle.portrait)
	battle._reset_pose(battle.enemy)
	var playback = battle.playback
	playback.start(replay,hero)
	playback.advance(0)
	var duration: float = playback._move.duration
	playback._finish_attack()
	playback.start(replay,hero)
	var defender = battle.portrait if right else battle.enemy
	var attacker = battle.enemy if right else battle.portrait
	var panel = battle.player_info if right else battle.enemy_info
	var rows := []
	var frames := roundi((duration+1.2)*100)
	var iterations := 5 if measure else 1
	for pass_index in iterations:
		if pass_index > 0:
			playback.start(replay,hero)
		for frame in frames:
			var t := float(frame)/100.0-0.6
			var begin := Time.get_ticks_usec()
			if frame >= 60: playback.advance(0.0 if frame == 60 else 0.01)
			if hide_effects:
				if playback.presentation: playback.presentation.hide()
				if playback.receiver: playback.receiver.contact_ink.hide()
			if playback.pose_changed: battle.get_node("DesktopHitRegion").update_pose()
			var sample_us := Time.get_ticks_usec()-begin
			await RenderingServer.frame_post_draw
			var frame_wall_us := Time.get_ticks_usec()-begin
			var probe_frames := [100,146,210,238,252,272,292,300,328,370] if critical else [100,132,140,154,168,172,186,208]
			if window_check and frame in probe_frames:
				root.get_texture().get_image().save_png(destination+"/native_%04d.png"%frame)
				FileAccess.open(destination+"/window.json",FileAccess.WRITE).store_string(JSON.stringify({"frame":frame,"handle":DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE),"width":root.size.x,"height":root.size.y}))
				while not FileAccess.file_exists(destination+"/ack_%04d"%frame):
					await process_frame
			if not measure and frame%2 == 0:
				var image: Image = root.get_texture().get_image().get_region(Rect2i(0,350,720,550))
				var paper := Image.create(720,550,false,Image.FORMAT_RGBA8)
				paper.fill(Color("#f4f1e9"))
				paper.blend_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),Vector2i.ZERO)
				paper.save_png(destination+"/frame_%04d.png"%frame)
			var target_rig = defender.get_node("InkPose")
			var rig = attacker.get_node("InkPose")
			rows.append({"frame":frame,"time":t,"pass":pass_index,"sample_us":sample_us,"frame_wall_us":frame_wall_us,
				"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()) if measure else 0,
				"render_gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()) if measure else 0,
				"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				"texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
				"render_buffer_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),
				"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),
				"camera":str(playback.camera.offset),"stage":str(playback.battlefield.position),"hud":str(battle.battle_info.global_position),
				"attacker_body":str(rig.body.get_transform()),"target_body":str(target_rig.body.get_transform()),
				"target_shadow":str(target_rig.shadow.get_transform()),"target_modulate":str(target_rig.modulate),
				"target_rig_visible":target_rig.visible,"damage_visible":playback.floating.visible,"damage_text":playback.label.text,
				"damage_transform":str(playback.floating.transform),"hp":panel.get_node("%CurrentHP").text,"gauge":panel.get_node("%Gauge").value})
	FileAccess.open(destination+"/states.json",FileAccess.WRITE).store_string(JSON.stringify({"duration":duration,"critical":critical,"right":right,"measure":measure,"effects_off":hide_effects,"frames":rows},"\t"))
	print("CAPTURE_COMPLETE ",destination," duration=",duration," frames=",rows.size())
	quit()
