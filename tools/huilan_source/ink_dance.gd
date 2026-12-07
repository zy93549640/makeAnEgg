extends Node2D
@onready var behind: Node2D = $BackInk
@onready var front: Node2D = $FrontInk
@onready var arc = $PerspectiveSweep
var material_ink: ShaderMaterial
var material_wave: ShaderMaterial
var material_trail: ShaderMaterial
var trail_config: Dictionary
var trail_dissolve := 0.0
var approach_height_ratio := 1.0
var pool: Array[MeshInstance2D] = []
var used := 0
var motion
var head_point := Vector2.ZERO
var flank_point := Vector2.ZERO
var t := 0.0
var target := Vector2(360,0)
var hit := Vector2(312.5,-10.5)
var offset := Vector2.ZERO
var extent := Rect2()
var brush := preload("res://水墨纹理/Texturelabs_InkPaint_141S.png")

func _ready() -> void:
    material_ink = ShaderMaterial.new()
    material_ink.shader = load(get_script().resource_path.get_base_dir()+"/ink_wash.gdshader")
    var img := brush.get_image()
    var lo := Vector2i(img.get_width(),img.get_height())
    var hi := Vector2i.ZERO
    for y in range(0,img.get_height(),3):
        for x in range(0,img.get_width(),3):
            if img.get_pixel(x,y).a > 0.25:
                lo = lo.min(Vector2i(x,y))
                hi = hi.max(Vector2i(x,y))
    var size := hi-lo
    material_ink.set_shader_parameter("brush_tex",brush)
    material_ink.set_shader_parameter("brush_rect",Vector4(float(lo.x)/img.get_width(),float(lo.y)/img.get_height(),float(size.x)/img.get_width(),float(size.y)/img.get_height()))
    material_wave = ShaderMaterial.new()
    material_wave.shader = load(get_script().resource_path.get_base_dir()+"/wave_source.gdshader")
    var wave_image := Image.load_from_file(get_script().resource_path.get_base_dir()+"/ink_wave_source_001.png")
    material_wave.set_shader_parameter("wave_tex",ImageTexture.create_from_image(wave_image))
    arc.configure_brush(brush,Vector4(float(lo.x)/img.get_width(),float(lo.y)/img.get_height(),float(size.x)/img.get_width(),float(size.y)/img.get_height()))
    trail_config = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir()+"/trail_config.json"))
    material_trail = ShaderMaterial.new()
    material_trail.shader = load(get_script().resource_path.get_base_dir()+"/trail_body.gdshader")
    material_trail.set_shader_parameter("brush_tex",brush)
    material_trail.set_shader_parameter("brush_rect",material_ink.get_shader_parameter("brush_rect"))

func _mesh(in_front: bool) -> MeshInstance2D:
    var node: MeshInstance2D
    if used == pool.size():
        node = MeshInstance2D.new()
        node.material = material_ink
        pool.append(node)
        (front if in_front else behind).add_child(node)
    else:
        node = pool[used]
        var parent: Node2D = front if in_front else behind
        if node.get_parent() != parent: node.reparent(parent,false)
    used += 1
    node.show()
    return node

func _stroke(curve: Callable, a: float, b: float, width: float, lateral: float, gray: float, opacity: float, in_front: bool, tag := 0.0, root_full := false, wave := false, uniform_uv := false, dense := false, flowing := false) -> void:
    if opacity < 0.015 or b-a < 0.004 or width < 0.1: return
    var vertices := PackedVector2Array()
    var uv := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    var count := int(trail_config.return_mesh_points) if flowing else 97
    var cumulative := PackedFloat32Array()
    cumulative.resize(count)
    var previous: Vector2 = curve.call(a)
    var length_sum := 0.0
    if uniform_uv:
        for i in range(1,count):
            var point: Vector2 = curve.call(lerpf(a,b,float(i)/(count-1)))
            length_sum += point.distance_to(previous)
            cumulative[i] = length_sum
            previous = point
    for i in count:
        var f := float(i)/(count-1)
        var u := lerpf(a,b,f)
        var center: Vector2 = curve.call(u)
        var tangent: Vector2 = (Vector2(curve.call(u+0.001))-Vector2(curve.call(u-0.001))).normalized()
        if tangent.length_squared() < 0.01: tangent = Vector2.RIGHT
        var normal := Vector2(tangent.y,-tangent.x)
        var taper := pow(maxf(sin(PI*f),0),0.55)
        if wave: taper = pow(maxf(sin(PI*f),0),0.55) if flowing else 0.72+0.28*sin(PI*f)
        if root_full: taper = pow(maxf(1.0-f,0),0.65)
        var pressure := 0.92+0.055*sin(u*27.0+tag)+0.025*sin(u*73.0+tag)
        var w := width*taper*pressure
        var side_offset := lateral
        var before: Vector2 = curve.call(u-(0.006 if flowing else 0.003))
        var after: Vector2 = curve.call(u+(0.006 if flowing else 0.003))
        var incoming := center-before
        var outgoing := after-center
        var turn := acos(clampf(incoming.normalized().dot(outgoing.normalized()),-1,1))
        if flowing:
            var cross := absf(incoming.cross(outgoing))
            if cross > 0.00001:
                var radius := incoming.length()*outgoing.length()*(after-before).length()/(2.0*cross)
                w = minf(w,maxf(1.0,radius*1.10))
                side_offset = signf(lateral)*minf(absf(lateral),radius*0.12)
        elif turn > 0.03 and incoming.length() > 0.001 and outgoing.length() > 0.001:
            var radius := (incoming.length()+outgoing.length())*0.25/maxf(sin(turn*0.5),0.001)
            w = minf(w,maxf(5.0,radius*1.25))
            side_offset = signf(lateral)*minf(absf(lateral),radius*0.2)
        center += normal*side_offset*taper
        for side in 2:
            var point := center+normal*(float(side)-0.5)*w
            vertices.append(point)
            var texture_progress := cumulative[i]/length_sum if uniform_uv and length_sum > 0.01 else f
            uv.append(Vector2(texture_progress,1.0-float(side)) if wave or dense else Vector2(u+tag*0.07,float(side)))
            colors.append(Color(gray,gray,gray,opacity))
            extent = extent.expand(point)
        if i+1 < count:
            var n := i*2
            indices.append_array([n,n+1,n+2,n+1,n+3,n+2])
    var arr := []
    arr.resize(Mesh.ARRAY_MAX)
    arr[Mesh.ARRAY_VERTEX] = vertices
    arr[Mesh.ARRAY_TEX_UV] = uv
    arr[Mesh.ARRAY_COLOR] = colors
    arr[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
    var drawing := _mesh(in_front)
    drawing.mesh = mesh
    drawing.material = material_wave if wave else (material_trail if dense else material_ink)

func _return_root(seconds: float, distance: float) -> Vector2:
    var point: Vector2 = motion.root(clampf(seconds,0.88,1.32))
    point.x *= distance/360.0
    return point

func sample(seconds: float, distance: float, displacement: Vector2, _contact_offset: Vector2, motion_seconds := -1.0) -> void:
    t = seconds
    var motion_t := seconds if motion_seconds < 0.0 else motion_seconds
    target = Vector2(distance,0)
    offset = displacement
    used = 0
    trail_dissolve = 0.0
    approach_height_ratio = 1.0
    extent = Rect2(offset,Vector2.ZERO)
    var clock: float = motion.flow_clock(motion_t)
    head_point = motion.force_point(clock,distance)
    flank_point = motion.flank(motion_t,distance)
    if t >= 0.015 and t < 0.14:
        var weight := smoothstep(0.015,0.09,t)*(1.0-smoothstep(0.10,0.14,t))
        var base: Vector2 = offset+Vector2(-30,65)
        var coil := func(u: float) -> Vector2:
            return base.bezier_interpolate(base+Vector2(-18,16),flank_point+Vector2(-20,28),flank_point,u)
        _stroke(coil,0,1,9,0,0.10,weight*0.8,false,0,true)
    if t >= 0.10 and t < float(trail_config.approach_dissolve_end):
        var end := minf(t,0.40)
        var start := maxf(0.09,end-0.22)
        approach_height_ratio = lerpf(1.0,float(trail_config.approach_height_ratio),smoothstep(float(trail_config.approach_compress_begin),float(trail_config.approach_compress_end),t))
        var anchor: Vector2 = motion.force_point(end,distance)
        var flow := func(u: float) -> Vector2:
            var point: Vector2 = motion.force_point(clampf(u,0.09,0.40),distance)
            if point.y < anchor.y: point.y = lerpf(anchor.y,point.y,approach_height_ratio)
            return point
        trail_dissolve = smoothstep(float(trail_config.approach_dissolve_begin),float(trail_config.approach_dissolve_end),t)
        material_wave.set_shader_parameter("dissolve",trail_dissolve)
        material_trail.set_shader_parameter("dissolve",trail_dissolve)
        var fade := smoothstep(0.10,0.14,t)*(1.0-smoothstep(0.60,0.64,t))
        var thinning := 1.0-0.30*trail_dissolve
        _stroke(flow,start,end,float(trail_config.approach_core_width)*thinning,7,0.065,fade*float(trail_config.core_opacity),false,0,false,false,false,true)
        _stroke(flow,start,end,float(trail_config.approach_wave_width)*thinning,16,0.10,fade*float(trail_config.wave_opacity),false,0,false,true)
    # Ink coils close to the planted mass, making the recoil before release visible.
    if t >= 0.40 and t < 0.66:
        var alpha := smoothstep(0.40,0.48,t)*(1.0-smoothstep(0.60,0.66,t))
        var base := offset+Vector2(-62,4)
        var coil := func(u: float) -> Vector2:
            return base.bezier_interpolate(offset+Vector2(-60,36),offset+Vector2(16,24),flank_point,u)
        _stroke(coil,0,1,26,0,0.18,alpha*0.8,false,0,true)
        _stroke(coil,0,1,3,7,0.03,alpha,true,2,true)
    if motion_t >= 0.88 and motion_t < 1.39:
        var end := minf(motion_t,1.32)
        var start := maxf(0.88,end-0.24)
        var tail_offset: Vector2 = motion.flank(start,distance)-_return_root(start,distance)
        var head_offset: Vector2 = motion.flank(end,distance)-_return_root(end,distance)
        var returning := func(u: float) -> Vector2:
            var progress := inverse_lerp(start,end,u) if end-start > 0.00001 else 1.0
            # Follow the body's travel arc while smoothly bridging the rotating edge offsets.
            return _return_root(u,distance)+tail_offset.lerp(head_offset,smoothstep(0.0,1.0,progress))
        trail_dissolve = smoothstep(float(trail_config.return_dissolve_begin),float(trail_config.return_dissolve_end),motion_t)
        material_wave.set_shader_parameter("dissolve",trail_dissolve)
        material_trail.set_shader_parameter("dissolve",trail_dissolve)
        var fade := smoothstep(0.88,0.94,motion_t)*(1.0-smoothstep(1.35,1.39,motion_t))
        _stroke(returning,start,end,float(trail_config.return_core_width),8,0.065,fade*float(trail_config.core_opacity),false,0,false,false,true,true,true)
        _stroke(returning,start,end,float(trail_config.return_wave_width),18,0.12,fade*float(trail_config.wave_opacity),false,0,false,true,true,false,true)
    for i in range(used,pool.size()): pool[i].hide()
    arc.motion = motion
    arc.sample(t,distance)
    if arc.visible: extent = extent.merge(arc.extent)





