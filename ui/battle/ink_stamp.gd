extends Sprite2D

const InkAtlas = preload("res://ui/battle/ink_atlas.gd")

@export var atlas: InkAtlas:
	set(value):
		atlas = value
		texture = value.texture if value else null

var _stamp: Dictionary

## Each key holds a stamp index, its local transform, and opacity.
func sample(key: Variant, placement := Transform2D.IDENTITY) -> void:
	visible = atlas != null and key != null
	if not visible: return
	_stamp = atlas.stamps[int(key[0])]
	if not atlas.pages.is_empty(): texture = atlas.pages[int(_stamp.get("page", 0))]
	region_rect = _stamp.region
	transform = placement * key[1]
	self_modulate.a = key[2]

func window_contours() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	if not is_visible_in_tree(): return result
	var pose := get_viewport_transform() * global_transform
	pose.origin += Vector2(0.5, 0.5)
	for shape: PackedVector2Array in _stamp.contours:
		var outline := pose * shape
		if pose.determinant() < 0: outline.reverse()
		result.append(outline)
	return result
