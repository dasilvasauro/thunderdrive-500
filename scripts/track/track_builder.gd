class_name TrackBuilder
extends Node3D
## Builds the 3D track meshes, dedicated pit lane, grandstands, billboards,
## trackside scenery, lighting, sky dome, searchlights and fireworks for a BakedTrack.

var track: TrackData.BakedTrack
var sky_cylinder: MeshInstance3D
var sun_dir := Vector3(0.5, 0.6, -0.5).normalized()
var start_lights: Array[StandardMaterial3D] = []
var crowd_mats: Array[StandardMaterial3D] = []
var searchlights: Array[Node3D] = []
var _firework_timer := 0.0
var _fireworks: Array = [] # [{node, vel, life, max_life, burst, color, particles}]
var _flash_sprites: Array[Sprite3D] = []
var _time := 0.0
var _flare_tex: Texture2D
var _flash_tex: Texture2D
var _water_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _carving_xz := Vector2(1e9, 1e9)
var _pit_beacon_mats: Array[StandardMaterial3D] = []
var _pit_arrow_mat: StandardMaterial3D


func build(baked: TrackData.BakedTrack, suit_color: Color) -> void:
	track = baked
	_rng.seed = 4200 + track.def.id.hash()
	_flare_tex = Game.tex("flare.png")
	_flash_tex = Game.tex("flash_star.png")
	_water_mat = null
	_flash_sprites.clear()

	_build_environment()
	_build_sky_cylinder()
	_build_ground_plane()
	_build_road_and_curbs()
	_build_terrain_skirts()
	_build_walls_and_fences()
	_build_pit_lane(suit_color)
	_build_start_gantry()
	_build_scenery()


func _add_camera_flash(parent: Node3D, pos: Vector3, px_size := 0.14) -> void:
	var sp := Sprite3D.new()
	sp.texture = _flash_tex if _flash_tex else _flare_tex
	sp.pixel_size = px_size
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.modulate = Color(1.0, 0.99, 0.95, 0.0)
	sp.position = pos
	sp.visible = false
	sp.set_meta("phase", _rng.randf_range(0.0, TAU * 2.0))
	sp.set_meta("r1", _rng.randf_range(4.2, 8.5))
	sp.set_meta("r2", _rng.randf_range(9.5, 16.5))
	parent.add_child(sp)
	_flash_sprites.append(sp)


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
	sun_dir = sun.basis.z.normalized()
	add_child(sun)


func _build_sky_cylinder() -> void:
	# Seamless spherical sky dome using sky_dome.gdshader (zero cylinder cap seam!)
	var mesh := SphereMesh.new()
	mesh.radius = 1200.0
	mesh.height = 2400.0
	mesh.radial_segments = 36
	mesh.rings = 18
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sky_dome.gdshader")
	mat.set_shader_parameter("sky_tex", Game.tex(track.def.backdrop, false))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	sky_cylinder = mi


func _build_ground_plane() -> void:
	var min_x := 1e9
	var max_x := -1e9
	var min_z := 1e9
	var max_z := -1e9
	for p in track.pos:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
	var cx := (min_x + max_x) * 0.5
	var cz := (min_z + max_z) * 0.5
	var pm := PlaneMesh.new()
	pm.size = Vector2(3200.0, 3200.0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = Vector3(cx, -0.45, cz)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Game.tex(track.def.ground_tex, true)
	mat.uv1_scale = Vector3(160.0, 160.0, 1.0)
	mat.roughness = 0.95
	mi.material_override = mat
	add_child(mi)


func _safe_skirt_run(edge_pos: Vector3, dir_xz: Vector3, self_idx: int, max_run: float) -> float:
	# Clamp skirt horizontal span so it NEVER cuts into a neighboring hairpin/chicane leg!
	var n := track.count
	var safe := max_run
	for k in range(0, n, 2):
		var d_idx := absi(k - self_idx)
		d_idx = mini(d_idx, n - d_idx)
		if d_idx <= 12:
			continue
		var tp := track.pos[k]
		var to_k := Vector2(tp.x - edge_pos.x, tp.z - edge_pos.z)
		var proj := to_k.dot(Vector2(dir_xz.x, dir_xz.z))
		if proj < -4.0 or proj > max_run + 22.0:
			continue
		var perp := absf(to_k.x * (-dir_xz.z) + to_k.y * dir_xz.x)
		var half_w := float(track.width[k]) + 3.8
		if perp < half_w:
			safe = minf(safe, maxf(1.5, proj - half_w))
	return safe


func _build_terrain_skirts() -> void:
	# Continuous sloped embankment hugging cleanly OUTSIDE the retaining wall (and pit apron),
	# always sloping strictly downward and clamped against neighboring track segments!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := track.count
	var step := track.step
	var ground_y := -0.45
	for side_v in [-1.0, 1.0]:
		var side := float(side_v)
		for i in n:
			var i1 := (i + 1) % n
			var s0 := float(i) * step
			var s1 := float(i1) * step
			var p0 := track.pos[i]; var p1 := track.pos[i1]
			var r0 := track.right[i]; var r1 := track.right[i1]
			var w0 := track.width[i]; var w1 := track.width[i1]

			var lat0 := side * (w0 + 2.35)
			var lat1 := side * (w1 + 2.35)
			if side == track.pit_side:
				var pb0 := track.pit_blend(s0)
				if pb0 > 0.01:
					var pw_eff0 := lerpf(4.2, 5.2, smoothstep(0.0, 0.15, pb0))
					var pc0 := track.pit_lane_center(s0) + side * (pw_eff0 + 0.25)
					if absf(pc0) > absf(lat0):
						lat0 = pc0
				var pb1 := track.pit_blend(s1)
				if pb1 > 0.01:
					var pw_eff1 := lerpf(4.2, 5.2, smoothstep(0.0, 0.15, pb1))
					var pc1 := track.pit_lane_center(s1) + side * (pw_eff1 + 0.25)
					if absf(pc1) > absf(lat1):
						lat1 = pc1

			var e0 := p0 + r0 * lat0 - Vector3(0, 0.08, 0)
			var e1 := p1 + r1 * lat1 - Vector3(0, 0.08, 0)

			var rf0 := Vector3(r0.x, 0.0, r0.z)
			rf0 = rf0.normalized() if rf0.length_squared() > 0.001 else Vector3.RIGHT
			var rf1 := Vector3(r1.x, 0.0, r1.z)
			rf1 = rf1.normalized() if rf1.length_squared() > 0.001 else Vector3.RIGHT

			var run0 := _safe_skirt_run(e0, rf0 * side, i, 26.0)
			var run1 := _safe_skirt_run(e1, rf1 * side, i1, 26.0)
			var o0 := Vector3(e0.x, minf(e0.y - 0.15, ground_y), e0.z) + rf0 * (side * run0)
			var o1 := Vector3(e1.x, minf(e1.y - 0.15, ground_y), e1.z) + rf1 * (side * run1)

			var v0 := float(i) * step / 18.0
			var v1 := float(i + 1) * step / 18.0
			var nrm := (e0 - o0).cross(e1 - o0).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			if side > 0.0:
				_add_quad(st, e0, o0, o1, e1, Vector2(0.0, v0), Vector2(2.0, v0), Vector2(2.0, v1), Vector2(0.0, v1), nrm)
			else:
				_add_quad(st, o0, e0, e1, o1, Vector2(2.0, v0), Vector2(0.0, v0), Vector2(0.0, v1), Vector2(2.0, v1), nrm)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Game.tex(track.def.ground_tex, true)
	mat.roughness = 0.96
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	add_child(mi)


func _is_clear_of_track(world_xz: Vector2, min_dist: float) -> bool:
	var n := track.count
	for k in range(0, n, 2):
		var tp := track.pos[k]
		var dx := world_xz.x - tp.x
		var dz := world_xz.y - tp.z
		var req := float(track.width[k]) + min_dist
		if track.pit_blend(float(k) * track.step) > 0.02:
			req += 12.0
		if dx * dx + dz * dz < req * req:
			return false
	return true


func _ground_y_at(d: Dictionary, lat: float) -> float:
	var p: Vector3 = (d.pos as Vector3) + (d.right as Vector3) * lat
	var hw := float(d.width) + 2.35
	var abs_lat := absf(lat)
	if abs_lat <= hw:
		return p.y
	var edge_p: Vector3 = (d.pos as Vector3) + (d.right as Vector3) * (signf(lat) * hw)
	var t := clampf((abs_lat - hw) / 26.0, 0.0, 1.0)
	return lerpf(edge_p.y - 0.08, -0.45, t)


func _upright_xf(d: Dictionary, lat: float, base_y: float) -> Transform3D:
	var p: Vector3 = (d.pos as Vector3) + (d.right as Vector3) * lat
	p.y = base_y
	var f: Vector3 = Vector3(d.fwd.x, 0.0, d.fwd.z)
	if f.length_squared() < 0.0001:
		f = Vector3(0, 0, -1)
	f = f.normalized()
	var r := f.cross(Vector3.UP).normalized()
	var b := Basis(r, Vector3.UP, -f)
	return Transform3D(b, p)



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
		var s_mid := float(i) * step
		var pit_open := track.pit_blend(s_mid) > 0.01
		for side_v in [-1.0, 1.0]:
			var side := float(side_v)
			if side == track.pit_side and pit_open:
				continue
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
				if side == track.pit_side and pit_open:
					continue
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
			if side == track.pit_side and pit_b > 0.01:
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


func _build_pit_lane(_suit_color: Color) -> void:
	var st_pit := SurfaceTool.new()
	st_pit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_div := SurfaceTool.new()
	st_div.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_arr := SurfaceTool.new()
	st_arr.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n := track.count
	var step := track.step
	var side := track.pit_side
	var total_len := track.pit_total_len()
	var ent_len := track.pit_entry_len()
	var ext_len := track.pit_exit_len()
	var pw := 5.2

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
		var pw_eff0 := lerpf(4.2, pw, smoothstep(0.0, 0.15, b0))
		var pw_eff1 := lerpf(4.2, pw, smoothstep(0.0, 0.15, b1))
		var out_lat0 := c0 + side * pw_eff0
		var out_lat1 := c1 + side * pw_eff1
		var in_edge0 := c0 - side * pw
		var in_edge1 := c1 - side * pw
		var a0 := p0 + r0 * (out_lat0 if side < 0.0 else in_edge0) + u0 * 0.02
		var d0 := p0 + r0 * (in_edge0 if side < 0.0 else out_lat0) + u0 * 0.02
		var a1 := p1 + r1 * (out_lat1 if side < 0.0 else in_edge1) + u1 * 0.02
		var d1 := p1 + r1 * (in_edge1 if side < 0.0 else out_lat1) + u1 * 0.02
		var v0 := float(i) * step / 12.0
		var v1 := float(i + 1) * step / 12.0
		_add_quad(st_pit, a0, d0, d1, a1, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1), u0)

		# Outer retaining wall blended smoothly into main track inner wall with zero gap
		var ob0 := p0 + r0 * out_lat0
		var ob1 := p1 + r1 * out_lat1
		var ot0 := ob0 + u0 * 1.45
		var ot1 := ob1 + u1 * 1.45
		if side > 0.0:
			_add_quad(st_div, ob0, ot0, ot1, ob1, Vector2(v0, 1), Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), -r0 * side)
		else:
			_add_quad(st_div, ob1, ot1, ot0, ob0, Vector2(v1, 1), Vector2(v1, 0), Vector2(v0, 0), Vector2(v0, 1), -r0 * side)

		# Painted yellow chevron arrows guiding player through the pit entry mouth
		var din0 := track.pit_dist_in(s0)
		var din1 := track.pit_dist_in(s1)
		if din0 >= 8.0 and din0 <= ent_len and din1 >= 0.0:
			var aw := 2.4
			var al0 := p0 + r0 * (c0 - aw) + u0 * 0.08
			var ar0 := p0 + r0 * (c0 + aw) + u0 * 0.08
			var al1 := p1 + r1 * (c1 - aw) + u1 * 0.08
			var ar1 := p1 + r1 * (c1 + aw) + u1 * 0.08
			var av0 := 1.0 - fmod(din0 / 9.0, 1.0)
			var av1 := av0 - (step / 9.0)
			_add_quad(st_arr, al0, ar0, ar1, al1, Vector2(0, av0), Vector2(1, av0), Vector2(1, av1), Vector2(0, av1), u0)

		# Dividing wall strictly between main track and pit lane (open entry & exit mouths)
		if din0 >= ent_len and din0 <= (total_len - ext_len):
			var div_lat0 := side * (track.width[i] + 1.8)
			var div_lat1 := side * (track.width[i1] + 1.8)
			var wb0 := p0 + r0 * div_lat0
			var wb1 := p1 + r1 * div_lat1
			var wt0 := wb0 + u0 * 1.25
			var wt1 := wb1 + u1 * 1.25
			_add_quad(st_div, wb0, wt0, wt1, wb1, Vector2(v0, 1), Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), -r0 * side)

	var m_pit := MeshInstance3D.new()
	m_pit.mesh = st_pit.commit()
	var mat_pit := StandardMaterial3D.new()
	mat_pit.albedo_texture = Game.tex("concrete.png", true)
	mat_pit.albedo_color = Color(0.76, 0.76, 0.80)
	m_pit.material_override = mat_pit
	add_child(m_pit)

	var m_div := MeshInstance3D.new()
	m_div.mesh = st_div.commit()
	var mat_div := StandardMaterial3D.new()
	mat_div.albedo_texture = Game.tex("wall.png", true)
	mat_div.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_div.material_override = mat_div
	add_child(m_div)

	var m_arr := MeshInstance3D.new()
	m_arr.mesh = st_arr.commit()
	_pit_arrow_mat = StandardMaterial3D.new()
	_pit_arrow_mat.albedo_texture = Game.tex("pit_arrows.png", true)
	_pit_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pit_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pit_arrow_mat.emission_enabled = true
	_pit_arrow_mat.emission = Color(1.0, 0.82, 0.08)
	_pit_arrow_mat.emission_energy_multiplier = 0.45
	_pit_arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_arr.material_override = _pit_arrow_mat
	add_child(m_arr)

	# Bright hazard crash-cushion nose at the exact start of the dividing wall
	var d_nose := track.sample(track.wrap_s(track.pit_start + ent_len))
	var nose_lat := side * (float(d_nose.width) + 1.8)
	var mat_haz := StandardMaterial3D.new()
	mat_haz.albedo_color = Color(1.0, 0.82, 0.06)
	mat_haz.emission_enabled = true
	mat_haz.emission = Color(1.0, 0.56, 0.04)
	mat_haz.emission_energy_multiplier = 0.85
	var nose := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(1.5, 1.75, 2.4)
	nose.mesh = nm
	nose.material_override = mat_haz
	nose.transform = _frame_at(d_nose, nose_lat, 0.88)
	add_child(nose)
	var nose_top := MeshInstance3D.new()
	var ntm := BoxMesh.new()
	ntm.size = Vector3(1.6, 0.35, 2.5)
	nose_top.mesh = ntm
	var mat_blk := StandardMaterial3D.new()
	mat_blk.albedo_color = Color(0.08, 0.09, 0.12)
	nose_top.material_override = mat_blk
	nose_top.transform = _frame_at(d_nose, nose_lat, 1.65)
	add_child(nose_top)

	# Pit garages upright along the inside of the pit lane, anchored down to y=-2.5
	var mat_gar := StandardMaterial3D.new()
	mat_gar.albedo_texture = Game.tex("garage.png", true)
	var gar_count := 8
	for g in gar_count:
		var gs := track.wrap_s(track.pit_box_s + (float(g) - 3.5) * 14.0)
		if track.pit_blend(gs) < 0.8:
			continue
		var d := track.sample(gs)
		var g_lat := track.pit_lane_center(gs) + side * 8.4
		var top_y: float = (d.pos as Vector3).y + 4.8
		var gh := maxf(5.0, top_y - (-2.5))
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(6.8, gh, 12.5)
		box.mesh = bm
		box.material_override = mat_gar
		box.transform = _upright_xf(d, g_lat, -2.5 + gh * 0.5)
		add_child(box)
		var gfl := Node3D.new()
		gfl.transform = _upright_xf(d, g_lat, 0.0)
		add_child(gfl)
		_add_camera_flash(gfl, Vector3(-side * 3.6, top_y - 1.2, -3.5), 0.13)
		_add_camera_flash(gfl, Vector3(-side * 3.6, top_y + 0.4, 3.5), 0.13)

	# 3 distinct Pit Box stalls (center golden-yellow checkered player stall, outer cyan/yellow stalls; no crew figures)
	var mat_chk := StandardMaterial3D.new()
	mat_chk.albedo_texture = Game.tex("checker.png", true)
	mat_chk.uv1_scale = Vector3(3.0, 2.0, 1.0)
	var mat_yel_border := StandardMaterial3D.new()
	mat_yel_border.albedo_color = Color(0.98, 0.80, 0.08)
	mat_yel_border.emission_enabled = true
	mat_yel_border.emission = Color(0.95, 0.65, 0.02)
	mat_yel_border.emission_energy_multiplier = 0.25
	var mat_pad_center := StandardMaterial3D.new()
	mat_pad_center.albedo_color = Color(1.0, 0.82, 0.05)
	mat_pad_center.emission_enabled = true
	mat_pad_center.emission = Color(1.0, 0.72, 0.0)
	mat_pad_center.emission_energy_multiplier = 0.55
	var mat_pad_outer := StandardMaterial3D.new()
	mat_pad_outer.albedo_color = Color(0.12, 0.82, 1.0)
	mat_pad_outer.emission_enabled = true
	mat_pad_outer.emission = Color(0.08, 0.68, 0.96)
	mat_pad_outer.emission_energy_multiplier = 0.42
	var br_m := BoxMesh.new()
	br_m.size = Vector3(4.8, 0.06, 9.8)
	var pm := BoxMesh.new()
	pm.size = Vector3(3.8, 0.08, 8.6)
	for off_m in [-13.0, 0.0, 13.0]:
		var ps := track.wrap_s(track.pit_box_s + float(off_m))
		var pb := track.sample(ps)
		var pb_lat := track.pit_lane_center(ps)
		var is_center := absf(float(off_m)) < 0.5
		var border := MeshInstance3D.new()
		border.mesh = br_m
		border.material_override = mat_chk if is_center else mat_yel_border
		border.transform = _frame_at(pb, pb_lat, 0.04)
		add_child(border)
		var pad := MeshInstance3D.new()
		pad.mesh = pm
		pad.material_override = mat_pad_center if is_center else mat_pad_outer
		pad.transform = _frame_at(pb, pb_lat, 0.05)
		add_child(pad)

	# Overhead "PIT IN" Gantry Arch spanning strictly the pit lane mouth (between divider & outer pit wall)
	var mat_steel := StandardMaterial3D.new()
	mat_steel.albedo_color = Color(0.68, 0.72, 0.80)
	mat_steel.metallic = 0.35
	var arch_s := track.wrap_s(track.pit_start + ent_len * 0.96)
	var pe := track.sample(arch_s)
	var pe_c := track.pit_lane_center(arch_s)
	var div_lat := side * (float(pe.width) + 1.8)
	var outer_lat := pe_c + side * (pw + 0.5)
	var mid_lat := (div_lat + outer_lat) * 0.5
	var half_w := absf(outer_lat - div_lat) * 0.5
	var pe_y: float = (pe.pos as Vector3).y
	var arch_top := pe_y + 6.4
	var arch_h := maxf(7.5, arch_top - (-2.5))
	var arch_node := Node3D.new()
	arch_node.transform = _upright_xf(pe, mid_lat, 0.0)
	add_child(arch_node)
	for sx in [-half_w, half_w]:
		var post := MeshInstance3D.new()
		var pbm := BoxMesh.new()
		pbm.size = Vector3(0.75, arch_h, 0.75)
		post.mesh = pbm
		post.material_override = mat_steel
		post.position = Vector3(sx, -2.5 + arch_h * 0.5, 0.0)
		arch_node.add_child(post)
	var beam := MeshInstance3D.new()
	var bb_m := BoxMesh.new()
	bb_m.size = Vector3(half_w * 2.0 + 1.2, 2.7, 0.7)
	beam.mesh = bb_m
	beam.material_override = mat_blk
	beam.position = Vector3(0.0, arch_top, 0.0)
	arch_node.add_child(beam)
	var mat_psign := StandardMaterial3D.new()
	mat_psign.albedo_texture = Game.tex("pit_sign.png", true)
	mat_psign.emission_enabled = true
	mat_psign.emission_texture = mat_psign.albedo_texture
	mat_psign.emission_energy_multiplier = 0.75
	var q_sign := QuadMesh.new()
	q_sign.size = Vector2(half_w * 2.0 + 0.9, 2.6)
	for side_z in [1.0, -1.0]:
		var sface := MeshInstance3D.new()
		sface.mesh = q_sign
		sface.material_override = mat_psign
		sface.position = Vector3(0.0, arch_top, side_z * 0.38)
		if side_z < 0.0:
			sface.rotation.y = PI
		arch_node.add_child(sface)

	# 4 pulsing urgency beacon lamps along top of PIT IN gantry arch
	_pit_beacon_mats.clear()
	var lamp_sp := SphereMesh.new()
	lamp_sp.radius = 0.55
	lamp_sp.height = 1.10
	lamp_sp.radial_segments = 10
	lamp_sp.rings = 5
	for li in 4:
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color("ffd818")
		lm.emission_enabled = true
		lm.emission = Color("ffd818")
		lm.emission_energy_multiplier = 0.6
		var lx := lerpf(-half_w * 0.78, half_w * 0.78, float(li) / 3.0)
		var lmi := MeshInstance3D.new()
		lmi.mesh = lamp_sp
		lmi.material_override = lm
		lmi.position = Vector3(lx, arch_top + 1.65, 0.0)
		arch_node.add_child(lmi)
		_pit_beacon_mats.append(lm)

	# 2 flashing entry pylons flanking the exact pit entry mouth (pit_start + 6.0)
	var mouth_s := track.wrap_s(track.pit_start + 6.0)
	var md_in := track.sample(mouth_s)
	var m_y: float = (md_in.pos as Vector3).y
	var m_b := track.pit_blend(mouth_s)
	var m_c := track.pit_lane_center(mouth_s)
	var m_out := m_c + side * (lerpf(4.2, pw, smoothstep(0.0, 0.15, m_b)) + 0.35)
	var m_in := side * (float(md_in.width) + 2.35)
	for p_lat in [m_in, m_out]:
		var py_node := Node3D.new()
		py_node.transform = _upright_xf(md_in, float(p_lat), 0.0)
		add_child(py_node)
		var py_h := maxf(3.2, (m_y + 2.6) - (-2.5))
		var post := MeshInstance3D.new()
		var pbm := BoxMesh.new()
		pbm.size = Vector3(0.45, py_h, 0.45)
		post.mesh = pbm
		post.material_override = mat_blk
		post.position = Vector3(0.0, -2.5 + py_h * 0.5, 0.0)
		py_node.add_child(post)
		var bm_mat := StandardMaterial3D.new()
		bm_mat.albedo_color = Color("ffd818")
		bm_mat.emission_enabled = true
		bm_mat.emission = Color("ffd818")
		bm_mat.emission_energy_multiplier = 0.6
		var head := MeshInstance3D.new()
		head.mesh = lamp_sp
		head.material_override = bm_mat
		head.position = Vector3(0.0, m_y + 2.8, 0.0)
		py_node.add_child(head)
		_pit_beacon_mats.append(bm_mat)

	# 3 glowing yellow/black chevron marker boards leading into the pit entry
	for off_m in [90.0, 55.0, 20.0]:
		var ms := track.wrap_s(track.pit_start - float(off_m))
		var md := track.sample(ms)
		var m_lat := side * (float(md.width) + 2.8)
		var m_top: float = (md.pos as Vector3).y + 3.4
		var m_node := Node3D.new()
		m_node.transform = _upright_xf(md, m_lat, 0.0)
		add_child(m_node)
		var mh := maxf(4.5, m_top - (-2.5))
		var mp := MeshInstance3D.new()
		var mpm := BoxMesh.new()
		mpm.size = Vector3(0.4, mh, 0.4)
		mp.mesh = mpm
		mp.material_override = mat_steel
		mp.position = Vector3(0.0, -2.5 + mh * 0.5, 0.0)
		m_node.add_child(mp)
		var mb_panel := MeshInstance3D.new()
		var mbm := QuadMesh.new()
		mbm.size = Vector2(4.6, 1.35)
		mb_panel.mesh = mbm
		mb_panel.material_override = mat_psign
		mb_panel.position = Vector3(0.0, m_top, 0.22)
		m_node.add_child(mb_panel)
		var mb_back := MeshInstance3D.new()
		mb_back.mesh = mbm
		mb_back.material_override = mat_blk
		mb_back.position = Vector3(0.0, m_top, -0.22)
		mb_back.rotation.y = PI
		m_node.add_child(mb_back)


func _build_start_gantry() -> void:
	var d := track.sample(0.0)
	var w: float = d.width + 2.4
	var base_y: float = (d.pos as Vector3).y
	var gantry := Node3D.new()
	gantry.transform = _upright_xf(d, 0.0, base_y)
	add_child(gantry)

	var mat_steel := StandardMaterial3D.new()
	mat_steel.albedo_color = Color(0.75, 0.78, 0.85)
	mat_steel.metallic = 0.4
	var post_h := 10.5 + maxf(0.0, base_y + 2.5)
	var post_cy := 10.5 - post_h * 0.5
	for sx in [-w, w]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.1, post_h, 1.1)
		post.mesh = pm
		post.material_override = mat_steel
		post.position = Vector3(sx, post_cy, 0)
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
	if theme == "day" or theme == "twilight" or theme == "daytona":
		stand_frags = [0.0, 0.06, 0.12, 0.88, 0.94, 0.45, 0.52, 0.58]
	else:
		stand_frags = [0.0, 0.05, 0.93, 0.97]
	for frac in stand_frags:
		var d := track.sample(float(frac) * track.length)
		_add_grandstand(d, d.width + 13.0, 1.0, mat_crowd, mat_stand_base, is_night)

	# 2. Billboards around the entire track (8 ads from billboards.png atlas), anchored with steel posts
	var bb_tex := Game.tex("billboards.png", true)
	var mat_post := StandardMaterial3D.new()
	mat_post.albedo_color = Color(0.32, 0.35, 0.42)
	var bb_step := 95.0
	var s := 28.0
	var bb_idx := 0
	while s < track.length - 30.0:
		var d := track.sample(s)
		var side := 1.0 if (bb_idx % 2 == 0) else -1.0
		if side == track.pit_side and track.pit_blend(s) > 0.05:
			side = -side
		var bb_lat := side * (float(d.width) + 5.8)
		var bb_y: float = (d.pos as Vector3).y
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
		var holder := Node3D.new()
		var xf := _upright_xf(d, bb_lat, 0.0)
		xf.basis = xf.basis.rotated(Vector3.UP, -PI * 0.5 * side)
		holder.transform = xf
		add_child(holder)
		var board_cy := bb_y + 3.6
		var board := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(18.0, 4.2)
		board.mesh = qm
		board.material_override = mat_bb
		board.position = Vector3(0.0, board_cy, 0.0)
		holder.add_child(board)
		var ph := maxf(3.0, (board_cy - 1.5) - (-2.5))
		for px_off in [-6.5, 6.5]:
			var post := MeshInstance3D.new()
			var pbm := BoxMesh.new()
			pbm.size = Vector3(0.45, ph, 0.45)
			post.mesh = pbm
			post.material_override = mat_post
			post.position = Vector3(px_off, -2.5 + ph * 0.5, 0.0)
			holder.add_child(post)
		bb_idx += 1
		s += bb_step

	# 3. Light towers (stadium floodlights), anchored upright down to y=-2.5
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
		var top_y: float = (d.pos as Vector3).y + 26.0
		var ph := maxf(26.0, top_y - (-2.5))
		var tower := Node3D.new()
		tower.transform = _upright_xf(d, float(d.width) + 18.0, 0.0)
		var pole := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.9, ph, 0.9)
		pole.mesh = pm
		pole.material_override = mat_pole
		pole.position = Vector3(0, -2.5 + ph * 0.5, 0)
		tower.add_child(pole)
		var head := MeshInstance3D.new()
		var hm := QuadMesh.new()
		hm.size = Vector2(7.0, 3.8)
		head.mesh = hm
		head.material_override = mat_lamps
		head.position = Vector3(-0.6, top_y - 0.5, 0)
		head.rotation.y = -PI * 0.5
		tower.add_child(head)
		if is_night:
			var fl := Sprite3D.new()
			fl.texture = _flare_tex
			fl.pixel_size = 0.22
			fl.modulate = Color(1.0, 0.95, 0.8, 0.75)
			fl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			fl.position = Vector3(-1.0, top_y - 0.5, 0)
			tower.add_child(fl)
		add_child(tower)

	# 4. Overhead 3D Sponsor Bridges spanning across the track (classic Daytona USA!)
	_build_overhead_bridges(bb_tex, is_night)

	# 5. Infield 3D Race Control Tower & Speedway Scoring Pylon
	_build_infield_towers(is_night)

	# 6. Theme-specific landmarks & foliage/buildings
	if theme == "day" or theme == "twilight":
		_build_trees("palm.png" if theme == "day" else "tree_round.png", 60)
	elif theme == "daytona":
		_build_daytona_lake()
		_build_infield_parked_cars()
		_build_daytona_mountains()
		_build_daytona_pines()
	elif theme == "canyon":
		_build_trees("tree_pine.png", 95)
		_build_mascot_carving()
		_build_canyon_rocks()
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
		var w: float = float(d.width) + 2.8
		var base_y: float = (d.pos as Vector3).y
		var span_y := base_y + 8.6
		var ph := maxf(9.6, (span_y + 1.0) - (-2.5))
		var bridge := Node3D.new()
		bridge.transform = _upright_xf(d, 0.0, 0.0)
		add_child(bridge)
		for sx in [-w, w]:
			var pillar := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(1.4, ph, 1.8)
			pillar.mesh = pm
			pillar.material_override = mat_steel
			pillar.position = Vector3(sx, -2.5 + ph * 0.5, 0)
			bridge.add_child(pillar)
		var span := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w * 2.0 + 1.8, 3.2, 1.8)
		span.mesh = bm
		span.material_override = mat_steel
		span.position = Vector3(0, span_y, 0)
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
			panel.position = Vector3(0, span_y, side_z * 0.94)
			if side_z < 0.0:
				panel.rotation.y = PI
			bridge.add_child(panel)


func _build_infield_towers(is_night: bool) -> void:
	# Scoring pylon near Start/Finish (tall black LED-style tower, anchored down to y=-2.5)
	var d0 := track.sample(track.length * 0.04)
	var p_top: float = (d0.pos as Vector3).y + 24.0
	var p_h := maxf(24.0, p_top - (-2.5))
	var pylon := Node3D.new()
	pylon.transform = _upright_xf(d0, -(float(d0.width) + 22.0), 0.0)
	add_child(pylon)
	var mat_pylon := StandardMaterial3D.new()
	mat_pylon.albedo_color = Color(0.10, 0.12, 0.16)
	var body := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(3.2, p_h, 3.2)
	body.mesh = pm
	body.material_override = mat_pylon
	body.position = Vector3(0, -2.5 + p_h * 0.5, 0)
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
		bar.position = Vector3(0, p_top - 18.0 + float(row) * 2.6, 0)
		pylon.add_child(bar)

	# Race Control / Media Tower overlooking Start/Finish (anchored down to y=-2.5)
	var d1 := track.sample(track.length * 0.96)
	var t_top: float = (d1.pos as Vector3).y + 22.0
	var t_h := maxf(22.0, t_top - (-2.5))
	var tower := Node3D.new()
	tower.transform = _upright_xf(d1, float(d1.width) + 32.0, 0.0)
	add_child(tower)
	var mat_con := StandardMaterial3D.new()
	mat_con.albedo_texture = Game.tex("building_night.png" if is_night else "building_day.png", true)
	if is_night:
		mat_con.emission_enabled = true
		mat_con.emission_texture = mat_con.albedo_texture
		mat_con.emission_energy_multiplier = 0.75
	var base := MeshInstance3D.new()
	var b1 := BoxMesh.new()
	b1.size = Vector3(12.0, t_h, 22.0)
	base.mesh = b1
	base.material_override = mat_con
	base.position = Vector3(0, -2.5 + t_h * 0.5, 0)
	tower.add_child(base)
	var cab := MeshInstance3D.new()
	var b2 := BoxMesh.new()
	b2.size = Vector3(15.0, 5.5, 25.0)
	cab.mesh = b2
	cab.material_override = mat_con
	cab.position = Vector3(0, t_top + 2.5, 0)
	tower.add_child(cab)

	# 7 camera flashes along the Race Control Tower windows facing the track
	for _fi in 4:
		_add_camera_flash(tower, Vector3(-7.8, _rng.randf_range(t_top + 1.0, t_top + 4.4), _rng.randf_range(-10.5, 10.5)), 0.14)
	for _fi in 3:
		_add_camera_flash(tower, Vector3(-6.3, _rng.randf_range(6.0, maxf(7.0, t_top - 2.0)), _rng.randf_range(-9.0, 9.0)), 0.13)


func _add_grandstand(d: Dictionary, lat: float, side: float, mat_crowd: Material, mat_base: Material, is_night: bool) -> void:
	if track.def.theme == "canyon" or track.def.theme == "night":
		var r_flat := Vector3(d.right.x, 0.0, d.right.z).normalized()
		var center_p: Vector3 = (d.pos as Vector3) + r_flat * (side * (lat + 8.0))
		if not _is_clear_of_track(Vector2(center_p.x, center_p.z), 10.0):
			return
	var deck_y: float = (d.pos as Vector3).y
	var stand := Node3D.new()
	var xf := _upright_xf(d, side * lat, 0.0)
	if side < 0.0:
		xf.basis = xf.basis.rotated(Vector3.UP, PI)
	stand.transform = xf
	add_child(stand)

	# Solid concrete foundation plinth reaching down to y=-2.5 so stands never float
	var plinth_h := maxf(2.0, deck_y - (-2.5))
	var plinth := MeshInstance3D.new()
	var plm := BoxMesh.new()
	plm.size = Vector3(18.0, plinth_h, 56.0)
	plinth.mesh = plm
	plinth.material_override = mat_base
	plinth.position = Vector3(8.5, -2.5 + plinth_h * 0.5, 0.0)
	stand.add_child(plinth)

	# Sloped seating tier with animated crowd texture
	var seat := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(56.0, 22.0)
	seat.mesh = qm
	seat.material_override = mat_crowd
	seat.position = Vector3(6.5, deck_y + 6.2, 0.0)
	seat.rotation = Vector3(deg_to_rad(-58.0), -PI * 0.5, 0.0)
	stand.add_child(seat)

	# Back wall & canopy roof
	var back_h := 16.0 + plinth_h
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.5, back_h, 56.0)
	back.mesh = bm
	back.material_override = mat_base
	back.position = Vector3(16.5, -2.5 + back_h * 0.5, 0)
	stand.add_child(back)

	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(20.0, 1.0, 56.0)
	roof.mesh = rm
	roof.material_override = mat_base
	roof.position = Vector3(7.5, deck_y + 16.0, 0)
	stand.add_child(roof)

	# 12 (14 at night) starburst camera flashes seated parametrically just IN FRONT of the sloped crowd plane!
	var f_count := 14 if is_night else 12
	for _f in f_count:
		var t := _rng.randf_range(0.08, 0.92)
		var s_off := lerpf(-9.8, 9.8, t)
		var pos := Vector3(
			6.5 + 0.848 * s_off - 0.530 * 0.60,
			deck_y + 6.2 + 0.530 * s_off + 0.848 * 0.60,
			_rng.randf_range(-25.0, 25.0))
		_add_camera_flash(stand, pos, 0.14 if is_night else 0.12)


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
	var xfs: Array[Transform3D] = []
	for _i in count:
		for _try in 20:
			var s := _rng.randf_range(0.0, track.length)
			var d := track.sample(s)
			var side := 1.0 if _rng.randf() > 0.45 else -1.0
			if side == track.pit_side and track.pit_blend(s) > 0.05:
				side = -side
			var dist: float = float(d.width) + _rng.randf_range(16.0, 62.0)
			var lat := side * dist
			var r_flat := Vector3(d.right.x, 0.0, d.right.z).normalized()
			var p: Vector3 = (d.pos as Vector3) + r_flat * lat
			if not _is_clear_of_track(Vector2(p.x, p.z), 9.0):
				continue
			var sc := _rng.randf_range(0.78, 1.38)
			p.y = _ground_y_at(d, lat) + 7.0 * sc - 0.5
			xfs.append(Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), p))
			break
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _build_mesa_mesh(seed_val: int, r_bot: float, r_top: float, height: float, tiers := 4) -> ArrayMesh:
	# Organic sculpted stratified Arizona mesa/mountain mesh (replaces giant rectangular boxes!)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var segs := 14
	var ang_warp := PackedFloat32Array()
	for k in segs:
		ang_warp.append(rng.randf_range(0.74, 1.24))

	# Tier profile: wide flared talus skirt -> steep cliff strata -> slightly indented plateau cap
	var ring_h: Array[float] = []
	var ring_r: Array[float] = []
	for ti in range(tiers + 1):
		var t := float(ti) / float(tiers)
		var y := t * height
		var r_frac: float
		if ti == 0:
			r_frac = 1.0
		elif ti == 1:
			r_frac = 0.72
		elif ti == 2:
			r_frac = 0.58
		elif ti == 3 and tiers >= 4:
			r_frac = 0.44
		else:
			r_frac = 0.0
		var r := lerpf(r_bot, r_top, 1.0 - r_frac) if ti > 0 else r_bot
		if ti == 1:
			r = lerpf(r_top, r_bot, 0.68)
		elif ti == 2:
			r = lerpf(r_top, r_bot, 0.46)
		elif ti == 3 and tiers >= 4:
			r = lerpf(r_top, r_bot, 0.20)
		elif ti == tiers:
			r = r_top
		ring_h.append(y)
		ring_r.append(r)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for ti in range(tiers + 1):
		var pts: Array[Vector3] = []
		var jag := 1.0 if ti == 0 else rng.randf_range(0.92, 1.08)
		for k in segs:
			var a := float(k) / float(segs) * TAU
			var warp := ang_warp[k] * jag * rng.randf_range(0.94, 1.06)
			var rx := cos(a) * ring_r[ti] * warp
			var rz := sin(a) * ring_r[ti] * warp
			var y_off := (rng.randf_range(-1.6, 2.2) if ti == tiers else 0.0)
			pts.append(Vector3(rx, ring_h[ti] + y_off, rz))
		rings.append(pts)

	# Side cliff strata
	for ti in range(tiers):
		var r0: Array = rings[ti]
		var r1: Array = rings[ti + 1]
		var v0 := float(ti) * 0.65
		var v1 := float(ti + 1) * 0.65
		for k in segs:
			var k1 := (k + 1) % segs
			var a: Vector3 = r0[k]
			var b: Vector3 = r0[k1]
			var c: Vector3 = r1[k1]
			var d: Vector3 = r1[k]
			var u0 := float(k) / float(segs) * 4.0
			var u1 := float(k + 1) / float(segs) * 4.0
			var nrm := (b - a).cross(d - a).normalized()
			# Ensure outward normal
			var mid := (a + b + c + d) * 0.25
			if nrm.dot(Vector3(mid.x, 0.0, mid.z)) < 0.0:
				nrm = -nrm
			_add_quad(st, a, b, c, d, Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0), nrm)

	# Cap plateau top
	var top_ring: Array = rings[tiers]
	var center := Vector3(0.0, height + rng.randf_range(0.5, 3.2), 0.0)
	for k in segs:
		var k1 := (k + 1) % segs
		var p0: Vector3 = top_ring[k]
		var p1: Vector3 = top_ring[k1]
		var nrm := (p1 - center).cross(p0 - center).normalized()
		if nrm.y < 0.0:
			nrm = -nrm
		st.set_normal(nrm)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(center)
		st.set_uv(Vector2(0.5 + p1.x / (r_top * 2.5), 0.5 + p1.z / (r_top * 2.5))); st.add_vertex(p1)
		st.set_uv(Vector2(0.5 + p0.x / (r_top * 2.5), 0.5 + p0.z / (r_top * 2.5))); st.add_vertex(p0)

	return st.commit()


func _build_canyon_rocks() -> void:
	var mat_rock := StandardMaterial3D.new()
	mat_rock.albedo_texture = Game.tex("rock.png", true)
	mat_rock.roughness = 0.96
	mat_rock.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mat_far := StandardMaterial3D.new()
	mat_far.albedo_texture = Game.tex("rock.png", true)
	mat_far.albedo_color = Color(0.86, 0.72, 0.64)
	mat_far.roughness = 0.98
	mat_far.cull_mode = BaseMaterial3D.CULL_DISABLED

	# 3 sculpted mesa archetypes for organic variety along the canyon
	const ARCH_R := [38.0, 46.0, 32.0]
	var meshes: Array[ArrayMesh] = [
		_build_mesa_mesh(101, 38.0, 17.0, 44.0, 4),
		_build_mesa_mesh(207, 46.0, 26.0, 56.0, 4),
		_build_mesa_mesh(313, 32.0, 10.0, 52.0, 4),
	]

	# Mid-distance canyon mesas (26 grounded formations cleared by FULL bounding radius!)
	var placed := 0
	for i in 60:
		if placed >= 26:
			break
		var s := float(i) / 60.0 * track.length
		var d := track.sample(s)
		var side := 1.0 if (i % 2 == 0) else -1.0
		if side == track.pit_side and track.pit_blend(s) > 0.05:
			side = -side
		var arch_idx := placed % meshes.size()
		var sc_xz := _rng.randf_range(0.85, 1.35)
		var sc_y := _rng.randf_range(0.75, 1.35)
		var max_r := float(ARCH_R[arch_idx]) * 1.28 * sc_xz + 14.0
		var dist: float = float(d.width) + max_r + _rng.randf_range(4.0, 28.0)
		var r_flat := Vector3(d.right.x, 0.0, d.right.z).normalized()
		var p: Vector3 = (d.pos as Vector3) + r_flat * (side * dist)
		if not _is_clear_of_track(Vector2(p.x, p.z), max_r):
			continue
		if Vector2(p.x, p.z).distance_to(_carving_xz) < 95.0:
			continue
		p.y = -2.5
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[arch_idx]
		mi.material_override = mat_rock
		mi.transform = Transform3D(
			Basis.from_euler(Vector3(0.0, _rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sc_xz, sc_y, sc_xz)),
			p)
		add_child(mi)
		placed += 1

	# Distant monumental mountain horizon ring encircling the canyon
	var cx := 0.0
	var cz := 0.0
	for k in range(0, track.count, 8):
		cx += track.pos[k].x
		cz += track.pos[k].z
	var cnt := float(int((track.count + 7) / 8))
	var center := Vector3(cx / maxf(1.0, cnt), 0.0, cz / maxf(1.0, cnt))
	for i in 16:
		var ang := float(i) / 16.0 * TAU + _rng.randf_range(-0.08, 0.08)
		var arch_idx := (i + 1) % meshes.size()
		var sc_xz := _rng.randf_range(2.6, 4.2)
		var sc_y := _rng.randf_range(1.6, 2.8)
		var max_r := float(ARCH_R[arch_idx]) * 1.28 * sc_xz + 20.0
		var rad := _rng.randf_range(maxf(440.0, max_r + 280.0), maxf(580.0, max_r + 380.0))
		var p := center + Vector3(cos(ang) * rad, -2.5, sin(ang) * rad)
		if not _is_clear_of_track(Vector2(p.x, p.z), max_r):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[arch_idx]
		mi.material_override = mat_far
		mi.transform = Transform3D(
			Basis.from_euler(Vector3(0.0, ang + _rng.randf_range(-0.5, 0.5), 0.0)).scaled(Vector3(sc_xz, sc_y, sc_xz)),
			p)
		add_child(mi)


func _build_mascot_carving() -> void:
	# Giant stone mascot relief carved flush into a massive grounded 3D canyon cliff mesa
	var d := track.sample(track.length * 0.34)
	var r_flat := Vector3(d.right.x, 0.0, d.right.z).normalized()
	var dist := float(d.width) + 38.0
	var front_xz := (d.pos as Vector3) + r_flat * dist
	var mesa_xz := (d.pos as Vector3) + r_flat * (dist + 19.0)
	while (not _is_clear_of_track(Vector2(front_xz.x, front_xz.z), 24.0) or not _is_clear_of_track(Vector2(mesa_xz.x, mesa_xz.z), 44.0)) and dist < 140.0:
		dist += 6.0
		front_xz = (d.pos as Vector3) + r_flat * dist
		mesa_xz = (d.pos as Vector3) + r_flat * (dist + 19.0)
	_carving_xz = Vector2(front_xz.x, front_xz.z)
	var road_y: float = (d.pos as Vector3).y

	var holder := Node3D.new()
	var xf := _upright_xf(d, dist, 0.0)
	# Rotate so local +Z faces inward across the track toward approaching cars
	xf.basis = xf.basis.rotated(Vector3.UP, -PI * 0.28)
	holder.transform = xf
	add_child(holder)

	var mat_rock := StandardMaterial3D.new()
	mat_rock.albedo_texture = Game.tex("rock.png", true)
	mat_rock.roughness = 0.96
	mat_rock.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Compact grounded cliff mesa behind the relief (reaches down to y=-2.5!)
	var mesa_h := maxf(54.0, road_y + 46.0 - (-2.5))
	var mesa := MeshInstance3D.new()
	mesa.mesh = _build_mesa_mesh(777, 32.0, 22.0, mesa_h, 4)
	mesa.material_override = mat_rock
	mesa.position = Vector3(0.0, -2.5, -19.0)
	mesa.scale = Vector3(1.15, 1.0, 0.85)
	holder.add_child(mesa)

	# Flat carved stone cliff face block anchored down to y=-2.5 and rising above the road
	var slab_h := maxf(42.0, road_y + 38.0 - (-2.5))
	var slab := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(38.0, slab_h, 12.0)
	slab.mesh = sbm
	slab.material_override = mat_rock
	slab.position = Vector3(0.0, -2.5 + slab_h * 0.5, -4.0)
	holder.add_child(slab)

	# Relief carving panel sitting flush on the carved stone slab front face above road height
	var cliff := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(34.0, 32.0)
	cliff.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Game.tex("carving.png", true)
	mat.roughness = 0.92
	cliff.material_override = mat
	cliff.position = Vector3(0.0, road_y + 18.0, 2.2)
	holder.add_child(cliff)


func _daytona_lake_radius_at(ang: float) -> Vector2:
	var mod := 1.0 + 0.08 * sin(ang * 2.0 + 0.4) + 0.05 * cos(ang * 3.0 - 0.7)
	return Vector2(212.0 * mod, 96.0 * mod)


func _in_daytona_lake(xz: Vector2, pad := 0.0) -> bool:
	var center := Vector2(0.0, -22.0)
	var dv := xz - center
	var ang := atan2(dv.y, dv.x)
	var rads := _daytona_lake_radius_at(ang)
	var rx := maxf(1.0, rads.x + pad)
	var rz := maxf(1.0, rads.y + pad)
	var nx := dv.x / rx
	var nz := dv.y / rz
	return (nx * nx + nz * nz) <= 1.0


func _build_daytona_lake() -> void:
	var center := Vector3(0.0, 0.0, -22.0)
	var segs := 40
	var st_water := SurfaceTool.new()
	st_water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_shore := SurfaceTool.new()
	st_shore.begin(Mesh.PRIMITIVE_TRIANGLES)

	var water_y := -0.30
	var inner_y := -0.33
	var outer_y := -0.42
	for k in segs:
		var k1 := (k + 1) % segs
		var a0 := float(k) / float(segs) * TAU
		var a1 := float(k1) / float(segs) * TAU
		var r0 := _daytona_lake_radius_at(a0)
		var r1 := _daytona_lake_radius_at(a1)
		var p0 := center + Vector3(cos(a0) * r0.x, water_y, sin(a0) * r0.y)
		var p1 := center + Vector3(cos(a1) * r1.x, water_y, sin(a1) * r1.y)
		var c_w := Vector3(center.x, water_y, center.z)
		st_water.set_normal(Vector3.UP)
		st_water.set_uv(Vector2(0.5, 0.5)); st_water.add_vertex(c_w)
		st_water.set_uv(Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)); st_water.add_vertex(p0)
		st_water.set_uv(Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)); st_water.add_vertex(p1)

		var s_in0 := center + Vector3(cos(a0) * (r0.x - 4.0), inner_y, sin(a0) * (r0.y - 4.0))
		var s_in1 := center + Vector3(cos(a1) * (r1.x - 4.0), inner_y, sin(a1) * (r1.y - 4.0))
		var s_out0 := center + Vector3(cos(a0) * (r0.x + 14.0), outer_y, sin(a0) * (r0.y + 14.0))
		var s_out1 := center + Vector3(cos(a1) * (r1.x + 14.0), outer_y, sin(a1) * (r1.y + 14.0))
		var u0 := float(k) / float(segs) * 16.0
		var u1 := float(k + 1) / float(segs) * 16.0
		_add_quad(st_shore, s_out0, s_in0, s_in1, s_out1, Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), Vector2(u1, 0.0), Vector3.UP)

	var m_water := MeshInstance3D.new()
	m_water.mesh = st_water.commit()
	_water_mat = StandardMaterial3D.new()
	_water_mat.albedo_texture = Game.tex("lake_water.png", true)
	_water_mat.uv1_scale = Vector3(14.0, 7.0, 1.0)
	_water_mat.roughness = 0.16
	_water_mat.metallic = 0.22
	_water_mat.emission_enabled = true
	_water_mat.emission = Color(0.04, 0.14, 0.22)
	_water_mat.emission_energy_multiplier = 0.25
	_water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_water.material_override = _water_mat
	add_child(m_water)

	var m_shore := MeshInstance3D.new()
	m_shore.mesh = st_shore.commit()
	var mat_shore := StandardMaterial3D.new()
	mat_shore.albedo_texture = Game.tex("rock_gray.png", true)
	mat_shore.albedo_color = Color(0.76, 0.78, 0.80)
	mat_shore.roughness = 0.94
	mat_shore.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_shore.material_override = mat_shore
	add_child(m_shore)

	# Rocky pine island inside Lake Lloyd
	var isl_pos := Vector3(58.0, -0.55, -28.0)
	var mat_isl := StandardMaterial3D.new()
	mat_isl.albedo_texture = Game.tex("rock_gray.png", true)
	mat_isl.albedo_color = Color(0.90, 0.92, 0.95)
	mat_isl.roughness = 0.94
	mat_isl.cull_mode = BaseMaterial3D.CULL_DISABLED
	var isl := MeshInstance3D.new()
	isl.mesh = _build_boulder_mesh(901, 28.0, 6.2)
	isl.material_override = mat_isl
	isl.position = isl_pos
	isl.scale = Vector3(1.25, 1.0, 0.88)
	add_child(isl)

	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_texture = Game.tex("tree_pine.png", true)
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	p_mat.alpha_scissor_threshold = 0.45
	p_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	p_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	var pq := QuadMesh.new()
	pq.size = Vector2(9.0, 14.0)
	for pi in 7:
		var ang := float(pi) / 7.0 * TAU + _rng.randf_range(-0.2, 0.2)
		var rad := _rng.randf_range(3.0, 14.0)
		var sc := _rng.randf_range(0.75, 1.15)
		var pt := MeshInstance3D.new()
		pt.mesh = pq
		pt.material_override = p_mat
		pt.position = isl_pos + Vector3(cos(ang) * rad, 3.8 + 6.5 * sc, sin(ang) * rad * 0.72)
		pt.scale = Vector3.ONE * sc
		add_child(pt)

	# Wooden lakeside viewing dock extending from the south shore
	var dock := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(7.5, 0.45, 22.0)
	dock.mesh = dm
	var mat_wood := StandardMaterial3D.new()
	mat_wood.albedo_color = Color(0.46, 0.31, 0.18)
	mat_wood.roughness = 0.9
	dock.material_override = mat_wood
	dock.position = Vector3(-25.0, -0.05, 62.0)
	add_child(dock)
	var mat_post := StandardMaterial3D.new()
	mat_post.albedo_color = Color(0.32, 0.20, 0.11)
	var post_m := CylinderMesh.new()
	post_m.top_radius = 0.25; post_m.bottom_radius = 0.25; post_m.height = 1.6
	for px in [-3.4, 3.4]:
		for pz in [-8.0, 0.0, 8.0]:
			var pp := MeshInstance3D.new()
			pp.mesh = post_m
			pp.material_override = mat_post
			pp.position = Vector3(-25.0 + px, 0.25, 62.0 + pz)
			add_child(pp)

	# 2 colorful lakeside spectator viewing pavilions with crowd strips & 10 flashes total
	var crowd_tex := Game.tex("crowd.png", true)
	var mat_l_crowd := StandardMaterial3D.new()
	mat_l_crowd.albedo_texture = crowd_tex
	mat_l_crowd.uv1_scale = Vector3(2.0, 1.0, 1.0)
	crowd_mats.append(mat_l_crowd)
	var roof_cols := [Color("d82824"), Color("1c62d8")]
	var pav_positions := [Vector3(-70.0, -0.45, 88.0), Vector3(85.0, -0.45, 86.0)]
	for pi in 2:
		var pav := Node3D.new()
		pav.position = pav_positions[pi]
		add_child(pav)
		var base := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(20.0, 1.2, 8.0)
		base.mesh = bm
		var mb := StandardMaterial3D.new(); mb.albedo_color = Color(0.30, 0.32, 0.38)
		base.material_override = mb
		base.position = Vector3(0, 0.6, 0)
		pav.add_child(base)
		var roof := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(22.0, 0.9, 10.0)
		roof.mesh = rm
		var mr := StandardMaterial3D.new(); mr.albedo_color = roof_cols[pi]
		roof.material_override = mr
		roof.position = Vector3(0, 5.4, 0)
		pav.add_child(roof)
		for sx in [-9.0, 9.0]:
			var pil := MeshInstance3D.new()
			var pm := BoxMesh.new(); pm.size = Vector3(0.55, 4.8, 0.55)
			pil.mesh = pm; pil.material_override = mb
			pil.position = Vector3(sx, 2.8, 3.2)
			pav.add_child(pil)
			var pil2 := pil.duplicate() as MeshInstance3D
			pil2.position.z = -3.2
			pav.add_child(pil2)
		var cr := MeshInstance3D.new()
		var cqm := QuadMesh.new(); cqm.size = Vector2(18.0, 3.4)
		cr.mesh = cqm; cr.material_override = mat_l_crowd
		cr.position = Vector3(0, 2.6, 4.1)
		pav.add_child(cr)
		for _fi in 5:
			_add_camera_flash(pav, Vector3(_rng.randf_range(-8.0, 8.0), _rng.randf_range(2.2, 4.5), 4.6), 0.10)


func _spawn_parked_vehicle(parent: Node3D, pos: Vector3, yaw: float, is_rv: bool, col: Color, mat_win: Material, mat_wheel: Material) -> void:
	var v := Node3D.new()
	v.position = pos
	v.rotation.y = yaw
	parent.add_child(v)
	var m_body := StandardMaterial3D.new()
	m_body.albedo_color = col
	m_body.roughness = 0.36
	m_body.metallic = 0.22
	if is_rv:
		var hull := MeshInstance3D.new()
		var hm := BoxMesh.new(); hm.size = Vector3(2.55, 2.45, 7.6)
		hull.mesh = hm; hull.material_override = m_body
		hull.position = Vector3(0, 1.55, 0)
		v.add_child(hull)
		var stripe := MeshInstance3D.new()
		var sm := BoxMesh.new(); sm.size = Vector3(2.62, 0.36, 7.65)
		stripe.mesh = sm
		var m_st := StandardMaterial3D.new()
		m_st.albedo_color = [Color("e62424"), Color("1858d8"), Color("ff8c18")][_rng.randi_range(0, 2)]
		stripe.material_override = m_st
		stripe.position = Vector3(0, 1.45, 0)
		v.add_child(stripe)
		var win := MeshInstance3D.new()
		var wm := BoxMesh.new(); wm.size = Vector3(2.25, 0.72, 0.25)
		win.mesh = wm; win.material_override = mat_win
		win.position = Vector3(0, 2.05, 3.72)
		v.add_child(win)
		var wh_m := CylinderMesh.new(); wh_m.top_radius = 0.42; wh_m.bottom_radius = 0.42; wh_m.height = 0.35; wh_m.radial_segments = 10
		for wx in [-1.2, 1.2]:
			for wz in [-2.3, 2.2]:
				var w := MeshInstance3D.new(); w.mesh = wh_m; w.material_override = mat_wheel
				w.position = Vector3(wx, 0.42, wz); w.rotation.z = PI * 0.5
				v.add_child(w)
	else:
		var low := MeshInstance3D.new()
		var lm := BoxMesh.new(); lm.size = Vector3(1.92, 0.78, 4.35)
		low.mesh = lm; low.material_override = m_body
		low.position = Vector3(0, 0.68, 0)
		v.add_child(low)
		var cab := MeshInstance3D.new()
		var cm := BoxMesh.new(); cm.size = Vector3(1.66, 0.62, 2.15)
		cab.mesh = cm; cab.material_override = mat_win
		cab.position = Vector3(0, 1.32, -0.15)
		v.add_child(cab)
		var wh_m := CylinderMesh.new(); wh_m.top_radius = 0.34; wh_m.bottom_radius = 0.34; wh_m.height = 0.28; wh_m.radial_segments = 10
		for wx in [-0.92, 0.92]:
			for wz in [-1.32, 1.32]:
				var w := MeshInstance3D.new(); w.mesh = wh_m; w.material_override = mat_wheel
				w.position = Vector3(wx, 0.34, wz); w.rotation.z = PI * 0.5
				v.add_child(w)


func _build_infield_parked_cars() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var car_cols := [
		Color("e82424"), Color("ffd018"), Color("1c62e8"), Color("20b848"), Color("ff7818"),
		Color("f2f4f8"), Color("7828d8"), Color("00b8d8"), Color("ff3c90"), Color("b0b8c4"),
	]
	var mat_win := StandardMaterial3D.new()
	mat_win.albedo_color = Color(0.10, 0.14, 0.22)
	mat_win.roughness = 0.25
	mat_win.metallic = 0.45
	var mat_wheel := StandardMaterial3D.new()
	mat_wheel.albedo_color = Color(0.08, 0.08, 0.10)
	mat_wheel.roughness = 0.92

	var placed_cars := 0
	var placed_rvs := 0
	var flash_anchors: Array[Vector3] = []

	# South lakefront spectator parking rows
	for row_z in [104.0, 122.0, 140.0, 158.0]:
		var x := -215.0
		while x <= 215.0:
			var xz := Vector2(x + _rng.randf_range(-2.0, 2.0), row_z + _rng.randf_range(-1.5, 1.5))
			if xz.y < 185.0 and _is_clear_of_track(xz, 22.0) and not _in_daytona_lake(xz, 12.0):
				var want_rv: bool = (float(row_z) >= 140.0 and placed_rvs < 8 and _rng.randf() < 0.26)
				if want_rv:
					_spawn_parked_vehicle(holder, Vector3(xz.x, -0.45, xz.y), _rng.randf_range(-0.18, 0.18), true, Color("f0f2f6"), mat_win, mat_wheel)
					placed_rvs += 1
					flash_anchors.append(Vector3(xz.x, 3.2, xz.y))
				elif placed_cars < 42:
					var col: Color = car_cols[_rng.randi_range(0, car_cols.size() - 1)]
					_spawn_parked_vehicle(holder, Vector3(xz.x, -0.45, xz.y), deg_to_rad(32.0 + _rng.randf_range(-6.0, 6.0)), false, col, mat_win, mat_wheel)
					placed_cars += 1
					if placed_cars % 8 == 0:
						flash_anchors.append(Vector3(xz.x, 2.2, xz.y))
			x += 18.0

	# East & West lakeside clearings
	for side_x in [-1.0, 1.0]:
		for z in [-52.0, -28.0, -4.0, 22.0, 46.0]:
			for off_x in [250.0, 282.0, 312.0]:
				var xz := Vector2(side_x * off_x, z + _rng.randf_range(-3.0, 3.0))
				if _is_clear_of_track(xz, 22.0) and not _in_daytona_lake(xz, 12.0):
					if placed_rvs < 8 and off_x > 295.0:
						_spawn_parked_vehicle(holder, Vector3(xz.x, -0.45, xz.y), PI * 0.5, true, Color("f0f2f6"), mat_win, mat_wheel)
						placed_rvs += 1
						flash_anchors.append(Vector3(xz.x, 3.2, xz.y))
					elif placed_cars < 48:
						var col: Color = car_cols[_rng.randi_range(0, car_cols.size() - 1)]
						_spawn_parked_vehicle(holder, Vector3(xz.x, -0.45, xz.y), PI * 0.4 + _rng.randf_range(-0.15, 0.15), false, col, mat_win, mat_wheel)
						placed_cars += 1

	# 10 camera flashes from tailgating fans near parked cars/RVs
	for fi in mini(10, flash_anchors.size()):
		_add_camera_flash(holder, flash_anchors[fi], 0.10)


func _build_boulder_mesh(seed_val: int, r_xz: float, height: float) -> ArrayMesh:
	# Squat, broad, beveled granite rock boulder/mound (no pointy witch-hat spikes!)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var segs := 14
	var ang_warp := PackedFloat32Array()
	var ph1 := rng.randf_range(0.0, TAU)
	var ph2 := rng.randf_range(0.0, TAU)
	for k in segs:
		var a := float(k) / float(segs) * TAU
		ang_warp.append(0.88 + 0.18 * sin(a * 2.0 + ph1) + 0.10 * cos(a * 3.0 + ph2) + rng.randf_range(-0.07, 0.07))

	var tier_r := [1.05, 0.90, 0.62, 0.30]
	var tier_y := [0.0, 0.36, 0.78, 0.96]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for ti in tier_r.size():
		var pts: Array[Vector3] = []
		for k in segs:
			var a := float(k) / float(segs) * TAU
			var warp := ang_warp[k] * rng.randf_range(0.92, 1.08)
			var y_j := rng.randf_range(-0.08, 0.10) * height if ti > 0 else 0.0
			pts.append(Vector3(cos(a) * r_xz * float(tier_r[ti]) * warp, height * float(tier_y[ti]) + y_j, sin(a) * r_xz * float(tier_r[ti]) * warp))
		rings.append(pts)

	for ti in range(rings.size() - 1):
		var r0: Array = rings[ti]
		var r1: Array = rings[ti + 1]
		var v0 := float(ti) * 0.45
		var v1 := float(ti + 1) * 0.45
		for k in segs:
			var k1 := (k + 1) % segs
			var a: Vector3 = r0[k]
			var b: Vector3 = r0[k1]
			var c: Vector3 = r1[k1]
			var d: Vector3 = r1[k]
			var u0 := float(k) / float(segs) * 2.6
			var u1 := float(k + 1) / float(segs) * 2.6
			var nrm := (b - a).cross(d - a).normalized()
			var mid := (a + b + c + d) * 0.25
			if nrm.dot(Vector3(mid.x, 0.25 * height, mid.z)) < 0.0:
				nrm = -nrm
			_add_quad(st, a, b, c, d, Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0), nrm)

	var top_ring: Array = rings[rings.size() - 1]
	var center := Vector3(rng.randf_range(-0.12, 0.12) * r_xz, height * 1.03, rng.randf_range(-0.12, 0.12) * r_xz)
	for k in segs:
		var k1 := (k + 1) % segs
		var p0: Vector3 = top_ring[k]
		var p1: Vector3 = top_ring[k1]
		var nrm := (p1 - center).cross(p0 - center).normalized()
		if nrm.y < 0.0:
			nrm = -nrm
		st.set_normal(nrm)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(center)
		st.set_uv(Vector2(0.8, 0.2)); st.add_vertex(p1)
		st.set_uv(Vector2(0.2, 0.2)); st.add_vertex(p0)

	return st.commit()


func _build_peak_mesh(seed_val: int, r_bot: float, height: float, tiers := 5) -> ArrayMesh:
	# Broad, rugged granite alpine mountain massif with irregular ridge crest (no sharp pyramid cones!)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var segs := 18
	var ridge_ang := rng.randf_range(0.0, PI)
	var ph1 := rng.randf_range(0.0, TAU)
	var ph2 := rng.randf_range(0.0, TAU)
	var ang_warp := PackedFloat32Array()
	for k in segs:
		var a := float(k) / float(segs) * TAU
		# Elongated massif along ridge axis + organic shoulders
		var elong := 1.0 + 0.34 * cos((a - ridge_ang) * 2.0)
		var spur := 0.92 + 0.16 * sin(a * 3.0 + ph1) + 0.10 * cos(a * 5.0 + ph2)
		ang_warp.append(elong * spur * rng.randf_range(0.92, 1.08))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for ti in tiers:
		var t := float(ti) / float(tiers)
		var y := t * height
		# Broad flared alpine foothills rising into craggy shoulders rather than tapering linearly
		var rad := r_bot * pow(1.0 - t * 0.78, 0.80)
		var pts: Array[Vector3] = []
		for k in segs:
			var a := float(k) / float(segs) * TAU
			var warp := ang_warp[k] * (1.0 if ti == 0 else rng.randf_range(0.88, 1.12))
			var ridge_lift := 0.0
			if ti >= 2:
				ridge_lift = cos((a - ridge_ang) * 2.0) * (height * 0.08 * t) + rng.randf_range(-0.04, 0.06) * height
			pts.append(Vector3(cos(a) * rad * warp, y + ridge_lift, sin(a) * rad * warp))
		rings.append(pts)

	for ti in range(tiers - 1):
		var r0: Array = rings[ti]
		var r1: Array = rings[ti + 1]
		var v0 := float(ti) * 0.85
		var v1 := float(ti + 1) * 0.85
		for k in segs:
			var k1 := (k + 1) % segs
			var a: Vector3 = r0[k]
			var b: Vector3 = r0[k1]
			var c: Vector3 = r1[k1]
			var d: Vector3 = r1[k]
			var u0 := float(k) / float(segs) * 5.0
			var u1 := float(k + 1) / float(segs) * 5.0
			var nrm := (b - a).cross(d - a).normalized()
			var mid := (a + b + c + d) * 0.25
			if nrm.dot(Vector3(mid.x, 0.0, mid.z)) < 0.0:
				nrm = -nrm
			_add_quad(st, a, b, c, d, Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0), nrm)

	# Craggy off-center ridge summit instead of centered cone point
	var top_ring: Array = rings[tiers - 1]
	var s_off := r_bot * 0.14
	var summit := Vector3(cos(ridge_ang) * s_off, height + rng.randf_range(2.0, 6.5), sin(ridge_ang) * s_off)
	for k in segs:
		var k1 := (k + 1) % segs
		var p0: Vector3 = top_ring[k]
		var p1: Vector3 = top_ring[k1]
		var nrm := (p1 - summit).cross(p0 - summit).normalized()
		if nrm.y < 0.0:
			nrm = -nrm
		st.set_normal(nrm)
		st.set_uv(Vector2(0.5, 0.1)); st.add_vertex(summit)
		st.set_uv(Vector2(1.0, 0.9)); st.add_vertex(p1)
		st.set_uv(Vector2(0.0, 0.9)); st.add_vertex(p0)

	return st.commit()


func _build_daytona_mountains() -> void:
	var mat_gray_rock := StandardMaterial3D.new()
	mat_gray_rock.albedo_texture = Game.tex("rock_gray.png", true)
	mat_gray_rock.albedo_color = Color(0.92, 0.95, 1.0)
	mat_gray_rock.roughness = 0.94
	mat_gray_rock.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mat_gray_far := StandardMaterial3D.new()
	mat_gray_far.albedo_texture = Game.tex("rock_gray.png", true)
	mat_gray_far.albedo_color = Color(0.76, 0.84, 0.93)
	mat_gray_far.roughness = 0.98
	mat_gray_far.cull_mode = BaseMaterial3D.CULL_DISABLED

	var peaks: Array[ArrayMesh] = [
		_build_peak_mesh(401, 74.0, 88.0, 5),
		_build_peak_mesh(419, 92.0, 118.0, 5),
		_build_peak_mesh(433, 62.0, 74.0, 5),
	]
	const PEAK_R := [74.0, 92.0, 62.0]

	# 26 mid-distance broad jagged gray mountain massifs strictly outside track clearance
	var placed := 0
	for i in 64:
		if placed >= 26:
			break
		var s := float(i) / 64.0 * track.length
		var d := track.sample(s)
		var out_side := -track.pit_side
		var p_idx := placed % peaks.size()
		var sc_xz := _rng.randf_range(0.85, 1.35)
		var sc_y := _rng.randf_range(0.80, 1.25)
		var max_r := float(PEAK_R[p_idx]) * 1.76 * sc_xz + 28.0
		var dist: float = float(d.width) + max_r + _rng.randf_range(16.0, 56.0)
		var r_flat := Vector3(d.right.x, 0.0, d.right.z).normalized()
		var p: Vector3 = (d.pos as Vector3) + r_flat * (out_side * dist)
		if not _is_clear_of_track(Vector2(p.x, p.z), max_r):
			continue
		p.y = -2.5
		var mi := MeshInstance3D.new()
		mi.mesh = peaks[p_idx]
		mi.material_override = mat_gray_rock
		mi.transform = Transform3D(
			Basis.from_euler(Vector3(0.0, _rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sc_xz, sc_y, sc_xz)),
			p)
		add_child(mi)
		placed += 1

	# 22 monumental alpine horizon massifs forming a distant continuous range with guaranteed track clearance
	for i in 22:
		var ang := float(i) / 22.0 * TAU + _rng.randf_range(-0.05, 0.05)
		var p_idx := (i + 1) % peaks.size()
		var sc_xz := _rng.randf_range(1.65, 2.35)
		var h_target := _rng.randf_range(145.0, 255.0)
		var base_h := 88.0 if p_idx == 0 else (118.0 if p_idx == 1 else 74.0)
		var sc_y := h_target / base_h
		var max_r := float(PEAK_R[p_idx]) * 1.76 * sc_xz + 28.0
		var rad := _rng.randf_range(maxf(880.0, max_r + 600.0), maxf(1060.0, max_r + 740.0))
		var p := Vector3(cos(ang) * rad, -2.5, sin(ang) * rad)
		if not _is_clear_of_track(Vector2(p.x, p.z), max_r):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = peaks[p_idx]
		mi.material_override = mat_gray_far
		mi.transform = Transform3D(
			Basis.from_euler(Vector3(0.0, ang + _rng.randf_range(-0.4, 0.4), 0.0)).scaled(Vector3(sc_xz, sc_y, sc_xz)),
			p)
		add_child(mi)

	# 38 rounded granite boulders/outcrops along outer pine slopes & lakeside shoreline
	var boulder_meshes: Array[ArrayMesh] = [
		_build_boulder_mesh(509, 6.2, 3.6),
		_build_boulder_mesh(521, 5.2, 2.8),
	]
	var placed_b := 0
	for _try in 260:
		if placed_b >= 38:
			break
		var pos_xz := Vector2.ZERO
		if placed_b < 22:
			var s := _rng.randf_range(0.0, track.length)
			var d := track.sample(s)
			var out_side := -track.pit_side
			var r_flat := Vector3(d.right.x, 0.0, d.right.z).normalized()
			var dist := float(d.width) + _rng.randf_range(22.0, 68.0)
			var wp: Vector3 = (d.pos as Vector3) + r_flat * (out_side * dist)
			pos_xz = Vector2(wp.x, wp.z)
		else:
			var ang := _rng.randf_range(0.0, TAU)
			var r_l := _daytona_lake_radius_at(ang)
			pos_xz = Vector2(cos(ang) * (r_l.x + _rng.randf_range(8.0, 15.0)), -22.0 + sin(ang) * (r_l.y + _rng.randf_range(8.0, 15.0)))
		var sc_r := _rng.randf_range(0.65, 1.45)
		var sc_h := _rng.randf_range(0.55, 1.05)
		var max_r := 6.2 * 1.25 * sc_r
		if not _is_clear_of_track(pos_xz, max_r + 8.0):
			continue
		if _in_daytona_lake(pos_xz, 5.0):
			continue
		var bmi := MeshInstance3D.new()
		bmi.mesh = boulder_meshes[placed_b % 2]
		bmi.material_override = mat_gray_rock
		bmi.transform = Transform3D(
			Basis.from_euler(Vector3(0.0, _rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sc_r, sc_h, sc_r * _rng.randf_range(0.8, 1.25))),
			Vector3(pos_xz.x, -1.35, pos_xz.y))
		add_child(bmi)
		placed_b += 1


func _build_daytona_pines() -> void:
	var t_tex := Game.tex("tree_pine.png", true)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = t_tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	var qm := QuadMesh.new()
	qm.size = Vector2(9.6, 15.0)
	var xfs: Array[Transform3D] = []

	# ~185 dense outer rocky-slope pines framing the gray mountains
	for _i in 185:
		for _try in 20:
			var s := _rng.randf_range(0.0, track.length)
			var d := track.sample(s)
			var out_side := -track.pit_side
			var dist := float(d.width) + _rng.randf_range(16.0, 96.0)
			var lat := out_side * dist
			var r_flat := Vector3(d.right.x, 0.0, d.right.z).normalized()
			var p: Vector3 = (d.pos as Vector3) + r_flat * lat
			var xz := Vector2(p.x, p.z)
			if not _is_clear_of_track(xz, 10.0) or _in_daytona_lake(xz, 6.0):
				continue
			var sc := _rng.randf_range(0.95, 1.85)
			p.y = _ground_y_at(d, lat) + 7.5 * sc - 0.8
			xfs.append(Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), p))
			break

	# ~95 infield framing pines (turns + lakeside perimeter, leaving south-center sightline open!)
	for _i in 95:
		for _try in 20:
			var ang := _rng.randf_range(0.0, TAU)
			# Keep south center frontstretch window mostly open so players see Lake Lloyd & parked cars!
			if ang > 1.25 and ang < 1.90:
				continue
			var rl := _daytona_lake_radius_at(ang)
			var dist_extra := _rng.randf_range(10.0, 95.0)
			var px := cos(ang) * (rl.x + dist_extra)
			var pz := -22.0 + sin(ang) * (rl.y + dist_extra)
			var xz := Vector2(px, pz)
			if not _is_clear_of_track(xz, 14.0) or _in_daytona_lake(xz, 6.0):
				continue
			# Don't hide the pit garage straight right in front of the start/finish line
			if xz.y > 180.0 and absf(xz.x) < 160.0:
				continue
			var sc := _rng.randf_range(0.88, 1.55)
			xfs.append(Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), Vector3(px, -0.45 + 7.5 * sc - 0.8, pz)))
			break

	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _build_city_skyscrapers() -> void:
	var mat_b := StandardMaterial3D.new()
	mat_b.albedo_texture = Game.tex("building_night.png", true)
	mat_b.uv1_scale = Vector3(2.0, 4.0, 1.0)
	mat_b.emission_enabled = true
	mat_b.emission_texture = mat_b.albedo_texture
	mat_b.emission_energy_multiplier = 0.85
	var bm := BoxMesh.new()
	bm.size = Vector3(24.0, 72.0, 24.0)
	var xfs: Array[Transform3D] = []
	for i in 72:
		if xfs.size() >= 42:
			break
		var s := float(i) / 72.0 * track.length
		var d := track.sample(s)
		var side := 1.0 if (i % 2 == 0) else -1.0
		if side == track.pit_side and track.pit_blend(s) > 0.05:
			side = -side
		var sc_xz := _rng.randf_range(0.7, 1.35)
		var max_r := 18.0 * sc_xz + 14.0
		var dist: float = float(d.width) + max_r + _rng.randf_range(4.0, 36.0)
		var r_flat := Vector3(d.right.x, 0.0, d.right.z).normalized()
		var p: Vector3 = (d.pos as Vector3) + r_flat * (side * dist)
		if not _is_clear_of_track(Vector2(p.x, p.z), max_r):
			continue
		var h_sc := _rng.randf_range(0.65, 1.9)
		p.y = -2.5 + 36.0 * h_sc
		var b := Basis.from_euler(Vector3(0, _rng.randf_range(0, TAU), 0)).scaled(
			Vector3(sc_xz, h_sc, sc_xz))
		xfs.append(Transform3D(b, p))
		# 3 camera flashes on the track-facing side of every skyscraper (outside rotated corner radius!)
		var to_track := Vector3((d.pos as Vector3).x - p.x, 0.0, (d.pos as Vector3).z - p.z).normalized()
		var tangent := Vector3(-to_track.z, 0.0, to_track.x)
		for _fi in 3:
			var h_y := _rng.randf_range(8.0, 56.0 * h_sc)
			var p_flash := Vector3(p.x, h_y, p.z) + to_track * (17.8 * sc_xz) + tangent * _rng.randf_range(-9.0 * sc_xz, 9.0 * sc_xz)
			_add_camera_flash(self, p_flash, 0.28)
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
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
		var p: Vector3 = (d.pos as Vector3) + Vector3(d.right.x, 0.0, d.right.z).normalized() * (float(d.width) + 32.0)
		p.y = -0.5
		pivot.position = p
		var beam := MeshInstance3D.new()
		beam.mesh = cm
		beam.material_override = mat
		beam.position = Vector3(0, 85.0, 0)
		pivot.add_child(beam)
		pivot.set_meta("phase", float(i) * 1.1)
		add_child(pivot)
		searchlights.append(pivot)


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


func update_scenery(delta: float, cam_pos: Vector3, celebrate := false, pit_urgency := 0, pit_full := false) -> void:
	_time += delta
	if sky_cylinder:
		sky_cylinder.global_position = cam_pos

	# Dynamic pit stop entry beacons & glowing road arrows scaled by condition/fuel urgency (or pit full!)
	var b_col := Color("ffd818")
	var b_energy := 0.6
	if pit_full:
		var strobe_full := fmod(_time * 10.0, 1.0) < 0.5
		b_col = Color(1.0, 0.08, 0.04) if strobe_full else Color(0.35, 0.02, 0.02)
		b_energy = 6.2 if strobe_full else 1.4
	elif pit_urgency == 1:
		var p1 := 0.5 + 0.5 * sin(_time * TAU * 2.8)
		b_col = Color("ffd818")
		b_energy = lerpf(1.0, 2.8, p1)
	elif pit_urgency == 2:
		var p2 := 0.5 + 0.5 * sin(_time * TAU * 5.5)
		b_col = Color("ff6a08")
		b_energy = lerpf(1.2, 4.0, p2)
	elif pit_urgency >= 3:
		var strobe := fmod(_time * 9.5, 1.0) < 0.5
		b_col = Color("ff1818") if strobe else Color("ffffff")
		b_energy = 5.5 if strobe else 1.5
	for lm in _pit_beacon_mats:
		lm.albedo_color = b_col
		lm.emission = b_col
		lm.emission_energy_multiplier = b_energy
	if _pit_arrow_mat:
		_pit_arrow_mat.emission = b_col
		_pit_arrow_mat.emission_energy_multiplier = 0.45 if (pit_urgency == 0 and not pit_full) else b_energy * 0.45

	if _water_mat:
		_water_mat.uv1_offset = Vector3(fmod(_time * 0.032, 1.0), sin(_time * 0.45) * 0.018, 0.0)

	# Lively crowd animation (bouncing cheer + bright starburst camera flashes)
	for cm in crowd_mats:
		cm.uv1_offset.y = sin(_time * 6.5) * 0.035
	for sp in _flash_sprites:
		var ph: float = sp.get_meta("phase")
		var r1: float = sp.get_meta("r1", 7.3)
		var r2: float = sp.get_meta("r2", 13.7)
		var v := sin(_time * r1 + ph) * sin(_time * r2 + ph * 1.73)
		var a := pow(clampf((v - 0.62) / 0.38, 0.0, 1.0), 1.45)
		sp.visible = a > 0.03
		if sp.visible:
			sp.modulate = Color(1.0, 0.99, 0.94, a)
			sp.scale = Vector3.ONE * lerpf(0.65, 1.42, a)

	# Searchlights sweeping the night sky
	for sl in searchlights:
		var ph: float = sl.get_meta("phase")
		sl.rotation.x = sin(_time * 0.65 + ph) * 0.45
		sl.rotation.z = cos(_time * 0.5 + ph * 1.3) * 0.45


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
