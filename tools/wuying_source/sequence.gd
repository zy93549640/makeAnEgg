extends RefCounted
var config: Dictionary
var cuts: Array = []
var cut_config: Dictionary
var camera_peak := 0.0

func _init() -> void:
    config = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir()+"/sequence.json"))
    cut_config = JSON.parse_string(FileAccess.get_file_as_string("res://tools/huilan_source/cut_config.json"))
    camera_peak = float(load("res://data/attack_camera.json").data.impulses.wuying)
    var rng := RandomNumberGenerator.new()
    rng.seed = int(config.seed)
    for i: int in config.angles.size():
        var onset: float = config.onsets[i]
        var travel: float = config.travels[i]
        var d := Vector2.from_angle(deg_to_rad(float(config.angles[i])))
        var center := Vector2(360+rng.randf_range(-22,22),rng.randf_range(25,47))
        if i == 0: center = Vector2(360,30)
        var radius := rng.randf_range(float(config.radius_range[0]),float(config.radius_range[1]))
        var start := center-d*radius
        var end := center+d*radius
        var contact_ratio := pow((0.5-float(cut_config.initial_length_ratio))/(1-float(cut_config.initial_length_ratio)),1.0/float(cut_config.extension_power))
        cuts.append({"id":i,"time":onset,"travel":travel,"hit_time":onset+travel*contact_ratio,"center":center,"d":d,"start":start,"end":end,"width":rng.randf_range(12,19),"life":travel+float(config.scar_linger)})

func point(cut: Dictionary, u: float) -> Vector2:
    var start: Vector2 = cut.start
    var end: Vector2 = cut.end
    return start.lerp(end,u)

func progress(cut: Dictionary, age: float) -> float:
    return lerpf(float(cut_config.initial_length_ratio),1.0,pow(clampf(age/float(cut.travel),0,1),float(cut_config.extension_power)))

func gather_weight(t: float) -> float:
    return smoothstep(float(config.gather_start),float(config.gather_end),t)

func camera_nudge(t: float) -> Vector2:
    var result := Vector2.ZERO
    for cut: Dictionary in cuts:
        var hit: float = cut.hit_time
        var attack_span: float = cut.travel*0.22
        var tail_span: float = cut.travel*0.66
        var strength := smoothstep(hit-attack_span,hit,t)*(1-smoothstep(hit,hit+tail_span,t))
        var direction: Vector2 = cut.d
        # Camera travels with the cut, so the field moves in the opposite direction.
        result -= direction.normalized()*camera_peak*strength
    return result.limit_length(camera_peak)*(1-gather_weight(t))
