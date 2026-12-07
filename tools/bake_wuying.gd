extends "res://tools/bake_huilan.gd"
## Bake approved preview 008. Reuses the normal attack's atlas packer and hit source.
const WUYING_SOURCE := "res://tools/wuying_source/"
const PART_NAMES := ["body","face","eye","clothing","hair"]

func run() -> void:
	OS.low_processor_usage_mode = false
	destination = "res://assets/battle/wuying/"
	atlas_prefix = "wuying"
	DirAccess.make_dir_recursive_absolute(destination)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1200,1100)
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var motion = load(WUYING_SOURCE+"motion.gd").new()
	var sequence = load(WUYING_SOURCE+"sequence.gd").new()
	var clone_motion = load(WUYING_SOURCE+"clone_motion.gd").new()
	var ink = load(WUYING_SOURCE+"ink.gd").new()
	ink.motion = motion
	ink.position = ORIGIN
	viewport.add_child(ink)
	ink.draw_impact = false
	for frame in 321:
		# Sample the right side of each clock tick, matching playback's accumulated
		# time and avoiding a one-frame leftover exactly at a scar's lifetime end.
		ink.sample(frame/100.0+0.000000001,360.0)
		ink.front.hide()
		await capture("back")
		ink.back.hide()
		ink.front.show()
		await capture("front")
		ink.back.show()
		if frame%80 == 0: print("BAKING wuying ink ",frame,"/320")
	ink.position = ORIGIN-Vector2(360,0)
	ink.draw_impact = true
	for frame in 143:
		ink.sample(1.78+frame/100.0+0.000000001,360.0)
		ink.front.hide()
		ink.back.hide()
		await capture("impact")
	for track: String in records: pack(track)
	var frames: Array = []
	for frame in 321:
		var t := frame/100.0
		var p: Vector2 = motion.root(t)
		var airborne := clampf(-p.y/175.0,0,1)
		var alpha: float = motion.opacity(t)
		var clones: Array = []
		for cut: Dictionary in sequence.cuts:
			var age: float = t-float(cut.time)
			var travel: float = cut.travel
			if age < 0 or age >= travel or t >= 1.56:
				clones.append(null)
				continue
			var u := clampf(age/travel,0,1)
			var d: Vector2 = cut.d
			var pos: Vector2 = sequence.point(cut,sequence.progress(cut,age))-d*35-Vector2(0,25)
			var facing := -1.0 if d.x < 0 else 1.0
			var transform := Transform2D((d*facing).angle(),Vector2(facing,1)*float(sequence.config.clone_scale),0,pos)
			clones.append({"pose":clampi(roundi(u*60),0,60),"transform":transform,"alpha":0.90*smoothstep(0,0.13,u)*(1-smoothstep(0.80,1,u)),"dissolve":smoothstep(0.67,1,u),"z":0 if u < 0.40 else 6})
		frames.append({"attacker":[frame,p.x,p.y,lerpf(1,0.65,airborne),lerpf(1,0.70,airborne),lerpf(1,0.30,airborne)*alpha,alpha],"back":records.back[frame],"front":records.front[frame],"clones":clones})
	for part: String in PART_NAMES:
		var clip := make_clip(motion,part,321,100.0)
		clip.frames = frames
		clip.contact_frame = 178
		clip.release_frame = 192
		assert(ResourceSaver.save(clip,destination+"wuying_"+part+"_001.res",ResourceSaver.FLAG_COMPRESS) == OK)
		var clone_clip := make_clip(clone_motion,part,61,60.0)
		assert(ResourceSaver.save(clone_clip,destination+"wuying_clone_"+part+"_001.res",ResourceSaver.FLAG_COMPRESS) == OK)
	var old: Resource = load(WUYING_SOURCE+"defender_reference_001.res")
	var reaction := Clip.new()
	reaction.columns = old.columns
	reaction.rows = old.rows
	reaction.contact_frame = 178
	reaction.release_frame = 192
	reaction.ink_angle_degrees = -90
	var original_move := Motion.new()
	original_move.duration = 2.0
	original_move.contact_time = 1.10
	original_move.hitstop = 0.14
	var poses := {}
	for frame in 321:
		var age := maxf(0,frame/100.0-1.78)
		var phase: float = original_move.phase_at(minf(2.0,1.10+age),true)
		var index := floori(old.frame_cursor(phase)+0.00001)
		var key: Array = old.frames[old.pose_frame(phase,index)].defender.duplicate()
		var old_pose := int(key[0])
		if not poses.has(old_pose):
			poses[old_pose] = reaction.vertices.size()
			reaction.vertices.append(old.vertices[old_pose])
		key[0] = poses[old_pose]
		reaction.frames.append({"defender":key,"impact":records.impact[frame-178] if frame >= 178 else null})
	assert(ResourceSaver.save(reaction,destination+"wuying_reaction_001.res",ResourceSaver.FLAG_COMPRESS) == OK)
	var move := Motion.new()
	move.move_id = "wuying"
	move.duration = float(motion.config.duration)
	move.contact_time = float(motion.config.contact)
	move.hitstop = float(motion.config.hitstop)
	move.contact_offset = Vector2.ZERO
	move.strike_degrees = -90
	for cut: Dictionary in sequence.cuts:
		move.camera_impulses.append(Vector4(float(cut.hit_time)/move.contact_time,float(cut.travel)*0.22/move.contact_time,float(cut.travel)*0.66/move.contact_time,rad_to_deg(Vector2(cut.d).angle())))
	assert(ResourceSaver.save(move,destination+"wuying_motion_001.tres") == OK)
	print("BAKE_COMPLETE wuying: 321 body samples, 61 clone poses, six directional camera pulses")
	quit()

func make_clip(motion: RefCounted, part: String, count: int, rate: float) -> Resource:
	var clip := Clip.new()
	clip.columns = 19
	clip.rows = 23
	for frame in count:
		var points := PackedVector2Array()
		for y in clip.rows:
			for x in clip.columns:
				points.append(motion.map_point(Vector2(float(x)/(clip.columns-1),float(y)/(clip.rows-1))*290.0,frame/rate,part))
		clip.vertices.append(points)
	return clip

func window_contours(image: Image) -> Array[PackedVector2Array]:
	# Input coverage can be coarser than the visible brush grain. Downsampling and
	# expanding its mask avoids tracing thousands of tiny loops in the return wash.
	var coarse := image.duplicate() as Image
	coarse.resize(ceili(image.get_width()/2.0),ceili(image.get_height()/2.0),Image.INTERPOLATE_BILINEAR)
	var padded := Image.create(coarse.get_width()+8,coarse.get_height()+8,false,Image.FORMAT_RGBA8)
	padded.blit_rect(coarse,Rect2i(Vector2i.ZERO,coarse.get_size()),Vector2i(4,4))
	var mask := BitMap.new()
	mask.create_from_image_alpha(padded,0.003)
	var bounds := Rect2i(Vector2i.ZERO,padded.get_size())
	mask.grow_mask(2,bounds)
	var result: Array[PackedVector2Array] = []
	for polygon in mask.opaque_to_polygons(bounds,1.0):
		result.append(Transform2D(Vector2(2,0),Vector2(0,2),Vector2(-8,-8))*polygon)
	return result
