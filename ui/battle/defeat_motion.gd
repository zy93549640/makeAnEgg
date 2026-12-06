extends Node

@export_range(0.01, 2.0) var rise_seconds := 0.60
@export_range(0.01, 2.0) var fall_seconds := 0.25
@export_range(0.01, 2.0) var shrink_seconds := 0.20
@export var height_in_bodies := 1.0
@export var spin_degrees := 900.0

var _portrait: Control
var _body: Control
var _shadow: TextureRect
var _rest: Vector2
var _age := 0.0

func start(portrait: Control) -> void:
	_portrait = portrait
	_body = portrait.get_node("Avatar")
	_shadow = portrait.get_node("Shadow")
	_rest = _body.position
	_age = 0.0
	_body.pivot_offset = _body.size * 0.5
	_shadow.pivot_offset = _shadow.size * 0.5

func is_playing() -> bool:
	return _portrait != null

func advance(delta: float) -> float:
	if not is_playing(): return delta
	_age += delta
	var duration := rise_seconds + fall_seconds + shrink_seconds
	if _age >= duration:
		_portrait.hide()
		_portrait = null
		return _age - duration
	var ascent := clampf(_age / rise_seconds, 0.0, 1.0)
	var descent := clampf((_age - rise_seconds) / fall_seconds, 0.0, 1.0)
	var lift := height_in_bodies * (1.0 - (1.0 - ascent) ** 2 - descent ** 2)
	var remaining := 1.0 - clampf((_age - rise_seconds - fall_seconds) / shrink_seconds, 0.0, 1.0)
	# Spin around the body in flight, then shrink into the contact point on the ground.
	_body.position = _rest + Vector2.DOWN * _body.size.y * (0.5 * (1.0 - remaining) - lift)
	_body.rotation_degrees = signf(_portrait.get_transform().determinant()) * spin_degrees * ascent
	_body.scale = Vector2.ONE * remaining
	var height := clampf(lift, 0.0, 1.0)
	_shadow.scale = Vector2.ONE * remaining * (1.0 + 0.2 * height)
	_shadow.self_modulate.a = remaining * lerpf(1.0, 0.2, height)
	return 0.0
