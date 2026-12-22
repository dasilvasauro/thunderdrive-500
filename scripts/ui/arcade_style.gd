class_name ArcadeStyle
## Factory for physical 3D beveled riveted buttons, Bayer-dithered animated backdrops,
## and bold outlined chrome/gold gradient arcade typography (Daytona USA 16-bit style).

static var _sh_bg: Shader
static var _sh_panel: Shader
static var _sh_text: Shader


static func _ensure() -> void:
	if _sh_bg == null:
		_sh_bg = load("res://shaders/arcade_bg.gdshader")
	if _sh_panel == null:
		_sh_panel = load("res://shaders/arcade_panel.gdshader")
	if _sh_text == null:
		_sh_text = load("res://shaders/arcade_text.gdshader")


static func make_bg(c_top: Color, c_mid: Color, c_bot: Color, checkers := true) -> ColorRect:
	_ensure()
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = _sh_bg
	mat.set_shader_parameter("col_top", c_top)
	mat.set_shader_parameter("col_mid", c_mid)
	mat.set_shader_parameter("col_bot", c_bot)
	mat.set_shader_parameter("show_checkers", 1.0 if checkers else 0.0)
	r.material = mat
	return r


static func make_panel(sz: Vector2, c_top: Color, c_mid: Color, c_bot: Color,
		has_bezel := true, selected := false, glow := Color("ff3020")) -> ColorRect:
	_ensure()
	var p := ColorRect.new()
	p.custom_minimum_size = sz
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = _sh_panel
	mat.set_shader_parameter("col_top", c_top)
	mat.set_shader_parameter("col_mid", c_mid)
	mat.set_shader_parameter("col_bot", c_bot)
	mat.set_shader_parameter("has_bezel", 1.0 if has_bezel else 0.0)
	mat.set_shader_parameter("selected", 1.0 if selected else 0.0)
	mat.set_shader_parameter("glow_col", glow)
	mat.set_shader_parameter("rect_size", sz)
	p.material = mat
	return p


static func make_label(text: String, fsize: int, top_col := Color.WHITE, bot_col := Color("ffc424"),
		outline_sz := 5, animated := false, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	_ensure()
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var f: Font = Game.arcade_font if Game.arcade_font else Game.pixel_font
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08))
	l.add_theme_constant_override("outline_size", outline_sz)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = _sh_text
	mat.set_shader_parameter("fill_top", top_col)
	mat.set_shader_parameter("fill_bot", bot_col)
	mat.set_shader_parameter("line_h", float(fsize) * 1.15)
	mat.set_shader_parameter("animated", 1.0 if animated else 0.0)
	l.material = mat
	return l


static func make_button(text: String, sz: Vector2, c_top: Color, c_mid: Color, c_bot: Color,
		fsize := 14, has_bezel := true, selected := false, glow := Color("ff3020"),
		txt_top := Color.WHITE, txt_bot := Color("ffd428")) -> BaseButton:
	_ensure()
	var b := TextureButton.new()
	b.custom_minimum_size = sz
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE

	# Physical recessed shadow underneath button
	var sh := ColorRect.new()
	sh.color = Color(0.02, 0.02, 0.05, 0.72)
	sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sh.offset_left = 2; sh.offset_top = 4; sh.offset_right = 2; sh.offset_bottom = 4
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(sh)

	var face := make_panel(sz, c_top, c_mid, c_bot, has_bezel, selected, glow)
	face.name = "Face"
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)

	var lbl := make_label(text, fsize, txt_top, txt_bot, maxi(3, fsize / 3), selected)
	lbl.name = "Lbl"
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.offset_top = -1; lbl.offset_bottom = -1
	b.add_child(lbl)

	# Physical push-in animation + bevel flip on press!
	b.button_down.connect(func():
		var fm := face.material as ShaderMaterial
		fm.set_shader_parameter("pressed", 1.0)
		face.position = Vector2(0, 2)
		lbl.position = Vector2(0, 2))
	b.button_up.connect(func():
		var fm := face.material as ShaderMaterial
		fm.set_shader_parameter("pressed", 0.0)
		face.position = Vector2.ZERO
		lbl.position = Vector2.ZERO)
	b.resized.connect(func():
		var fm := face.material as ShaderMaterial
		fm.set_shader_parameter("rect_size", b.size))
	return b


static func set_selected(btn: Control, is_sel: bool, glow := Color("ff3020")) -> void:
	var face := btn.get_node_or_null("Face") as ColorRect
	if face and face.material is ShaderMaterial:
		var fm := face.material as ShaderMaterial
		fm.set_shader_parameter("selected", 1.0 if is_sel else 0.0)
		fm.set_shader_parameter("glow_col", glow)
		fm.set_shader_parameter("rect_size", btn.size)
	var lbl := btn.get_node_or_null("Lbl") as Label
	if lbl and lbl.material is ShaderMaterial:
		(lbl.material as ShaderMaterial).set_shader_parameter("animated", 1.0 if is_sel else 0.0)


static func set_button_text(btn: Control, txt: String) -> void:
	var lbl := btn.get_node_or_null("Lbl") as Label
	if lbl:
		lbl.text = txt
