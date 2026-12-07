extends Node
## Read-only phase tracks: 0..1 approach, 1..2 hitstop, 2..3 recovery.
## The playback owns the clock and combines this offset with its own shake.
const CONFIG: JSON = preload("res://data/attack_camera.json")
const AttackMotion = preload("res://ui/battle/attack_motion.gd")

var distance_px := 0.0
var offset := Vector2.ZERO
var _profiles := {}
var _defaults := {}
var _track := PackedVector2Array()
var _facing := 1.0
var max_impulse_px := 0.0
var impulse_offset := Vector2.ZERO
var _impulse_peaks := {}
var _impulses: Array[Vector4] = []
var _impulse_peak := 0.0

func _ready() -> void:
	for error in configure(CONFIG.data):
		push_error("攻击镜头配置：" + error)

func configure(data: Variant) -> PackedStringArray:
	finish()
	distance_px = 0.0
	_profiles.clear()
	_defaults.clear()
	_impulse_peaks.clear()
	max_impulse_px = 0.0
	var errors := PackedStringArray()
	if not data is Dictionary or not _number(data.get("distance_px")) or data.distance_px < 0:
		errors.append("distance_px 必须是非负有限数值（战场逻辑像素）")
		return errors
	if not data.get("profiles") is Dictionary or not data.get("defaults") is Dictionary:
		errors.append("缺少 profiles 或 defaults")
		return errors
	distance_px = float(data.distance_px)
	for id: String in data.profiles:
		var points := _read_track(data.profiles[id])
		# Keep an invalid explicit profile disabled, rather than silently falling back.
		_profiles[id] = points
		if points.is_empty(): errors.append("无效轨道 " + id)
	for slot in ["normal", "critical"]:
		var id: Variant = data.defaults.get(slot)
		if id is String and _profiles.has(id):
			_defaults[slot] = id
		else:
			errors.append("无效默认轨道 " + slot)
	var peaks: Variant = data.get("impulses",{})
	if not peaks is Dictionary:
		errors.append("impulses 必须为招式编号与非负峰值的映射")
	else:
		for id: String in peaks:
			if not _profiles.has(id) or not _number(peaks[id]) or peaks[id] < 0:
				errors.append("无效镜头偏移峰值 " + id)
				continue
			_impulse_peaks[id] = float(peaks[id])
			max_impulse_px = maxf(max_impulse_px,float(peaks[id]))
	return errors

static func _number(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(value)

static func _read_track(raw: Variant) -> PackedVector2Array:
	var points := PackedVector2Array()
	if not raw is Array or raw.size() < 2: return points
	var previous := -1.0
	for key: Variant in raw:
		if not key is Array or key.size() != 2: return PackedVector2Array()
		if not _number(key[0]) or not _number(key[1]): return PackedVector2Array()
		if key[0] <= previous or key[0] < 0 or key[0] > 3 or key[1] < 0 or key[1] > 1:
			return PackedVector2Array()
		points.append(Vector2(key[0], key[1]))
		previous = key[0]
	if points[0] != Vector2.ZERO or points[-1] != Vector2(3, 0): return PackedVector2Array()
	# A hold must stay still and meet recovery without a discontinuity.
	var contact := _ratio(points, 1.0)
	if not is_equal_approx(contact, _ratio(points, 2.0)): return PackedVector2Array()
	for point in points:
		if point.x > 1 and point.x < 2 and not is_equal_approx(point.y, contact):
			return PackedVector2Array()
	return points

static func _ratio(points: PackedVector2Array, phase: float) -> float:
	if points.is_empty() or phase <= 0 or phase >= 3: return 0.0
	for i in range(1, points.size()):
		var next := points[i]
		if phase <= next.x:
			var previous := points[i - 1]
			return lerpf(previous.y, next.y, smoothstep(previous.x, next.x, phase))
	return 0.0

func begin(move_id: String, critical: bool, facing: float, move: AttackMotion = null) -> void:
	finish()
	_facing = facing
	var id: String = move_id if _profiles.has(move_id) else _defaults.get("critical" if critical else "normal", "")
	_track = _profiles.get(id, PackedVector2Array())
	if move and not _track.is_empty() and _impulse_peaks.has(move_id):
		for key: Vector4 in move.camera_impulses:
			if not key.is_finite() or key.y <= 0 or key.z <= 0 or key.x-key.y < 0 or key.x+key.z > 3:
				push_error("无效分身镜头时序："+move_id)
				_impulses.clear()
				return
			_impulses.append(key)
		_impulse_peak = _impulse_peaks[move_id]

func sample(phase: float) -> void:
	offset = Vector2(-_facing * distance_px * _ratio(_track, phase), 0)
	impulse_offset = Vector2.ZERO
	for key: Vector4 in _impulses:
		var strength := smoothstep(key.x-key.y,key.x,phase)*(1-smoothstep(key.x,key.x+key.z,phase))
		impulse_offset -= Vector2.from_angle(deg_to_rad(key.w)).normalized()*_impulse_peak*strength
	impulse_offset = impulse_offset.limit_length(_impulse_peak)*Vector2(_facing,1)
	offset += impulse_offset

func finish() -> void:
	_track = PackedVector2Array()
	offset = Vector2.ZERO
	impulse_offset = Vector2.ZERO
	_impulses.clear()
	_impulse_peak = 0.0
