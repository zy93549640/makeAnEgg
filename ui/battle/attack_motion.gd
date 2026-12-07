extends Resource
## One move, authored facing right. Offsets are stage pixels from the target's resting pivot.
@export var move_id := ""
@export_range(0.01, 10.0, 0.01, "suffix:s") var duration := 0.80
@export_range(0.0, 10.0, 0.01, "suffix:s") var contact_time := 0.10
@export_range(0.0, 2.0, 0.01, "suffix:s") var hitstop := 0.0
@export var contact_offset := Vector2(-48, 10)
@export_range(-180.0, 180.0, 0.1, "degrees") var strike_degrees := 0.0
## Optional directional camera pulses: peak phase, lead span, return span, angle.
## Authored alongside the move; amplitude lives in data/attack_camera.json.
@export var camera_impulses: Array[Vector4]

func contact_transform(target_pivot: Vector2, facing: float) -> Transform2D:
	var target_axes := Transform2D(Vector2(facing, 0), Vector2.DOWN, target_pivot)
	return target_axes * Transform2D(deg_to_rad(strike_degrees), contact_offset)

## 0..1 approach, 1..2 contact hold, 2..3 recovery. Effects advance through the hold.
func phase_at(elapsed: float, hit: bool) -> float:
	if elapsed < contact_time:
		return elapsed / contact_time
	var hold := hitstop if hit else 0.0
	if elapsed < contact_time + hold:
		return 1.0 + (elapsed - contact_time) / hold
	return 2.0 + clampf(inverse_lerp(contact_time + hold, duration, elapsed), 0.0, 1.0)
