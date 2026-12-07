extends "res://ui/battle/weapon_presentation.gd"
## Approved 008: cached body/clone meshes and ink stamps on the shared playback clock.
const InkPose = preload("res://ui/battle/ink_pose.gd")
const Clip = preload("res://ui/battle/iron_sword_clip.gd")
const CLIP: Clip = preload("res://assets/battle/wuying/wuying_body_001.res")
const PARTS := {
	"body":CLIP,
	"face":preload("res://assets/battle/wuying/wuying_face_001.res"),
	"eye":preload("res://assets/battle/wuying/wuying_eye_001.res"),
	"clothing":preload("res://assets/battle/wuying/wuying_clothing_001.res"),
	"hair":preload("res://assets/battle/wuying/wuying_hair_001.res")}
var _fighter: InkPose
var _spacing_ratio := 1.0
var _tick := -1
@onready var _stamps := {"back":$BackInk,"front":$FrontInk}
@onready var _clones := $Clones

func _ready() -> void:
	for clip: Clip in PARTS.values(): clip.prepare_meshes()

func prepare_actor_contours(avatar: Control, parts: Dictionary) -> void:
	_clones.prepare_actor_contours(avatar,parts)

func begin(actor: Control, swing: Transform2D, spacing: float, _critical_variant: bool) -> void:
	transform = swing
	_spacing_ratio = spacing/360.0
	_fighter = actor.get_node("InkPose")
	_fighter.bind(CLIP,true,null,PARTS)
	_fighter.z_index = 4
	_clones.bind(actor.get_node("Avatar"))
	_tick = -1
	show()

func sample(phase: float) -> void:
	var index := clampi(roundi(CLIP.frame_cursor(phase)),0,CLIP.frames.size()-1)
	if index == _tick: return
	_tick = index
	var frame: Dictionary = CLIP.frames[index]
	var pose: Array = CLIP.frames[CLIP.pose_frame(phase,index)].attacker
	_fighter.sample(pose,global_transform.basis_xform(Vector2(float(pose[1])*_spacing_ratio,pose[2])))
	var placement := Transform2D(Vector2(_spacing_ratio,0),Vector2.DOWN,Vector2.ZERO)
	for track: String in _stamps: _stamps[track].sample(frame[track],placement)
	_clones.sample(frame.clones,_spacing_ratio)

func finish() -> void:
	if _fighter:
		_fighter.release()
		_fighter = null
	for sprite: Sprite2D in _stamps.values(): sprite.hide()
	_clones.finish()
	_tick = -1
	hide()

func window_contours(actor_outlines: Dictionary) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	if not is_visible_in_tree() or _tick < 0: return pieces
	for sprite in _stamps.values(): pieces.append_array(sprite.window_contours())
	if _fighter and actor_outlines.has(_fighter.body):
		var layer: TextureRect = _fighter.body.get_child(0)
		pieces.append_array(_clones.window_contours(actor_outlines[_fighter.body],layer.texture.get_size()))
	return pieces
