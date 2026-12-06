extends Panel

## One hint per page. Bind controls to their text once; bounds optionally
## confines the hint to the visible panel of a transparent desktop window.
@export var bounds: Control
## Total width including padding, in the project's 720-wide logical viewport.
@export_range(100, 800) var max_width := 306
@export_range(0, 32) var gap := 8

var active: Control
@onready var caption: Label = $Caption

func _ready() -> void:
	get_window().focus_exited.connect(_dismiss)
	get_viewport().size_changed.connect(_dismiss)

func bind_to(target: Control, description: String) -> void:
	if description.is_empty(): return
	if target.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		target.mouse_filter = Control.MOUSE_FILTER_PASS
	target.mouse_entered.connect(_show_for.bind(target, description))
	target.mouse_exited.connect(_leave.bind(target))
	target.hidden.connect(_leave.bind(target))
	target.tree_exiting.connect(_leave.bind(target))

func _show_for(target: Control, description: String) -> void:
	var area := bounds.get_global_rect() if bounds else get_viewport_rect()
	var panel_style := get_theme_stylebox("panel")
	var padding := panel_style.get_minimum_size()
	var font := caption.get_theme_font("font")
	var font_size := caption.get_theme_font_size("font_size")
	var natural_width := ceilf(font.get_multiline_string_size(description, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var available := maxf(1.0, minf(max_width, area.size.x) - padding.x)
	var text_width := minf(natural_width, available)
	caption.position = panel_style.get_offset()
	caption.size = Vector2(text_width, 0)
	caption.text = description
	caption.size.y = caption.get_minimum_size().y
	size = Vector2(text_width, caption.size.y) + padding
	var anchor := _anchor_rect(target)
	var point := Vector2(anchor.get_center().x - size.x * 0.5, anchor.end.y + gap)
	if point.y + size.y > area.end.y:
		point.y = anchor.position.y - gap - size.y
	global_position = point.clamp(area.position, (area.end - size).max(area.position)).round()
	active = target
	show()

func _anchor_rect(target: Control) -> Rect2:
	if target is Label:
		var text_rect := Rect2()
		for index in target.text.length():
			var glyph: Rect2 = target.get_character_bounds(index)
			if glyph.has_area():
				text_rect = text_rect.merge(glyph) if text_rect.has_area() else glyph
		if text_rect.has_area():
			return target.get_global_transform() * text_rect
	return target.get_global_rect()

func _leave(target: Control) -> void:
	if active == target:
		_dismiss()

func _dismiss() -> void:
	active = null
	hide()
