class_name CarVisual
extends Node3D
## Exact sculpted Daytona USA Model-2 stock car body shared by ALL cars on track.
## Differences between cars come from their GPU-painted NASCAR liveries, sponsors,
## racing numbers, and extra metallic sheen on named Rivals.

static var _body_mesh: ArrayMesh = null
static var _livery_shader: Shader = null
static var _tex_shading: Texture2D = null
static var _tex_patterns: Texture2D = null
static var _tex_digits: Texture2D = null
static var _tex_sponsors: Texture2D = null
static var _tex_tire: Texture2D = null
static var _tire_mat: StandardMaterial3D = null
static var _rubber_mat: StandardMaterial3D = null

var body_root: Node3D
var wheels: Array[Node3D] = []
var front_wheels: Array[Node3D] = []
var brake_mat: StandardMaterial3D
var flame_mesh: MeshInstance3D
var smoke_left: Sprite3D
var smoke_right: Sprite3D
var rival_label: Label3D


static func _ensure_assets() -> void:
	if _livery_shader == null:
		_livery_shader = load("res://shaders/car_livery.gdshader")
	if _tex_shading == null:
		_tex_shading = Game.tex("car_shading.png", true)
	if _tex_patterns == null:
		_tex_patterns = Game.tex("car_patterns.png", true)
	if _tex_digits == null:
		_tex_digits = Game.tex("car_digits.png", true)
	if _tex_sponsors == null:
		_tex_sponsors = Game.tex("sponsors.png", true)
	if _tex_tire == null:
		_tex_tire = Game.tex("car_tire.png", true)
	if _tire_mat == null:
		_tire_mat = StandardMaterial3D.new()
		_tire_mat.albedo_texture = _tex_tire
		_tire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_tire_mat.alpha_scissor_threshold = 0.5
		_tire_mat.roughness = 0.65
		_tire_mat.metallic = 0.15
	if _rubber_mat == null:
		_rubber_mat = StandardMaterial3D.new()
		_rubber_mat.albedo_color = Color(0.08, 0.08, 0.10)
		_rubber_mat.roughness = 0.92
	if _body_mesh == null:
		_body_mesh = _build_daytona_mesh()


func build(_model_id: int, livery: Dictionary, rival_name := "") -> void:
	_ensure_assets()
	body_root = Node3D.new()
	add_child(body_root)

	var is_riv := (rival_name != "") or bool(livery.get("is_rival", false))
	var mat_body := ShaderMaterial.new()
	mat_body.shader = _livery_shader
	mat_body.set_shader_parameter("tex_shading", _tex_shading)
	mat_body.set_shader_parameter("tex_patterns", _tex_patterns)
	mat_body.set_shader_parameter("tex_digits", _tex_digits)
	mat_body.set_shader_parameter("tex_sponsors", _tex_sponsors)
	mat_body.set_shader_parameter("c1", livery.c1)
	mat_body.set_shader_parameter("c2", livery.c2)
	mat_body.set_shader_parameter("c3", livery.c3)
	mat_body.set_shader_parameter("skirt_col", livery.get("skirt", Color(0.76, 0.78, 0.82)))
	mat_body.set_shader_parameter("num_col", livery.get("num_col", Color(1.0, 0.92, 0.14)))
	mat_body.set_shader_parameter("pattern_idx", int(livery.pattern) % 8)
	var num := int(livery.number) % 100
	var tens := -1 if num < 10 else (num / 10)
	var ones := num % 10
	mat_body.set_shader_parameter("num_tens", tens)
	mat_body.set_shader_parameter("num_ones", ones)
	mat_body.set_shader_parameter("sponsor_idx", int(livery.sponsor) % 16)
	mat_body.set_shader_parameter("sponsor2_idx", int(livery.sponsor2) % 16)
	mat_body.set_shader_parameter("is_rival", 1.0 if is_riv else 0.0)

	# 1. Exact sculpted Daytona stock car body mesh
	var body := MeshInstance3D.new()
	body.mesh = _body_mesh
	body.material_override = mat_body
	body_root.add_child(body)

	# 2. Angled NASCAR rear lip spoiler (matches Daytona Hornet & Scorpio!)
	var mat_spoiler := StandardMaterial3D.new()
	mat_spoiler.albedo_color = livery.c2
	mat_spoiler.roughness = 0.28
	mat_spoiler.metallic = 0.25
	var spoiler := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.88, 0.24, 0.08)
	spoiler.mesh = sm
	spoiler.material_override = mat_spoiler
	spoiler.position = Vector3(0.0, 0.95, 2.34)
	spoiler.rotation.x = deg_to_rad(-38.0)
	body_root.add_child(spoiler)

	# 3. Dark underbody pan + twin chrome side exhausts
	var pan := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(1.86, 0.14, 4.45)
	pan.mesh = pm
	pan.material_override = _rubber_mat
	pan.position = Vector3(0, 0.22, -0.02)
	body_root.add_child(pan)

	# 4. Brake lights (glowing red NASCAR strips at rear fascia)
	brake_mat = StandardMaterial3D.new()
	brake_mat.albedo_color = Color(0.55, 0.05, 0.04)
	brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.1, 0.04)
	brake_mat.emission_energy_multiplier = 0.35
	var bm_tail := BoxMesh.new()
	bm_tail.size = Vector3(0.46, 0.16, 0.06)
	for sx in [-0.66, 0.66]:
		var tl := MeshInstance3D.new()
		tl.mesh = bm_tail
		tl.material_override = brake_mat
		tl.position = Vector3(sx, 0.64, 2.43)
		body_root.add_child(tl)

	# 5. Exhaust backfire flame (hidden until shift/downshift)
	flame_mesh = MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.02
	fm.bottom_radius = 0.16
	fm.height = 0.72
	fm.radial_segments = 6
	flame_mesh.mesh = fm
	var mat_flame := StandardMaterial3D.new()
	mat_flame.albedo_color = Color(1.0, 0.74, 0.15)
	mat_flame.emission_enabled = true
	mat_flame.emission = Color(1.0, 0.52, 0.06)
	mat_flame.emission_energy_multiplier = 4.0
	mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mesh.material_override = mat_flame
	flame_mesh.position = Vector3(0.68, 0.26, 2.68)
	flame_mesh.rotation.x = PI * 0.5
	flame_mesh.visible = false
	body_root.add_child(flame_mesh)

	# 6. Ground contact shadow quad
	var sh := MeshInstance3D.new()
	var shm := QuadMesh.new()
	shm.size = Vector2(2.38, 5.20)
	sh.mesh = shm
	var mat_sh := StandardMaterial3D.new()
	mat_sh.albedo_color = Color(0.0, 0.0, 0.0, 0.62)
	mat_sh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_sh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh.material_override = mat_sh
	sh.position = Vector3(0, 0.05, -0.02)
	sh.rotation.x = -PI * 0.5
	add_child(sh)

	# 7. Four wide racing slicks with spinning RADIX EAGLE sidewall decals!
	var wheel_pos := [
		Vector3(-0.96, 0.36, -1.46), Vector3(0.96, 0.36, -1.46),
		Vector3(-0.96, 0.36, 1.44), Vector3(0.96, 0.36, 1.44),
	]
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.36
	cyl.bottom_radius = 0.36
	cyl.height = 0.34
	cyl.radial_segments = 16
	var disc := QuadMesh.new()
	disc.size = Vector2(0.72, 0.72)
	for i in 4:
		var pivot := Node3D.new()
		pivot.position = wheel_pos[i]
		var spin := Node3D.new()
		var tire := MeshInstance3D.new()
		tire.mesh = cyl
		tire.material_override = _rubber_mat
		tire.rotation.z = PI * 0.5
		spin.add_child(tire)
		# Outer wheel disc showing yellow RADIX EAGLE letters + 5-lug steel rim
		var sx := -1.0 if (i % 2 == 0) else 1.0
		var face := MeshInstance3D.new()
		face.mesh = disc
		face.material_override = _tire_mat
		face.position = Vector3(sx * 0.175, 0.0, 0.0)
		face.rotation.y = PI * 0.5 * sx
		spin.add_child(face)
		pivot.add_child(spin)
		add_child(pivot)
		wheels.append(spin)
		if i < 2:
			front_wheels.append(pivot)

	# 8. Tire smoke sprites
	var smoke_tex := Game.tex("smoke.png")
	for sx in [-0.94, 0.94]:
		var sp := Sprite3D.new()
		sp.texture = smoke_tex
		sp.pixel_size = 0.032
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.modulate = Color(0.92, 0.92, 0.95, 0.0)
		sp.position = Vector3(sx, 0.40, 2.02)
		add_child(sp)
		if sx < 0.0:
			smoke_left = sp
		else:
			smoke_right = sp

	# 9. Floating Rival tag
	if rival_name != "":
		rival_label = Label3D.new()
		rival_label.text = "★ " + rival_name + " ★"
		rival_label.font = Game.arcade_font if Game.arcade_font else Game.pixel_font
		rival_label.font_size = 34
		rival_label.pixel_size = 0.012
		rival_label.modulate = Color(1.0, 0.92, 0.12)
		rival_label.outline_modulate = Color(0.68, 0.0, 0.0)
		rival_label.outline_size = 8
		rival_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		rival_label.position = Vector3(0, 2.15, 0)
		add_child(rival_label)


func update_visual(delta: float, speed: float, steer: float, braking: bool, drift_amt: float,
		roll: float, pitch: float, lift_y: float, backfire_t: float) -> void:
	for w in wheels:
		w.rotation.x -= speed * delta / 0.36
	for fw in front_wheels:
		fw.rotation.y = -steer * 0.40
	body_root.rotation.z = lerpf(body_root.rotation.z, roll, clampf(delta * 10.0, 0.0, 1.0))
	body_root.rotation.x = lerpf(body_root.rotation.x, pitch, clampf(delta * 10.0, 0.0, 1.0))
	body_root.position.y = lerpf(body_root.position.y, lift_y, clampf(delta * 12.0, 0.0, 1.0))
	brake_mat.emission_energy_multiplier = 3.6 if braking else 0.35
	flame_mesh.visible = backfire_t > 0.0
	if flame_mesh.visible:
		flame_mesh.scale = Vector3(1.0, randf_range(0.7, 1.4), 1.0)
	var sa := clampf(drift_amt * 0.85, 0.0, 0.85)
	if smoke_left:
		smoke_left.modulate.a = sa
		smoke_left.scale = Vector3.ONE * (0.8 + drift_amt * 1.1)
	if smoke_right:
		smoke_right.modulate.a = sa
		smoke_right.scale = Vector3.ONE * (0.8 + drift_amt * 1.1)


# ---------------------------------------------------------------- exact sculpted Daytona USA coupe mesh
static func _build_daytona_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Longitudinal stations: [z, y_top, half_w_top, y_belt, half_w_belt, y_bot, half_w_bot, v_top]
	# Maps cleanly onto car_shading.png & car_patterns.png left half u=[0.0..0.5], v=[0.0..1.0]
	var stations := [
		[-2.44, 0.22, 0.90, 0.22, 0.94, 0.16, 0.94, 0.01], # 0: front air dam bottom
		[-2.42, 0.44, 0.95, 0.36, 0.99, 0.17, 0.97, 0.05], # 1: front valance/grille bottom
		[-2.34, 0.66, 0.98, 0.56, 1.02, 0.18, 1.00, 0.11], # 2: nose edge / headlight top
		[-1.80, 0.77, 1.00, 0.66, 1.04, 0.18, 1.02, 0.22], # 3: mid hood
		[-1.02, 0.85, 1.00, 0.75, 1.05, 0.18, 1.02, 0.34], # 4: base of windshield
		[-0.28, 1.29, 0.77, 0.80, 1.05, 0.18, 1.02, 0.48], # 5: front roof header
		[ 0.58, 1.28, 0.76, 0.81, 1.05, 0.18, 1.02, 0.64], # 6: rear roof header
		[ 1.56, 0.89, 0.96, 0.82, 1.05, 0.19, 1.02, 0.78], # 7: base of fastback rear glass
		[ 2.34, 0.85, 0.97, 0.79, 1.02, 0.22, 0.98, 0.89], # 8: trunk deck rear lip
		[ 2.43, 0.50, 0.95, 0.48, 0.98, 0.24, 0.95, 0.96], # 9: rear fascia lower ridge
		[ 2.36, 0.24, 0.92, 0.24, 0.94, 0.22, 0.92, 0.99], # 10: rear bumper under-tuck
	]

	var n := stations.size()
	# 1. TOP / FRONT / REAR SHELL (left half UV u=[0.01..0.49], v=v_top)
	# 4 strips across width: [-1.0, -0.5, 0.0, 0.5, 1.0] with slight roof/hood crown!
	var xs := [-1.0, -0.55, 0.0, 0.55, 1.0]
	var crowns := [0.0, 0.028, 0.04, 0.028, 0.0]
	var us := [0.015, 0.13, 0.25, 0.37, 0.485]
	for i in n - 1:
		var s0: Array = stations[i]
		var s1: Array = stations[i + 1]
		var is_cabin := (i == 4 or i == 5 or i == 6)
		var c_scale := 1.0 if (i >= 2 and i <= 7) else 0.15
		for j in 4:
			var a := Vector3(xs[j] * float(s0[2]), float(s0[1]) + crowns[j] * c_scale, float(s0[0]))
			var b := Vector3(xs[j + 1] * float(s0[2]), float(s0[1]) + crowns[j + 1] * c_scale, float(s0[0]))
			var c := Vector3(xs[j + 1] * float(s1[2]), float(s1[1]) + crowns[j + 1] * c_scale, float(s1[0]))
			var d := Vector3(xs[j] * float(s1[2]), float(s1[1]) + crowns[j] * c_scale, float(s1[0]))
			var ua := Vector2(us[j], float(s0[7]))
			var ub := Vector2(us[j + 1], float(s0[7]))
			var uc := Vector2(us[j + 1], float(s1[7]))
			var ud := Vector2(us[j], float(s1[7]))
			# CW winding from +Y (front->back is +Z down, left->right is +X right)
			st.set_uv(ua); st.add_vertex(a)
			st.set_uv(ub); st.add_vertex(b)
			st.set_uv(uc); st.add_vertex(c)
			st.set_uv(ua); st.add_vertex(a)
			st.set_uv(uc); st.add_vertex(c)
			st.set_uv(ud); st.add_vertex(d)
		# Keep cabin edge smooth (side greenhouse connects directly to top edge)
		if is_cabin:
			pass

	# 2. LEFT & RIGHT SCULPTED FLANKS + SIDE GREENHOUSE (right half UV u=[0.51..0.99], v=[0.06..0.96])
	for sx in [-1.0, 1.0]:
		for i in n - 1:
			var s0: Array = stations[i]
			var s1: Array = stations[i + 1]
			var ru0 := lerpf(0.51, 0.99, (float(s0[0]) + 2.44) / 4.88)
			var ru1 := lerpf(0.51, 0.99, (float(s1[0]) + 2.44) / 4.88)
			# Upper strip: greenhouse / tumble-home shoulder (v=0.06..0.35 on cabin, else 0.35..0.38)
			var top_v0 := 0.06 if (i >= 4 and i <= 7) else 0.35
			var top_v1 := 0.06 if (i + 1 >= 4 and i + 1 <= 7) else 0.35
			var p0_top := Vector3(sx * float(s0[2]), float(s0[1]), float(s0[0]))
			var p1_top := Vector3(sx * float(s1[2]), float(s1[1]), float(s1[0]))
			var p0_blt := Vector3(sx * float(s0[4]), float(s0[3]), float(s0[0]))
			var p1_blt := Vector3(sx * float(s1[4]), float(s1[3]), float(s1[0]))
			var p0_bot := Vector3(sx * float(s0[6]), float(s0[5]), float(s0[0]))
			var p1_bot := Vector3(sx * float(s1[6]), float(s1[5]), float(s1[0]))

			# Upper side band (tumble-home + side windows!)
			_emit_side_quad(st, sx, p0_blt, p1_blt, p1_top, p0_top,
				Vector2(ru0, 0.35), Vector2(ru1, 0.35), Vector2(ru1, top_v1), Vector2(ru0, top_v0))
			# Lower side body band (doors, number plate, contingency decals, skirt, wheel arches!)
			_emit_side_quad(st, sx, p0_bot, p1_bot, p1_blt, p0_blt,
				Vector2(ru0, 0.95), Vector2(ru1, 0.95), Vector2(ru1, 0.35), Vector2(ru0, 0.35))

	st.generate_normals()
	return st.commit()


static func _emit_side_quad(st: SurfaceTool, sx: float,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2) -> void:
	if sx > 0.0:
		# Right flank (+X): CW from +X is (a, b, c) + (a, c, d)
		st.set_uv(uva); st.add_vertex(a)
		st.set_uv(uvb); st.add_vertex(b)
		st.set_uv(uvc); st.add_vertex(c)
		st.set_uv(uva); st.add_vertex(a)
		st.set_uv(uvc); st.add_vertex(c)
		st.set_uv(uvd); st.add_vertex(d)
	else:
		# Left flank (-X): CW from -X is (a, d, c) + (a, c, b)
		st.set_uv(uva); st.add_vertex(a)
		st.set_uv(uvd); st.add_vertex(d)
		st.set_uv(uvc); st.add_vertex(c)
		st.set_uv(uva); st.add_vertex(a)
		st.set_uv(uvc); st.add_vertex(c)
		st.set_uv(uvb); st.add_vertex(b)
