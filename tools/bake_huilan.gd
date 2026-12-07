extends SceneTree
## Rebuild the approved 011 motion and ink. No character art is baked into an atlas.
const Clip = preload("res://ui/battle/iron_sword_clip.gd")
const Atlas = preload("res://ui/battle/ink_atlas.gd")
const Motion = preload("res://ui/battle/attack_motion.gd")
const SOURCE := "res://tools/huilan_source/"
var destination := "res://assets/battle/huilan/"
var atlas_prefix := "huilan"
const ORIGIN := Vector2(450,500)
const PAGE_LIMIT := 4096
var viewport: SubViewport
var records := {"back":[],"front":[],"impact":[]}
var images := {"back":[],"front":[],"impact":[]}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	OS.low_processor_usage_mode = false
	DirAccess.make_dir_recursive_absolute(destination)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1200,850)
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var source = load(SOURCE+"attacker_preview.tscn").instantiate()
	viewport.add_child(source)
	source.position = ORIGIN
	source.show()
	var motion = source.motion
	var timing = source.timing
	var ink = source.ink
	for frame in 161:
		var seconds := frame/100.0
		var authored: float = timing.authored(seconds)
		var pose: Array = motion.pose(authored)
		ink.sample(seconds,360,Vector2(pose[0],pose[1]),Vector2(-47.5,-10.5),authored)
		var near_visible: bool = ink.arc.near_arc.visible
		ink.front.hide()
		ink.arc.near_arc.hide()
		await capture("back")
		ink.behind.hide()
		ink.arc.far_arc.hide()
		ink.front.show()
		ink.arc.near_arc.visible = near_visible
		await capture("front")
		ink.behind.show()
		if frame%40 == 0: print("BAKING attacker ",frame,"/160")
	source.hide()
	var cut = load(SOURCE+"cut_feedback.tscn").instantiate()
	viewport.add_child(cut)
	# Stamp placement is relative to AttackMotion's fixed contact, not a recoiling body.
	cut.position = ORIGIN-Vector2(-47.5,-10.5)
	cut.configure_brush(ink.brush,ink.material_ink.get_shader_parameter("brush_rect"))
	for frame in 89:
		cut.sample(frame/100.0)
		await capture("impact")
	for track: String in records: pack(track)
	for part: String in source.part_clips:
		var clip: Resource = source.part_clips[part]
		clip.contact_frame = 72
		clip.release_frame = 80
		clip.ink_angle_degrees = -56.0
		for frame in 161:
			var key: Array = motion.pose(timing.authored(frame/100.0))
			var airborne := clampf(-float(key[1])/130.0,0,1)
			clip.frames.append({"attacker":[frame,key[0],key[1],lerpf(1,0.68,airborne),lerpf(1,0.75,airborne),lerpf(1,0.38,airborne)],"back":records.back[frame],"front":records.front[frame]})
		assert(ResourceSaver.save(clip,destination+"huilan_"+part+"_001.res",ResourceSaver.FLAG_COMPRESS) == OK)
	var old: Resource = load(SOURCE+"defender_reference_001.res")
	var reaction := Clip.new()
	reaction.columns = old.columns
	reaction.rows = old.rows
	reaction.contact_frame = 72
	reaction.release_frame = 80
	reaction.ink_angle_degrees = -56.0
	var remap := {}
	var old_motion := Motion.new()
	old_motion.duration = 1.0
	old_motion.contact_time = 0.46
	old_motion.hitstop = 0.08
	for frame in 161:
		var age := maxf(0.0,frame/100.0-0.72)
		var phase: float = old_motion.phase_at(minf(1.0,0.46+age),true)
		var cursor: int = floori(old.frame_cursor(phase)+0.00001)
		var key: Array = old.frames[old.pose_frame(phase,cursor)].defender.duplicate()
		var original_pose := int(key[0])
		if not remap.has(original_pose):
			remap[original_pose] = reaction.vertices.size()
			reaction.vertices.append(old.vertices[original_pose])
		key[0] = remap[original_pose]
		reaction.frames.append({"defender":key,"impact":records.impact[frame-72] if frame >= 72 else null})
	assert(ResourceSaver.save(reaction,destination+"huilan_reaction_001.res",ResourceSaver.FLAG_COMPRESS) == OK)
	var move := Motion.new()
	move.move_id = "huilan"
	move.duration = float(timing.config.duration)
	move.contact_time = float(timing.config.contact)
	move.hitstop = float(timing.config.hitstop)
	move.contact_offset = Vector2(-47.5,-10.5)
	move.strike_degrees = -56.0
	assert(ResourceSaver.save(move,destination+"huilan_motion_001.tres") == OK)
	print("BAKE_COMPLETE: 161 body samples, 100Hz ink, unchanged defender recovery")
	quit()

func capture(track: String) -> void:
	await RenderingServer.frame_post_draw
	var full := viewport.get_texture().get_image()
	var bounds := full.get_used_rect()
	if bounds.size == Vector2i.ZERO:
		records[track].append(null)
		return
	var image := full.get_region(bounds)
	var id: int = images[track].size()
	images[track].append({"image":image,"contours":window_contours(image)})
	records[track].append([id,Transform2D(0,Vector2(bounds.position)-ORIGIN),1.0])

func window_contours(image: Image) -> Array[PackedVector2Array]:
	# The native window needs coverage, not a polygon for each transparent brush grain.
	# Join nearby pixels before tracing, preserving blank space between separate effects.
	var padded := Image.create(image.get_width()+8,image.get_height()+8,false,Image.FORMAT_RGBA8)
	padded.blit_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),Vector2i(4,4))
	var mask := BitMap.new()
	mask.create_from_image_alpha(padded,0.005)
	var bounds := Rect2i(Vector2i.ZERO,padded.get_size())
	mask.grow_mask(2,bounds)
	var result: Array[PackedVector2Array] = []
	for polygon in mask.opaque_to_polygons(bounds,0.8):
		for expanded in Geometry2D.offset_polygon(polygon,0.8,Geometry2D.JOIN_ROUND):
			result.append(Transform2D(0,Vector2(-4,-4))*expanded)
	return result

func pack(track: String) -> void:
	var atlas := Atlas.new()
	var pages: Array[Image] = []
	var extents: Array[Vector2i] = []
	var page := -1
	var cursor := Vector2i.ZERO
	var row_height := 0
	for item: Dictionary in images[track]:
		var image: Image = item.image
		var size := image.get_size()+Vector2i(4,4)
		assert(size.x <= PAGE_LIMIT and size.y <= PAGE_LIMIT)
		if cursor.x+size.x > PAGE_LIMIT:
			cursor = Vector2i(0,cursor.y+row_height)
			row_height = 0
		if page < 0 or cursor.y+size.y > PAGE_LIMIT:
			pages.append(Image.create(PAGE_LIMIT,PAGE_LIMIT,false,Image.FORMAT_RGBA8))
			extents.append(Vector2i.ZERO)
			page += 1
			cursor = Vector2i.ZERO
			row_height = 0
		var origin := cursor+Vector2i(2,2)
		pages[page].blit_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),origin)
		atlas.stamps.append({"page":page,"region":Rect2(origin,image.get_size()),"contours":item.contours})
		extents[page] = extents[page].max(cursor+size)
		cursor.x += size.x
		row_height = maxi(row_height,size.y)
	for i in pages.size():
		var path := destination+"ink_"+atlas_prefix+"_"+track+"_%03d.png"%(i+1)
		assert(pages[i].get_region(Rect2i(Vector2i.ZERO,extents[i])).save_png(path) == OK)
		# Resource paths bind imported PNGs after the import pass; no duplicate embedded textures.
		var texture := ImageTexture.create_from_image(Image.create(1,1,false,Image.FORMAT_RGBA8))
		texture.take_over_path(path)
		atlas.pages.append(texture)
	atlas.texture = atlas.pages[0]
	assert(ResourceSaver.save(atlas,destination+"ink_"+atlas_prefix+"_"+track+"_001.res",ResourceSaver.FLAG_COMPRESS) == OK)
	print("PACKED ",track," stamps=",atlas.stamps.size()," pages=",pages.size()," sizes=",extents)
