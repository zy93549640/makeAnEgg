extends Resource
## Read-only attack and reaction tracks on the same authored timeline.
const REFERENCE_SPACING := 450.0
@export var columns: int
@export var rows: int
@export var vertices: Array[PackedVector2Array]
@export var frames: Array
## Registration of the source artwork, independent of the move's playback timings.
@export var contact_frame: int
@export var release_frame: int
@export var ink_angle_degrees: float

var meshes: Array[ArrayMesh] = []

func frame_cursor(phase: float) -> float:
	if phase < 1.0: return phase * contact_frame
	if phase < 2.0: return lerpf(contact_frame, release_frame, phase - 1.0)
	return lerpf(release_frame, frames.size() - 1, phase - 2.0)

func pose_frame(phase: float, effects_frame: int) -> int:
	return contact_frame if phase >= 1.0 and phase < 2.0 else effects_frame

func prepare_meshes() -> void:
	if not meshes.is_empty(): return
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for y in rows:
		for x in columns:
			uv.append(Vector2(float(x) / (columns - 1), float(y) / (rows - 1)))
			if x + 1 < columns and y + 1 < rows:
				var a := y * columns + x
				indices.append_array([a, a + 1, a + columns, a + 1, a + columns + 1, a + columns])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	for points in vertices:
		var mesh := ArrayMesh.new()
		arrays[Mesh.ARRAY_VERTEX] = points
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes.append(mesh)

func map_point(pose: int, source_uv: Vector2) -> Vector2:
	var cell := source_uv * Vector2(columns - 1, rows - 1)
	var x := clampi(floori(cell.x), 0, columns - 2)
	var y := clampi(floori(cell.y), 0, rows - 2)
	var f := cell - Vector2(x, y)
	var i := y * columns + x
	var p := vertices[pose]
	# Use the same triangle diagonal as the textured mesh, including near its outline.
	if f.x + f.y <= 1.0:
		return p[i] + f.x * (p[i + 1] - p[i]) + f.y * (p[i + columns] - p[i])
	var corner := p[i + columns + 1]
	return corner + (1.0 - f.x) * (p[i + columns] - corner) + (1.0 - f.y) * (p[i + 1] - corner)
