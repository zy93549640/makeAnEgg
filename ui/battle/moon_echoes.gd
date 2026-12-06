extends Node2D

const SwordClip = preload("res://ui/battle/iron_sword_clip.gd")
@onready var portrait: SubViewport = $Portrait
@onready var echoes: Array[MeshInstance2D] = [$First, $Second, $Third, $Fourth]

var _pose_keys: Array = []
var _clip: SwordClip

func capture(avatar: Control, clip: SwordClip) -> Texture2D:
	_clip = clip
	portrait.size = Vector2i(avatar.size)
	for source: TextureRect in avatar.get_children():
		var copy := portrait.get_node_or_null(NodePath(source.name)) as TextureRect
		if not copy:
			copy = TextureRect.new()
			copy.name = source.name
			copy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.add_child(copy)
		copy.size = avatar.size
		copy.texture = source.texture
		copy.material = source.material
	portrait.render_target_update_mode = SubViewport.UPDATE_ONCE
	for echo in echoes: echo.texture = portrait.get_texture()
	return portrait.get_texture()

func sample(keys: Array, adjustment: float) -> void:
	_pose_keys = keys
	for i in echoes.size():
		var echo := echoes[i]
		var key: Variant = keys[i]
		echo.visible = key != null
		if echo.visible:
			echo.mesh = _clip.meshes[int(key[0])]
			echo.position = Vector2(key[1] + adjustment, key[2])
			echo.self_modulate.a = key[3]

func window_contours(outline: Array, texture_size: Vector2) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	for i in echoes.size():
		var echo := echoes[i]
		if not echo.is_visible_in_tree(): continue
		var pose := echo.get_viewport_transform() * echo.global_transform
		pose.origin += Vector2(0.5, 0.5)
		for path: PackedVector2Array in outline:
			var polygon := PackedVector2Array()
			for pt in path:
				polygon.append(pose * _clip.map_point(int(_pose_keys[i][0]), pt / texture_size))
			# One of the four authored poses also faces inward across the moon.
			if Geometry2D.is_polygon_clockwise(polygon) != Geometry2D.is_polygon_clockwise(path):
				polygon.reverse()
			pieces.append(polygon)
	return pieces
