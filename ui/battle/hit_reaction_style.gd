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
