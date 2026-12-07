extends Node2D
@onready var far_arc: MeshInstance2D = $FarArc
@onready var near_arc: MeshInstance2D = $NearArc
var config: Dictionary
var motion
var anchor := Vector2.ZERO
var material_ink: ShaderMaterial
var used := 0
var contact_error := 0.0
var head_point := Vector2.ZERO
var span_degrees := 0.0
var extent := Rect2()

func _ready() -> void:
    config = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir()+"/arc_config.json"))
    var contact := Vector2(config.contact_point[0],config.contact_point[1])
    anchor = contact-_project(float(config.contact_angle),float(config.radius))
    material_ink = ShaderMaterial.new()
    material_ink.shader = load(get_script().resource_path.get_base_dir()+"/arc_ink.gdshader")
    far_arc.material = material_ink
    near_arc.material = material_ink
    hide()

func configure_brush(brush: Texture2D, rect: Vector4) -> void:
    material_ink.set_shader_parameter("brush_tex",brush)
    material_ink.set_shader_parameter("brush_rect",rect)

func _project(degrees: float, radius: float) -> Vector2:
    var angle := deg_to_rad(degrees)
    var projection := 1.0/(1.0-float(config.perspective)*sin(angle)*radius/float(config.radius))
    var point := Vector2(cos(angle)*radius,sin(angle)*radius*float(config.flattening))*projection
    return point.rotated(deg_to_rad(float(config.bank_degrees)))

func _center(time: float) -> Vector2:
    if time <= float(config.contact_time):
        return anchor+motion.flank(time)-motion.flank(float(config.contact_time))
    return anchor+Vector2(13,-3)*smoothstep(0.80,0.96,time)

func lead_angle(time: float) -> float:
    if time <= float(config.contact_time):
        var start_yaw: float = motion.state(float(config.sweep_start))[3]
        var end_yaw: float = motion.state(float(config.contact_time))[3]
        var yaw: float = motion.state(time)[3]
        var u := clampf(inverse_lerp(start_yaw,end_yaw,yaw),0,1)
        return lerpf(float(config.start_angle),float(config.contact_angle),u)
    if time <= float(config.release_time):
        return lerpf(float(config.contact_angle),float(config.release_angle),smoothstep(float(config.contact_time),float(config.release_time),time))
    return lerpf(float(config.release_angle),float(config.end_angle),smoothstep(0.80,0.88,time))

func sample(time: float, distance: float) -> void:
    used = 0
    far_arc.hide()
    near_arc.hide()
    span_degrees = 0.0
    if time < float(config.sweep_start) or time >= float(config.fade_end):
        hide()
        return
    show()
    var head := lead_angle(time)
    var span := clampf(float(config.start_angle)-head,0,float(config.trail_degrees))
    span *= 1.0-0.60*smoothstep(0.87,float(config.fade_end),time)
    var tail := head+span
    span_degrees = span
    var alpha := smoothstep(0.66,0.69,time)*(1.0-smoothstep(0.82,float(config.fade_end),time))
    var center := _center(time)
    head_point = center+_project(head,float(config.radius))
    head_point.x *= distance/360.0
    extent = Rect2(head_point,Vector2.ZERO)
    var exact := anchor+_project(float(config.contact_angle),float(config.radius))
    contact_error = exact.distance_to(Vector2(config.contact_point[0],config.contact_point[1]))
    if span < 0.01 or alpha < 0.01: return
    _sector(far_arc,false,head,tail,center,distance,alpha)
    _sector(near_arc,true,head,tail,center,distance,alpha)

func _sector(node: MeshInstance2D, front: bool, head: float, tail: float, center: Vector2, distance: float, alpha: float) -> void:
    var vertices := PackedVector2Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    var steps := 150
    var rows := 8
    for i in steps+1:
        var f := float(i)/steps
        var angle := lerpf(tail,head,f)
        var near := clampf(sin(deg_to_rad(angle)),0,1)
        var taper := pow(maxf(sin(PI*f),0),0.65)*smoothstep(0.0,0.12,f)
        var thickness := float(config.radial_thickness)*taper*lerpf(0.60,1.18,near)
        var feather := 2.1*sin(angle*0.37)+1.2*sin(angle*0.91+1.7)
        var outer := float(config.radius)+feather*taper
        var inner := outer-thickness
        var opacity := alpha*lerpf(float(config.far_opacity),float(config.near_opacity),near)
        for j in rows+1:
            var v := float(j)/rows
            var radial := lerpf(inner,outer,v)
            var point := center+_project(angle,radial)
            point.x *= distance/360.0
            vertices.append(point)
            uvs.append(Vector2((angle+180.0)/360.0,v))
            colors.append(Color(1,1,1,opacity))
            extent = extent.expand(point)
        if i < steps:
            var middle_angle := lerpf(tail,head,(float(i)+0.5)/steps)
            var is_front := sin(deg_to_rad(middle_angle)) >= 0.0
            if is_front == front:
                for j in rows:
                    var n := i*(rows+1)+j
                    indices.append_array([n,n+1,n+rows+1,n+1,n+rows+2,n+rows+1])
    if indices.is_empty(): return
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    node.mesh = mesh
    node.show()
    used += 1
