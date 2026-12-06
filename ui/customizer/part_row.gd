@tool
extends HBoxContainer

signal step_requested(direction: int)
signal palette_requested

@export_enum("body","clothing","hair","eye","face") var part: String = "clothing":
	set(key):
		part = key
		if Engine.is_editor_hint() and is_node_ready(): _editor_preview()
@onready var swatch: Button = %Swatch

func _ready() -> void:
	if Engine.is_editor_hint():
		_editor_preview()
		return
	%Previous.pressed.connect(func(): step_requested.emit(-1))
	%Next.pressed.connect(func(): step_requested.emit(1))
	swatch.pressed.connect(func(): palette_requested.emit())

func present(label: String, style_name: String, color: Color, multiple: bool) -> void:
	%Caption.text = label
	%StyleName.text = style_name
	for arrow: Button in [%Previous, %Next]:
		arrow.disabled = not multiple
		arrow.modulate.a = 1.0 if multiple else 0.0
		arrow.mouse_filter = Control.MOUSE_FILTER_STOP if multiple else Control.MOUSE_FILTER_IGNORE
	%Ink.self_modulate = color
	swatch.tooltip_text = "调整%s颜色" % label

func _editor_preview() -> void:
	var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/appearance.json"))
	if cfg is Dictionary and cfg.has(part):
		var group: Dictionary = cfg[part]
		for style in group.styles:
			if style.id == group.default_id:
				present(group.label, style.name, Color.from_string(group.get("default_color",style.tone), Color.WHITE), group.styles.size()>1)
				break
