extends Node

const DESKTOP_MARGIN := Vector2i(12, 12)
const PLACEMENT_FILE := "user://window_placement.cfg"

var _standalone_desktop := false
var _dragging := false
var _drag_origin := Vector2i.ZERO

func _ready() -> void:
	_standalone_desktop = OS.has_feature("pc") and DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--wid")
	if not _standalone_desktop:
		return
	get_window().always_on_top = true
	_restore_placement()
	get_window().window_input.connect(_on_window_input)


static func fit_to_work_area(requested: Vector2i, available: Vector2i) -> Vector2i:
	var space := available - DESKTOP_MARGIN * 2
	# Use whole 9:16 steps so even a short work area keeps the original aspect.
	var units := floori(minf(mini(requested.x, space.x) / 9.0, mini(requested.y, space.y) / 16.0))
	return Vector2i(9, 16) * maxi(1, units)


func _restore_placement() -> void:
	var window := get_window()
	var work_area := DisplayServer.screen_get_usable_rect(window.current_screen)
	var placement := ConfigFile.new()
	var saved: Variant = null
	var previous_area: Variant = null
	if placement.load(PLACEMENT_FILE) == OK:
		saved = placement.get_value("window", "position", null)
		previous_area = placement.get_value("window", "work_area", null)
	if saved is Vector2i:
		var screen := DisplayServer.get_screen_from_rect(Rect2i(saved, window.size))
		if screen >= 0:
			work_area = DisplayServer.screen_get_usable_rect(screen)
		else:
			saved = null
	window.size = fit_to_work_area(window.size, work_area.size)
	var frame_size := window.get_size_with_decorations()
	var client_offset := window.position - window.get_position_with_decorations()
	var origin := work_area.get_center() - frame_size / 2
	if saved is Vector2i:
		origin = saved
		if work_area != previous_area:
			origin = origin.clamp(work_area.position, work_area.end - frame_size)
	window.position = origin + client_offset


func enable_window_drag(surface: Control) -> void:
	if _standalone_desktop:
		surface.gui_input.connect(_on_drag_surface_input)


func _on_drag_surface_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_drag_origin = get_window().get_position_with_decorations()
		_dragging = true
		get_window().start_drag()


func _on_window_input(event: InputEvent) -> void:
	if _dragging and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_drag()


func _exit_tree() -> void:
	if _dragging:
		_finish_drag()


func _finish_drag() -> void:
	_dragging = false
	var window := get_window()
	var position := window.get_position_with_decorations()
	if position == _drag_origin:
		return
	var placement := ConfigFile.new()
	placement.set_value("window", "position", position)
	placement.set_value("window", "work_area", DisplayServer.screen_get_usable_rect(window.current_screen))
	var temp := PLACEMENT_FILE + ".%d.tmp" % OS.get_process_id()
	var error := placement.save(temp)
	if error == OK:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(PLACEMENT_FILE))
	if error != OK:
		push_warning("保存窗口位置失败：" + error_string(error))
