extends Node

## The Win32 mouse region also clips the drawn window. Update it in the same
## input callback as the texture change; never wait for a screenshot of the new hair.
const AvatarPreview = preload("res://ui/customizer/avatar.gd")
const Outline = preload("res://ui/components/alpha_outline.gd")
@export var portrait: Control
@export var naming_card: PanelContainer
@onready var avatar: AvatarPreview = portrait.get_node("Avatar")
@onready var shadow: TextureRect = portrait.get_node("Shadow")
@onready var panel: PanelContainer = get_node_or_null("%PartsPanel")

var _enabled := false
var _layout_pending := false
var _ui_path := PackedVector2Array()
var _panel_path := PackedVector2Array()
var _background: Image
var _source_bounds: Rect2i
var _source_size: Vector2i
var _outlines: Dictionary = {}

func _ready() -> void:
	_enabled = OS.get_name() == "Windows" and DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--wid")
	if not _enabled: return
	get_viewport().size_changed.connect(_layout_changed)
	var anchors: Array[Control] = [avatar, shadow]
	if panel: anchors.append_array([panel, %Randomize, %Confirm])
	if naming_card:
		anchors.append(naming_card)
		naming_card.visibility_changed.connect(_naming_visibility_changed)
	for control in anchors:
		control.item_rect_changed.connect(_layout_changed)
	_layout_changed()

func _exit_tree() -> void:
	if _enabled:
		get_window().mouse_passthrough_polygon = PackedVector2Array()

func _layout_changed() -> void:
	if _layout_pending: return
	_layout_pending = true
	_capture_layout.call_deferred()

func _panel_window_bounds(surface: PanelContainer) -> Rect2:
	var bounds := surface.get_global_rect()
	var skin := surface.get_theme_stylebox("panel") as StyleBoxTexture
	if skin:
		bounds = bounds.grow_individual(skin.get_expand_margin(SIDE_LEFT), skin.get_expand_margin(SIDE_TOP),
				skin.get_expand_margin(SIDE_RIGHT), skin.get_expand_margin(SIDE_BOTTOM))
	return surface.get_viewport_transform() * bounds

func _naming_visibility_changed() -> void:
	if not is_inside_tree() or not naming_card.is_inside_tree(): return
	if naming_card.is_visible_in_tree():
		# Narrow the native window immediately. The next draw refines the rounded corners.
		var bounds := _panel_window_bounds(naming_card)
		# Close the card contour before refresh_avatar() joins the portrait islands.
		_ui_path.clear()
		Outline.append_island(_ui_path, PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
				bounds.end, Vector2(bounds.position.x, bounds.end.y)]))
	else:
		_ui_path = _panel_path.duplicate()
	refresh_avatar()
	_layout_changed()

func _capture_layout() -> void:
	await RenderingServer.frame_post_draw
	_layout_pending = false
	if not is_inside_tree(): return
	var window := get_window()
	var frame := window.get_texture().get_image()
	if frame == null or frame.is_empty(): return
	var screen_scale := Vector2(frame.get_size()) / Vector2(window.size)
	var naming := naming_card != null and naming_card.is_visible_in_tree()
	var surface := naming_card if naming else panel
	var top := floori(_panel_window_bounds(surface).position.y * screen_scale.y) - 2
	top = clampi(top, 0, frame.get_height() - 1)
	var bounds := Rect2i(0, top, frame.get_width(), frame.get_height() - top)
	var ui := frame.get_region(bounds)
	var mask := BitMap.new()
	mask.create_from_image_alpha(ui, 0.005)
	_ui_path.clear()
	var to_window := Transform2D.IDENTITY.scaled(Vector2.ONE / screen_scale)
	to_window.origin = Vector2(bounds.position) / screen_scale
	for contour in mask.opaque_to_polygons(Rect2i(Vector2i.ZERO, ui.get_size()), 0.5):
		var island := to_window * contour
		Outline.append_island(_ui_path, island if naming else _fit_action_hit_area(island))
	if not naming:
		_panel_path = _ui_path.duplicate()
	_prepare_shadow()
	refresh_avatar()

func _fit_action_hit_area(contour: PackedVector2Array) -> PackedVector2Array:
	# The OS region also clips rendering. Reserve each button's stable height,
	# even when capturing a face partway through its vertical travel.
	for button: Button in [%Randomize, %Confirm]:
		var bounds: Rect2 = button.get_viewport_transform() * button.get_global_rect()
		if Geometry2D.is_point_in_polygon(bounds.get_center(), contour):
			var face: Panel = button.get_node("Face")
			var drawn: Rect2 = face.get_viewport_transform() * face.get_global_rect()
			for i in contour.size():
				var top_half := contour[i].y < drawn.get_center().y
				contour[i].y += bounds.position.y - drawn.position.y if top_half else bounds.end.y - drawn.end.y
			return contour
	return contour

func _prepare_shadow() -> void:
	var first: TextureRect = avatar.get_child(0)
	_source_size = Vector2i(first.texture.get_size())
	var pixel_scale := Vector2(_source_size) / avatar.size
	var local_shadow := avatar.get_global_transform().affine_inverse() * shadow.get_global_rect()
	var shadow_box := Rect2i(Vector2i((local_shadow.position * pixel_scale).floor()),
			Vector2i((local_shadow.size * pixel_scale).ceil()))
	_source_bounds = Rect2i(Vector2i.ZERO, _source_size).merge(shadow_box).grow(1)
	_background = Image.create_empty(_source_bounds.size.x, _source_bounds.size.y, false, Image.FORMAT_RGBA8)
	var wash := shadow.texture.get_image()
	wash.convert(Image.FORMAT_RGBA8)
	wash.resize(shadow_box.size.x, shadow_box.size.y, Image.INTERPOLATE_BILINEAR)
	_background.blit_rect(wash, Rect2i(Vector2i.ZERO, wash.get_size()), shadow_box.position - _source_bounds.position)
	_outlines.clear()

func refresh_avatar() -> void:
	if not _enabled or _background == null: return
	var ids := PackedStringArray()
	for layer: TextureRect in avatar.get_children():
		ids.append(layer.texture.resource_path)
	var key := "|".join(ids)
	if not _outlines.has(key):
		var image := _background.duplicate() as Image
		for layer: TextureRect in avatar.get_children():
			image.blend_rect(avatar.base_image(layer.texture), Rect2i(Vector2i.ZERO, _source_size), -_source_bounds.position)
		_outlines[key] = Outline.trace(image, 0.18, 0.55)
	var box: Rect2 = avatar.get_viewport_transform() * avatar.get_global_rect()
	var transform := Transform2D.IDENTITY.scaled(box.size / Vector2(_source_size))
	transform.origin = box.position + Vector2(_source_bounds.position) * transform.get_scale()
	var region := _ui_path.duplicate()
	for island: PackedVector2Array in _outlines[key]:
		Outline.append_island(region, transform * island)
	if region.size() >= 3 and region != get_window().mouse_passthrough_polygon:
		get_window().mouse_passthrough_polygon = region

