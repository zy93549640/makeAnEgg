extends "res://ui/battle/weapon_presentation.gd"

const InkPose = preload("res://ui/battle/ink_pose.gd")
const MoonEchoes = preload("res://ui/battle/moon_echoes.gd")
const SwordClip = preload("res://ui/battle/iron_sword_clip.gd")
const CLIP: SwordClip = preload("res://assets/battle/iron_sword/iron_sword_001.res")
const MOON_CLIP: SwordClip = preload("res://assets/battle/iron_sword/iron_sword_002.res")
const BRAKE_TRAVEL := 251.0

const InkStamp = preload("res://ui/battle/ink_stamp.gd")
@onready var _normal_sprites := {"trail": $Trail, "slash": $Slash, "blade": $Blade}
@onready var _moon_sprites := {
	"trail": $Trail, "blade": $Blade, "lane": $Critical/LongTrail, "moon": $Critical/Moon,
	"filaments": $Critical/InkThreads, "glint": $Critical/SwordCharge,
	"pass": $Critical/PassThrough, "cut": $Critical/DiagonalCut,
	"echo0": $Critical/EchoBlades/First, "echo1": $Critical/EchoBlades/Second,
	"echo2": $Critical/EchoBlades/Third, "echo3": $Critical/EchoBlades/Fourth}
@onready var _echoes: MoonEchoes = $Critical/Echoes
var _sprites: Dictionary
var _clip: SwordClip
var critical := false
var _fighter: InkPose
var _spacing_delta := 0.0
var _tick := -1

func _ready() -> void:
	CLIP.prepare_meshes()
	MOON_CLIP.prepare_meshes()

func begin(actor: Control, swing: Transform2D, spacing: float, is_critical: bool) -> void:
	transform = swing
	_spacing_delta = spacing - SwordClip.REFERENCE_SPACING
	_fighter = actor.get_node("InkPose")
	critical = is_critical
	_clip = MOON_CLIP if critical else CLIP
	_sprites = _moon_sprites if critical else _normal_sprites
	$Trail.z_index = 0 if critical else 1
	$Critical.visible = critical
	var portrait: Texture2D
	if critical:
		portrait = _echoes.capture(actor.get_node("Avatar"), _clip)
	_fighter.bind(_clip, true, portrait)
	show()

func sample(phase: float) -> void:
	var cursor := _clip.frame_cursor(phase)
	var index := floori(cursor + 0.00001)
	if index == _tick: return
	_tick = index
	var frame: Dictionary = _clip.frames[index]
	var body: Array = _clip.frames[_clip.pose_frame(phase, index)].attacker
	# Keep the final reach fixed at the target if the configured starting distance changes.
	var adjustment := _spacing_delta * clampf(float(body[1]) / BRAKE_TRAVEL, 0.0, 1.0)
	_fighter.sample(body, global_transform.basis_xform(Vector2(body[1] + adjustment, body[2])))
	if critical:
		_echoes.sample(frame.echoes, adjustment)
		_fighter.z_index = 0 if cursor > 77 and cursor < 88 else 2
	var follow_actor := Transform2D(0.0, Vector2(adjustment, 0))
	var follow_target := Transform2D(0.0, Vector2(_spacing_delta, 0))
	for track: String in _sprites:
		var sprite: InkStamp = _sprites[track]
		sprite.sample(frame[track], follow_target if track == "slash" else follow_actor)

func finish() -> void:
	if not _fighter: return
	for sprite: Sprite2D in _sprites.values(): sprite.hide()
	$Critical.hide()
	_fighter.release()
	_fighter = null
	hide()
	_tick = -1

func window_contours(actor_outlines: Dictionary) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	if not is_visible_in_tree() or _tick < 0: return pieces
	for sprite: InkStamp in _sprites.values():
		pieces.append_array(sprite.window_contours())
	if critical and actor_outlines.has(_fighter.body):
		var layer := _fighter.body.get_child(0) as TextureRect
		pieces.append_array(_echoes.window_contours(actor_outlines[_fighter.body], layer.texture.get_size()))
	return pieces
