class_name TrackBuilder
extends Node3D
## Builds the 3D track meshes, dedicated pit lane, grandstands, billboards,
## trackside scenery, lighting, sky dome, searchlights and fireworks for a BakedTrack.

var track: TrackData.BakedTrack
var sky_cylinder: MeshInstance3D
var start_lights: Array[StandardMaterial3D] = []
var crowd_mats: Array[StandardMaterial3D] = []
var searchlights: Array[Node3D] = []
var blimp: Node3D
var _firework_timer := 0.0
var _fireworks: Array = [] # [{node, vel, life, max_life, burst, color, particles}]
var _flash_sprites: Array[Sprite3D] = []
var _time := 0.0
var _flare_tex: Texture2D
var _rng := RandomNumberGenerator.new()


func build(baked: TrackData.BakedTrack, suit_color: Color) -> void:
	track = baked
	_rng.seed = 4200 + track.def.id.hash()
	_flare_tex = Game.tex("flare.png")

	_build_environment()
	_build_sky_cylinder()
	_build_ground_plane()
	_build_road_and_curbs()
	_build_walls_and_fences()
	_build_pit_lane(suit_color)
	_build_start_gantry()
	_build_scenery()


func _build_environment() -> void:
	var def := track.def
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = def.sky_top
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = def.ambient
	env.ambient_light_energy = float(def.ambient_energy)
	env.fog_enabled = true
	env.fog_light_color = def.fog_color
	env.fog_density = float(def.fog_density)
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = (def.theme == "night" or def.theme == "twilight")
	env.glow_intensity = 0.55
	env.glow_bloom = 0.25
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = def.sun_color
	sun.light_energy = float(def.sun_energy)
	var rot: Vector3 = def.sun_rot
	sun.rotation_degrees = rot
	sun.shadow_enabled = false # keep 60fps rock-solid on mobile GL Compatibility
	add_child(sun)


func _build_sky_cylinder() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 950.0
	mesh.bottom_radius = 950.0
	mesh.height = 460.0
	mesh.radial_segments = 36
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Game.tex(track.def.backdrop, false)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mat.disable_fog = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	sky_cylinder = mi

	# Seamless unshaded cap closing the top rim (avoids tonemap/sRGB mismatch with Environment bg)
	var cap := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 955.0
	dm.bottom_radius = 955.0
	dm.height = 1.0
	dm.radial_segments = 36
	cap.mesh = dm
	var mat_cap := StandardMaterial3D.new()
	mat_cap.albedo_color = track.def.sky_top
	mat_cap.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_cap.disable_fog = true
	mat_cap.cull_mode = BaseMaterial3D.CULL_DISABLED
	cap.material_override = mat_cap
	cap.position = Vector3(0, 229.5, 0)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky_cylinder.add_child(cap)


func _build_ground_plane() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400.0, 2400.0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = Vector3(-250.0, -0.45, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Game.tex(track.def.ground_tex, true)
	mat.uv1_scale = Vector3(120.0, 120.0, 1.0)
	mat.roughness = 0.95
	mi.material_override = mat
	add_child(mi)


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2, nrm: Vector3) -> void:
	st.set_normal(nrm)
	st.set_uv(uva); st.add_vertex(a)
	st.set_uv(uvd); st.add_vertex(d)
	st.set_uv(uvc); st.add_vertex(c)
	st.set_uv(uva); st.add_vertex(a)
	st.set_uv(uvc); st.add_vertex(c)
	st.set_uv(uvb); st.add_vertex(b)


func _build_road_and_curbs() -> void:
	var st_road := SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb := SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_stripe := SurfaceTool.new()
	st_stripe.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n := track.count
	var step := track.step
	for i in n:
		var i1 := (i + 1) % n
		var p0 := track.pos[i]; var p1 := track.pos[i1]
		var r0 := track.right[i]; var r1 := track.right[i1]
		var u0 := track.up[i]; var u1 := track.up[i1]
		var w0 := track.width[i]; var w1 := track.width[i1]
		var v0 := float(i) * step / 14.0
		var v1 := float(i + 1) * step / 14.0
		var nrm := (u0 + u1).normalized()

		# Road surface (slightly wider by 1.2m shoulder)
		var l0 := p0 - r0 * (w0 + 1.2)
		var rr0 := p0 + r0 * (w0 + 1.2)
		var l1 := p1 - r1 * (w1 + 1.2)
		var rr1 := p1 + r1 * (w1 + 1.2)
		_add_quad(st_road, l0, rr0, rr1, l1, Vector2(0, v0), Vector2(2.0, v0), Vector2(2.0, v1), Vector2(0, v1), nrm)

		# White edge stripes & dashed center line
		for side_v in [-1.0, 1.0]:
			var side := float(side_v)
			var sl0 := p0 + r0 * (side * (w0 - 0.55)) + u0 * 0.03
			var sr0 := p0 + r0 * (side * (w0 - 0.15)) + u0 * 0.03
			var sl1 := p1 + r1 * (side * (w1 - 0.55)) + u1 * 0.03
			var sr1 := p1 + r1 * (side * (w1 - 0.15)) + u1 * 0.03
			if side < 0.0:
				_add_quad(st_stripe, sr0, sl0, sl1, sr1, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, nrm)
			else:
				_add_quad(st_stripe, sl0, sr0, sr1, sl1, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, nrm)
		if (i % 4) < 2:
			var cl0 := p0 - r0 * 0.14 + u0 * 0.03
			var cr0 := p0 + r0 * 0.14 + u0 * 0.03
			var cl1 := p1 - r1 * 0.14 + u1 * 0.03
			var cr1 := p1 + r1 * 0.14 + u1 * 0.03
			_add_quad(st_stripe, cl0, cr0, cr1, cl1, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, nrm)

		# Curbs on corners (or inside of oval)
		var is_corner := absf(track.curv[i]) > 0.0022
		if is_corner:
			var cv0 := float(i) * step / 6.0
			var cv1 := float(i + 1) * step / 6.0
			for side_v in [-1.0, 1.0]:
				var side := float(side_v)
				var in0 := p0 + r0 * (side * (w0 - 0.1)) + u0 * 0.04
				var out0 := p0 + r0 * (side * (w0 + 1.5)) + u0 * 0.18
				var in1 := p1 + r1 * (side * (w1 - 0.1)) + u1 * 0.04
				var out1 := p1 + r1 * (side * (w1 + 1.5)) + u1 * 0.18
				if side < 0.0:
					_add_quad(st_curb, out0, in0, in1, out1, Vector2(cv0, 0), Vector2(cv0, 1), Vector2(cv1, 1), Vector2(cv1, 0), nrm)
				else:
					_add_quad(st_curb, in0, out0, out1, in1, Vector2(cv0, 0), Vector2(cv0, 1), Vector2(cv1, 1), Vector2(cv1, 0), nrm)

	var m_road := MeshInstance3D.new()
	m_road.mesh = st_road.commit()
	var mat_road := StandardMaterial3D.new()
	mat_road.albedo_texture = Game.tex("asphalt.png", true)
	mat_road.roughness = 0.85
	m_road.material_override = mat_road
	add_child(m_road)

	var m_curb := MeshInstance3D.new()
	m_curb.mesh = st_curb.commit()
	var mat_curb := StandardMaterial3D.new()
	mat_curb.albedo_texture = Game.tex(track.def.curb_tex, true)
	mat_curb.roughness = 0.75
	m_curb.material_override = mat_curb
	add_child(m_curb)

	var m_stripe := MeshInstance3D.new()
	m_stripe.mesh = st_stripe.commit()
	var mat_stripe := StandardMaterial3D.new()
	mat_stripe.albedo_color = Color(0.95, 0.95, 0.92)
	mat_stripe.roughness = 0.6
	m_stripe.material_override = mat_stripe
	add_child(m_stripe)

	# Checkered start/finish line across the road
	var st_sf := SurfaceTool.new()
	st_sf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d0 := track.sample(0.0)
	var d1 := track.sample(4.0)
	var sw: float = d0.width
	_add_quad(st_sf,
		d0.pos - d0.right * sw + d0.up * 0.05,
		d0.pos + d0.right * sw + d0.up * 0.05,
		d1.pos + d1.right * sw + d1.up * 0.05,
		d1.pos - d1.right * sw + d1.up * 0.05,
		Vector2(0, 0), Vector2(6, 0), Vector2(6, 1), Vector2(0, 1), d0.up)
	var m_sf := MeshInstance3D.new()
	m_sf.mesh = st_sf.commit()
	var mat_sf := StandardMaterial3D.new()
	mat_sf.albedo_texture = Game.tex("checker.png", true)
	m_sf.material_override = mat_sf
	add_child(m_sf)


func _build_walls_and_fences() -> void:
	var st_wall := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_fence := SurfaceTool.new()
	st_fence.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n := track.count
	var step := track.step
	var h_wall := 1.45
	var h_fence := 3.4
	for i in n:
		var i1 := (i + 1) % n
		var s_mid := float(i) * step
		var p0 := track.pos[i]; var p1 := track.pos[i1]
		var r0 := track.right[i]; var r1 := track.right[i1]
		var u0 := track.up[i]; var u1 := track.up[i1]
		var w0 := track.width[i]; var w1 := track.width[i1]
		var uv0 := float(i) * step / 8.0
		var uv1 := float(i + 1) * step / 8.0

		for side_v in [-1.0, 1.0]:
			var side := float(side_v)
			# Skip inner wall where pit lane opens up!
			var pit_b := track.pit_blend(s_mid)
			if side == track.pit_side and pit_b > 0.05:
				continue
			var off0 := side * (w0 + 2.2)
			var off1 := side * (w1 + 2.2)
			var b0 := p0 + r0 * off0
			var b1 := p1 + r1 * off1
			var t0 := b0 + u0 * h_wall
			var t1 := b1 + u1 * h_wall
			var face_nrm := -r0 * side
			if side > 0.0:
				_add_quad(st_wall, b0, t0, t1, b1, Vector2(uv0, 1), Vector2(uv0, 0), Vector2(uv1, 0), Vector2(uv1, 1), face_nrm)
			else:
				_add_quad(st_wall, b1, t1, t0, b0, Vector2(uv1, 1), Vector2(uv1, 0), Vector2(uv0, 0), Vector2(uv0, 1), face_nrm)
			# Outer catch fence
			if side > 0.0:
				var f0 := t0 + u0 * h_fence
				var f1 := t1 + u1 * h_fence
				_add_quad(st_fence, t0, f0, f1, t1, Vector2(uv0, 1), Vector2(uv0, 0), Vector2(uv1, 0), Vector2(uv1, 1), face_nrm)

	var m_wall := MeshInstance3D.new()
	m_wall.mesh = st_wall.commit()
	var mat_wall := StandardMaterial3D.new()
	mat_wall.albedo_texture = Game.tex("wall.png", true)
	mat_wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_wall.material_override = mat_wall
	add_child(m_wall)

	var m_fence := MeshInstance3D.new()
	m_fence.mesh = st_fence.commit()
	var mat_fence := StandardMaterial3D.new()
	mat_fence.albedo_texture = Game.tex("fence.png", true)
	mat_fence.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat_fence.alpha_scissor_threshold = 0.4
	mat_fence.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_fence.material_override = mat_fence
	add_child(m_fence)


func _build_pit_lane(suit_color: Color) -> void:
	var st_pit := SurfaceTool.new()
	st_pit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_div := SurfaceTool.new()
	st_div.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n := track.count
	var step := track.step
	var side := track.pit_side
	for i in n:
		var s0 := float(i) * step
		var s1 := float((i + 1) % n) * step
		var b0 := track.pit_blend(s0)
		var b1 := track.pit_blend(s1)
		if b0 <= 0.01 and b1 <= 0.01:
			continue
		var i1 := (i + 1) % n
		var p0 := track.pos[i]; var p1 := track.pos[i1]
		var r0 := track.right[i]; var r1 := track.right[i1]
		var u0 := track.up[i]; var u1 := track.up[i1]
		var c0 := track.pit_lane_center(s0)
		var c1 := track.pit_lane_center(s1)
		var pw := 5.2
		var a0 := p0 + r0 * (c0 - pw) + u0 * 0.02
		var d0 := p0 + r0 * (c0 + pw) + u0 * 0.02
		var a1 := p1 + r1 * (c1 - pw) + u1 * 0.02
		var d1 := p1 + r1 * (c1 + pw) + u1 * 0.02
		var v0 := float(i) * step / 12.0
		var v1 := float(i + 1) * step / 12.0
		_add_quad(st_pit, a0, d0, d1, a1, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1), u0)

		# Low dividing wall between main track and pit lane (only in the middle 65% so entry/exit are open)
		if b0 > 0.92 and b1 > 0.92:
			var div_lat0 := side * (track.width[i] + 1.8)
			var div_lat1 := side * (track.width[i1] + 1.8)
			var wb0 := p0 + r0 * div_lat0
			var wb1 := p1 + r1 * div_lat1
			var wt0 := wb0 + u0 * 1.15
			var wt1 := wb1 + u1 * 1.15
			_add_quad(st_div, wb0, wt0, wt1, wb1, Vector2(v0, 1), Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), -r0 * side)

	var m_pit := MeshInstance3D.new()
	m_pit.mesh = st_pit.commit()
	var mat_pit := StandardMaterial3D.new()
	mat_pit.albedo_texture = Game.tex("concrete.png", true)
	mat_pit.albedo_color = Color(0.75, 0.75, 0.78)
	m_pit.material_override = mat_pit
	add_child(m_pit)

	var m_div := MeshInstance3D.new()
	m_div.mesh = st_div.commit()
	var mat_div := StandardMaterial3D.new()
	mat_div.albedo_texture = Game.tex("wall.png", true)
	mat_div.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_div.material_override = mat_div
	add_child(m_div)

	# Pit garages along the inside of the pit lane
	var mat_gar := StandardMaterial3D.new()
	mat_gar.albedo_texture = Game.tex("garage.png", true)
	var mat_roof := StandardMaterial3D.new()
	mat_roof.albedo_color = Color(0.22, 0.24, 0.3)
	var gar_count := 8
	for g in gar_count:
		var gs := track.wrap_s(track.pit_box_s + (float(g) - 3.5) * 14.0)
		if track.pit_blend(gs) < 0.8:
			continue
		var d := track.sample(gs)
		var g_lat := track.pit_lane_center(gs) + side * 8.0
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(6.5, 4.6, 12.5)
		box.mesh = bm
		box.material_override = mat_gar
		box.transform = _frame_at(d, g_lat, 2.3)
		add_child(box)

	# Yellow highlighted Player Pit Box with checkered border (no crew figures)
	var pb := track.sample(track.pit_box_s)
	var pb_lat := track.pit_lane_center(track.pit_box_s)
	var border := MeshInstance3D.new()
	var br_m := BoxMesh.new()
	br_m.size = Vector3(4.8, 0.06, 9.8)
	border.mesh = br_m
	var mat_chk := StandardMaterial3D.new()
	mat_chk.albedo_texture = Game.tex("checker.png", true)
	mat_chk.uv1_scale = Vector3(3.0, 2.0, 1.0)
	border.material_override = mat_chk
	border.transform = _frame_at(pb, pb_lat, 0.04)
	add_child(border)

	var pad := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(3.8, 0.08, 8.6)
	pad.mesh = pm
	var mat_pad := StandardMaterial3D.new()
	mat_pad.albedo_color = Color(1.0, 0.82, 0.05)
	mat_pad.emission_enabled = true
	mat_pad.emission = Color(1.0, 0.72, 0.0)
	mat_pad.emission_energy_multiplier = 0.45
	pad.material_override = mat_pad
	pad.transform = _frame_at(pb, pb_lat, 0.05)
	add_child(pad)

	# "PIT IN" bright sign at pit entry
	var pe := track.sample(track.pit_start + 12.0)
	var sign_m := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(5.0, 2.2, 0.4)
	sign_m.mesh = sm
	var mat_sign := StandardMaterial3D.new()
	mat_sign.albedo_color = Color(1.0, 0.85, 0.0)
	mat_sign.emission_enabled = true
	mat_sign.emission = Color(1.0, 0.65, 0.0)
	mat_sign.emission_energy_multiplier = 0.7
	sign_m.material_override = mat_sign
	sign_m.transform = _frame_at(pe, side * (pe.width + 2.5), 4.2)
	add_child(sign_m)


func _build_start_gantry() -> void:
	var d := track.sample(0.0)
	var w: float = d.width + 2.4
	var gantry := Node3D.new()
	gantry.transform = _frame_at(d, 0.0, 0.0)
	add_child(gantry)

	var mat_steel := StandardMaterial3D.new()
	mat_steel.albedo_color = Color(0.75, 0.78, 0.85)
	mat_steel.metallic = 0.4
	for sx in [-w, w]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.1, 10.5, 1.1)
		post.mesh = pm
		post.material_override = mat_steel
		post.position = Vector3(sx, 5.25, 0)
		gantry.add_child(post)

	var mat_beam := StandardMaterial3D.new()
	mat_beam.albedo_color = Color(0.10, 0.14, 0.24)
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w * 2.0 + 1.2, 4.4, 1.0)
	beam.mesh = bm
	beam.material_override = mat_beam
	beam.position = Vector3(0, 9.6, 0)
	gantry.add_child(beam)

	var mat_ban := StandardMaterial3D.new()
	mat_ban.albedo_texture = Game.tex("startgantry.png", true)
	mat_ban.emission_enabled = true
	mat_ban.emission_texture = mat_ban.albedo_texture
	mat_ban.emission_energy_multiplier = 0.4
	var q_ban := QuadMesh.new()
	q_ban.size = Vector2(w * 2.0 + 1.2, 4.4)
	for side_z in [1.0, -1.0]:
		var face := MeshInstance3D.new()
		face.mesh = q_ban
		face.material_override = mat_ban
		face.position = Vector3(0, 9.6, side_z * 0.54)
		if side_z < 0.0:
			face.rotation.y = PI
		gantry.add_child(face)

	# 4 Start lights under the gantry
	start_lights.clear()
	for i in 4:
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.15, 0.15, 0.15)
		lm.emission_enabled = true
		lm.emission = Color.BLACK
		var bulb := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.48
		sp.height = 0.96
		sp.radial_segments = 8
		sp.rings = 4
		bulb.mesh = sp
		bulb.material_override = lm
		bulb.position = Vector3(-3.0 + i * 2.0, 7.1, 0.65)
		gantry.add_child(bulb)
		start_lights.append(lm)


func set_start_lights(state: int) -> void:
	# 0 = off, 1..3 = red count, 4 = ALL GREEN!
	for i in start_lights.size():
		var m := start_lights[i]
		if state == 4:
			m.albedo_color = Color(0.1, 1.0, 0.2)
			m.emission = Color(0.1, 1.0, 0.2)
			m.emission_energy_multiplier = 3.0
		elif state > 0 and i < state:
			m.albedo_color = Color(1.0, 0.1, 0.1)
			m.emission = Color(1.0, 0.1, 0.1)
			m.emission_energy_multiplier = 2.6
		else:
			m.albedo_color = Color(0.15, 0.15, 0.15)
			m.emission = Color.BLACK
			m.emission_energy_multiplier = 0.0


func _build_scenery() -> void:
	var theme: String = track.def.theme
	var is_night := (theme == "night" or theme == "twilight")

	# 1. Grandstands with animated crowd!
	var crowd_tex := Game.tex("crowd_night.png" if is_night else "crowd.png", true)
	var mat_crowd := StandardMaterial3D.new()
	mat_crowd.albedo_texture = crowd_tex
	mat_crowd.uv1_scale = Vector3(4.0, 2.0, 1.0)
	if is_night:
		mat_crowd.emission_enabled = true
		mat_crowd.emission_texture = crowd_tex
		mat_crowd.emission_energy_multiplier = 0.55
	crowd_mats.append(mat_crowd)

	var mat_stand_base := StandardMaterial3D.new()
	mat_stand_base.albedo_color = Color(0.28, 0.30, 0.36)

	var stand_frags: Array = []
	if theme == "day" or theme == "twilight":
		stand_frags = [0.0, 0.06, 0.12, 0.88, 0.94, 0.45, 0.52, 0.58]
	else:
		stand_frags = [0.0, 0.05, 0.93, 0.97]
	for frac in stand_frags:
		var d := track.sample(float(frac) * track.length)
		_add_grandstand(d, d.width + 13.0, 1.0, mat_crowd, mat_stand_base, is_night)

	# 2. Billboards around the entire track (8 ads from billboards.png atlas)
	var bb_tex := Game.tex("billboards.png", true)
	var bb_step := 95.0
	var s := 28.0
	var bb_idx := 0
	while s < track.length - 30.0:
		var d := track.sample(s)
		var side := 1.0 if (bb_idx % 2 == 0) else -1.0
		if side == track.pit_side and track.pit_blend(s) > 0.05:
			side = -side
		var row := bb_idx % 8
		var mat_bb := StandardMaterial3D.new()
		mat_bb.albedo_texture = bb_tex
		mat_bb.uv1_scale = Vector3(1.0, 0.125, 1.0)
		mat_bb.uv1_offset = Vector3(0.0, float(row) * 0.125, 0.0)
		mat_bb.cull_mode = BaseMaterial3D.CULL_DISABLED
		if is_night:
			mat_bb.emission_enabled = true
			mat_bb.emission_texture = bb_tex
			mat_bb.emission_energy_multiplier = 0.75
		var board := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(18.0, 4.2)
		board.mesh = qm
		board.material_override = mat_bb
		var xf := _frame_at(d, side * (d.width + 5.5), 3.4)
		# Face inward toward the road
		xf.basis = xf.basis.rotated(d.up, -PI * 0.5 * side)
		board.transform = xf
		add_child(board)
		bb_idx += 1
		s += bb_step

	# 3. Light towers (stadium floodlights)
	var mat_pole := StandardMaterial3D.new()
	mat_pole.albedo_color = Color(0.45, 0.48, 0.54)
	var mat_lamps := StandardMaterial3D.new()
	mat_lamps.albedo_texture = Game.tex("light_tower.png", false)
	mat_lamps.emission_enabled = true
	mat_lamps.emission_texture = mat_lamps.albedo_texture
	mat_lamps.emission_energy_multiplier = 2.6 if is_night else 0.7
	mat_lamps.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lt_count := 14 if (theme == "twilight" or theme == "night") else 8
	for i in lt_count:
		var d := track.sample(float(i) / float(lt_count) * track.length)
		var tower := Node3D.new()
		tower.transform = _frame_at(d, d.width + 18.0, 0.0)
		var pole := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.9, 26.0, 0.9)
		pole.mesh = pm
		pole.material_override = mat_pole
		pole.position = Vector3(0, 13.0, 0)
		tower.add_child(pole)
		var head := MeshInstance3D.new()
		var hm := QuadMesh.new()
		hm.size = Vector2(7.0, 3.8)
		head.mesh = hm
		head.material_override = mat_lamps
		head.position = Vector3(-0.6, 25.5, 0)
		head.rotation.y = -PI * 0.5
		tower.add_child(head)
		if is_night:
			var fl := Sprite3D.new()
			fl.texture = _flare_tex
			fl.pixel_size = 0.22
			fl.modulate = Color(1.0, 0.95, 0.8, 0.75)
			fl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			fl.position = Vector3(-1.0, 25.5, 0)
			tower.add_child(fl)
		add_child(tower)

	# 4. Overhead 3D Sponsor Bridges spanning across the track (classic Daytona USA!)
	_build_overhead_bridges(bb_tex, is_night)

	# 5. Infield 3D Race Control Tower & Speedway Scoring Pylon
	_build_infield_towers(is_night)

	# 6. Theme-specific landmarks & foliage/buildings
	if theme == "day" or theme == "twilight":
		_build_trees("palm.png" if theme == "day" else "tree_round.png", 55)
		_build_blimp()
	elif theme == "canyon":
		_build_trees("tree_pine.png", 90)
		_build_canyon_rocks()
		_build_mascot_carving()
	elif theme == "night":
		_build_city_skyscrapers()
		_build_searchlights()


func _build_overhead_bridges(bb_tex: Texture2D, is_night: bool) -> void:
	var mat_steel := StandardMaterial3D.new()
	mat_steel.albedo_color = Color(0.68, 0.72, 0.78)
	mat_steel.metallic = 0.35
	var bridge_count := 4
	for i in range(1, bridge_count):
		var frac := float(i) / float(bridge_count)
		var d := track.sample(frac * track.length)
		var w: float = d.width + 2.8
		var bridge := Node3D.new()
		bridge.transform = _frame_at(d, 0.0, 0.0)
		add_child(bridge)
		for sx in [-w, w]:
			var pillar := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(1.4, 9.6, 1.8)
			pillar.mesh = pm
			pillar.material_override = mat_steel
			pillar.position = Vector3(sx, 4.8, 0)
			bridge.add_child(pillar)
		var span := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w * 2.0 + 1.8, 3.2, 1.8)
		span.mesh = bm
		span.material_override = mat_steel
		span.position = Vector3(0, 8.6, 0)
		bridge.add_child(span)
		var row := (i * 2) % 8
		var mat_ad := StandardMaterial3D.new()
		mat_ad.albedo_texture = bb_tex
		mat_ad.uv1_scale = Vector3(1.0, 0.125, 1.0)
		mat_ad.uv1_offset = Vector3(0.0, float(row) * 0.125, 0.0)
		if is_night:
			mat_ad.emission_enabled = true
			mat_ad.emission_texture = bb_tex
			mat_ad.emission_energy_multiplier = 0.85
		var q_ad := QuadMesh.new()
		q_ad.size = Vector2(w * 2.0 + 1.8, 3.2)
		for side_z in [1.0, -1.0]:
			var panel := MeshInstance3D.new()
			panel.mesh = q_ad
			panel.material_override = mat_ad
			panel.position = Vector3(0, 8.6, side_z * 0.94)
			if side_z < 0.0:
				panel.rotation.y = PI
			bridge.add_child(panel)


func _build_infield_towers(is_night: bool) -> void:
	# Scoring pylon near Start/Finish (tall black LED-style tower)
	var d0 := track.sample(track.length * 0.04)
	var pylon := Node3D.new()
	pylon.transform = _frame_at(d0, -(d0.width + 22.0), 0.0)
	add_child(pylon)
	var mat_pylon := StandardMaterial3D.new()
	mat_pylon.albedo_color = Color(0.10, 0.12, 0.16)
	var body := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(3.2, 24.0, 3.2)
	body.mesh = pm
	body.material_override = mat_pylon
	body.position = Vector3(0, 12.0, 0)
	pylon.add_child(body)
	var mat_led := StandardMaterial3D.new()
	mat_led.albedo_color = Color(1.0, 0.72, 0.1)
	mat_led.emission_enabled = true
	mat_led.emission = Color(1.0, 0.55, 0.05)
	mat_led.emission_energy_multiplier = 2.2 if is_night else 1.1
	for row in 6:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.4, 1.2, 3.4)
		bar.mesh = bm
		bar.material_override = mat_led
		bar.position = Vector3(0, 6.0 + float(row) * 2.6, 0)
		pylon.add_child(bar)

	# Race Control / Media Tower overlooking Start/Finish
	var d1 := track.sample(track.length * 0.96)
	var tower := Node3D.new()
	tower.transform = _frame_at(d1, d1.width + 32.0, 0.0)
	add_child(tower)
	var mat_con := StandardMaterial3D.new()
	mat_con.albedo_texture = Game.tex("building_night.png" if is_night else "building_day.png", true)
	if is_night:
		mat_con.emission_enabled = true
		mat_con.emission_texture = mat_con.albedo_texture
		mat_con.emission_energy_multiplier = 0.75
	var base := MeshInstance3D.new()
	var b1 := BoxMesh.new()
	b1.size = Vector3(12.0, 22.0, 22.0)
	base.mesh = b1
	base.material_override = mat_con
	base.position = Vector3(0, 11.0, 0)
	tower.add_child(base)
	var cab := MeshInstance3D.new()
	var b2 := BoxMesh.new()
	b2.size = Vector3(15.0, 5.5, 25.0)
	cab.mesh = b2
	cab.material_override = mat_con
	cab.position = Vector3(0, 24.5, 0)
	tower.add_child(cab)


func _add_grandstand(d: Dictionary, lat: float, side: float, mat_crowd: Material, mat_base: Material, is_night: bool) -> void:
	var stand := Node3D.new()
	var xf := _frame_at(d, side * lat, 0.0)
	if side < 0.0:
		xf.basis = xf.basis.rotated(d.up, PI)
	stand.transform = xf
	add_child(stand)

	# Sloped seating tier with animated crowd texture
	var seat := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(56.0, 22.0)
	seat.mesh = qm
	seat.material_override = mat_crowd
	seat.position = Vector3(6.5, 6.2, 0.0)
	seat.rotation = Vector3(deg_to_rad(-58.0), -PI * 0.5, 0.0)
	stand.add_child(seat)

	# Back wall & canopy roof
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.5, 16.0, 56.0)
	back.mesh = bm
	back.material_override = mat_base
	back.position = Vector3(16.5, 8.0, 0)
	stand.add_child(back)

	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(20.0, 1.0, 56.0)
	roof.mesh = rm
	roof.material_override = mat_base
	roof.position = Vector3(7.5, 16.0, 0)
	stand.add_child(roof)

	# Camera flashes embedded in the crowd!
	for f in (4 if is_night else 2):
		var sp := Sprite3D.new()
		sp.texture = _flare_tex
		sp.pixel_size = 0.09
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.modulate = Color(1, 1, 1, 0)
		sp.position = Vector3(_rng.randf_range(0.0, 13.0), _rng.randf_range(2.5, 11.0), _rng.randf_range(-24.0, 24.0))
		sp.set_meta("phase", _rng.randf_range(0.0, 10.0))
		stand.add_child(sp)
		_flash_sprites.append(sp)


func _build_trees(tex_name: String, count: int) -> void:
	var t_tex := Game.tex(tex_name, true)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = t_tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	var qm := QuadMesh.new()
	qm.size = Vector2(9.0, 14.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = count
	for i in count:
		var s := _rng.randf_range(0.0, track.length)
		var d := track.sample(s)
		var side := 1.0 if _rng.randf() > 0.45 else -1.0
		if side == track.pit_side and track.pit_blend(s) > 0.05:
			side = -side
		var dist: float = float(d.width) + _rng.randf_range(12.0, 55.0)
		var p: Vector3 = (d.pos as Vector3) + (d.right as Vector3) * (side * dist)
		p.y = maxf(p.y, 0.0) + 6.5
		var sc := _rng.randf_range(0.75, 1.35)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _build_canyon_rocks() -> void:
	var mat_rock := StandardMaterial3D.new()
	mat_rock.albedo_texture = Game.tex("rock.png", true)
	mat_rock.uv1_scale = Vector3(3.0, 2.0, 1.0)
	mat_rock.roughness = 0.95
	var bm := BoxMesh.new()
	bm.size = Vector3(28.0, 42.0, 32.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	var count := 28
	mm.instance_count = count
	for i in count:
		var s := float(i) / float(count) * track.length
		var d := track.sample(s)
		var side := 1.0 if (i % 2 == 0) else -1.0
		if side == track.pit_side and track.pit_blend(s) > 0.05:
			side = -side
		var dist: float = float(d.width) + _rng.randf_range(34.0, 75.0)
		var p: Vector3 = (d.pos as Vector3) + (d.right as Vector3) * (side * dist) + Vector3(0, 16.0, 0)
		var b := Basis.from_euler(Vector3(0, _rng.randf_range(0, TAU), 0)).scaled(
			Vector3(_rng.randf_range(0.8, 1.7), _rng.randf_range(0.7, 1.8), _rng.randf_range(0.8, 1.7)))
		mm.set_instance_transform(i, Transform3D(b, p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat_rock
	add_child(mmi)


func _build_mascot_carving() -> void:
	# Giant stone mascot relief overlooking the canyon straight (homage to Daytona's cliff carving!)
	var d := track.sample(track.length * 0.34)
	var cliff := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(46.0, 46.0)
	cliff.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Game.tex("carving.png", true)
	mat.roughness = 0.9
	cliff.material_override = mat
	var xf := _frame_at(d, float(d.width) + 44.0, 26.0)
	xf.basis = xf.basis.rotated(Vector3.UP, -PI * 0.38)
	cliff.transform = xf
	add_child(cliff)


func _build_city_skyscrapers() -> void:
	var mat_b := StandardMaterial3D.new()
	mat_b.albedo_texture = Game.tex("building_night.png", true)
	mat_b.uv1_scale = Vector3(2.0, 4.0, 1.0)
	mat_b.emission_enabled = true
	mat_b.emission_texture = mat_b.albedo_texture
	mat_b.emission_energy_multiplier = 0.85
	var bm := BoxMesh.new()
	bm.size = Vector3(24.0, 72.0, 24.0)
	var count := 42
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = count
	for i in count:
		var s := float(i) / float(count) * track.length
		var d := track.sample(s)
		var side := 1.0 if (i % 2 == 0) else -1.0
		if side == track.pit_side and track.pit_blend(s) > 0.05:
			side = -side
		var dist: float = float(d.width) + _rng.randf_range(26.0, 58.0)
		var h_sc := _rng.randf_range(0.6, 1.9)
		var p: Vector3 = (d.pos as Vector3) + (d.right as Vector3) * (side * dist) + Vector3(0, 36.0 * h_sc - 2.0, 0)
		var b := Basis.from_euler(Vector3(0, _rng.randf_range(0, TAU), 0)).scaled(
			Vector3(_rng.randf_range(0.7, 1.4), h_sc, _rng.randf_range(0.7, 1.4)))
		mm.set_instance_transform(i, Transform3D(b, p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat_b
	add_child(mmi)


func _build_searchlights() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.85, 1.0, 0.16)
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.85, 1.0)
	mat.emission_energy_multiplier = 1.4
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var cm := CylinderMesh.new()
	cm.top_radius = 12.0
	cm.bottom_radius = 0.8
	cm.height = 170.0
	cm.radial_segments = 10
	cm.cap_top = false
	cm.cap_bottom = false
	for i in 6:
		var d := track.sample(float(i) / 6.0 * track.length)
		var pivot := Node3D.new()
		pivot.position = d.pos + d.right * (d.width + 32.0)
		var beam := MeshInstance3D.new()
		beam.mesh = cm
		beam.material_override = mat
		beam.position = Vector3(0, 85.0, 0)
		pivot.add_child(beam)
		pivot.set_meta("phase", float(i) * 1.1)
		add_child(pivot)
		searchlights.append(pivot)


func _build_blimp() -> void:
	blimp = Node3D.new()
	var hull := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 10.0
	sp.height = 20.0
	hull.mesh = sp
	hull.scale = Vector3(1.0, 0.75, 2.8)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.96, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.15, 0.45, 0.95)
	mat.emission_energy_multiplier = 0.35
	hull.material_override = mat
	blimp.add_child(hull)
	blimp.position = Vector3(-180.0, 120.0, 0.0)
	add_child(blimp)


func _frame_at(d: Dictionary, lat: float, height: float) -> Transform3D:
	# Basis where -Z is track forward, +X is track right, +Y is track up
	var b := Basis(d.right, d.up, -d.fwd)
	return Transform3D(b, d.pos + d.right * lat + d.up * height)


func spawn_firework(around: Vector3, silent := false) -> void:
	var colors := [Color(1.0, 0.25, 0.2), Color(1.0, 0.85, 0.15), Color(0.2, 0.9, 1.0), Color(1.0, 0.3, 0.9), Color(0.3, 1.0, 0.4)]
	var col: Color = colors[_rng.randi_range(0, colors.size() - 1)]
	var ang := _rng.randf_range(0.0, TAU)
	var dist := _rng.randf_range(70.0, 190.0)
	var origin := around + Vector3(cos(ang) * dist, 12.0, sin(ang) * dist)
	var holder := Node3D.new()
	holder.position = origin
	add_child(holder)
	var rocket := Sprite3D.new()
	rocket.texture = _flare_tex
	rocket.pixel_size = 0.25
	rocket.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rocket.modulate = col
	holder.add_child(rocket)
	_fireworks.append({
		"node": holder, "rocket": rocket, "vel": Vector3(0, _rng.randf_range(45.0, 68.0), 0),
		"life": 0.0, "burst_t": _rng.randf_range(0.9, 1.4), "bursted": false, "col": col, "sparks": [], "silent": silent,
	})


func update_scenery(delta: float, cam_pos: Vector3, celebrate := false) -> void:
	_time += delta
	if sky_cylinder:
		sky_cylinder.global_position = Vector3(cam_pos.x, cam_pos.y + 85.0, cam_pos.z)

	# Lively crowd animation (bouncing cheer + camera flashes)
	for cm in crowd_mats:
		cm.uv1_offset.y = sin(_time * 6.5) * 0.035
	for sp in _flash_sprites:
		var ph: float = sp.get_meta("phase")
		var v := sin(_time * 7.3 + ph * 3.1) * sin(_time * 13.7 + ph)
		sp.modulate.a = clampf((v - 0.92) * 12.5, 0.0, 1.0)

	# Searchlights sweeping the night sky
	for sl in searchlights:
		var ph: float = sl.get_meta("phase")
		sl.rotation.x = sin(_time * 0.65 + ph) * 0.45
		sl.rotation.z = cos(_time * 0.5 + ph * 1.3) * 0.45

	# Blimp circling overhead
	if blimp:
		var a := _time * 0.055
		blimp.position = Vector3(-180.0 + cos(a) * 210.0, 120.0 + sin(_time * 0.4) * 5.0, sin(a) * 260.0)
		blimp.rotation.y = -a

	# Fireworks!
	if track.def.fireworks or celebrate:
		_firework_timer -= delta
		if _firework_timer <= 0.0:
			_firework_timer = _rng.randf_range(0.35, 0.75) if celebrate else _rng.randf_range(2.2, 4.5)
			spawn_firework(cam_pos, not celebrate)

	var i := 0
	while i < _fireworks.size():
		var fw: Dictionary = _fireworks[i]
		fw.life += delta
		var node: Node3D = fw.node
		if not fw.bursted:
			node.position += fw.vel * delta
			if fw.life >= fw.burst_t:
				fw.bursted = true
				fw.rocket.visible = false
				if not fw.silent:
					Audio.sfx("firework_boom", -8.0, _rng.randf_range(0.85, 1.15))
				for k in 14:
					var sp := Sprite3D.new()
					sp.texture = _flare_tex
					sp.pixel_size = 0.22
					sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					sp.modulate = fw.col
					node.add_child(sp)
					var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 1), _rng.randf_range(-1, 1)).normalized()
					fw.sparks.append({"sp": sp, "vel": dir * _rng.randf_range(22.0, 42.0)})
		else:
			var age: float = fw.life - fw.burst_t
			var alpha := clampf(1.0 - age / 1.4, 0.0, 1.0)
			for s_data in fw.sparks:
				var sp: Sprite3D = s_data.sp
				s_data.vel.y -= 18.0 * delta
				sp.position += s_data.vel * delta
				sp.modulate.a = alpha
			if age >= 1.45:
				node.queue_free()
				_fireworks.remove_at(i)
				continue
		i += 1
