extends Resource
## Optional replacements for the target's normal recoil and contact effect.
const SwordClip = preload("res://ui/battle/iron_sword_clip.gd")
const InkAtlas = preload("res://ui/battle/ink_atlas.gd")
@export var clip: SwordClip
@export var use_defender_pose := true
@export var impact_atlas: InkAtlas
@export var impact_material: Material
@export var fleck_atlas: InkAtlas
@export var foreground_target := false
## Negative means follow the whole move; an authored shorter recoil releases independently.
@export var defender_end_age := -1.0
## Absolute impact layer; defaults to the existing foreground hit ink.
@export var impact_z_index := 3
