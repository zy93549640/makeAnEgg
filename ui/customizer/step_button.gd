@tool
extends Button

@export var forward := false:
	set(value):
		forward = value
		if is_node_ready():
			$Face.flip_h = forward

func _ready() -> void:
	$Face.flip_h = forward
