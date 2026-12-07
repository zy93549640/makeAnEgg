extends Node2D

const InkPose = preload("res://ui/battle/ink_pose.gd")
const Style = preload("res://ui/battle/hit_reaction_style.gd")
const AttackMotion = preload("res://ui/battle/attack_motion.gd")
const InkStamp = preload("res://ui/battle/ink_stamp.gd")
const LAUNCH_CONFIG: JSON = preload("res://data/hit_reaction.json")
@export var contact_ink: Node2D
@onready var actor: Control = get_parent()
@onready var _rig: InkPose = $"../InkPose"
@onready var impact: InkStamp = contact_ink.get_node("Impact")
@onready var flecks: InkStamp = contact_ink.get_node("Flecks")
@onready var spark: Node2D = contact_ink.get_node("CriticalSpark")

var _style: Style
var _rest_z: int
var pose_changed := false
var _launch_config := {}
var _owns_body := false
var _body_rest: Vector2
var _body_scale: Vector2
var _shadow_rest: Vector2
var _shadow_scale: Vector2
var _shadow_alpha: float
var _bound_pose := false
var _ink_turn := Transform2D.IDENTITY
var _tick := -1
var _strike_direction: Vector2
var _rest_impact_z := 3

func _ready() -> void:
	for error in configure_launch(LAUNCH_CONFIG.data):
		push_error("受击击飞配置：" + error)

func configure_launch(data: Variant) -> PackedStringArray:
	_launch_config = {}
	var errors := PackedStringArray()
	if not data is Dictionary: return PackedStringArray(["需要 JSON 对象"])
	for field in ["backward_px", "shadow_height_px", "shadow_min_scale", "shadow_min_alpha", "landing_fraction"]:
		if not _valid_number(data.get(field), 0.0, 1.0 if field in ["shadow_min_scale", "shadow_min_alpha", "landing_fraction"] else INF):
			errors.append("无效字段 " + field)
	for kind in ["normal", "critical"]:
		if not data.get(kind) is Dictionary:
			errors.append("缺少 " + kind)
			continue
		for field in ["height_px", "flight_seconds", "settle_seconds", "contact_squash", "landing_squash"]:
			if not _valid_number(data[kind].get(field), 0.0, 0.5 if field.ends_with("squash") else INF):
				errors.append("无效字段 " + kind + "." + field)
	if errors.is_empty(): _launch_config = data.duplicate(true)
	return errors

static func _valid_number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is float or value is int) and is_finite(value) and value > minimum and value <= maximum

func prepare(style: Style, swing: Transform2D, contact: Transform2D) -> void:
	_style = style if style and style.clip else null
	_rest_impact_z = impact.z_index
	_rest_z = actor.z_index
	_body_rest = _rig.body.position
	_body_scale = _rig.body.scale
	_shadow_rest = _rig.shadow.position
	_shadow_scale = _rig.shadow.scale
	_shadow_alpha = _rig.shadow.self_modulate.a
	global_transform = Transform2D(swing.x, swing.y, actor.get_global_transform() * actor.pivot_offset)
	# The world-space contact stays planted even if the target recoils or falls.
	contact_ink.global_transform = Transform2D(swing.x, swing.y, contact.origin)
	_strike_direction = contact_ink.global_transform.affine_inverse().basis_xform(contact.x)
	spark.rotation = _strike_direction.angle()
	if _style:
		# The atlas already includes the original cut angle. Rotate only by the change.
		var rotation_delta := spark.rotation - deg_to_rad(_style.clip.ink_angle_degrees)
		_ink_turn = Transform2D(0.0 if is_zero_approx(rotation_delta) else rotation_delta, Vector2.ZERO)
		impact.atlas = _style.impact_atlas
		impact.z_index = _style.impact_z_index
		impact.material = _style.impact_material
		flecks.atlas = _style.fleck_atlas
		if _style.foreground_target: actor.z_index = 1
		if _style.use_defender_pose: _style.clip.prepare_meshes()

func sample(attack: Dictionary, phase: float, age: float, move: AttackMotion) -> void:
	pose_changed = _owns_body or _bound_pose
	if not attack.hit: return
	var damaged: bool = attack.hp_before > attack.hp_after
	var heavy: bool = damaged and attack.critical
	var launch: bool = damaged and attack.damage > 0 and attack.hp_after > 0 and not _launch_config.is_empty()
	var end_age := move.duration - move.contact_time
	if _style and _style.defender_end_age >= 0.0:
		end_age = minf(end_age, _style.defender_end_age)
	elif not _style and launch:
		var profile: Dictionary = _launch_config["critical" if heavy else "normal"]
		end_age = minf(end_age, move.hitstop + profile.flight_seconds + profile.settle_seconds)
	var pose_active := age < end_age - 0.00001
	if not pose_active: _restore_body()
	if _style:
		var clip := _style.clip
		if not pose_active and _style.foreground_target: actor.z_index = _rest_z
		if not pose_active and _bound_pose:
			_rig.release()
			_bound_pose = false
		if _style.use_defender_pose and damaged and attack.hp_after > 0 and pose_active:
			if not _bound_pose:
				_rig.bind(clip, false)
				_bound_pose = true
			var index := floori(clip.frame_cursor(phase) + 0.00001)
			var key: Array = clip.frames[clip.pose_frame(phase, index)].defender
			# Keep authored compression, but let the common trajectory own translation.
			_rig.sample(key, Vector2.ZERO if launch else global_transform.basis_xform(Vector2(key[1], key[2])))
			pose_changed = true
		if _style.impact_atlas or _style.fleck_atlas:
			var progress := age / (move.duration - move.contact_time)
			var ink_tick := floori(lerpf(clip.contact_frame, clip.frames.size() - 1, progress) + 0.00001)
			if ink_tick != _tick:
				_tick = ink_tick
				var frame: Dictionary = clip.frames[clampi(ink_tick, 0, clip.frames.size() - 1)]
				impact.sample(frame.impact, _ink_turn)
				flecks.sample(frame.get("flecks"), _ink_turn)
	if launch and pose_active:
		_sample_launch(heavy, age, move.hitstop, end_age)
	if heavy and (not _style or not _style.impact_atlas):
		spark.visible = age < 0.10
		if spark.visible:
			var t := age / 0.10
			spark.scale = Vector2.ONE * (1.0 + 0.45 * t)
			spark.modulate.a = 1.0 - smoothstep(0.45, 1.0, t)

func _sample_launch(heavy: bool, age: float, hitstop: float, end_age: float) -> void:
	var profile: Dictionary = _launch_config["critical" if heavy else "normal"]
	var available := maxf(end_age - hitstop, 0.0)
	if is_zero_approx(available): return
	var timing_scale := minf(1.0, available / (profile.flight_seconds + profile.settle_seconds))
	var flight: float = profile.flight_seconds * timing_scale
	var settle := available - flight
	var t := maxf(age - hitstop, 0.0)
	var u := clampf(t / flight, 0.0, 1.0)
	var height: float = 4.0 * profile.height_px * u * (1.0 - u)
	var backward: float = _launch_config.backward_px * u
	var squash := 0.0
	if not _bound_pose:
		squash = profile.contact_squash * (1.0 - smoothstep(0.0, 0.25, u))
	if t >= flight:
		var recovery := clampf((t - flight) / settle, 0.0, 1.0)
		var landing: float = _launch_config.landing_fraction
		squash = profile.landing_squash * sin(PI * clampf(recovery / landing, 0.0, 1.0))
		backward *= 1.0 - smoothstep(landing * 0.5, 1.0, recovery)
	var displacement := global_transform.basis_xform(Vector2(backward, -height))
	var local_offset := actor.get_global_transform().affine_inverse().basis_xform(displacement)
	var stretch := Vector2(1.0 / (1.0 - squash), 1.0 - squash)
	var foot := Vector2(_rig.body.size.x * 0.5, _rig.body.size.y)
	_rig.body.scale = _body_scale * stretch
	# Scale around the feet even though the portrait uses a central pivot.
	_rig.body.position = _body_rest + local_offset + (Vector2.ONE - stretch) * _body_scale * (foot - _rig.body.pivot_offset)
	if _bound_pose: _rig.transform = _rig.body.get_transform()
	var airborne := clampf(height / float(_launch_config.shadow_height_px), 0.0, 1.0)
	_rig.shadow.position = _shadow_rest + Vector2(local_offset.x, 0.0)
	_rig.shadow.scale = _shadow_scale * lerpf(1.0, _launch_config.shadow_min_scale, airborne)
	_rig.shadow.self_modulate.a = _shadow_alpha * lerpf(1.0, _launch_config.shadow_min_alpha, airborne)
	_owns_body = true
	pose_changed = true

func _restore_body() -> void:
	if not _owns_body: return
	_rig.body.position = _body_rest
	_rig.body.scale = _body_scale
	_rig.shadow.position = _shadow_rest
	_rig.shadow.scale = _shadow_scale
	_rig.shadow.self_modulate.a = _shadow_alpha
	if _bound_pose: _rig.transform = _rig.body.get_transform()
	_owns_body = false
	pose_changed = true

func finish() -> void:
	_restore_body()
	if _bound_pose:
		_rig.release()
		_bound_pose = false
	actor.z_index = _rest_z
	impact.hide()
	impact.z_index = _rest_impact_z
	flecks.hide()
	spark.hide()
	_style = null
	_tick = -1

func window_contours() -> Array[PackedVector2Array]:
	var pieces := impact.window_contours()
	pieces.append_array(flecks.window_contours())
	if spark.is_visible_in_tree():
		for mark: Polygon2D in spark.get_children():
			var pose := mark.get_viewport_transform() * mark.global_transform
			pose.origin += Vector2(0.5, 0.5)
			var outline := pose * mark.polygon
			if pose.determinant() < 0: outline.reverse()
			pieces.append(outline)
	return pieces
