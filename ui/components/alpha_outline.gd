extends RefCounted

static func trace(image: Image, tolerance: float, padding: float, alpha_threshold := 0.005) -> Array[PackedVector2Array]:
	var mask := BitMap.new()
	mask.create_from_image_alpha(image, alpha_threshold)
	var contours: Array[PackedVector2Array] = []
	for island in mask.opaque_to_polygons(Rect2i(Vector2i.ZERO, image.get_size()), tolerance):
		# Cover the partially transparent edge introduced by bilinear filtering.
		contours.append_array(Geometry2D.offset_polygon(island, padding, Geometry2D.JOIN_ROUND))
	return contours

static func append_island(path: PackedVector2Array, island: PackedVector2Array) -> void:
	if island.size() < 3: return
	path.append_array(island)
	path.append(island[0])
	# Retrace the bridge between islands so it encloses no pixels on Windows.
	path.append(path[0])
