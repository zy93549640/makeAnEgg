extends Node2D

const ForecastSide = preload("res://ui/battle/forecast_side.gd")
const DefeatMotion = preload("res://ui/battle/defeat_motion.gd")
const Presentation = preload("res://ui/battle/weapon_presentation.gd")
const Replay = preload("res://data/battle_replay.gd")
const HitReaction = preload("res://ui/battle/hit_reaction.gd")
const Combat = preload("res://data/combat_forecast.gd")
const AttackMotion = preload("res://ui/battle/attack_motion.gd")
const AttackCamera = preload("res://ui/battle/attack_camera.gd")
const HP_DRAIN_SECONDS := 0.15
const TEXT_SECONDS := 0.50
const SHOCK_SECONDS := 0.80
const SHOCK_HZ := 16.0
const SHOCK_PEAK := Vector2(26, -10)
const NORMAL_SHOCK_SCALE := 0.25

@export var player: Control
@export var enemy: Control
@export var default_normal: AttackMotion
@export var default_critical: AttackMotion
@export var player_info: ForecastSide
@export var enemy_info: ForecastSide
@onready var floating: Node2D = $FloatingText
@onready var label: Label = $FloatingText/Amount
@onready var defeat: DefeatMotion = $DefeatMotion
@onready var battlefield: Control = get_parent()
@onready var camera: AttackCamera = $CameraMotion

var pose_changed := false
var unused_time := 0.0
var _attacks: Array
var presentation: Presentation
var _presenters: Dictionary[String, Presentation] = {}
var _unit_moves := {}
var _player_id: String
var _loser: Control
var _index := 0
var _elapsed := 0.0
var _struck := false
var _target: Control
var _panel: ForecastSide
var _outward := 1.0
var _shock_remaining := 0.0
var _shock_duration := SHOCK_SECONDS
var _shock_peak := SHOCK_PEAK
var _shock_outward := 1.0
var _stage_origin := Vector2.ZERO
var _shock_shift := Vector2.ZERO
var _world_shift := Vector2.ZERO
var receiver: HitReaction
var _text_anchor := Vector2.ZERO
var _move: AttackMotion

func _ready() -> void:
	_stage_origin = battlefield.position
	for child in get_children():
		if child is Presentation:
			for motion: AttackMotion in [child.normal_motion, child.critical_motion]:
				if not motion: continue
				if motion.move_id.is_empty() or _presenters.has(motion.move_id):
					push_error("招式编号为空或重复：" + motion.move_id)
					continue
				_presenters[motion.move_id] = child

func _moves_for(weapon: Dictionary) -> Dictionary:
	if weapon.is_empty(): return {}
	var defaults: Dictionary = Combat.FAMILIES.data[weapon.family]
	var overrides: Dictionary = weapon.get("move_overrides", {})
	var selected := {}
	for slot in ["normal", "critical"]:
		for moves: Dictionary in [overrides, defaults]:
			if not moves.has(slot): continue
			var id: String = moves[slot]
			if _presenters.has(id):
				selected[slot] = id
				break
			push_error("未注册的武器演出：" + id)
	return selected

static func text_for(attack: Dictionary) -> String:
	if not attack.hit: return "闪避"
	var damage := int(attack.damage)
	return "0" if damage == 0 else "−%d" % damage

func start(replay: Dictionary, player_id: String) -> void:
	_finish_attack()
	_shock_remaining = 0.0
	_shock_shift = Vector2.ZERO
	_apply_stage_shift()
	_unit_moves.clear()
	for unit_id: String in replay.opening:
		_unit_moves[unit_id] = _moves_for(Combat.weapon_by_id(Replay.weapon_id_for(replay, unit_id)))
	_attacks = replay.attacks
	_player_id = player_id
	match replay.outcome:
		"player_win": _loser = enemy
		"enemy_win": _loser = player
		_: _loser = null
	_index = 0
	_elapsed = 0.0
	_struck = false
	if _attacks.is_empty() and _loser != null:
		defeat.start(_loser)

func advance(delta: float) -> bool:
	pose_changed = floating.visible or defeat.is_playing()
	unused_time = 0.0
	var after_defeat := defeat.advance(delta)
	_shock_remaining = maxf(_shock_remaining - delta, -delta)
	_elapsed += delta
	while _index < _attacks.size():
		var attack: Dictionary = _attacks[_index]
		if not receiver: _prepare_attack(attack)
		var duration := _move.duration
		var contact := _move.contact_time
		if is_equal_approx(_elapsed, contact): _elapsed = contact
		if is_equal_approx(_elapsed, duration): _elapsed = duration
		var phase := _move.phase_at(_elapsed, attack.hit)
		camera.sample(phase)
		if presentation and _elapsed < duration:
			presentation.sample(phase)
			pose_changed = true
		if _elapsed < contact: break
		var age := _elapsed - contact
		if not _struck:
			pose_changed = true
			_begin_impact(attack, age)
			if _target == _loser and attack.hp_before > 0 and attack.hp_after == 0:
				defeat.start(_target)
				after_defeat = defeat.advance(age)
		if _elapsed < duration:
			_sample_feedback(attack, age)
			receiver.sample(attack, phase, age, _move)
			pose_changed = pose_changed or receiver.pose_changed
			break
		# A long frame may cross several attacks, including the final blow.
		_panel.set_gauge_hp(attack.hp_after)
		_finish_attack()
		_elapsed -= duration
		_index += 1
		_struck = false
	_sample_shock()
	if _index < _attacks.size() or defeat.is_playing() or _shock_remaining > 0.0: return true
	unused_time = minf(_elapsed, minf(after_defeat, -_shock_remaining))
	return false

func _prepare_attack(attack: Dictionary) -> void:
	var actor: Control = player if attack.attacker_id == _player_id else enemy
	var on_player: bool = attack.target_id == _player_id
	_target = player if on_player else enemy
	_panel = player_info if on_player else enemy_info
	var origin := to_local(actor.get_global_transform() * actor.pivot_offset)
	var destination := to_local(_target.get_global_transform() * _target.pivot_offset)
	var facing := -1.0 if destination.x < origin.x else 1.0
	var swing := Transform2D(Vector2(facing, 0.0), Vector2.DOWN, origin)
	var style: HitReaction.Style
	_move = default_critical if attack.critical else default_normal
	var move_id: String = _unit_moves[attack.attacker_id].get("critical" if attack.critical else "normal", "")
	presentation = _presenters.get(move_id)
	if presentation:
		var critical_variant := presentation.critical_motion != null and presentation.critical_motion.move_id == move_id
		_move = presentation.critical_motion if critical_variant else presentation.normal_motion
		style = presentation.critical_reaction if critical_variant else presentation.normal_reaction
		if _elapsed < _move.duration:
			presentation.begin(actor, swing, absf(destination.x - origin.x), critical_variant)
	assert(_move.contact_time + _move.hitstop < _move.duration, "An attack must leave time for recovery")
	camera.begin(_move.move_id, attack.critical, facing, _move)
	# Set the contact before a cut can cross the opponent.
	var contact := _move.contact_transform(destination, facing)
	_outward = signf(contact.determinant()) if is_zero_approx(contact.x.x) else signf(contact.x.x)
	_text_anchor = destination
	receiver = _target.get_node("HitReaction")
	receiver.prepare(style, global_transform * swing, global_transform * contact)

func _begin_impact(attack: Dictionary, age: float) -> void:
	_struck = true
	if attack.hit and attack.damage > 0 and attack.hp_before > attack.hp_after:
		var strength := 1.0 if attack.critical else NORMAL_SHOCK_SCALE
		_shock_duration = SHOCK_SECONDS * strength
		_shock_peak = SHOCK_PEAK * strength
		_shock_remaining = _shock_duration - age
		_shock_outward = _outward
	_panel.set_current_hp(attack.hp_after)
	label.text = text_for(attack)
	var color := Color("#fff4da")
	if int(attack.damage) == 0: color = Color("#eae1d1")
	elif attack.critical: color = Color("#ffcb58")
	label.add_theme_color_override("font_color", color)
	floating.show()

func _sample_feedback(attack: Dictionary, age: float) -> void:
	var heavy: bool = attack.critical and attack.damage > 0
	if age < TEXT_SECONDS:
		_throw_text(age, heavy, _outward, _text_anchor + Vector2(76.0 * _outward, -40.0))
	else:
		floating.hide()
	if attack.hp_before != attack.hp_after:
		_panel.set_gauge_hp(lerpf(attack.hp_before, attack.hp_after, smoothstep(0.0, HP_DRAIN_SECONDS, age)))

func _sample_shock() -> void:
	if is_zero_approx(_shock_remaining): _shock_remaining = 0.0
	if _shock_remaining <= 0.0:
		_shock_shift = Vector2.ZERO
		_apply_stage_shift()
		return
	var age := _shock_duration - _shock_remaining
	var progress := age / _shock_duration
	var amplitude := 1.0 - progress * progress
	var oscillation := cos(TAU * SHOCK_HZ * age)
	_shock_shift = _shock_peak * Vector2(_shock_outward, 1.0) * (amplitude * oscillation)
	_apply_stage_shift()

func _throw_text(age: float, heavy: bool, outward: float, center: Vector2) -> void:
	var hold := 0.06 if heavy else 0.0
	var flight := 0.44
	var progress := clampf((age - hold) / flight, 0.0, 1.0)
	var travel := 31.0
	var apex := 39.0
	var landing := 10.0 if heavy else 8.0
	var dx := bezier_interpolate(0.0, 0.16 * travel, travel, travel, progress)
	var dy := 4.0 * apex * progress * (1.0 - progress) + landing * progress
	floating.position = center + Vector2(outward * (dx - 6.0), -54.0 - dy)
	var contact := 1.0 - smoothstep(hold, hold + 0.07, age)
	var stroke := sin(PI * clampf((age - hold) / 0.18, 0.0, 1.0))
	var crest := 0.5 + landing / (8.0 * apex)
	var shrink := lerpf(1.0, 0.70, smoothstep(crest, 1.0, progress))
	var body := 1.26 if heavy else 1.10
	floating.scale = shrink * Vector2(body + (0.53 if heavy else 0.20) * contact - 0.09 * stroke,
			body - 0.20 * contact + (0.55 if heavy else 0.25) * stroke)
	floating.rotation_degrees = outward * lerpf(-10.0, 4.0, smoothstep(0.0, 0.85, progress))
	floating.modulate.a = 1.0 - smoothstep(TEXT_SECONDS - 0.09, TEXT_SECONDS, age)

func _apply_stage_shift() -> void:
	var shift := camera.offset + _shock_shift
	if shift == _world_shift: return
	battlefield.position = _stage_origin + shift
	_world_shift = shift
	pose_changed = true

func _finish_attack() -> void:
	camera.finish()
	_apply_stage_shift()
	if presentation:
		presentation.finish()
		presentation = null
	if receiver:
		receiver.finish()
		pose_changed = true
		receiver = null
	floating.hide()

func _exit_tree() -> void:
	# Removing playback must release airborne bodies as well as the stage offset.
	_finish_attack()
	_shock_remaining = 0.0
	_shock_shift = Vector2.ZERO
	_world_shift = Vector2.ZERO
	battlefield.position = _stage_origin
