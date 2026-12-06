@tool
extends HBoxContainer

@export var stat_id: StringName
@export var last := false

func _ready() -> void:
	if Engine.is_editor_hint():
		var config: JSON = preload("res://data/unit_rules.json")
		for stat in config.data.attributes:
			if stat.id == stat_id:
				present(stat.label, stat.initial[0], stat.aptitude[0])
				break

func present(label: String, initial: int, aptitude: int) -> void:
	$Title.text = label
	$Initial.text = str(initial)
	$Bar.points = aptitude

func _draw() -> void:
	if not last:
		draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), Color("#ded3beaa"), 1)
