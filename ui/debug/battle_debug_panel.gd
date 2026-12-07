extends Control

signal submitted(base: Dictionary, weapon_id: String)

const DebugSession = preload("res://data/local_battle_debug.gd")
const RULES: JSON = preload("res://data/unit_rules.json")
var _inputs: Dictionary = {}
var _weapon_ids: Array[String] = []
var _weapon_index := 0
var _loading := false
@onready var card: PanelContainer = %Card

func _ready() -> void:
	if not DebugSession.available():
		hide()
		queue_free()
		return
	var error := DebugSession.settings_error()
	if not error.is_empty():
		%Status.text = error
		%Apply.disabled = true
		%Close.pressed.connect(close)
		return
	_weapon_ids = DebugSession.weapon_ids()
	for stat: Dictionary in RULES.data.attributes:
		var row := %Stats.get_node(NodePath(stat.id))
		row.get_node("Title").text = stat.label
		var field: LineEdit = row.get_node("Value")
		field.max_length = str(DebugSession.maximum()).length() + 1
		_inputs[stat.id] = field
		field.text_changed.connect(_edited.unbind(1))
	%PreviousWeapon.pressed.connect(_step_weapon.bind(-1))
	%NextWeapon.pressed.connect(_step_weapon.bind(1))
	%PreviousWeapon.disabled = _weapon_ids.size() < 2
	%NextWeapon.disabled = _weapon_ids.size() < 2
	if _weapon_ids.size() < 2:
		%PreviousWeapon.modulate.a = 0.4
		%NextWeapon.modulate.a = 0.4
	%Close.pressed.connect(close)
	%Apply.pressed.connect(_submit)
	%Limits.text = "气血 %d～%d，其余 %d～%d（整数）" % [DebugSession.minimum("hp"), DebugSession.maximum(), int(DebugSession.SETTINGS.data.minimum), DebugSession.maximum()]

func open(player_name: String, values: Dictionary, queued: bool, active: bool) -> void:
	_loading = true
	%Subtitle.text = "我方 · " + player_name
	for id: String in _inputs:
		_inputs[id].text = str(int(values.base.get(id, 0)))
	_weapon_index = _weapon_ids.find(values.weapon_id)
	_show_weapon()
	%Status.text = "已确认，将在下场战斗生效" if queued else ("本地调试中，可继续修改下一场参数" if active else "修改后点击「确认修改」")
	_loading = false
	show()
	# Avoid a blinking caret until the user chooses an input.
	%Close.grab_focus()

func close() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused and is_ancestor_of(focused): focused.release_focus()
	hide()

func _edited() -> void:
	if not _loading: %Status.text = "尚未确认，关闭面板将放弃本次编辑"

func _step_weapon(direction: int) -> void:
	if _weapon_ids.is_empty(): return
	_weapon_index = posmod(_weapon_index + direction, _weapon_ids.size())
	_show_weapon()
	_edited()

func _show_weapon() -> void:
	if _weapon_index < 0 or _weapon_index >= _weapon_ids.size():
		%WeaponName.text = "请选择武器"
		return
	var id := _weapon_ids[_weapon_index]
	%WeaponName.text = "%s  ·  %d / %d" % [DebugSession.Combat.weapon_by_id(id).name, _weapon_index + 1, _weapon_ids.size()]

func _submit() -> void:
	if not visible or not DebugSession.available(): return
	var base := {}
	for stat: Dictionary in RULES.data.attributes:
		var field: LineEdit = _inputs[stat.id]
		var value := field.text.strip_edges()
		if not value.is_valid_int():
			%Status.text = "%s请输入整数" % stat.label
			field.grab_focus()
			return
		base[stat.id] = value.to_int()
	var weapon_id := _weapon_ids[_weapon_index] if _weapon_index >= 0 and _weapon_index < _weapon_ids.size() else ""
	var error := DebugSession.validate(base, weapon_id)
	if not error.is_empty():
		%Status.text = error
		return
	submitted.emit(base, weapon_id)

func show_submission(error: String) -> void:
	%Status.text = error if not error.is_empty() else "已确认，将在下场战斗生效"

func show_applied() -> void:
	%Status.text = "已确认的参数已生效；新编辑仍需确认"
