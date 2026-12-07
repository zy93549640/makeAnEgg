extends RefCounted
var config: Dictionary

func _init() -> void:
    config = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir()+"/timing_config.json"))

func authored(seconds: float) -> float:
    var t := clampf(seconds,0,float(config.duration))
    if t <= float(config.return_start): return t
    if t <= float(config.landing):
        return lerpf(float(config.return_start),float(config.authored_landing),inverse_lerp(float(config.return_start),float(config.landing),t))
    return lerpf(float(config.authored_landing),float(config.authored_duration),inverse_lerp(float(config.landing),float(config.duration),t))
