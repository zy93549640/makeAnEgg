extends VBoxContainer

signal reroll_requested

const DESCRIPTIONS: JSON = preload("res://data/attribute_descriptions.json")

@export var hint_bounds: Control

func _ready() -> void:
	if hint_bounds:
		$HoverHint.bounds = hint_bounds
	%Reroll.pressed.connect(func(): reroll_requested.emit())
	for row in %StatRows.get_children():
		$HoverHint.bind_to(row.get_node("Title"), DESCRIPTIONS.data[row.stat_id])

func present(unit: Dictionary, attributes: Array) -> void:
	for stat in attributes:
		for row in %StatRows.get_children():
			if row.stat_id == stat.id:
				row.present(stat.label, unit.initial[stat.id], unit.aptitudes[stat.id])
				break
