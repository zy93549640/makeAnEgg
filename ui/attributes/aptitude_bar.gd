@tool
extends Control

const CELLS := 20
@export var ink := Color("#557865")
@export var gold := Color("#cd9935")
@export var empty := Color("#e0d6c1")
@export var points: int = 0:
	set(value):
		if points != value:
			points = value
			queue_redraw()

func _draw() -> void:
	var gap := 4.0
	var width := (size.x - gap * (CELLS - 1)) / CELLS
	if width <= 0: return
	var y := floorf((size.y - 10) / 2)
	for i in CELLS:
		var x := i * (width + gap)
		var color := empty
		if points >= 100 + 5 * (i + 1):
			color = gold
		elif points >= 5 * (i + 1):
			color = ink
		if color != empty and i % 3 == 2:
			color = color.darkened(0.07)
		var corners := PackedVector2Array([
			Vector2(x + width * 0.08, y + 2), Vector2(x + width * 0.96, y),
			Vector2(x + width, y + 3), Vector2(x + width * 0.88, y + 8),
			Vector2(x + width * 0.03, y + 10), Vector2(x, y + 7)])
		draw_colored_polygon(corners, color)
		corners.append(corners[0])
		draw_polyline(corners, color, 0.65, true)
