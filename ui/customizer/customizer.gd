extends Control

const PlayerSave = preload("res://data/player_save.gd")
const Generator = preload("res://data/unit_generator.gd")
const BATTLE := "res://ui/battle/battle.tscn"
var saved_appearance: Dictionary
var draft: Dictionary
var generation_rng := RandomNumberGenerator.new()
var saving := false
const CONFIG: JSON = preload("res://data/appearance.json")

var catalog: Dictionary
var choices: Dictionary
var rows: Dictionary
var active_part: StringName = &""
@onready var avatar = $Content/Portrait/Avatar
@onready var picker = %Palette

func _ready() -> void:
	var data = CONFIG.data
	if not data is Dictionary or not _valid_catalog(data):
		push_error("无效的造型配置：" + CONFIG.resource_path)
		%Confirm.text = "配置读取失败"
		%Content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		return
	catalog = data
	for row in %Rows.get_children():
		if row.has_signal("step_requested"):
			rows[row.part] = row
			row.step_requested.connect(_step.bind(row.part))
			row.palette_requested.connect(_toggle_palette.bind(row.part))
	choices = PlayerSave.appearance(saved_appearance)
	for part in rows:
		_refresh(part)
	%Randomize.pressed.connect(_left_action)
	%Confirm.pressed.connect(_right_action)
	%Attributes.reroll_requested.connect(_roll)
	%NameDialog.cancelled.connect(_close_name)
	%NameDialog.submitted.connect(_finish)
	generation_rng.randomize()
	picker.picked.connect(_set_color)
	get_viewport().size_changed.connect(_close_palette)
	get_window().focus_exited.connect(_close_palette)
	DesktopWindow.enable_window_drag(%PartsPanel)
	avatar.warm_catalog(catalog)

func _valid_catalog(data: Dictionary) -> bool:
	for part in [&"body", &"clothing", &"hair", &"eye", &"face"]:
		var group = data.get(part)
		if not group is Dictionary or not group.get("styles") is Array or group.styles.is_empty():
			return false
		if not group.has_all(["label","default_id"]):
			return false
		if group.has("fixed_random_color") and (not group.fixed_random_color is String or not Color.html_is_valid(group.fixed_random_color)):
			return false
		var seen := {}
		for style in group.styles:
			if not style is Dictionary or not style.has_all(["id","name","tone","texture"]):
				return false
			if seen.has(style.id) or not Color.html_is_valid(str(style.tone)):
				return false
			seen[style.id] = true
			for field in ["texture","mask","gray"]:
				if style.has(field) and not ResourceLoader.exists(style[field]):
					return false
		if not seen.has(group.default_id):
			return false
	return true

func _style(part: StringName) -> Dictionary:
	return PlayerSave.find_style(part, choices[part].id)

func _tone(part: StringName) -> Color:
	return PlayerSave.tone(choices[part], _style(part))

func _refresh(part: StringName) -> void:
	var style := _style(part)
	var tint := _tone(part)
	rows[part].present(catalog[part].label, style.name, tint, catalog[part].styles.size() > 1)
	avatar.show_part(part, style, tint)

func _step(direction: int, part: StringName) -> void:
	_close_palette()
	var styles: Array = catalog[part].styles
	var current := styles.find(_style(part))
	choices[part].id = styles[posmod(current + direction, styles.size())].id
	_refresh(part)
	%DesktopHitRegion.refresh_avatar()

func _toggle_palette(part: StringName) -> void:
	if picker.visible and active_part == part:
		_close_palette()
		return
	active_part = part
	var swatch: Button = rows[part].swatch
	var panel: Rect2 = %PartsPanel.get_global_rect()
	var anchor := swatch.get_global_rect()
	var y := anchor.end.y + 8.0
	var below: bool = y + picker.size.y <= panel.end.y
	if not below:
		y = anchor.position.y - picker.size.y - 8.0
	picker.global_position = Vector2(panel.end.x - picker.size.x - 8.0, y).round()
	picker.point_at(anchor.get_center().x, below)
	picker.set_color(_tone(part))
	picker.show()

func _set_color(tint: Color) -> void:
	if active_part == &"": return
	choices[active_part].color = tint.to_html(false)
	_refresh(active_part)

func _close_palette() -> void:
	if not picker.visible: return
	picker.hide()
	active_part = &""

func _input(event: InputEvent) -> void:
	if not is_node_ready() or not picker.visible: return
	if event.is_action_pressed("ui_cancel"):
		_close_palette()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var pos := get_global_mouse_position()
		if not picker.get_global_rect().has_point(pos) and not rows[active_part].swatch.get_global_rect().has_point(pos):
			_close_palette()

func _randomize() -> void:
	_close_palette()
	choices = PlayerSave.random_appearance(RandomNumberGenerator.new())
	for part in rows:
		_refresh(part)
	%DesktopHitRegion.refresh_avatar()

func _left_action() -> void:
	if %NameDialog.visible: return
	if %Attributes.visible:
		_show_attributes(false)
	else:
		_randomize()

func _right_action() -> void:
	if %NameDialog.visible: return
	_close_palette()
	if %Attributes.visible:
		var panel_rect: Rect2 = %PartsPanel.get_global_rect()
		%PartsPanel.hide()
		%ActionInset.hide()
		%NameDialog.open_at(panel_rect)
	else:
		if draft.is_empty(): _roll()
		_show_attributes(true)

func _show_attributes(open: bool) -> void:
	%Rows.visible = not open
	%Attributes.visible = open
	%Randomize.text = "上一步" if open else "随机一下"
	%Confirm.text = "捏好了" if open else "下一步"

func _roll() -> void:
	draft = Generator.generate(generation_rng.randi())
	%Attributes.present(draft, Generator.RULES.data.attributes)

func _close_name() -> void:
	%PartsPanel.show()
	%ActionInset.show()
	%NameDialog.hide()
	%Confirm.grab_focus()

func _finish(unit_name: String) -> void:
	if saving: return
	saving = true
	var error := PlayerSave.create_hero(unit_name, choices, draft)
	if error == OK:
		error = get_tree().change_scene_to_file(BATTLE)
	if error != OK:
		saving = false
		%NameDialog.show_failure()
