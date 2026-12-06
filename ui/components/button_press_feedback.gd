class_name ButtonPressFeedback
extends Node

## Add beneath a BaseButton. Target a mouse-ignoring visual, leaving the hit box stationary.
@export var visual: Control
@export_range(0.0, 8.0, 0.25, "suffix:px") var travel := 2.5
@export_range(0.01, 0.5, 0.01, "suffix:s") var press_time := 0.05
@export_range(0.01, 0.5, 0.01, "suffix:s") var release_time := 0.08

var _rest_top: float
var _motion: Tween
var _held := false

func _ready() -> void:
	var button := get_parent() as BaseButton
	if not button or not visual:
		push_warning("ButtonPressFeedback requires a parent button and a visual.")
		return
	_rest_top = visual.offset_top
	button.button_down.connect(_press)
	button.button_up.connect(_release)
	button.visibility_changed.connect(_reset)
	get_window().focus_exited.connect(_reset)

func _set_offset(distance: float) -> void:
	# Translate relative to the anchors, including when the button is resized.
	visual.position.y += _rest_top + distance - visual.offset_top

func _slide_to(distance: float, seconds: float) -> void:
	if _motion:
		_motion.kill()
	_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_method(_set_offset, visual.offset_top - _rest_top, distance, seconds)

func _press() -> void:
	_held = true
	_set_offset(maxf(visual.offset_top - _rest_top, travel * 0.5))
	_slide_to(travel, press_time)

func _release() -> void:
	if not _held:
		return
	_held = false
	_slide_to(0.0, release_time)

func _reset() -> void:
	if _motion:
		_motion.kill()
	_held = false
	_set_offset(0.0)
