extends Node2D
## Six editable ink doubles, reusing the current actor's five textures.
const Clip = preload("res://ui/battle/iron_sword_clip.gd")
const PARTS := {
	"body":preload("res://assets/battle/wuying/wuying_clone_body_001.res"),
	"face":preload("res://assets/battle/wuying/wuying_clone_face_001.res"),
	"eye":preload("res://assets/battle/wuying/wuying_clone_eye_001.res"),
	"clothing":preload("res://assets/battle/wuying/wuying_clone_clothing_001.res"),
	"hair":preload("res://assets/battle/wuying/wuying_clone_hair_001.res")}
var _keys: Array = []
var _actor_id := 0
var _outline_parts := {}
var _outline_poses := {}
@onready var _groups := get_children()

func _ready() -> void:
	for clip: Clip in PARTS.values(): clip.prepare_meshes()

func bind(avatar: Control) -> void:
	_actor_id = avatar.get_instance_id()
	for group: Node2D in _groups:
		for layer: MeshInstance2D in group.get_children():
			layer.texture = avatar.get_node(NodePath(layer.name)).texture

func prepare_actor_contours(avatar: Control, parts: Dictionary) -> void:
	var id := avatar.get_instance_id()
	_outline_parts[id] = parts
	_outline_poses[id] = {}

func sample(keys: Array, spacing_ratio: float) -> void:
	_keys = keys
	for i in _groups.size():
		var group: Node2D = _groups[i]
		var key: Variant = keys[i]
		group.visible = key != null
		if not group.visible: continue
		group.transform = key.transform
		group.position.x *= spacing_ratio
		group.z_index = key.z
		group.modulate.a = key.alpha
		for layer: MeshInstance2D in group.get_children():
			layer.mesh = PARTS[str(layer.name)].meshes[int(key.pose)]
			layer.material.set_shader_parameter("dissolve",key.dissolve)

func finish() -> void:
	for group: Node2D in _groups: group.hide()
	# Frames belong to the shared, read-only clip. Never clear its key array.
	_keys = []

func window_contours(outlines: Array, texture_size: Vector2) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	for i in _groups.size():
		var group: Node2D = _groups[i]
		if not group.is_visible_in_tree() or group.modulate.a < 0.005 or _keys.is_empty(): continue
		var pose := group.get_viewport_transform()*group.global_transform
		pose.origin += Vector2(0.5,0.5)
		var frame := int(_keys[i].pose)
		if not _outline_poses.has(_actor_id): _outline_poses[_actor_id] = {}
		var cache: Dictionary = _outline_poses[_actor_id]
		if not cache.has(frame):
			var local: Array[PackedVector2Array] = []
			for part: String in PARTS:
				var clip: Clip = PARTS[part]
				var source: Array = _outline_parts.get(_actor_id,{}).get(part,outlines)
				for outline: PackedVector2Array in source:
					var polygon := PackedVector2Array()
					for p in outline: polygon.append(clip.map_point(frame,p/texture_size))
					local.append(polygon)
			cache[frame] = local
		for outline: PackedVector2Array in cache[frame]:
			var polygon := pose*outline
			if pose.determinant() < 0: polygon.reverse()
			pieces.append(polygon)
	return pieces
