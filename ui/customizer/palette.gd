extends Panel

signal picked(color: Color)
@export var white_wash: GradientTexture2D
@export var black_wash: GradientTexture2D
@export var hue_ramp: GradientTexture2D
var hue := 0.0
var saturation := 0.0
var value := 1.0
var _drag: Control

func _ready() -> void:
	for area: Control in [%Square, %Hue]:
		area.gui_input.connect(_on_input.bind(area))
		area.draw.connect(_draw_area.bind(area))

func set_color(color: Color) -> void:
	hue = color.h
	saturation = color.s
	value = color.v
	_redraw()

func point_at(global_x: float, below: bool) -> void:
	%Pointer.position = Vector2(global_x - global_position.x, 1.0 if below else size.y - 1.0)
	%Pointer.scale.y = 1.0 if below else -1.0

func _redraw() -> void:
	%Square.queue_redraw()
	%Hue.queue_redraw()

func _draw_area(area: Control) -> void:
	if area == %Square:
		var r := Rect2(Vector2.ZERO, area.size)
		area.draw_rect(r, Color.from_hsv(hue, 1.0, 1.0))
		area.draw_texture_rect(white_wash, r, false)
		area.draw_texture_rect(black_wash, r, false)
		var pos := Vector2(saturation, 1.0 - value) * area.size
		area.draw_arc(pos, 8, 0, TAU, 30, Color(0.15,0.15,0.15), 4, true)
		area.draw_arc(pos, 8, 0, TAU, 30, Color.WHITE, 2, true)
	else:
		area.draw_texture_rect(hue_ramp, Rect2(Vector2.ZERO, area.size), false)
		var marker := Rect2(-2, clampf(hue * area.size.y-3, 0, area.size.y-6), area.size.x+4, 6)
		area.draw_rect(marker.grow(1), Color.DIM_GRAY, false, 2)
		area.draw_rect(marker, Color.WHITE, false, 2)

func _on_input(event: InputEvent, area: Control) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = area if event.pressed else null
	elif not (event is InputEventMouseMotion and _drag == area and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	if _drag == area:
		var at: Vector2 = (event.position / area.size).clamp(Vector2.ZERO, Vector2.ONE)
		if area == %Square:
			saturation = at.x
			value = 1.0 - at.y
		else:
			hue = at.y
		_redraw()
		picked.emit(Color.from_hsv(hue, saturation, value))
	area.accept_event()
