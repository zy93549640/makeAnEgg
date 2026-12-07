extends Node2D
@onready var mark: MeshInstance2D = $CutMark
var config: Dictionary
var material_ink: ShaderMaterial
var droplets: Array = []
var age := -1.0
var live_droplets := 0
var start := Vector2.ZERO
var end := Vector2.ZERO
var extent := Rect2()
var length_ratio := 0.0

func _ready() -> void:
    var folder: String = get_script().resource_path.get_base_dir()
    config = JSON.parse_string(FileAccess.get_file_as_string(folder+"/cut_config.json"))
    start = Vector2(config.start[0],config.start[1])
    end = Vector2(config.end[0],config.end[1])
    material_ink = ShaderMaterial.new()
    material_ink.shader = load(folder+"/cut_ink.gdshader")
    mark.material = material_ink
    var rng := RandomNumberGenerator.new()
    rng.seed = int(config.seed)
    var direction := (end-start).normalized()
    for i in int(config.droplet_count):
        var u := rng.randf_range(0.12,0.73)
        var origin := start.lerp(end,u)+Vector2(rng.randf_range(-4,4),rng.randf_range(-3,3))
        var velocity := direction.rotated(rng.randf_range(-0.85,0.65))*rng.randf_range(90,300)
        var size := rng.randf_range(0.65,1.45) if i%3 else rng.randf_range(1.8,3.4)
        var arrival := float(config.extend_seconds)*pow(clampf((u-float(config.initial_length_ratio))/(1.0-float(config.initial_length_ratio)),0,1),1.0/float(config.extension_power))
        droplets.append({"origin":origin,"velocity":velocity,"size":size,"delay":arrival+rng.randf_range(0.005,0.025),"life":rng.randf_range(0.20,0.39),"gray":rng.randf_range(0.015,0.13)})
    hide()

func configure_brush(brush: Texture2D, rect: Vector4) -> void:
    material_ink.set_shader_parameter("brush_tex",brush)
    material_ink.set_shader_parameter("brush_rect",rect)

func sample(seconds: float, enabled := true) -> void:
    age = seconds
    length_ratio = 0.0
    live_droplets = 0
    if not enabled or age < 0.0 or age >= float(config.effect_end):
        hide()
        mark.hide()
        return
    show()
    length_ratio = lerpf(float(config.initial_length_ratio),1.0,pow(clampf(age/float(config.extend_seconds),0,1),float(config.extension_power)))
    mark.visible = age < float(config.line_end)
    if mark.visible: _line_mesh()
    extent = Rect2(start,Vector2.ZERO).expand(end)
    for drop: Dictionary in droplets:
        var t := age-float(drop.delay)
        if t >= 0 and t < float(drop.life):
            live_droplets += 1
            extent = extent.expand(_drop_position(drop,t))
    queue_redraw()

func _line_mesh() -> void:
    var tip := start.lerp(end,length_ratio)
    var direction := (tip-start).normalized()
    var normal := Vector2(-direction.y,direction.x)
    var opacity := 1.0-smoothstep(0.08,float(config.line_end),age)
    var width := float(config.width)*(1.0-0.50*smoothstep(0.06,float(config.line_end),age))
    var vertices := PackedVector2Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    for i in 65:
        var u := float(i)/64
        var half_width := width*0.5*pow(maxf(sin(PI*u),0),0.70)
        half_width *= 1.0+0.20*sin(u*41)+0.12*sin(u*93)
        var center := start.lerp(tip,u)+normal*(sin(PI*u)*1.5)
        for j in 2:
            vertices.append(center+normal*half_width*(float(j)*2-1))
            uvs.append(Vector2(u,j))
            colors.append(Color(0.025,0.025,0.025,opacity))
        if i < 64:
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
    mark.mesh = mesh

func _drop_position(drop: Dictionary, time: float) -> Vector2:
    return drop.origin+drop.velocity*(0.14*(1.0-exp(-time/0.14)))+Vector2(0,90*time*time)

func _draw() -> void:
    if age < 0.0: return
    for drop: Dictionary in droplets:
        var t := age-float(drop.delay)
        var life: float = drop.life
        if t < 0 or t >= life: continue
        var alpha := 1.0-smoothstep(life*0.48,life,t)
        var direction: Vector2 = drop.velocity.normalized()
        var normal := Vector2(-direction.y,direction.x)
        var size: float = drop.size*(1.0-0.65*smoothstep(life*0.40,life,t))
        var center := _drop_position(drop,t)
        var polygon := PackedVector2Array()
        for i in 7:
            var theta := TAU*float(i)/7
            var irregular := 1.0+0.16*sin(float(i)*4.1+float(drop.size))
            polygon.append(center+(direction*cos(theta)*1.8+normal*sin(theta))*size*irregular)
        var gray: float = drop.gray
        draw_colored_polygon(polygon,Color(gray,gray,gray,alpha))
