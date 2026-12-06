@tool
extends Control

# Fractions of the camera transition, shared by both sides.
const WEAPON_START := 0.30
const WEAPON_SETTLE := 0.50
const HEALTH_START := 0.72
const FILL_START := 0.78

@export var opponent := false:
	set(value):
		opponent = value
		if is_node_ready(): _apply_side()
@export var player_color := Color("#568bb0")
@export var enemy_color := Color("#c26258")
@export var player_paper := Color("#e6edf0")
@export var enemy_paper := Color("#f4e6df")

var _opening_hp := 0.0

func _ready() -> void:
	_apply_side()
	var slot: Control = %GaugeSlot
	slot.resized.connect(_fit_gauge)
	_fit_gauge()
	if not Engine.is_editor_hint():
		for panel in [%Stats, %Weapon, %Health]:
			DesktopWindow.enable_window_drag(panel)

func _fit_gauge() -> void:
	%Gauge.size = %GaugeSlot.size / %Gauge.scale

func _apply_side() -> void:
	var direction := Control.LAYOUT_DIRECTION_RTL if opponent else Control.LAYOUT_DIRECTION_LTR
	$TopRow.layout_direction = direction
	%HealthRow.layout_direction = direction
	%CurrentHP.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if opponent else HORIZONTAL_ALIGNMENT_LEFT
	%Stats.self_modulate = enemy_paper if opponent else player_paper
	var paper := get_theme_stylebox("panel", "PanelContainer") as StyleBoxTexture
	%Weapon.self_modulate = paper.modulate_color
	%Health.self_modulate = paper.modulate_color
	var ink := enemy_color if opponent else player_color
	%Gauge.tint_progress = ink
	%Gauge.fill_mode = TextureProgressBar.FILL_RIGHT_TO_LEFT if opponent else TextureProgressBar.FILL_LEFT_TO_RIGHT
	%CurrentHP.add_theme_color_override("font_color", ink.darkened(0.23))

func present(opening: Dictionary, weapon: Dictionary) -> void:
	var stats: Dictionary = opening.forecast
	%Hit.text = str(int(stats.hit))
	%Damage.text = str(int(stats.damage))
	%Critical.text = str(int(stats.critical))
	%WeaponName.text = weapon.name
	%WeaponIcon.texture = load(weapon.icon)
	_opening_hp = opening.current_hp
	set_current_hp(int(_opening_hp))
	%Gauge.max_value = opening.max_hp
	%Gauge.value = _opening_hp

func set_current_hp(hp: int) -> void:
	%CurrentHP.text = str(hp)

func set_gauge_hp(hp: float) -> void:
	%Gauge.value = hp

func set_intro_progress(t: float) -> void:
	# Only the card moves, so its container reserves the final position throughout.
	var weapon_x := lerpf(24.0, -2.0, smoothstep(WEAPON_START, 0.45, t))
	weapon_x += 2.0 * smoothstep(0.45, WEAPON_SETTLE, t)
	_place_card(%Weapon, weapon_x, smoothstep(WEAPON_START, 0.36, t))
	var stats_slide := smoothstep(WEAPON_SETTLE, 0.60, t)
	_place_card(%Stats, 10.0 * (1.0 - stats_slide), stats_slide)
	_reveal_row(%HitCaption, %Hit, t, 0.55)
	_reveal_row(%DamageCaption, %Damage, t, 0.60)
	_reveal_row(%CriticalCaption, %Critical, t, 0.65)
	var health_slide := smoothstep(HEALTH_START, 0.90, t)
	_place_card(%Health, 28.0 * (1.0 - health_slide), smoothstep(HEALTH_START, FILL_START, t))
	%Gauge.value = _opening_hp * clampf(inverse_lerp(FILL_START, 1.0, t), 0.0, 1.0)

func _place_card(panel: Panel, outward_px: float, opacity: float) -> void:
	panel.visible = opacity > 0.0
	panel.position.x = outward_px if opponent else -outward_px
	panel.modulate.a = opacity

func _reveal_row(caption: Label, value: Label, t: float, start: float) -> void:
	var opacity := smoothstep(start, start + 0.06, t)
	caption.modulate.a = opacity
	value.modulate.a = opacity
