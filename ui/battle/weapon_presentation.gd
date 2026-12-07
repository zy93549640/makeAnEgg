@abstract
extends Node2D
## Register either authored move by its stable ID under AttackPlayback.
const AttackMotion = preload("res://ui/battle/attack_motion.gd")
const HitStyle = preload("res://ui/battle/hit_reaction_style.gd")

@export var normal_motion: AttackMotion
@export var critical_motion: AttackMotion
@export var normal_reaction: HitStyle
@export var critical_reaction: HitStyle

## Called when a live avatar's transparent-window silhouettes are refreshed.
## Presentations without extra copies need no additional contour cache.
func prepare_actor_contours(_avatar: Control, _parts: Dictionary) -> void:
	pass

@abstract func begin(actor: Control, swing: Transform2D, spacing: float, critical_variant: bool) -> void
@abstract func sample(phase: float) -> void
@abstract func finish() -> void
@abstract func window_contours(actor_outlines: Dictionary) -> Array[PackedVector2Array]
