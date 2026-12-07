extends Resource
## A single ink sequence in local coordinates. Both moves can sample the same stamps.
@export var texture: Texture2D
## Optional pages for tightly packed longer sequences. Old single-sheet atlases remain valid.
@export var pages: Array[Texture2D]
@export var stamps: Array[Dictionary]
