extends Node

const Outline = preload("res://ui/components/alpha_outline.gd")
const AvatarPreview = preload("res://ui/customizer/avatar.gd")
const InkPose = preload("res://ui/battle/ink_pose.gd")
const AttackPlayback = preload("res://ui/battle/attack_playback.gd")
const WeaponPresentation = preload("res://ui/battle/weapon_presentation.gd")
@export var player: AvatarPreview
@export var enemy: AvatarPreview
@export var strip: Control
@export var battle_info: Control
@export var notice: Label
@export var amount: Label
@onready var playback: AttackPlayback = $"../Battlefield/AttackPlayback"
@export var light: Control
@export var blackout: ColorRect
var _enabled := false
var _contours := {}
var _part_contours := {}
var _occupied_bounds: Array[Rect2] = []
var _ground: Array[PackedVector2Array] = []
var _panels: Array[Node] = []
var _paper_contours: Array[PackedVector2Array] = []
var _notice_paths := {}
var _amount_paths := {}
var debug_card: Control

func prepare(found_text: String) -> bool:
	_enabled = OS.get_name() == "Windows" and DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--wid")
	if not _enabled: return false
	_contours[player] = _trace_actor(player)
	_panels = battle_info.find_children("*", "Panel", true, false)
	var skin := (_panels[0] as Panel).get_theme_stylebox("panel") as StyleBoxTexture
	_paper_contours = Outline.trace(skin.texture.get_image(), 0.25, 0.85, 0.035)
	_cache_text_paths(notice, [notice.text, found_text], _notice_paths)
	strip.resized.connect(_cache_ground)
	get_viewport().size_changed.connect(update_pose, CONNECT_DEFERRED)
	_cache_ground()
	return true

func refresh_enemy_contour() -> void:
	if _enabled: _contours[enemy] = _trace_actor(enemy)

func prepare_attack_text(attacks: Array) -> void:
	if not _enabled: return
	_amount_paths.clear()
	if attacks.is_empty(): return
	var messages: Array[String] = []
	for attack: Dictionary in attacks:
		var message := AttackPlayback.text_for(attack)
		if not messages.has(message): messages.append(message)
	_cache_text_paths(amount, messages, _amount_paths)

func _cache_text_paths(source: Label, messages: Array[String], cache: Dictionary) -> void:
	# Win32 clips drawing to the input region. Trace each distinct text once,
	# before it appears, then transform the cached contours during playback.
	var label_size := Vector2i(source.size.ceil())
	var capture := SubViewport.new()
	capture.size = Vector2i(label_size.x, label_size.y * messages.size())
	capture.transparent_bg = true
	capture.disable_3d = true
	capture.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(capture)
	for i in messages.size():
		var copy := source.duplicate() as Label
		capture.add_child(copy)
		copy.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		copy.position = Vector2(0, i * label_size.y)
		copy.size = label_size
		copy.text = messages[i]
		copy.show()
	await RenderingServer.frame_post_draw
	if not is_instance_valid(capture) or not capture.is_inside_tree(): return
	var image := capture.get_texture().get_image()
	for i in messages.size():
		var bounds := Rect2i(Vector2i(0, i * label_size.y), label_size)
		var mask := BitMap.new()
		mask.create_from_image_alpha(image.get_region(bounds), 0.005)
		# Expand on the bitmap so adjacent strokes merge. Overlapping vector
		# outlines would cancel each other in Win32's alternate-fill region.
		var local_bounds := Rect2i(Vector2i.ZERO, label_size)
		mask.grow_mask(2, local_bounds)
		cache[messages[i]] = mask.opaque_to_polygons(local_bounds, 0.25)
	capture.queue_free()
	update_pose()

func _trace_actor(avatar: AvatarPreview) -> Array[PackedVector2Array]:
	var layer: TextureRect = avatar.get_child(0)
	var bounds := Rect2i(Vector2i.ZERO, Vector2i(layer.texture.get_size()))
	var image := Image.create_empty(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
	var parts := {}
	for part: TextureRect in avatar.get_children():
		var source := avatar.base_image(part.texture)
		image.blend_rect(source, bounds, Vector2i.ZERO)
		# A half-size, deformed portrait needs a full native pixel of coverage after rounding.
		parts[str(part.name)] = Outline.trace(source, 0.25, 2.5, 0.035)
	_part_contours[avatar] = parts
	for effect in playback.get_children():
		if effect is WeaponPresentation: effect.prepare_actor_contours(avatar,parts)
	return Outline.trace(image, 0.25, 1.25, 0.035)

func _cache_ground() -> void:
	var size := Vector2i(strip.size.ceil())
	if size.x <= 0 or size.y <= 0: return
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for layer: TextureRect in strip.get_children():
		var tile := layer.texture.get_image()
		tile.convert(Image.FORMAT_RGBA8)
		var bounds := Rect2i(Vector2i.ZERO, tile.get_size())
		for x in range(0, size.x, bounds.size.x):
			image.blend_rect(tile, bounds, Vector2i(layer.position) + Vector2i(x, 0))
	# Ignore the almost transparent export speckles outside the painted
	# edges. Otherwise one grass tile produces dozens of tiny native regions.
	_ground = Outline.trace(image, 0.45, 0.9, 0.035)
	update_pose()

func update_pose() -> void:
	if not _enabled or _ground.is_empty(): return
	if blackout.is_visible_in_tree() and blackout.color.a > 0.0:
		var rect := _window_rect(blackout)
		if get_window().mouse_passthrough_polygon != rect:
			get_window().mouse_passthrough_polygon = rect
		return
	var ground_transform := strip.get_viewport_transform() * strip.get_global_transform()
	# Win32 truncates polygon vertices to whole window pixels.
	ground_transform.origin += Vector2(0.5, 0.5)
	var region := PackedVector2Array()
	var overlay := PackedVector2Array()
	if is_instance_valid(debug_card) and debug_card.is_visible_in_tree():
		overlay = _window_rect(debug_card)
		Outline.append_island(region, overlay)
	var band := PackedVector2Array()
	if light.is_visible_in_tree() and light.size.y > 0.0:
		band = _window_rect(light)
		_append_outside_band(region, band, overlay)
	var exposed: Array[PackedVector2Array] = []
	_occupied_bounds.clear()
	if battle_info.is_visible_in_tree():
		for panel: Panel in _panels:
			if panel.is_visible_in_tree():
				_append_panel(panel, exposed)
	var crossing := player.is_visible_in_tree() and enemy.is_visible_in_tree() and (
			(player.get_global_transform() * Rect2(Vector2.ZERO, player.size))
			.intersects(enemy.get_global_transform() * Rect2(Vector2.ZERO, enemy.size)))
	var effect := playback.presentation
	var has_effect := effect != null and effect.is_visible_in_tree()
	for actor: AvatarPreview in _contours:
		if not actor.is_visible_in_tree(): continue
		var layer: TextureRect = actor.get_child(0)
		var rig: InkPose = actor.get_node("../InkPose")
		var pose := actor.get_viewport_transform() * actor.get_global_transform()
		if not rig.visible: pose = pose.scaled_local(actor.size / layer.texture.get_size())
		pose.origin += Vector2(0.5, 0.5)
		if rig.visible and not rig.part_clips.is_empty():
			var silhouette: Array[PackedVector2Array] = []
			for part: String in _part_contours[actor]:
				for shape: PackedVector2Array in _part_contours[actor][part]:
					var polygon := pose * rig.contour(shape, layer.texture.get_size(), part)
					if pose.determinant() < 0: polygon.reverse()
					_merge_actor_shape(polygon, silhouette)
			for polygon in silhouette: _append_effect_shape(polygon, exposed)
			continue
		for shape: PackedVector2Array in _contours[actor]:
			var polygon := pose * (rig.contour(shape, layer.texture.get_size()) if rig.visible else shape)
			if pose.determinant() < 0:
				polygon.reverse()
			if (crossing or has_effect) and actor == enemy:
				_append_effect_shape(polygon, exposed)
			else:
				exposed.append(polygon)
	if has_effect:
		for shape in effect.window_contours(_contours): _append_effect_shape(shape, exposed)
	if playback.receiver:
		for shape in playback.receiver.window_contours(): _append_effect_shape(shape, exposed)
	if amount.is_visible_in_tree():
		var pose := amount.get_viewport_transform() * amount.get_global_transform()
		pose.origin += Vector2(0.5, 0.5)
		for shape: PackedVector2Array in _amount_paths.get(amount.text, []):
			_append_effect_shape(pose * shape, exposed)
	if notice.is_visible_in_tree() and _notice_paths.has(notice.text):
		var pose := notice.get_viewport_transform() * notice.get_global_transform()
		pose.origin += Vector2(0.5, 0.5)
		for shape: PackedVector2Array in _notice_paths[notice.text]:
			_append_effect_shape(pose * shape, exposed)
	# The shadow sits inside the opaque road. Remove ground overlap from the
	# actor before appending it: Windows uses an alternate-fill window region.
	for shape in _ground:
		var ground := ground_transform * shape
		var ground_bounds := _bounds(ground)
		_append_below_overlay(region, ground, band, overlay)
		var above: Array[PackedVector2Array] = []
		for piece in exposed:
			if _bounds(piece).intersects(ground_bounds):
				above.append_array(Geometry2D.clip_polygons(piece, ground))
			else:
				above.append(piece)
		exposed = above
	for piece in exposed:
		_append_below_overlay(region, piece, band, overlay)
	if region.size() >= 3 and region != get_window().mouse_passthrough_polygon:
		get_window().mouse_passthrough_polygon = region

func _window_rect(control: Control) -> PackedVector2Array:
	var extent := control.size
	var rect := PackedVector2Array([Vector2.ZERO, Vector2(extent.x, 0), extent, Vector2(0, extent.y)])
	return control.get_viewport_transform() * control.get_global_transform() * rect

func _append_below_overlay(region: PackedVector2Array, piece: PackedVector2Array, band: PackedVector2Array, overlay: PackedVector2Array) -> void:
	if overlay.is_empty():
		_append_outside_band(region, piece, band)
	else:
		for outside in Geometry2D.clip_polygons(piece, overlay):
			_append_outside_band(region, outside, band)

func _append_outside_band(region: PackedVector2Array, piece: PackedVector2Array, band: PackedVector2Array) -> void:
	if band.is_empty():
		Outline.append_island(region, piece)
	else:
		for outside in Geometry2D.clip_polygons(piece, band):
			Outline.append_island(region, outside)

func _merge_actor_shape(shape: PackedVector2Array, silhouette: Array[PackedVector2Array]) -> void:
	# Keep overlapping body parts as one island. Subtracting their overlap first
	# creates shared edges that can open pixel cracks when Win32 rounds vertices.
	var bounds := _bounds(shape)
	for index in range(silhouette.size() - 1, -1, -1):
		if not bounds.intersects(_bounds(silhouette[index])): continue
		var merged := Geometry2D.merge_polygons(shape, silhouette[index])
		# Preserve separate islands/holes for the existing overlap handling.
		if merged.size() != 1: continue
		shape = merged[0]
		bounds = _bounds(shape)
		silhouette.remove_at(index)
	silhouette.append(shape)

func _append_effect_shape(shape: PackedVector2Array, exposed: Array[PackedVector2Array]) -> void:
	# The damage outline and the spark can cross the target's hair. Win32's
	# alternate-fill rule would punch a hole wherever two solid islands overlap.
	var pieces: Array[PackedVector2Array] = [shape]
	var bounds := _bounds(shape)
	while _occupied_bounds.size() < exposed.size():
		_occupied_bounds.append(_bounds(exposed[_occupied_bounds.size()]))
	for index in exposed.size():
		if not bounds.intersects(_occupied_bounds[index]): continue
		var occupied := exposed[index]
		var outside: Array[PackedVector2Array] = []
		for piece in pieces:
			outside.append_array(Geometry2D.clip_polygons(piece, occupied))
		pieces = outside
		if pieces.is_empty(): return
	exposed.append_array(pieces)

static func _bounds(shape: PackedVector2Array) -> Rect2:
	if shape.is_empty(): return Rect2()
	var bounds := Rect2(shape[0],Vector2.ZERO)
	for point in shape: bounds = bounds.expand(point)
	return bounds

func _append_panel(panel: Panel, exposed: Array[PackedVector2Array]) -> void:
	# Stretch the original alpha contour at the same nine-patch cuts as the card.
	var skin := panel.get_theme_stylebox("panel") as StyleBoxTexture
	var source := skin.texture.get_size()
	var pose := panel.get_viewport_transform() * panel.get_global_transform()
	pose.origin += Vector2(0.5, 0.5)
	for shape in _paper_contours:
		var points := PackedVector2Array()
		for p in shape:
			var x := _patch_axis(p.x, source.x, panel.size.x, skin.texture_margin_left, skin.texture_margin_right)
			var y := _patch_axis(p.y, source.y, panel.size.y, skin.texture_margin_top, skin.texture_margin_bottom)
			points.append(pose * Vector2(x, y))
		exposed.append(points)

func _patch_axis(value: float, source: float, extent: float, first: float, last: float) -> float:
	if value <= first: return value
	if value >= source - last: return extent - (source - value)
	return remap(value, first, source - last, first, extent - last)

func _exit_tree() -> void:
	if _enabled:
		get_window().mouse_passthrough_polygon = PackedVector2Array()
