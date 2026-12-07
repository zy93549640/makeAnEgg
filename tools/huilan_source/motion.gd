extends RefCounted
var config: Dictionary
var contact_tip := Vector2(312.5,-10.5)
var cut_radius := 0.0
var cut_angle := 0.0
const SOURCE_UV := Vector2(245.0/290.0,210.0/290.0)

func _init() -> void:
    config = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir()+"/motion_config.json"))
    var delta := contact_tip-flank(0.72)
    var elliptical := Vector2(delta.x,(delta.y+14.0)/0.65)
    cut_radius = elliptical.length()
    cut_angle = rad_to_deg(elliptical.angle())

func state(time: float) -> Array:
    var t := clampf(time,0.0,1.4)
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
    return [360.0,1.0,0.0,0.0,1.0,0.0]

func _slope(keys: Array, i: int, j: int) -> float:
    if i == 0 or i == keys.size()-1: return 0.0
    var a: Array = keys[i-1]
    var b: Array = keys[i]
    var c: Array = keys[i+1]
    var before := (float(b[j])-float(a[j]))/(float(b[0])-float(a[0]))
    var after := (float(c[j])-float(b[j]))/(float(c[0])-float(b[0]))
    if before*after <= 0.0: return 0.0
    return 2.0*before*after/(before+after)

func _raw_point(p: Vector2, key: Array, part: String, time: float) -> Vector2:
    var roll: float = key[0]
    var sy: float = key[1]
    var bend: float = key[2]
    var twist: float = key[3]
    var v := clampf((282.0-p.y)/210.0,0,1)
    var head := smoothstep(0.16,0.85,v)
    var q := p-Vector2(145,170)
    # The head, middle and lower mass follow a curved axis, not one rotating card.
    q.y *= sy
    q.x *= pow(1.0/sy,0.80)*(1.0-0.18*absf(twist)*head)
    q.x += bend*v*v+twist*20.0*head
    q.y += absf(bend)*0.11*head
    q = (q-Vector2(0,-24)).rotated(deg_to_rad(bend*0.32*head))+Vector2(0,-24)
    if part == "eye" or part == "face":
        q.x += twist*12.0*head
        q.x *= 1.0-0.12*absf(twist)*head
    if part == "hair" or part == "clothing":
        var lag: Array = state(maxf(time-(0.025 if part == "hair" else 0.012),0.0))
        var delay := clampf(float(lag[0])-roll,-28.0,28.0)
        if time >= 0.72 and time <= 0.80: delay = clampf(float(state(0.695)[0])-roll,-28,28)
        var weight := pow(head,1.65) if part == "hair" else (1.0-head)*0.28
        q = (q-Vector2(0,8)).rotated(deg_to_rad(delay*weight))+Vector2(0,8)
        q.x += (float(lag[2])-bend)*weight*0.14
    return Vector2(145,170)+q.rotated(deg_to_rad(roll))

func map_point(p: Vector2, time: float, part := "body") -> Vector2:
    var key: Array = state(time)
    var mapped := _raw_point(p,key,part,time)
    var bottom := _raw_point(Vector2(145,282),key,"body",time)
    var upper := mapped+(Vector2(145,282)-bottom)
    var height := clampf((282.0-p.y)/210.0,0,1)
    # The lower band remains planted while torque travels into the upper mass.
    var lower_width := lerpf(1.0,pow(1.0/float(key[1]),0.32),1.0-height)
    var lower := Vector2(145+(p.x-145)*lower_width,282+(p.y-282)*lerpf(1.0,float(key[1]),0.35))
    var planted := lower.lerp(upper,smoothstep(0.0,0.70,height))
    var usual := mapped.lerp(planted,float(key[4]))
    return usual.lerp(_sweep_body(p,time,part),sweep_weight(time))

func sweep_weight(time: float) -> float:
    return smoothstep(0.42,0.49,time)*(1.0-smoothstep(0.84,0.91,time))

func _sweep_body(p: Vector2, time: float, part: String) -> Vector2:
    var sample_time := 0.72 if time >= 0.72 and time <= 0.80 else time
    var key: Array = state(sample_time)
    var yaw: float = key[3]
    var h := clampf((282.0-p.y)/210.0,0,1)
    var upper := smoothstep(0.02,0.78,h)
    var middle := sin(PI*clampf(h,0,1))
    var row_yaw := yaw
    # Horizontal lag in the upper mass and accessories makes the body wind and release.
    if part == "hair": row_yaw = float(state(maxf(sample_time-0.024,0))[3])
    elif part == "clothing": row_yaw = lerpf(yaw,float(state(maxf(sample_time-0.012,0))[3]),0.3)
    var breadth := 1.04-0.18*absf(row_yaw)*upper
    var x := 145+(p.x-145)*breadth
    x += row_yaw*(42.0*upper+16.0*middle)
    # Faces turn across the rounded body instead of rotating the whole drawing upward.
    if part == "eye" or part == "face":
        x += sin(yaw*0.9)*19.0*upper
        x = 145+(x-145)*(1.0-0.08*absf(yaw)*upper)
    var y := 282+(p.y-282)*float(key[1])
    y += 1.5*sin(yaw)*middle
    return Vector2(x,y)

func source_uv(time: float) -> Vector2:
    # Lower torso emission; approved body poses are unchanged.
    return SOURCE_UV.lerp(Vector2(215.0/290.0,205.0/290.0),sweep_weight(time))

func edge_relative(t: float) -> Vector2:
    var key: Array = state(t)
    var side := (map_point(source_uv(t)*290.0,t)-Vector2(145,145))*0.5
    if t >= 0.40 and t <= 0.88:
        var angle := 150.0
        var radius := 28.0
        if t < 0.60:
            radius = lerpf(18,45,smoothstep(0.40,0.60,t))
            angle = lerpf(110,150,smoothstep(0.40,0.60,t))
        elif t <= 0.72:
            var u := clampf((t-0.60)/0.12,0,1)
            var release := u*u*(3.0-2.0*u)
            angle = lerpf(150,cut_angle,release)
            radius = lerpf(45,cut_radius,pow(u,1.3))
        elif t <= 0.80:
            angle = cut_angle
            radius = cut_radius
        else:
            var u := smoothstep(0.80,0.88,t)
            angle = lerpf(cut_angle,-65,u)
            radius = lerpf(cut_radius,150,u)
        return side+Vector2(cos(deg_to_rad(angle))*radius,sin(deg_to_rad(angle))*radius*0.65-14)
    return side+Vector2(float(key[5]),0).rotated(deg_to_rad(float(key[0])-55.0))

func root(time: float) -> Vector2:
    var t := clampf(time,0,1.4)
    if t < 0.10: return Vector2(-10*smoothstep(0,0.10,t),0)
    if t >= 0.40 and t <= 0.88: return Vector2(float(config.plant_x),0)
    if t >= 1.32: return Vector2.ZERO
    for seg: Array in config.root_segments:
        if t >= float(seg[0]) and t <= float(seg[1]):
            var a := Vector2(seg[2][0],seg[2][1])
            return a.bezier_interpolate(Vector2(seg[3][0],seg[3][1]),Vector2(seg[4][0],seg[4][1]),Vector2(seg[5][0],seg[5][1]),(t-float(seg[0]))/(float(seg[1])-float(seg[0])))
    return Vector2.ZERO
func pose(time: float) -> Array:
    var p := root(time)
    var key := state(time)
    return [p.x,p.y,key[1],key[2],key[0]]

func flow_clock(time: float) -> float:
    return time if time < 0.72 else (0.72 if time <= 0.80 else time-0.08)

func flow_time(clock: float) -> float:
    return clock if clock <= 0.72 else clock+0.08

func force_point(clock: float, distance := 360.0) -> Vector2:
    var t := flow_time(clock)
    var p := root(t)+edge_relative(t)
    p.x *= distance/360.0
    return p

func flank(time: float, distance := 360.0) -> Vector2:
    var p := root(time)+(map_point(source_uv(time)*290.0,time)-Vector2(145,145))*0.5
    p.x *= distance/360.0
    return p

func cut_curve(u: float, time: float, distance := 360.0) -> Vector2:
    var reference := flank(0.72)
    var contact := contact_tip
    var point: Vector2
    if u <= 0.30:
        var tail := Vector2(92,38)
        point = tail.bezier_interpolate(tail+Vector2(48,10),reference+Vector2(-86,15.48),reference,clampf(u/0.30,0,1))
    elif u <= 0.55:
        var handle := (contact-reference).length()/3.0
        var tangent := Vector2(1,-0.18).normalized()*handle
        point = reference.bezier_interpolate(reference+tangent,contact-tangent,contact,clampf((u-0.30)/0.25,0,1))
    else:
        point = contact.bezier_interpolate(contact+Vector2(95,-17.1),Vector2(487,-45),Vector2(555,-105),clampf((u-0.55)/0.45,0,1))
    var key: Array = state(time)
    var bank := deg_to_rad((1.15-float(key[3]))*3.8)
    point = flank(time)+(point-reference).rotated(bank)
    point.x *= distance/360.0
    return point




