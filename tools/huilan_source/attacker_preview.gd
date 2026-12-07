extends "res://ui/battle/weapon_presentation.gd"
const Clip = preload("res://ui/battle/iron_sword_clip.gd")
var motion
var timing
var clip: Resource
var part_clips: Dictionary = {}
var rig
var spacing := 360.0
var offset := Vector2.ZERO
var current_angle := 0.0
var body_only := false
@onready var ink = $InkDance

func _ready() -> void:
    motion = load(get_script().resource_path.get_base_dir()+"/motion.gd").new()
    timing = load(get_script().resource_path.get_base_dir()+"/timing_map.gd").new()
    for part in ["body","face","eye","clothing","hair"]: part_clips[part] = make_clip(part)
    clip = part_clips.body
    ink.motion = motion
    hide()

func make_clip(part: String) -> Resource:
    var result := Clip.new()
    result.columns = 19
    result.rows = 23
    for frame in 161:
        var t: float = timing.authored(float(frame)/100.0)
        if t >= 0.72 and t <= 0.80: t = 0.72
        var points := PackedVector2Array()
        for y in result.rows:
            for x in result.columns:
                var p := Vector2(float(x)/(result.columns-1),float(y)/(result.rows-1))*290.0
                points.append(motion.map_point(p,t,part))
        result.vertices.append(points)
    result.prepare_meshes()
    return result

func begin(actor: Control, swing: Transform2D, distance: float, _critical: bool) -> void:
    transform = swing
    spacing = distance
    rig = actor.get_node("InkPose")
    rig.bind(clip,true)
    show()

func sample(phase: float) -> void:
    var t := 0.0
    if phase < 1.0: t = phase*normal_motion.contact_time
    elif phase < 2.0: t = normal_motion.contact_time+(phase-1.0)*normal_motion.hitstop
    else: t = normal_motion.contact_time+normal_motion.hitstop+(phase-2.0)*(normal_motion.duration-normal_motion.contact_time-normal_motion.hitstop)
    var authored_t: float = timing.authored(t)
    var key: Array = motion.pose(authored_t)
    var index := clampi(roundi(t*100),0,160)
    offset = Vector2(float(key[0])*spacing/360.0,key[1])
    current_angle = key[4]
    var airborne := clampf(-offset.y/130.0,0,1)
    var spread := lerpf(1.0,0.68,airborne)
    rig.sample([index,0,0,spread,lerpf(1.0,0.75,airborne),lerpf(1.0,0.38,airborne)],global_transform.basis_xform(offset))
    for i in rig._layers.size():
        var part := str(rig._sources[i].name)
        rig._layers[i].mesh = part_clips[part].meshes[index]
    ink.sample(t,spacing,offset,normal_motion.contact_offset,authored_t)
    ink.visible = not body_only

func finish() -> void:
    if rig:
        rig.release()
        rig = null
    offset = Vector2.ZERO
    hide()

func window_contours(_outlines: Dictionary) -> Array[PackedVector2Array]:
    return []

