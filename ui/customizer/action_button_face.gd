@tool
extends Panel

## The parent owns the hit box, caption text and theme. Its visible face moves as one.
@onready var button := get_parent() as Button
@onready var caption: Label = $Caption

func _ready() -> void:
	button.draw.connect(_sync_face)
	_sync_face()

func _sync_face() -> void:
	var state := &"normal"
	if button.disabled:
		state = &"disabled"
	elif button.is_hovered():
		state = &"hover"
	var style := button.get_theme_stylebox(state)
	if style != get_theme_stylebox("panel"):
		add_theme_stylebox_override("panel", style)
	caption.text = button.text
	var font := button.get_theme_font("font")
	if caption.get_theme_font("font") != font:
		caption.add_theme_font_override("font", font)
	var font_size := button.get_theme_font_size("font_size")
	if caption.get_theme_font_size("font_size") != font_size:
		caption.add_theme_font_size_override("font_size", font_size)
	var color_name := "font_color" if state == &"normal" else "font_%s_color" % state
	var color := button.get_theme_color(color_name)
	if caption.get_theme_color("font_color") != color:
		caption.add_theme_color_override("font_color", color)
	queue_redraw()

func _draw() -> void:
	if is_instance_valid(button) and button.has_focus(true):
		draw_style_box(button.get_theme_stylebox("focus"), Rect2(Vector2.ZERO, size))
