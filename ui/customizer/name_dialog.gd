extends Control

signal cancelled
signal submitted(unit_name: String)

const NAME_POOL: JSON = preload("res://data/name_pool.json")
var surnames := PackedStringArray()
var given_names := PackedStringArray()
var last_pick := -1

func _ready() -> void:
	if NAME_POOL.data is Dictionary:
		surnames = _read_entries(NAME_POOL.data.get("surnames"))
		given_names = _read_entries(NAME_POOL.data.get("given_names"))
	%RandomName.disabled = surnames.is_empty() or given_names.is_empty()
	if %RandomName.disabled:
		push_warning("姓名库缺少可用的姓或名：" + NAME_POOL.resource_path)
	%RandomName.pressed.connect(_randomize_name)
	%Back.pressed.connect(func(): cancelled.emit())
	%Accept.pressed.connect(_submit)
	%NameInput.text_submitted.connect(func(_text: String): _submit())
	%NameInput.text_changed.connect(func(_text: String): %Message.text = "")

func _read_entries(entries: Variant) -> PackedStringArray:
	var names := PackedStringArray()
	if entries is Array:
		for entry in entries:
			if entry is String:
				var word: String = entry.strip_edges()
				if not word.is_empty() and not names.has(word):
					names.append(word)
	return names

func _randomize_name() -> void:
	var count := surnames.size() * given_names.size()
	var pick := 0
	if last_pick < 0:
		pick = randi_range(0, count - 1)
	elif count > 1:
		# Draw uniformly from the other combinations, without retries.
		pick = randi_range(0, count - 2)
		if pick >= last_pick: pick += 1
	last_pick = pick
	@warning_ignore("integer_division")
	var surname := surnames[pick / given_names.size()]
	%NameInput.text = surname + given_names[pick % given_names.size()]
	%Message.text = ""
	%NameInput.grab_focus()
	%NameInput.caret_column = %NameInput.text.length()

func open_at(panel_rect: Rect2) -> void:
	%Card.global_position = (panel_rect.get_center() - %Card.size * 0.5).round()
	%Message.text = ""
	show()
	%NameInput.grab_focus()

func _submit() -> void:
	if not visible: return
	var unit_name: String = %NameInput.text.strip_edges()
	if unit_name.is_empty():
		%Message.text = "请输入名字"
		%NameInput.grab_focus()
		return
	submitted.emit(unit_name)

func show_failure() -> void:
	%Message.text = "保存失败，请重试"
