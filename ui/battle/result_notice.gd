extends Control

@export_range(0.01, 2.0) var rise_seconds := 0.30
@export_range(0.01, 4.0) var hold_seconds := 1.00
@export_range(0.01, 2.0) var fall_seconds := 0.20
@export var victory_color := Color("#e69b30")
@export var defeat_color := Color("#c35848")
@export var draw_color := Color("#438fa6")
@onready var light: TextureRect = $Light
@onready var title: Label = $Light/Title

func duration() -> float:
	return rise_seconds + hold_seconds + fall_seconds

func present(outcome: String) -> void:
	var ink := draw_color
	match outcome:
		"player_win":
			title.text = "我方胜利"
			ink = victory_color
		"enemy_win":
			title.text = "我方败北"
			ink = defeat_color
		"draw":
			title.text = "平手"
	title.add_theme_color_override("font_color", ink.darkened(0.12))
	(light.material as ShaderMaterial).set_shader_parameter("ink", ink)
	set_elapsed(0.0)
	show()

# The light grows upward from the road. Its child title travels with the top edge.
func set_elapsed(elapsed: float) -> float:
	var hidden_fraction := 0.0
	if elapsed < rise_seconds:
		hidden_fraction = (1.0 - elapsed / rise_seconds) ** 2
	elif elapsed > rise_seconds + hold_seconds:
		hidden_fraction = clampf((elapsed - rise_seconds - hold_seconds) / fall_seconds, 0.0, 1.0) ** 2
	light.anchor_top = hidden_fraction
	return 1.0 - clampf((elapsed - rise_seconds - hold_seconds) / fall_seconds, 0.0, 1.0)
