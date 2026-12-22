class_name CarVisual
extends Node3D
## Builds one of 4 distinct Sega Model 2 style low-poly stock car bodies
## with a unique painted livery texture, spinning wheels, brake lights,
## drift smoke, and optional rival nameplate.

static var _livery_tex_cache := {}
static var _sponsors_img: Image = null

var body_root: Node3D
var wheels: Array[Node3D] = []
var front_wheels: Array[Node3D] = []
var brake_mat: StandardMaterial3D
var flame_mesh: MeshInstance3D
var smoke_left: Sprite3D
var smoke_right: Sprite3D
var rival_label: Label3D


func build(model_id: int, livery: Dictionary, rival_name := "") -> void:
	body_root = Node3D.new()
	add_child(body_root)

	var liv_tex := _get_livery_texture(livery, false)
	var num_tex := _get_number_texture(livery)
	var mat_body := StandardMaterial3D.new()
	mat_body.albedo_texture = liv_tex
	mat_body.uv1_scale = Vector3(3.0, 2.0, 1.0)
	mat_body.roughness = 0.35
	mat_body.metallic = 0.2

	var mat_decal := StandardMaterial3D.new()
	mat_decal.albedo_texture = num_tex
	mat_decal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_decal.roughness = 0.35

	var mat_glass := StandardMaterial3D.new()
	mat_glass.albedo_color = Color(0.10, 0.16, 0.26)
	mat_glass.roughness = 0.15
	mat_glass.metallic = 0.55

	var mat_dark := StandardMaterial3D.new()
	mat_dark.albedo_color = Color(0.10, 0.10, 0.12)
	mat_dark.roughness = 0.85

	var mat_accent := StandardMaterial3D.new()
	mat_accent.albedo_color = livery.c2
	mat_accent.roughness = 0.35

	var mat_rim := StandardMaterial3D.new()
	mat_rim.albedo_color = Color(0.88, 0.86, 0.72)
	mat_rim.metallic = 0.5

	brake_mat = StandardMaterial3D.new()
	brake_mat.albedo_color = Color(0.45, 0.04, 0.04)
	brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.08, 0.04)
	brake_mat.emission_energy_multiplier = 0.35

	var side_x := 1.03
	# Model dimensions differ clearly across all 4 chassis!
	match model_id % 4:
		0: # STALLION GT - classic balanced NASCAR coupe
			_add_box(body_root, Vector3(2.04, 0.62, 4.75), Vector3(0, 0.60, 0), mat_body)
			_add_box(body_root, Vector3(1.66, 0.50, 2.05), Vector3(0, 1.10, 0.10), mat_body)
			_add_box(body_root, Vector3(1.56, 0.42, 2.15), Vector3(0, 1.07, 0.10), mat_glass)
			_add_box(body_root, Vector3(1.94, 0.24, 0.16), Vector3(0, 1.02, 2.24), mat_accent, Vector3(-0.35, 0, 0)) # lip spoiler
			_add_box(body_root, Vector3(2.08, 0.18, 0.30), Vector3(0, 0.34, -2.35), mat_dark) # front splitter
			side_x = 1.03
		1: # VIPER X - sleek low-slung aero wedge
			_add_box(body_root, Vector3(2.08, 0.52, 4.95), Vector3(0, 0.54, 0), mat_body)
			_add_box(body_root, Vector3(1.96, 0.30, 1.55), Vector3(0, 0.66, -1.65), mat_body, Vector3(0.14, 0, 0)) # wedge nose
			_add_box(body_root, Vector3(1.54, 0.42, 1.90), Vector3(0, 0.98, 0.22), mat_body)
			_add_box(body_root, Vector3(1.46, 0.35, 2.02), Vector3(0, 0.96, 0.22), mat_glass)
			_add_box(body_root, Vector3(2.04, 0.12, 0.34), Vector3(0, 1.18, 2.25), mat_accent) # high wing
			for sx in [-0.72, 0.72]:
				_add_box(body_root, Vector3(0.08, 0.42, 0.26), Vector3(sx, 0.96, 2.25), mat_dark)
			side_x = 1.05
		2: # BRUISER 427 - wide boxy muscle fastback
			_add_box(body_root, Vector3(2.16, 0.68, 4.82), Vector3(0, 0.64, 0), mat_body)
			_add_box(body_root, Vector3(1.78, 0.52, 2.25), Vector3(0, 1.18, 0.18), mat_body)
			_add_box(body_root, Vector3(1.68, 0.44, 2.34), Vector3(0, 1.14, 0.18), mat_glass)
			_add_box(body_root, Vector3(0.68, 0.20, 1.15), Vector3(0, 1.04, -1.35), mat_dark) # hood blower scoop
			_add_box(body_root, Vector3(2.14, 0.30, 0.18), Vector3(0, 1.08, 2.32), mat_accent, Vector3(-0.22, 0, 0))
			side_x = 1.09
		3: # PHANTOM RS - compact agile GT racer with wide fenders + wing
			_add_box(body_root, Vector3(2.00, 0.56, 4.60), Vector3(0, 0.56, 0), mat_body)
			_add_box(body_root, Vector3(2.14, 0.36, 1.25), Vector3(0, 0.52, -1.35), mat_accent) # wide front arches
			_add_box(body_root, Vector3(2.16, 0.38, 1.35), Vector3(0, 0.54, 1.32), mat_accent) # wide rear arches
			_add_box(body_root, Vector3(1.56, 0.46, 1.85), Vector3(0, 1.02, 0.08), mat_body)
			_add_box(body_root, Vector3(1.48, 0.38, 1.98), Vector3(0, 1.00, 0.08), mat_glass)
			_add_box(body_root, Vector3(2.08, 0.10, 0.40), Vector3(0, 1.26, 2.12), mat_dark) # GT wing
			for sx in [-0.82, 0.82]:
				_add_box(body_root, Vector3(0.08, 0.48, 0.24), Vector3(sx, 1.00, 2.12), mat_dark)
			side_x = 1.01

	# Crisp racing number plate decals on roof and both doors
	var q_roof := QuadMesh.new()
	q_roof.size = Vector2(1.05, 0.82)
	var roof_num := MeshInstance3D.new()
	roof_num.mesh = q_roof
	roof_num.material_override = mat_decal
	roof_num.position = Vector3(0, 1.45 if model_id == 2 else (1.20 if model_id == 1 else 1.36), 0.12)
	roof_num.rotation.x = -PI * 0.5
	body_root.add_child(roof_num)

	var q_door := QuadMesh.new()
	q_door.size = Vector2(0.95, 0.56)
	for sx in [-1.0, 1.0]:
		var dn := MeshInstance3D.new()
		dn.mesh = q_door
		dn.material_override = mat_decal
		dn.position = Vector3(sx * side_x, 0.62, 0.05)
		dn.rotation.y = PI * 0.5 * sx
		body_root.add_child(dn)

	# Brake lights
	for sx in [-0.72, 0.72]:
		_add_box(body_root, Vector3(0.46, 0.18, 0.10), Vector3(sx, 0.68, 2.38), brake_mat)
	# Headlights
	var mat_head := StandardMaterial3D.new()
	mat_head.albedo_color = Color(1.0, 0.98, 0.85)
	mat_head.emission_enabled = true
	mat_head.emission = Color(1.0, 0.96, 0.82)
	mat_head.emission_energy_multiplier = 1.6
	for sx in [-0.72, 0.72]:
		_add_box(body_root, Vector3(0.42, 0.16, 0.10), Vector3(sx, 0.62, -2.38), mat_head)

	# Exhaust backfire cone (hidden until gear shift)
	flame_mesh = MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.02
	fm.bottom_radius = 0.18
	fm.height = 0.75
	fm.radial_segments = 6
	flame_mesh.mesh = fm
	var mat_flame := StandardMaterial3D.new()
	mat_flame.albedo_color = Color(1.0, 0.72, 0.15)
	mat_flame.emission_enabled = true
	mat_flame.emission = Color(1.0, 0.5, 0.05)
	mat_flame.emission_energy_multiplier = 4.0
	mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mesh.material_override = mat_flame
	flame_mesh.position = Vector3(0.48, 0.34, 2.75)
	flame_mesh.rotation.x = PI * 0.5
	flame_mesh.visible = false
	body_root.add_child(flame_mesh)

	# Dark ground shadow quad under car (cheap & crisp!)
	var sh := MeshInstance3D.new()
	var sm := QuadMesh.new()
	sm.size = Vector2(2.45, 5.25)
	sh.mesh = sm
	var mat_sh := StandardMaterial3D.new()
	mat_sh.albedo_color = Color(0.0, 0.0, 0.0, 0.58)
	mat_sh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_sh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh.material_override = mat_sh
	sh.position = Vector3(0, 0.06, 0)
	sh.rotation.x = -PI * 0.5
	add_child(sh)

	# 4 Wheels
	var wheel_pos := [
		Vector3(-1.02, 0.38, -1.45), Vector3(1.02, 0.38, -1.45),
		Vector3(-1.02, 0.38, 1.45), Vector3(1.02, 0.38, 1.45),
	]
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.38
	cyl.bottom_radius = 0.38
	cyl.height = 0.34
	cyl.radial_segments = 10
	var rim_cyl := CylinderMesh.new()
	rim_cyl.top_radius = 0.22
	rim_cyl.bottom_radius = 0.22
	rim_cyl.height = 0.36
	rim_cyl.radial_segments = 8
	for i in 4:
		var pivot := Node3D.new()
		pivot.position = wheel_pos[i]
		var spin := Node3D.new()
		var tire := MeshInstance3D.new()
		tire.mesh = cyl
		tire.material_override = mat_dark
		tire.rotation.z = PI * 0.5
		spin.add_child(tire)
		var rim := MeshInstance3D.new()
		rim.mesh = rim_cyl
		rim.material_override = mat_rim
		rim.rotation.z = PI * 0.5
		spin.add_child(rim)
		pivot.add_child(spin)
		add_child(pivot)
		wheels.append(spin)
		if i < 2:
			front_wheels.append(pivot)

	# Tire smoke sprites (rear wheels)
	var smoke_tex := Game.tex("smoke.png")
	for sx in [-0.95, 0.95]:
		var sp := Sprite3D.new()
		sp.texture = smoke_tex
		sp.pixel_size = 0.032
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.modulate = Color(0.92, 0.92, 0.95, 0.0)
		sp.position = Vector3(sx, 0.42, 2.05)
		add_child(sp)
		if sx < 0.0:
			smoke_left = sp
		else:
			smoke_right = sp

	# Optional floating Rival tag above car
	if rival_name != "":
		rival_label = Label3D.new()
		rival_label.text = "★ " + rival_name + " ★"
		rival_label.font = Game.pixel_font
		rival_label.font_size = 24
		rival_label.pixel_size = 0.015
		rival_label.modulate = Color(1.0, 0.92, 0.1)
		rival_label.outline_modulate = Color(0.65, 0.0, 0.0)
		rival_label.outline_size = 6
		rival_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		rival_label.no_depth_test = false
		rival_label.position = Vector3(0, 2.35, 0)
		add_child(rival_label)


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func update_visual(delta: float, speed: float, steer: float, braking: bool, drift_amt: float,
		roll: float, pitch: float, lift_y: float, backfire_t: float) -> void:
	for w in wheels:
		w.rotation.x -= speed * delta / 0.38
	for fw in front_wheels:
		fw.rotation.y = -steer * 0.42
	body_root.rotation.z = lerpf(body_root.rotation.z, roll, clampf(delta * 10.0, 0.0, 1.0))
	body_root.rotation.x = lerpf(body_root.rotation.x, pitch, clampf(delta * 10.0, 0.0, 1.0))
	body_root.position.y = lerpf(body_root.position.y, lift_y, clampf(delta * 12.0, 0.0, 1.0))
	brake_mat.emission_energy_multiplier = 3.2 if braking else 0.35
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


# ---------------------------------------------------------------- procedural livery painter
static func _get_livery_texture(liv: Dictionary, with_number := true) -> ImageTexture:
	var cache_key := "%s_%d_%d_%s" % [str(liv.key), int(liv.number), int(liv.sponsor), "n" if with_number else "b"]
	if _livery_tex_cache.has(cache_key):
		return _livery_tex_cache[cache_key]

	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c1: Color = liv.c1
	var c2: Color = liv.c2
	var c3: Color = liv.c3
	var pat: int = int(liv.pattern)
	img.fill(c1)

	for y in sz:
		for x in sz:
			var u := float(x) / float(sz)
			var v := float(y) / float(sz)
			var col := c1
			match pat:
				0: # Classic dual center stripes
					if absf(u - 0.5) < 0.16:
						col = c2
					elif absf(u - 0.5) < 0.20:
						col = c3
				1: # Daytona split hood/rear (yellow front, red rear + white skirt)
					if v < 0.36:
						col = c2
					elif v > 0.84:
						col = c3
				2: # Bold diagonal racing slash
					var d := u * 0.7 + v * 0.7
					if absf(d - 0.65) < 0.12:
						col = c2
					elif absf(d - 0.80) < 0.05:
						col = c3
				3: # Lightning / zig-zag side flash
					var wave := 0.5 + 0.14 * sin(v * 18.0)
					if absf(u - wave) < 0.11:
						col = c2
					elif absf(u - wave) < 0.16:
						col = c3
				4: # Chevron V-nose
					var dv := absf(u - 0.5) + v * 0.6
					if dv < 0.42:
						col = c2
					elif dv < 0.48:
						col = c3
				5: # Horizontal triple-band stock car
					if v > 0.38 and v < 0.62:
						col = c2
					elif v > 0.62 and v < 0.70:
						col = c3
				6: # Side scallops / two-tone
					if u < 0.24 or u > 0.76:
						col = c2
					elif u < 0.29 or u > 0.71:
						col = c3
				7: # Checkerboard tail + nose stripe
					if v > 0.72:
						if ((x / 8) + (y / 8)) % 2 == 0:
							col = c2
						else:
							col = c3
					elif absf(u - 0.5) < 0.10:
						col = c2
			img.set_pixel(x, y, col)

	if with_number:
		# White oval number plate in center + crisp pixel digits
		var cx := 64
		var cy := 64
		for y in range(cy - 22, cy + 22):
			for x in range(cx - 28, cx + 28):
				var dx := float(x - cx) / 28.0
				var dy := float(y - cy) / 22.0
				var r2 := dx * dx + dy * dy
				if r2 < 0.82:
					img.set_pixel(x, y, Color.WHITE)
				elif r2 < 1.0:
					img.set_pixel(x, y, Color.BLACK)
		_draw_number(img, int(liv.number), cx, cy, Color(0.08, 0.08, 0.10))
		# Stamp a tiny sponsor badge from sponsors.png onto the hood area
		_stamp_sponsor(img, int(liv.sponsor))

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_livery_tex_cache[cache_key] = tex
	return tex


static func _get_number_texture(liv: Dictionary) -> ImageTexture:
	var cache_key := "num_%d" % int(liv.number)
	if _livery_tex_cache.has(cache_key):
		return _livery_tex_cache[cache_key]
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := 32
	var cy := 32
	for y in sz:
		for x in sz:
			var dx := float(x - cx) / 29.0
			var dy := float(y - cy) / 23.0
			var r2 := dx * dx + dy * dy
			if r2 < 0.80:
				img.set_pixel(x, y, Color.WHITE)
			elif r2 < 1.0:
				img.set_pixel(x, y, Color.BLACK)
	_draw_number(img, int(liv.number), cx, cy, Color(0.08, 0.08, 0.10))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_livery_tex_cache[cache_key] = tex
	return tex


static func _stamp_sponsor(dst: Image, sponsor_idx: int) -> void:
	if _sponsors_img == null:
		var t := Game.tex("sponsors.png", false)
		if t:
			var im := t.get_image()
			if im:
				if im.is_compressed():
					im.decompress()
				_sponsors_img = im
	if _sponsors_img == null or _sponsors_img.get_width() < 256:
		return
	var idx := sponsor_idx % 16
	var sx := (idx % 4) * 256
	var sy := (idx / 4) * 256
	var patch := _sponsors_img.get_region(Rect2i(sx, sy, 256, 256))
	patch.resize(44, 24, Image.INTERPOLATE_BILINEAR)
	dst.blend_rect(patch, Rect2i(0, 0, 44, 24), Vector2i(42, 10))


const DIGITS := {
	"0": ["111", "101", "101", "101", "111"],
	"1": ["010", "110", "010", "010", "111"],
	"2": ["111", "001", "111", "100", "111"],
	"3": ["111", "001", "111", "001", "111"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "111", "001", "111"],
	"6": ["111", "100", "111", "101", "111"],
	"7": ["111", "001", "001", "010", "010"],
	"8": ["111", "101", "111", "101", "111"],
	"9": ["111", "101", "111", "001", "111"],
}


static func _draw_number(img: Image, num: int, cx: int, cy: int, col: Color) -> void:
	var s := str(num)
	var sc := 4
	var char_w := 3 * sc
	var gap := 3
	var total_w := s.length() * char_w + (s.length() - 1) * gap
	var start_x := cx - total_w / 2
	var start_y := cy - (5 * sc) / 2
	for ci in s.length():
		var ch := s.substr(ci, 1)
		if not DIGITS.has(ch):
			continue
		var rows: Array = DIGITS[ch]
		var ox := start_x + ci * (char_w + gap)
		for r in 5:
			for c in 3:
				if rows[r][c] == "1":
					for py in sc:
						for px in sc:
							img.set_pixel(ox + c * sc + px, start_y + r * sc + py, col)
