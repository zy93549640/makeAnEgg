extends "res://tools/huilan_source/motion.gd"
## Preview-only body articulation. Original avatar layers stay independently dyed.
func _init() -> void:
    config = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir()+"/motion.json"))

func state(time: float) -> Array:
    var t := clampf(time,0,3.2)
    var keys: Array = config.pose_keys
    for i in range(keys.size()-1):
        var a: Array = keys[i]
        var b: Array = keys[i+1]
        if t >= float(a[0]) and t <= float(b[0]):
            var span := float(b[0])-float(a[0])
            var u := (t-float(a[0]))/span
            var result: Array = []
            for j in range(1,a.size()):
                var m0 := _slope(keys,i,j)*span
                var m1 := _slope(keys,i+1,j)*span
                result.append((2*u*u*u-3*u*u+1)*float(a[j])+(u*u*u-2*u*u+u)*m0+(-2*u*u*u+3*u*u)*float(b[j])+(u*u*u-u*u)*m1)
            return result
    return [-360.0,1.0,0.0,0.0,1.0,0.0]

func map_point(p: Vector2, time: float, part := "body") -> Vector2:
    var t := 1.78 if time >= 1.78 and time < 1.92 else time
    var key: Array = state(t)
    var mapped := _raw_point(p,key,part,t)
    var bottom := _raw_point(Vector2(145,282),key,"body",t)
    var upper := mapped+(Vector2(145,282)-bottom)
    var height := clampf((282.0-p.y)/210.0,0,1)
    var lower := Vector2(145+(p.x-145)*pow(1.0/float(key[1]),0.25),282+(p.y-282)*lerpf(1.0,float(key[1]),0.35))
    var planted := lower.lerp(upper,smoothstep(0.0,0.70,height))
    var result := mapped.lerp(planted,float(key[4]))
    if t > 0.35 and t < 0.40:
        var collapse := smoothstep(0.35,0.40,t)
        result = Vector2(145,190)+(result-Vector2(145,190))*Vector2(1.0+0.65*collapse,1.0-0.95*collapse)
    if t >= 1.68 and t < 1.72:
        var appear := smoothstep(1.68,1.72,t)
        result = Vector2(145,225)+(result-Vector2(145,225))*Vector2(lerpf(0.4,1,appear),lerpf(0.65,1,appear))
    return result

func root(time: float) -> Vector2:
    var t := clampf(time,0,3.2)
    if t <= 0.18: return Vector2(-13*smoothstep(0,0.18,t),0)
    if t < 0.40:
        var u := (t-0.18)/0.22
        return Vector2(lerpf(-13,310,pow(u,1.55)),-12*sin(PI*u))
    if t < 1.68: return Vector2(360,45)
    if t < 1.78:
        var u := clampf((t-1.68)/0.10,0,1)
        return Vector2(360,lerpf(45,-175,pow(u,0.82)))
    if t <= 1.92: return Vector2(360,-175)
    if t < 3.0:
        var u := (t-1.92)/1.08
        return Vector2(360,-175).bezier_interpolate(Vector2(310,-212),Vector2(42,-180),Vector2.ZERO,u)
    return Vector2.ZERO

func opacity(time: float) -> float:
    if time < 0.40: return 1.0-smoothstep(0.36,0.40,time)
    if time < 1.68: return 0.0
    return smoothstep(1.68,1.705,time)

func ribbon_point(time: float) -> Vector2:
    # Sample travel rather than the rotating surface: smooth trailing curvature.
    var t := clampf(time,1.92,3.0)
    var u := (t-1.92)/1.08
    return root(t)+Vector2(18*(1.0-u),18-10*sin(PI*u))
