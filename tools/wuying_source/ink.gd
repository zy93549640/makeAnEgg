extends Node2D
var motion
var back: Node2D
var front: Node2D
var pool: Array[MeshInstance2D] = []
var used := 0
var slashes: Array = []
var particles: Array = []
var visible_particles: Array = []
var arc_material: ShaderMaterial
var trail_material: ShaderMaterial
var wave_material: ShaderMaterial
var current_time := 0.0
var distance := 360.0
var live_slashes := 0
var sequence
var cut_marks: Array = []
var finisher_mark
var finisher_config: Dictionary
var draw_impact := true

func _ready() -> void:
    back = Node2D.new()
    front = Node2D.new()
    back.z_index = -1
    front.z_index = 5
    add_child(back)
    add_child(front)
    var folder: String = get_script().resource_path.get_base_dir()
    var brush := load("res://水墨纹理/Texturelabs_InkPaint_141S.png") as Texture2D
    var img := brush.get_image()
    var lo := Vector2i(img.get_width(),img.get_height())
    var hi := Vector2i.ZERO
    for y in range(0,img.get_height(),3):
        for x in range(0,img.get_width(),3):
            if img.get_pixel(x,y).a > 0.25:
                lo = lo.min(Vector2i(x,y))
                hi = hi.max(Vector2i(x,y))
    var size := hi-lo
    var rect := Vector4(float(lo.x)/img.get_width(),float(lo.y)/img.get_height(),float(size.x)/img.get_width(),float(size.y)/img.get_height())
    arc_material = ShaderMaterial.new()
    arc_material.shader = load(folder+"/arc_ink.gdshader")
    arc_material.set_shader_parameter("brush_tex",brush)
    arc_material.set_shader_parameter("brush_rect",rect)
    trail_material = ShaderMaterial.new()
    trail_material.shader = load(folder+"/trail_body.gdshader")
    trail_material.set_shader_parameter("brush_tex",brush)
    trail_material.set_shader_parameter("brush_rect",rect)
    wave_material = ShaderMaterial.new()
    wave_material.shader = load(folder+"/wave_source.gdshader")
    wave_material.set_shader_parameter("wave_tex",ImageTexture.create_from_image(Image.load_from_file(folder+"/ink_wave_source_001.png")))
    sequence = load(folder+"/sequence.gd").new()
    slashes = sequence.cuts
    var normal_cut := load("res://tools/huilan_source/cut_feedback.tscn") as PackedScene
    for cut: Dictionary in slashes:
        var mark = normal_cut.instantiate()
        mark.name = "NormalHitScar%02d"%int(cut.id)
        mark.z_index = 0
        front.add_child(mark)
        mark.configure_brush(brush,rect)
        cut_marks.append(mark)
    finisher_config = JSON.parse_string(FileAccess.get_file_as_string(folder+"/finisher.json"))
    finisher_mark = normal_cut.instantiate()
    finisher_mark.name = "FinalStraightScar"
    finisher_mark.z_index = 0
    front.add_child(finisher_mark)
    finisher_mark.configure_brush(brush,rect)
    # Keep the already approved final impact spray; only replace its blade mark.
    finisher_mark.droplets.clear()
    var preserved: Array = JSON.parse_string(FileAccess.get_file_as_string(folder+"/finisher_particles.json"))
    for p: Dictionary in preserved:
        p.origin = Vector2(p.origin[0],p.origin[1])
        p.v = Vector2(p.v[0],p.v[1])
        particles.append(p)

func _mesh(in_front: bool) -> MeshInstance2D:
    var node: MeshInstance2D
    var parent := front if in_front else back
    if used == pool.size():
        node = MeshInstance2D.new()
        parent.add_child(node)
        pool.append(node)
    else:
        node = pool[used]
        if node.get_parent() != parent: node.reparent(parent,false)
    used += 1
    node.show()
    return node

func stroke(curve: Callable, a: float, b: float, width: float, alpha: float, in_front: bool, style := 0, side_shift := 0.0) -> void:
    if b-a < 0.0001 or alpha < 0.008 or width < 0.1: return
    var vertices := PackedVector2Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    var count := 97
    for i in count:
        var f := float(i)/(count-1)
        var u := lerpf(a,b,f)
        var center: Vector2 = curve.call(u)
        var previous: Vector2 = curve.call(u-0.001)
        var next: Vector2 = curve.call(u+0.001)
        var tangent := (next-previous).normalized()
        if tangent.length_squared() < 0.01: tangent = Vector2.UP
        var normal := Vector2(-tangent.y,tangent.x)
        var taper := pow(maxf(sin(PI*f),0),0.65)
        var w := width*taper*(0.96+0.035*sin(u*41)+0.015*sin(u*97))
        var incoming := center-previous
        var outgoing := next-center
        var cross := absf(incoming.cross(outgoing))
        if cross > 0.00001:
            var radius := incoming.length()*outgoing.length()*(next-previous).length()/(2*cross)
            w = minf(w,maxf(0.7,radius*0.8))
        center += normal*side_shift*taper
        center.x *= distance/360.0
        for j in 2:
            vertices.append(center+normal*(float(j)-0.5)*w)
            uvs.append(Vector2(f,j))
            colors.append(Color(0.045,0.045,0.045,alpha))
        if i < count-1:
            var n := i*2
            indices.append_array([n,n+1,n+2,n+1,n+3,n+2])
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var node := _mesh(in_front)
    node.mesh = mesh
    node.material = arc_material if style == 0 else (trail_material if style == 1 else wave_material)

func slash_point(slash: Dictionary, u: float) -> Vector2:
    var point: Vector2 = sequence.point(slash,u)
    return point.lerp(Vector2(360,66),sequence.gather_weight(current_time))

func sample_normal_cut(index: int, slash: Dictionary, age: float, t: float) -> void:
    var mark = cut_marks[index]
    if age < 0 or age >= float(slash.life) or t >= 1.67:
        mark.sample(-1.0)
        return
    live_slashes += 1
    var travel: float = slash.travel
    var extension: float = mark.config.extend_seconds
    # Preserve the normal attack's extending ink mark and droplets, retimed per cut.
    var local_age := extension*age/travel if age <= travel else extension+(age-travel)/float(sequence.config.scar_linger)*(float(mark.config.line_end)-extension)
    mark.sample(local_age)
    var source_start: Vector2 = mark.start
    var source_end: Vector2 = mark.end
    var source_d := (source_end-source_start).normalized()
    var source_n := Vector2(-source_d.y,source_d.x)
    var target_d: Vector2 = slash.d
    var target_n := Vector2(-target_d.y,target_d.x)
    var gather: float = sequence.gather_weight(t)
    var start: Vector2 = slash_point(slash,0.0)
    var long_scale: float = (Vector2(slash.end)-Vector2(slash.start)).length()/(source_end-source_start).length()
    var width_scale: float = float(slash.width)/float(mark.config.width)
    var basis_x := (target_d*long_scale*source_d.x+target_n*width_scale*source_n.x)*(1-gather)
    var basis_y := (target_d*long_scale*source_d.y+target_n*width_scale*source_n.y)*(1-gather)
    var placement := Transform2D(basis_x,basis_y,Vector2.ZERO)
    placement.origin = start-placement.basis_xform(source_start)
    var spacing_scale := Vector2(distance/360.0,1.0)
    placement.x *= spacing_scale
    placement.y *= spacing_scale
    placement.origin *= spacing_scale
    mark.transform = placement
    mark.modulate.a = 1-gather

func sample_finisher(t: float) -> void:
    var began: float = finisher_config.start_time
    var ended: float = finisher_config.end_time
    if t < began or t >= ended:
        finisher_mark.sample(-1.0)
        return
    var extension: float = finisher_mark.config.extend_seconds
    var local_age := extension*clampf((t-began)/float(finisher_config.extend_seconds),0,1)
    if t > float(finisher_config.fade_start):
        local_age = lerpf(extension,float(finisher_mark.config.line_end),(t-float(finisher_config.fade_start))/(ended-float(finisher_config.fade_start)))
    finisher_mark.sample(local_age)
    var source_start: Vector2 = finisher_mark.start
    var source_end: Vector2 = finisher_mark.end
    var source_d := (source_end-source_start).normalized()
    var source_n := Vector2(-source_d.y,source_d.x)
    var start := Vector2(finisher_config.start[0],finisher_config.start[1])
    var end := Vector2(finisher_config.end[0],finisher_config.end[1])
    var target_d := (end-start).normalized()
    var target_n := Vector2(-target_d.y,target_d.x)
    var long_scale := (end-start).length()/(source_end-source_start).length()
    var width_scale := float(finisher_config.width)/float(finisher_mark.config.width)
    var basis_x := target_d*long_scale*source_d.x+target_n*width_scale*source_n.x
    var basis_y := target_d*long_scale*source_d.y+target_n*width_scale*source_n.y
    var placement := Transform2D(basis_x,basis_y,Vector2.ZERO)
    placement.origin = start-placement.basis_xform(source_start)
    var spacing_scale := Vector2(distance/360.0,1.0)
    placement.x *= spacing_scale
    placement.y *= spacing_scale
    placement.origin *= spacing_scale
    finisher_mark.transform = placement

func sample(t: float, spacing: float) -> void:
    current_time = t
    distance = spacing
    used = 0
    live_slashes = 0
    trail_material.set_shader_parameter("dissolve",0.0)
    wave_material.set_shader_parameter("dissolve",0.0)
    if t >= 0.035 and t < 0.23:
        var p: Vector2 = motion.root(t)
        var coil := func(u: float) -> Vector2:
            return (p+Vector2(-57,53)).bezier_interpolate(p+Vector2(-55,72),p+Vector2(42,73),p+Vector2(50,42),u)
        var alpha := smoothstep(0.035,0.15,t)*(1.0-smoothstep(0.18,0.23,t))
        stroke(coil,0,1,12,alpha*0.62,false)
    if t >= 0.19 and t < 0.65:
        var end := minf(t,0.40)
        var start := lerpf(0.18,end,smoothstep(0.42,0.65,t))
        var flow := func(u: float) -> Vector2:
            return motion.root(u)+Vector2(-15,35)
        var fade := smoothstep(0.19,0.25,t)*(1-smoothstep(0.48,0.65,t))
        stroke(flow,start,end,27,fade*0.34,false,1)
        stroke(flow,start,end,48,fade*0.53,false,2,5)
        stroke(flow,start,end,2,fade*0.48,false,0,-10)
    for index in slashes.size():
        var slash: Dictionary = slashes[index]
        var age := t-float(slash.time)
        sample_normal_cut(index,slash,age,t)
    if t >= 1.55 and t < 1.73:
        var u := smoothstep(1.55,1.68,t)
        var gather := func(v: float) -> Vector2:
            return Vector2(430,-60).bezier_interpolate(Vector2(460,15),Vector2(392,70),Vector2(360,67),v)
        var tail := smoothstep(1.65,1.73,t)
        stroke(gather,tail,u,11,(1-smoothstep(1.68,1.73,t))*0.72,false)
        var base := func(v: float) -> Vector2: return Vector2(325,68).lerp(Vector2(390,68),v)
        stroke(base,0,1,8,smoothstep(1.61,1.67,t)*(1-smoothstep(1.69,1.73,t)),true)
    sample_finisher(t)
    if t >= 1.93 and t < 3.20:
        var end := minf(t,3.0)
        var start := maxf(1.92,end-0.35)
        start = lerpf(start,end,smoothstep(3.0,3.2,t))
        var return_curve := func(u: float) -> Vector2: return motion.ribbon_point(u)
        var fade := smoothstep(1.93,2.04,t)*(1-smoothstep(3.02,3.20,t))
        var first_return_layer := used
        stroke(return_curve,start,end,26.7,fade*0.34,false,1)
        stroke(return_curve,start,end,52,fade*0.53,false,2,6)
        stroke(return_curve,start,end,1.3,fade*0.44,false,0,-11)
        # Preserve the return ribbon's original compositing order after replacing
        # the old three finisher meshes with one reusable scene instance.
        for i in range(first_return_layer,used):
            back.move_child(pool[i],back.get_child_count()-1)
    for i in range(used,pool.size()): pool[i].hide()
    visible_particles.clear()
    for particle: Dictionary in particles:
        var age := t-float(particle.time)
        if particle.get("fast_cut",false) and t >= 1.67: continue
        if age >= 0 and age < float(particle.life): visible_particles.append(particle)
    queue_redraw()

func _draw() -> void:
    if not draw_impact: return
    for p: Dictionary in visible_particles:
        var age := current_time-float(p.time)
        var progress := age/float(p.life)
        var origin: Vector2 = p.origin
        origin.x *= distance/360.0
        var velocity: Vector2 = p.v
        var center := origin+velocity*(0.10*(1-exp(-age/0.10)))+Vector2(0,35*age*age)
        var gather: float = sequence.gather_weight(current_time) if p.get("fast_cut",false) else 0.0
        center = center.lerp(Vector2(distance,66),gather)
        var d := velocity.normalized()
        var n := Vector2(-d.y,d.x)
        var size: float = p.size*(1-0.60*progress)
        var polygon := PackedVector2Array()
        for i in 7:
            var angle := TAU*float(i)/7
            polygon.append(center+(d*cos(angle)*1.8+n*sin(angle))*size*(1+0.14*sin(i*3.2)))
        draw_colored_polygon(polygon,Color(0.035,0.035,0.035,(1-smoothstep(0.3,1,progress))*(1-gather)))
