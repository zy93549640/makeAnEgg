extends Node2D

const InkPose = preload("res://ui/battle/ink_pose.gd")
const Style = preload("res://ui/battle/hit_reaction_style.gd")
const AttackMotion = preload("res://ui/battle/attack_motion.gd")
const InkStamp = preload("res://ui/battle/ink_stamp.gd")
@export var contact_ink: Node2D
@onready var actor: Control = get_parent()
@onready var _rig: InkPose = $"../InkPose"
@onready var impact: InkStamp = contact_ink.get_node("Impact")
@onready var flecks: InkStamp = contact_ink.get_node("Flecks")
@onready var spark: Node2D = contact_ink.get_node("CriticalSpark")

var _style: Style
var _rest_z: int
var _recoil := Vector2.ZERO
var _bound_pose := false
var _ink_turn := Transform2D.IDENTITY
var _tick := -1
var _strike_direction: Vector2

func prepare(style: Style, swing: Transform2D, contact: Transform2D) -> void:
	_style = style if style and style.clip else null
	_rest_z = actor.z_index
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
		impact.material = _style.impact_material
		flecks.atlas = _style.fleck_atlas
		if _style.foreground_target: actor.z_index = 1
		if _style.use_defender_pose: _style.clip.prepare_meshes()

func sample(attack: Dictionary, phase: float, age: float, move: AttackMotion) -> void:
	if not attack.hit: return
	var damaged: bool = attack.hp_before > attack.hp_after
	var heavy: bool = damaged and attack.critical
	if _style:
		var clip := _style.clip
		if _style.use_defender_pose and damaged and attack.hp_after > 0:
			if not _bound_pose:
				_rig.bind(clip, false)
				_bound_pose = true
			var index := floori(clip.frame_cursor(phase) + 0.00001)
			var key: Array = clip.frames[clip.pose_frame(phase, index)].defender
			_rig.sample(key, global_transform.basis_xform(Vector2(key[1], key[2])))
		if _style.impact_atlas or _style.fleck_atlas:
			var progress := age / (move.duration - move.contact_time)
			var ink_tick := floori(lerpf(clip.contact_frame, clip.frames.size() - 1, progress) + 0.00001)
			if ink_tick != _tick:
				_tick = ink_tick
				var frame: Dictionary = clip.frames[ink_tick]
				impact.sample(frame.impact, _ink_turn)
				flecks.sample(frame.get("flecks"), _ink_turn)
	if damaged and attack.hp_after > 0 and (not _style or not _style.use_defender_pose):
		var recoil_age := maxf(age - move.hitstop, 0.0)
		var recoil := 3.5 * (1.0 - smoothstep(0.0, 0.10, recoil_age))
		if heavy:
			recoil = 16.0 * (1.0 - smoothstep(0.04, 0.18, recoil_age)) - 3.0 * (1.0 - smoothstep(0.18, 0.26, recoil_age))
		var parent_space := actor.get_parent() as CanvasItem
		var direction := contact_ink.global_transform.basis_xform(_strike_direction)
		_set_recoil(parent_space.get_global_transform().affine_inverse().basis_xform(direction * recoil))
	if heavy and (not _style or not _style.impact_atlas):
		spark.visible = age < 0.10
		if spark.visible:
			var t := age / 0.10
			spark.scale = Vector2.ONE * (1.0 + 0.45 * t)
			spark.modulate.a = 1.0 - smoothstep(0.45, 1.0, t)

func _set_recoil(offset: Vector2) -> void:
	if offset != _recoil:
		actor.position += offset - _recoil
		_recoil = offset

func finish() -> void:
	if _bound_pose:
		_rig.release()
		_bound_pose = false
	actor.z_index = _rest_z
	_set_recoil(Vector2.ZERO)
	impact.hide()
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
