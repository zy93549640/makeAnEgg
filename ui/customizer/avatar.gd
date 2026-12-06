extends Control

const DYE := preload("res://ui/customizer/dye.gdshader")
const PARTS := [&"body", &"clothing", &"hair", &"eye", &"face"]

var _textures: Dictionary[String, Texture2D] = {}
var _base_images: Dictionary[Texture2D, Image] = {}

func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path)
	return _textures[path]

func base_image(texture: Texture2D) -> Image:
	if not _base_images.has(texture):
		_base_images[texture] = texture.get_image()
	return _base_images[texture]

func warm_catalog(catalog: Dictionary) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	# Hold strong references; distribute first-use loading across idle frames.
	for group in catalog.values():
		for style in group.styles:
			await get_tree().process_frame
			base_image(_texture(style.texture))
			for field in ["mask", "gray"]:
				if style.has(field): _texture(style[field])

func show_part(part: StringName, style: Dictionary, tint: Color) -> void:
	var layer := get_node(NodePath(part)) as TextureRect
	var dye := layer.material as ShaderMaterial
	if dye == null:
		dye = ShaderMaterial.new()
		dye.shader = DYE
		layer.material = dye
		dye.set_shader_parameter("part", PARTS.find(part))
	if layer.get_meta(&"style_id", "") != style.id:
		layer.texture = _texture(style.texture)
		dye.set_shader_parameter("use_mask", style.has("mask"))
		if style.has("mask"):
			dye.set_shader_parameter("dye_mask", _texture(style.mask))
		if style.has("gray"):
			dye.set_shader_parameter("gray_base", _texture(style.gray))
		layer.set_meta(&"style_id", style.id)
	var natural := Color.from_string(style.tone, Color.WHITE)
	dye.set_shader_parameter("original_tone", natural)
	dye.set_shader_parameter("pigment", tint)
	dye.set_shader_parameter("apply_dye", tint.to_html(false) != natural.to_html(false))
