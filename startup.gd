extends Node

const PlayerSave = preload("res://data/player_save.gd")

func _ready() -> void:
	var record := PlayerSave.read()
	if PlayerSave.hero(record).is_empty():
		var creator = preload("res://main.tscn").instantiate()
		creator.saved_appearance = record
		add_child(creator)
	else:
		var battle = preload("res://ui/battle/battle.tscn").instantiate()
		battle.record = record
		add_child(battle)
