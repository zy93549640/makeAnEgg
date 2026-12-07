extends Control

const PlayerSave = preload("res://data/player_save.gd")
const AvatarPreview = preload("res://ui/customizer/avatar.gd")
const Combat = preload("res://data/combat_forecast.gd")
const ForecastSide = preload("res://ui/battle/forecast_side.gd")
const AttackPlayback = preload("res://ui/battle/attack_playback.gd")
const ResultNotice = preload("res://ui/battle/result_notice.gd")
const LocalDebug = preload("res://data/local_battle_debug.gd")
const WALK: JSON = preload("res://data/battle_walk.json")
const DEFAULT_BATTLE_FPS := 60
enum Stage { ENTRY, WALK, ENCOUNTER, ATTACKS, RESULT, RECENTER, BLACK_OUT, BLACK_IN }
@export var opponent_found_text := "对手出现！"
@export_range(0.01, 2.0) var blackout_seconds := 0.30
var record: Dictionary
var _preview := false
var _debug_session: LocalDebug
var _debug_panel: Control
var _walk: Dictionary
var _entry: Dictionary
var _encounter: Dictionary
var _entry_elapsed := 0.0
var _entry_duration := 0.0
var _walked := 0.0
var _stage := Stage.ENTRY
var _stage_elapsed := 0.0
var _road_start := 0.0
var _passing := false
var _fighting_id := ""
var _prepared_enemy_id := ""
var _outcome := ""
var _phase := 0.0
var _strength := 0.0
var _avatar_rest: Vector2
var _shadow_rest: Vector2
var _period: float
var _terrain_margin := 0.0
var _previous_max_fps: int
var _restore_vsync := false
var _previous_vsync: DisplayServer.VSyncMode
@onready var actors: Control = $Battlefield/Actors
@onready var portrait: Control = $Battlefield/Actors/Player
@onready var avatar: AvatarPreview = $Battlefield/Actors/Player/Avatar
@onready var shadow: TextureRect = $Battlefield/Actors/Player/Shadow
@onready var enemy: Control = $Battlefield/Actors/Enemy
@onready var enemy_avatar: AvatarPreview = $Battlefield/Actors/Enemy/Avatar
@onready var strip: Control = $Battlefield/Terrain/Strip
@onready var battle_info: Control = $BattleInfo
@onready var notice: Label = $EncounterNotice
@onready var player_info: ForecastSide = $BattleInfo/PlayerInfo
@onready var enemy_info: ForecastSide = $BattleInfo/EnemyInfo
@onready var playback: AttackPlayback = $Battlefield/AttackPlayback
@onready var result: ResultNotice = $ResultNotice
@onready var blackout: ColorRect = $BattleBlackout
@onready var _search_text := notice.text

func _ready() -> void:
	battle_info.hide()
	notice.hide()
	actors.move_child(enemy, 0) # Player passes in front on a draw.
	_previous_max_fps = Engine.max_fps
	if _previous_max_fps == 0 or _previous_max_fps > DEFAULT_BATTLE_FPS:
		Engine.max_fps = DEFAULT_BATTLE_FPS
	DesktopWindow.enable_window_drag($Battlefield/Terrain)
	for surface: Control in [portrait, avatar, enemy, enemy_avatar]:
		surface.mouse_filter = Control.MOUSE_FILTER_STOP
		DesktopWindow.enable_window_drag(surface)
	if record.is_empty():
		record = PlayerSave.read()
	if PlayerSave.hero(record).is_empty():
		# Running the battle scene directly can preview both actors without a save.
		_preview = true
		var draft := PlayerSave.Generator.generate(0)
		record = PlayerSave.new_record("预览", PlayerSave.appearance({}), draft)
	_show_appearance(avatar, PlayerSave.hero(record))
	if LocalDebug.available():
		_debug_session = LocalDebug.new()
	else:
		set_process_input(false)
	_period = $Battlefield/Terrain/Strip/RoadSurface.texture.get_width()
	_terrain_margin = ceilf(playback.camera.distance_px + playback.camera.max_impulse_px + absf(AttackPlayback.SHOCK_PEAK.x)) + 2.0
	$Battlefield/Terrain.offset_left = -_terrain_margin
	$Battlefield/Terrain.offset_right = _terrain_margin
	strip.offset_right = _period
	_avatar_rest = avatar.position
	_shadow_rest = shadow.position
	if not _load_walk():
		push_error("无效的战斗动作配置：" + WALK.resource_path)
		set_process(false)
		return
	_start_entry()

func _show_appearance(actor: AvatarPreview, unit: Dictionary) -> void:
	var choices := PlayerSave.appearance(unit.appearance)
	for part in choices:
		var style := PlayerSave.find_style(part, choices[part].id)
		actor.show_part(part, style, PlayerSave.tone(choices[part], style))

func _start_entry() -> void:
	var error := PlayerSave.prepare_encounters(record)
	if error != OK:
		_save_failed(error, _start_entry)
		return
	_entry_duration = _entry.throw_seconds + _entry.bounce_seconds + _entry.settle_seconds
	_begin_entry_motion()
	set_process(true)
	if $DesktopHitRegion.prepare(opponent_found_text):
		# Windows already composites this transparent window. Avoid a second
		# vsync wait when its native region changes with the artwork.
		_previous_vsync = DisplayServer.window_get_vsync_mode()
		_restore_vsync = _previous_vsync != DisplayServer.VSYNC_DISABLED
		if _restore_vsync:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_prepare_enemy_art(record.enemy_queue[0])
	if DisplayServer.get_name() != "headless":
		# Show the starting pose even when opening the window took a long frame.
		set_process(false)
		RenderingServer.frame_post_draw.connect(set_process.bind(true), CONNECT_ONE_SHOT)

func _begin_entry_motion() -> void:
	_stage = Stage.ENTRY
	_entry_elapsed = 0.0
	_reset_pose(portrait)
	portrait.show()
	_show_entry(0.0)

func _reset_pose(actor: Control) -> void:
	var body: Control = actor.get_node("Avatar")
	var shade: Control = actor.get_node("Shadow")
	body.position = _avatar_rest
	body.rotation = 0.0
	body.scale = Vector2.ONE
	body.pivot_offset = body.size * 0.5
	shade.position = _shadow_rest
	shade.pivot_offset = shade.size * 0.5
	shade.scale = Vector2.ONE
	shade.self_modulate.a = 1.0

func _prepare_enemy_art(rival: Dictionary) -> void:
	if _prepared_enemy_id == rival.id: return
	_show_appearance(enemy_avatar, rival)
	$DesktopHitRegion.refresh_enemy_contour()
	_prepared_enemy_id = rival.id

func _load_walk() -> bool:
	if not WALK.data is Dictionary:
		return false
	_walk = WALK.data
	if not _walk.get("entry") is Dictionary or not _walk.get("encounter") is Dictionary:
		return false
	_entry = _walk.entry
	_encounter = _walk.encounter
	return (_valid_numbers(_walk, ["speed_px_per_second", "stride_px_per_cycle", "max_cycles_per_second",
			"sway_degrees", "lift_px", "start_blend_seconds"])
			and _valid_numbers(_entry, ["throw_seconds", "bounce_seconds", "settle_seconds", "start_left_px",
			"start_height_px", "arc_coefficient_px", "bounce_distance_px", "bounce_height_px",
			"shadow_spread_ratio", "shadow_min_opacity_ratio"])
			and _valid_numbers(_encounter, ["walk_distance_px", "enemy_distance_px", "camera_seconds",
					"search_pulse_seconds", "search_min_opacity", "found_notice_seconds"])
			and _encounter.search_pulse_seconds > 0 and _encounter.search_min_opacity <= 1
			and _encounter.walk_distance_px > 0 and _encounter.enemy_distance_px > 0 and _encounter.camera_seconds > 0
			and _walk.stride_px_per_cycle > 0 and _walk.max_cycles_per_second > 0
			and _entry.throw_seconds > 0 and _entry.bounce_seconds > 0 and _entry.shadow_min_opacity_ratio <= 1)

func _valid_numbers(group: Dictionary, keys: Array) -> bool:
	for key in keys:
		var value = group.get(key)
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value) or value < 0:
			return false
	return true

func _show_entry(t: float) -> void:
	var x := 0.0
	var height := 0.0
	var angle := 0.0
	if t < _entry.throw_seconds:
		var u: float = t / _entry.throw_seconds
		x = -lerpf(_entry.start_left_px, _entry.bounce_distance_px, u)
		height = (_entry.start_height_px + _entry.arc_coefficient_px * u) * (1.0 - u)
		angle = TAU * u
	elif t < _entry.throw_seconds + _entry.bounce_seconds:
		var u: float = (t - _entry.throw_seconds) / _entry.bounce_seconds
		x = -_entry.bounce_distance_px * (1.0 - u)
		height = 4.0 * _entry.bounce_height_px * u * (1.0 - u)
	avatar.position = _avatar_rest + Vector2(x, -height) / portrait.scale
	avatar.rotation = angle
	shadow.position = _shadow_rest + Vector2(x / portrait.scale.x, 0)
	var lift := clampf(height / (avatar.size.y * portrait.scale.y), 0.0, 1.0)
	shadow.scale = Vector2.ONE * (1.0 + _entry.shadow_spread_ratio * lift)
	shadow.self_modulate.a = lerpf(1.0, _entry.shadow_min_opacity_ratio, lift)

func _process(delta: float) -> void:
	var dirty := false
	while delta > 0.0:
		var before := _stage
		var old_light := result.light.anchor_top
		var had_notice := notice.visible
		delta = _advance_stage(delta)
		if before == Stage.ATTACKS:
			dirty = dirty or playback.pose_changed or had_notice != notice.visible
		elif before == Stage.RESULT:
			dirty = dirty or old_light != result.light.anchor_top
		else:
			dirty = true
		if before == _stage: break
		dirty = true
	if dirty: $DesktopHitRegion.update_pose()

# Each phase consumes its own time. Carry a frame's remainder into the next phase.
func _advance_stage(delta: float) -> float:
	match _stage:
		Stage.ENTRY:
			var before := _entry_elapsed
			_entry_elapsed = _next_time(before, delta, _entry_duration)
			var pose_time := _entry_elapsed
			if before < _entry.throw_seconds and _entry_elapsed >= _entry.throw_seconds and _entry_elapsed < _entry.throw_seconds + _entry.bounce_seconds:
				pose_time = _entry.throw_seconds
			_show_entry(pose_time)
			if _entry_elapsed >= _entry_duration:
				avatar.pivot_offset = Vector2(avatar.size.x * 0.5, avatar.size.y)
				_stage = Stage.WALK
				if _walk.speed_px_per_second == 0: set_process(false)
			return maxf(0.0, delta - (_entry_elapsed - before))
		Stage.WALK:
			if _walk.speed_px_per_second <= 0: return 0.0
			var remaining: float = _encounter.walk_distance_px - _walked
			var time_left: float = remaining / _walk.speed_px_per_second
			var step := minf(delta, time_left)
			var distance: float = remaining if step == time_left else step * _walk.speed_px_per_second
			_advance_walk(step, distance)
			if step == time_left: _begin_encounter()
			return delta - step
		Stage.ENCOUNTER:
			var duration := float(_encounter.camera_seconds)
			var step := _advance_time(delta, duration)
			notice.visible = _stage_elapsed < _encounter.found_notice_seconds
			_place_camera(_encounter.enemy_distance_px * 0.5 * smoothstep(0.0, duration, _stage_elapsed))
			_update_battle_info(_stage_elapsed / duration)
			if _stage_elapsed >= duration:
				playback.start(record.enemy_queue[0].battle_replay, record.player_unit_id)
				_stage = Stage.ATTACKS
			return delta - step
		Stage.ATTACKS:
			_stage_elapsed += delta
			notice.visible = _stage_elapsed < _encounter.found_notice_seconds
			if not playback.advance(delta):
				_settle_encounter()
				return playback.unused_time
		Stage.RESULT:
			var duration := result.duration()
			var step := _advance_time(delta, duration)
			battle_info.modulate.a = result.set_elapsed(_stage_elapsed)
			if _stage_elapsed >= duration: _leave_result()
			return delta - step
		Stage.RECENTER:
			var duration := float(_encounter.camera_seconds)
			var step := _advance_time(delta, duration)
			_place_camera(_return_pan(_stage_elapsed))
			if _stage_elapsed >= duration: _stage = Stage.WALK
			return delta - step
		Stage.BLACK_OUT, Stage.BLACK_IN:
			var step := _advance_time(delta, blackout_seconds)
			var opacity := smoothstep(0.0, blackout_seconds, _stage_elapsed)
			blackout.color.a = opacity if _stage == Stage.BLACK_OUT else 1.0 - opacity
			if _stage_elapsed >= blackout_seconds:
				if _stage == Stage.BLACK_OUT:
					portrait.hide()
					enemy.hide()
					_prepare_enemy_art(record.enemy_queue[0])
					_place_camera(0.0)
					_stage = Stage.BLACK_IN
					_stage_elapsed = 0.0
				else:
					blackout.hide()
					_begin_entry_motion()
			return delta - step
	return 0.0

func _next_time(before: float, delta: float, duration: float) -> float:
	return duration if before + delta >= duration - 1e-9 else before + delta

func _advance_time(delta: float, duration: float) -> float:
	var before := _stage_elapsed
	_stage_elapsed = _next_time(before, delta, duration)
	return minf(delta, _stage_elapsed - before)

func _settle_encounter() -> void:
	var persist := not _preview and not (_debug_session and _debug_session.active)
	var error := PlayerSave.finish_encounter(record, _fighting_id, persist)
	if error != OK:
		_save_failed(error, _settle_encounter)
		return
	_stage = Stage.RESULT
	_stage_elapsed = 0.0
	notice.hide()
	result.present(_outcome)
	set_process(true)

func _leave_result() -> void:
	result.hide()
	battle_info.hide()
	battle_info.modulate.a = 1.0
	_road_start = fposmod(_road_start + _walked, _period)
	_walked = 0.0
	_strength = 0.0
	_phase = 0.0
	_stage_elapsed = 0.0
	notice.text = _search_text
	match _outcome:
		"player_win":
			_prepare_enemy_art(record.enemy_queue[0])
			_stage = Stage.RECENTER
		"enemy_win":
			_stage = Stage.BLACK_OUT
			blackout.color.a = 0.0
			blackout.show()
		"draw":
			_passing = true
			enemy_avatar.pivot_offset = Vector2(enemy_avatar.size.x * 0.5, enemy_avatar.size.y)
			_stage = Stage.WALK

func _return_pan(seconds: float) -> float:
	return _encounter.enemy_distance_px * 0.5 * (1.0 - smoothstep(0.0, _encounter.camera_seconds, seconds))

func _place_camera(pan: float) -> void:
	actors.position.x = -pan
	# Compensate the extra left coverage so existing road tiles keep their phase.
	strip.position.x = -fposmod(_road_start + _walked + pan - _terrain_margin, _period)

func _update_battle_info(progress: float) -> void:
	if progress < ForecastSide.WEAPON_START: return
	if not battle_info.visible:
		var rival: Dictionary = record.enemy_queue[0]
		var replay: Dictionary = rival.battle_replay
		var player_weapon := Combat.weapon_by_id(PlayerSave.BattleReplay.weapon_id_for(replay, record.player_unit_id))
		var enemy_weapon := Combat.weapon_by_id(PlayerSave.BattleReplay.weapon_id_for(replay, rival.id))
		if player_weapon.is_empty() or enemy_weapon.is_empty(): return
		player_info.present(replay.opening[record.player_unit_id], player_weapon)
		enemy_info.present(replay.opening[rival.id], enemy_weapon)
		battle_info.show()
	player_info.set_intro_progress(progress)
	enemy_info.set_intro_progress(progress)

func _advance_walk(delta: float, distance: float) -> void:
	_walked += distance
	var walk_time: float = _walked / _walk.speed_px_per_second
	var pulse := 0.5 + 0.5 * cos(TAU * walk_time / _encounter.search_pulse_seconds)
	notice.modulate.a = lerpf(_encounter.search_min_opacity, 1.0, pulse)
	notice.show()
	_place_camera(_return_pan(walk_time) if _passing else 0.0)
	var cycles := minf(distance / _walk.stride_px_per_cycle, delta * _walk.max_cycles_per_second)
	_phase = fposmod(_phase + TAU * cycles, TAU)
	_strength = minf(1.0, _strength + delta / _walk.start_blend_seconds) if _walk.start_blend_seconds > 0 else 1.0
	var stop_blend := 1.0
	if _walk.start_blend_seconds > 0:
		var blend_distance: float = _walk.speed_px_per_second * _walk.start_blend_seconds
		stop_blend = clampf((_encounter.walk_distance_px - _walked) / blend_distance, 0.0, 1.0)
	var sway := sin(_phase) * minf(_strength, stop_blend)
	avatar.rotation = deg_to_rad(_walk.sway_degrees) * sway
	avatar.position.y = _avatar_rest.y - absf(sway) * _walk.lift_px / portrait.scale.y
	if _passing:
		enemy.position.x = portrait.position.x + _encounter.enemy_distance_px - 2.0 * _walked
		enemy_avatar.rotation = -avatar.rotation
		enemy_avatar.position.y = avatar.position.y
		var center := enemy.get_global_transform() * enemy.pivot_offset
		if center.x + enemy_avatar.size.x * absf(enemy.scale.x) * 0.55 < 0.0:
			enemy.hide()
			_passing = false
			_prepare_enemy_art(record.enemy_queue[0])

func _begin_encounter() -> void:
	var had_pending := _debug_session != null and not _debug_session.pending.is_empty()
	var error := (_debug_session.lock_encounter(record, not _preview) if _debug_session
			else PlayerSave.lock_encounter(record, not _preview))
	if error != OK:
		_save_failed(error, _begin_encounter)
		return
	if had_pending and _debug_session.pending.is_empty() and is_instance_valid(_debug_panel):
		_debug_panel.show_applied()
	var rival: Dictionary = record.enemy_queue[0]
	_fighting_id = rival.id
	_outcome = rival.battle_replay.outcome
	_passing = false
	_reset_pose(enemy)
	enemy.position.x = portrait.position.x + float(_encounter.enemy_distance_px)
	_prepare_enemy_art(rival)
	$DesktopHitRegion.prepare_attack_text(rival.battle_replay.attacks)
	enemy.show()
	notice.text = opponent_found_text
	notice.modulate.a = 1.0
	notice.show()
	_stage = Stage.ENCOUNTER
	_stage_elapsed = 0.0
	set_process(true)

func _save_failed(error: Error, retry: Callable) -> void:
	set_process(false)
	push_error("无法准备遇敌存档：" + error_string(error))
	if error != ERR_INVALID_DATA:
		get_tree().create_timer(1.0).timeout.connect(retry, CONNECT_ONE_SHOT)

func _input(event: InputEvent) -> void:
	if not _debug_session or not LocalDebug.available(): return
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode == KEY_F12:
		_toggle_debug_panel()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and is_instance_valid(_debug_panel) and _debug_panel.visible:
		_debug_panel.close()
		get_viewport().set_input_as_handled()

func _toggle_debug_panel() -> void:
	if not is_instance_valid(_debug_panel):
		# Load on demand only in a local editor binary; exports never instantiate it.
		_debug_panel = load("res://ui/debug/battle_debug_panel.tscn").instantiate()
		add_child(_debug_panel)
		$DesktopHitRegion.debug_card = _debug_panel.card
		# Descendant visibility/layout must settle before updating a stationary window.
		_debug_panel.visibility_changed.connect($DesktopHitRegion.update_pose, CONNECT_DEFERRED)
		_debug_panel.card.resized.connect($DesktopHitRegion.update_pose, CONNECT_DEFERRED)
		_debug_panel.submitted.connect(_queue_debug_changes)
	if _debug_panel.visible:
		_debug_panel.close()
	else:
		var player := PlayerSave.hero(record)
		_debug_panel.open(player.name, _debug_session.draft(player), not _debug_session.pending.is_empty(), _debug_session.active)

func _queue_debug_changes(base: Dictionary, weapon_id: String) -> void:
	_debug_panel.show_submission(_debug_session.queue_changes(base, weapon_id))

func _exit_tree() -> void:
	Engine.max_fps = _previous_max_fps
	if _restore_vsync:
		DisplayServer.window_set_vsync_mode(_previous_vsync)
