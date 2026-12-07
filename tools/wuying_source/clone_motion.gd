extends "res://tools/huilan_source/motion.gd"

func _init() -> void:
    config = {"pose_keys":[
        [0.0,-10,0.82,-38,-0.55,0,0],
        [0.18,12,1.12,14,-0.05,0,0],
        [0.48,28,0.97,42,0.90,0,0],
        [0.68,8,0.91,7,0.25,0,0],
        [0.86,-12,0.83,-21,-0.40,0,0],
        [1.0,-18,0.76,-30,-0.55,0,0]]}

func map_point(p: Vector2, t: float, part := "body") -> Vector2:
    return _raw_point(p,state(t),part,t)-Vector2(145,145)
