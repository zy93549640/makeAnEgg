extends Node2D
## A temporary mesh for each of this fighter's own dyed portrait layers.
const SwordClip = preload("res://ui/battle/iron_sword_clip.gd")
@onready var body: Control = $"../Avatar"
@onready var shadow: Control = $"../Shadow"

var _layers: Array[MeshInstance2D] = []
var _sources: Array[TextureRect] = []
var _rest: Vector2
var _shadow_rest: Vector2
var _shadow_scale: Vector2
var _shadow_alpha: float
var _clip: SwordClip
var part_clips: Dictionary = {}
var _pose := -1

func bind(clip: SwordClip, attacking: bool, portrait_texture: Texture2D = null, parts: Dictionary = {}) -> void:
	_clip = clip
	part_clips = parts
	_rest = body.position
	_shadow_rest = shadow.position
	_shadow_scale = shadow.scale
	_shadow_alpha = shadow.self_modulate.a
	if _layers.is_empty():
		for source: TextureRect in body.get_children():
			var layer := MeshInstance2D.new()
			add_child(layer)
			_layers.append(layer)
			_sources.append(source)
	for i in _sources.size():
		_layers[i].texture = _sources[i].texture
		_layers[i].material = _sources[i].material
		_layers[i].visible = portrait_texture == null or i == 0
		_sources[i].hide()
	if portrait_texture:
		_layers[0].texture = portrait_texture
		_layers[0].material = null
	z_index = 2 if attacking else 0
	show()

func sample(key: Array, displacement: Vector2) -> void:
	var portrait := get_parent() as Control
	var offset_local := portrait.get_global_transform().affine_inverse().basis_xform(displacement)
	var next_pose := int(key[0])
	body.position = _rest + offset_local
	transform = body.get_transform()
	if next_pose != _pose:
		for i in _layers.size():
			var selected: SwordClip = part_clips.get(str(_sources[i].name), _clip)
			_layers[i].mesh = selected.meshes[next_pose]
		_pose = next_pose
	shadow.position = _shadow_rest + Vector2(offset_local.x, 0)
	shadow.scale = _shadow_scale * Vector2(key[3], key[4])
	shadow.self_modulate.a = _shadow_alpha * float(key[5])
	if key.size() > 6: modulate.a = key[6]

func contour(source: PackedVector2Array, texture_size: Vector2, part := "") -> PackedVector2Array:
	var selected: SwordClip = part_clips.get(part, _clip)
	var result := PackedVector2Array()
	result.resize(source.size())
	for i in source.size():
		result[i] = selected.map_point(_pose, source[i] / texture_size)
	return result

func release() -> void:
	if not visible: return
	hide()
	for source in _sources: source.show()
	body.position = _rest
	shadow.position = _shadow_rest
	shadow.scale = _shadow_scale
	shadow.self_modulate.a = _shadow_alpha
	modulate.a = 1.0
	_pose = -1
	part_clips = {}
