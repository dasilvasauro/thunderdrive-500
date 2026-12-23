class_name MenusUI
extends Control
## ARIZONA 500 — Centered Sega Daytona USA 16-bit arcade menus:
## Full-bleed animated shaders (fire energy Title, checkered wipes, Bayer dithering),
## 640x360 centered stage safe on any ultrawide Android screen,
## Alpha/vibe-coding disclaimer, From the Woods 16-bit logo boot splash,
## authentic Daytona credit coin-insert & attract-mode High Scores cycling loop,
## tilt-to-select horizontal card carousels, 4-car 3D showroom, and 2-column Settings.

signal start_race_requested
signal start_demo_requested

enum Screen { DISCLAIMER, STUDIO_LOGO, TITLE, HIGH_SCORES, MODE, CUSTOM, COURSE, CAR, TRANS, SETTINGS, RECORDS, RESULTS }

var screen: int = Screen.TITLE
var _bg_host: Control
var _container: Control
var _trans_rect: ColorRect
var _trans_mat: ShaderMaterial
var _transitioning := false

var _countdown := 0.0
var _last_tick := -1
var _pulse := 0.0
var _screen_t := 0.0

# Title animation & coin flash
var _title_logo: TextureRect
var _coin_btn: Control
var _coin_flash_lbl: Label
var _coin_flash_t := 0.0

# Studio logo fade
var _studio_tex: TextureRect

# Disclaimer pulse
var _disc_cta: Label

# High Scores cycling state
var _hs_track := 0
var _hs_cycle_t := 0.0
var _hs_blink_lbl: Control
var _hs_tab_btns: Array = []

# Tilt-to-select horizontal navigation state (Schmitt-trigger edge-only!)
var _focus_idx := 0
var _tilt_cd := 0.0
var _tilt_armed := true
var _cards: Array = []
var _card_glows: Array = []
var _wheel_icon: TextureRect
var _arrow_lbl: Label

# 4-car horizontal 3D showroom
var _preview_vp: SubViewport
var _preview_cars: Array[CarVisual] = []
var _preview_spin := 0.0

# Results initials entry
var _initials := ["A", "A", "A"]
var _init_saved := false

var _sh_fire: Shader
var _sh_shine: Shader
var _sh_trans: Shader


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sh_fire = load("res://shaders/title_fire_bg.gdshader")
	_sh_shine = load("res://shaders/logo_shine.gdshader")
	_sh_trans = load("res://shaders/arcade_transition.gdshader")

	_bg_host = Control.new()
	_bg_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_host)

	# Centered 640x360 virtual stage so menus stay perfectly centered on ultrawide Android screens!
	_container = Control.new()
	_container.anchor_left = 0.5
	_container.anchor_right = 0.5
	_container.anchor_top = 0.5
	_container.anchor_bottom = 0.5
	_container.offset_left = -320.0
	_container.offset_right = 320.0
	_container.offset_top = -180.0
	_container.offset_bottom = 180.0
	_container.pivot_offset = Vector2(320.0, 180.0)
	add_child(_container)

	_trans_rect = ColorRect.new()
	_trans_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_trans_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trans_rect.z_index = 50
	_trans_mat = ShaderMaterial.new()
	_trans_mat.shader = _sh_trans
	_trans_mat.set_shader_parameter("progress", 0.0)
	_trans_rect.material = _trans_mat
	add_child(_trans_rect)

	show_screen(Screen.TITLE, true)


func show_results() -> void:
	_initials = ["A", "A", "A"]
	_init_saved = false
	show_screen(Screen.RESULTS, true)


func _clear_bg() -> void:
	for c in _bg_host.get_children():
		c.queue_free()


func _set_arcade_bg(c_top: Color, c_mid: Color, c_bot: Color, checkers := true) -> void:
	_clear_bg()
	_bg_host.add_child(ArcadeStyle.make_bg(c_top, c_mid, c_bot, checkers))


func _set_solid_bg(col: Color) -> void:
	_clear_bg()
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_host.add_child(r)


func _set_fire_bg() -> void:
	_clear_bg()
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = _sh_fire
	r.material = m
	_bg_host.add_child(r)


func transition_to(s: int) -> void:
	show_screen(s, false)


func show_screen(s: int, instant := false) -> void:
	if instant or not is_inside_tree():
		_show_screen_immediate(s)
		return
	if _transitioning:
		return
	_transitioning = true
	var tw := create_tween()
	tw.tween_method(func(v: float): _trans_mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.16)
	tw.tween_callback(func():
		_show_screen_immediate(s)
		_container.scale = Vector2(1.04, 1.04)
		_container.modulate.a = 0.65)
	tw.parallel().tween_property(_container, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_container, "modulate:a", 1.0, 0.18)
	tw.tween_method(func(v: float): _trans_mat.set_shader_parameter("progress", v), 1.0, 2.0, 0.20)
	tw.tween_callback(func():
		_trans_mat.set_shader_parameter("progress", 0.0)
		_transitioning = false)


func _show_screen_immediate(s: int) -> void:
	screen = s
	_countdown = 0.0
	_last_tick = -1
	_tilt_cd = 0.22
	_tilt_armed = absf(Game.get_tilt_raw()) < 0.28
	_screen_t = 0.0
	_title_logo = null
	_coin_btn = null
	_coin_flash_lbl = null
	_studio_tex = null
	_disc_cta = null
	_hs_blink_lbl = null
	_hs_tab_btns.clear()
	_cards.clear()
	_card_glows.clear()
	_wheel_icon = null
	_arrow_lbl = null
	_preview_vp = null
	_preview_cars.clear()
	_container.scale = Vector2.ONE
	_container.modulate = Color.WHITE
	for c in _container.get_children():
		c.queue_free()

	match screen:
		Screen.DISCLAIMER:
			_set_arcade_bg(Color("16182c"), Color("10101e"), Color("080912"), false)
			_build_disclaimer()
		Screen.STUDIO_LOGO:
			_set_solid_bg(Color("060d0a"))
			_build_studio_logo()
		Screen.TITLE:
			_set_fire_bg()
			Audio.play_music("music_title", 0.5)
			if Game.credits == 0:
				Audio.voice("vo_title")
			_build_title()
		Screen.HIGH_SCORES, Screen.RECORDS:
			screen = Screen.HIGH_SCORES
			_set_arcade_bg(Color("0e2258"), Color("181242"), Color("080e24"), true)
			_hs_cycle_t = 0.0
			_build_high_scores()
		Screen.MODE:
			_set_arcade_bg(Color("162666"), Color("281652"), Color("100c2c"))
			_focus_idx = clampi(Game.mode, 0, 3)
			Audio.play_music("music_select", 0.4)
			Audio.voice("vo_select_mode")
			_countdown = 22.0
			_build_mode_select()
		Screen.CUSTOM:
			_set_arcade_bg(Color("123254"), Color("1b244e"), Color("0a1228"))
			_build_custom_mode()
		Screen.COURSE:
			_set_arcade_bg(Color("1240a0"), Color("1a68c8"), Color("0a1e58"))
			_focus_idx = Game.track_index
			Audio.play_music("music_select", 0.4)
			Audio.voice("vo_select_course")
			_countdown = 20.0
			_build_course_select()
		Screen.CAR:
			_set_arcade_bg(Color("0e3a2e"), Color("104c52"), Color("081e2c"))
			_focus_idx = Game.car_index
			Audio.voice("vo_select_car")
			_countdown = 25.0
			_build_car_select()
		Screen.TRANS:
			_set_arcade_bg(Color("3c1428"), Color("5a1820"), Color("1c0818"))
			_focus_idx = 1 if Game.manual else 0
			Audio.voice("vo_select_trans")
			_countdown = 15.0
			_build_trans_select()
		Screen.SETTINGS:
			_set_arcade_bg(Color("141e4c"), Color("1e1244"), Color("0c0a22"))
			_build_settings()
		Screen.RESULTS:
			_set_arcade_bg(Color("2e1a4a"), Color("4a1834"), Color("160a22"))
			Audio.play_music("music_results", 0.5)
			_build_results()


func _process(delta: float) -> void:
	_pulse += delta
	_screen_t += delta
	if _tilt_cd > 0.0:
		_tilt_cd -= delta
	if _coin_flash_t > 0.0:
		_coin_flash_t = maxf(0.0, _coin_flash_t - delta)
		if _coin_flash_lbl:
			_coin_flash_lbl.visible = true
			_coin_flash_lbl.modulate.a = clampf(_coin_flash_t * 1.6, 0.0, 1.0)
	elif _coin_flash_lbl:
		_coin_flash_lbl.visible = false

	# Disclaimer auto-advance + pulsing CTA
	if screen == Screen.DISCLAIMER:
		if _disc_cta:
			_disc_cta.modulate.a = 0.45 + 0.55 * absf(sin(_pulse * 4.2))
		if _screen_t >= 6.0 and not _transitioning:
			transition_to(Screen.STUDIO_LOGO)

	# Studio logo fade-in/out + auto-advance
	if screen == Screen.STUDIO_LOGO:
		var a := clampf(_screen_t / 0.45, 0.0, 1.0)
		if _screen_t > 2.15:
			a *= clampf((2.65 - _screen_t) / 0.5, 0.0, 1.0)
		if _studio_tex:
			_studio_tex.modulate.a = a
			var sc := 0.96 + 0.04 * ease(clampf(_screen_t / 0.65, 0.0, 1.0), 0.35)
			_studio_tex.scale = Vector2(sc, sc)
		if _screen_t >= 2.65 and not _transitioning:
			transition_to(Screen.TITLE)

	# Title logo alive pulse & bob + Daytona attract-mode loop (Title -> High Scores -> Demo!)
	if screen == Screen.TITLE:
		if _title_logo:
			var s_mul := 1.0 + sin(_pulse * 2.7) * 0.024
			_title_logo.scale = Vector2(s_mul, s_mul)
			_title_logo.position.y = 32.0 + sin(_pulse * 1.9) * 3.0
		if _coin_btn and Game.credits == 0:
			var bp := 1.0 + sin(_pulse * 5.4) * 0.035
			_coin_btn.scale = Vector2(bp, bp)
		if Game.credits == 0 and _screen_t >= 9.0 and not _transitioning:
			transition_to(Screen.HIGH_SCORES)

	# High Scores track auto-cycle & launch live CPU Demo race at 0 credits
	if screen == Screen.HIGH_SCORES:
		_hs_cycle_t += delta
		if _hs_blink_lbl:
			_hs_blink_lbl.modulate.a = 0.55 + 0.45 * absf(sin(_pulse * 5.0))
		if _hs_cycle_t >= 4.5:
			_hs_cycle_t = 0.0
			_hs_track = (_hs_track + 1) % TrackData.TRACKS.size()
			_rebuild_hs_content()
		if Game.credits == 0 and _screen_t >= 9.0 and not _transitioning:
			start_demo_requested.emit()
			return

	# Live rotating steering wheel icon + Schmitt-trigger re-arm check
	var raw_tilt := Game.get_tilt_raw()
	if absf(raw_tilt) < 0.24:
		_tilt_armed = true
	if _wheel_icon:
		var target_rot := raw_tilt * 0.78
		_wheel_icon.rotation = lerpf(_wheel_icon.rotation, target_rot, clampf(delta * 12.0, 0.0, 1.0))

	# 4-car horizontal 3D showroom animation
	if _preview_cars.size() == 4:
		_preview_spin += delta * 0.85
		for i in 4:
			var car := _preview_cars[i]
			var is_sel := (i == _focus_idx)
			var slot_x := (float(i) - 1.5) * 4.4
			var target_pos := Vector3(slot_x * 0.68, 0.0, 2.2) if is_sel else Vector3(slot_x, 0.0, -2.0)
			car.position = car.position.lerp(target_pos, clampf(delta * 7.5, 0.0, 1.0))
			var target_scale := 0.96 if is_sel else 0.76
			car.scale = car.scale.lerp(Vector3.ONE * target_scale, clampf(delta * 7.5, 0.0, 1.0))
			var side_sign := -1.0 if slot_x < 0.0 else 1.0
			if is_sel:
				car.rotation.y = side_sign * (2.10 + sin(_preview_spin) * 0.25)
			else:
				car.rotation.y = lerpf(car.rotation.y, side_sign * 2.25, clampf(delta * 5.0, 0.0, 1.0))

	# Edge-only intentional tilt-to-select + keyboard Left/Right carousel navigation!
	if _cards.size() > 1 and screen in [Screen.MODE, Screen.COURSE, Screen.CAR, Screen.TRANS]:
		var dir := 0
		if Input.is_action_just_pressed("steer_left"):
			dir = -1
		elif Input.is_action_just_pressed("steer_right"):
			dir = 1
		elif _tilt_armed and _tilt_cd <= 0.0 and absf(raw_tilt) > 0.58:
			dir = 1 if raw_tilt > 0.0 else -1
			_tilt_armed = false
			_tilt_cd = 0.22
		if dir != 0:
			_set_focus((_focus_idx + dir + _cards.size()) % _cards.size())

	# Urgent arcade countdown timer on selection screens (rapid two-color blink when expiring!)
	if _countdown > 0.0 and not _transitioning:
		_countdown -= delta
		var sec := maxi(0, int(ceil(_countdown)))
		var lbl := _container.get_node_or_null("CountdownLbl") as Label
		var tbox := _container.get_node_or_null("CountdownBox") as ColorRect
		if sec != _last_tick:
			_last_tick = sec
			if lbl:
				lbl.text = "%02d" % sec
			if sec <= 5 and sec > 0:
				Audio.sfx("ui_tick", -2.0, 1.15)
		if _countdown <= 5.5:
			var blink_a := fmod(_pulse * 9.5, 1.0) < 0.5
			if lbl and lbl.material is ShaderMaterial:
				var lm := lbl.material as ShaderMaterial
				lm.set_shader_parameter("fill_top", Color("ff4838") if blink_a else Color("ffffff"))
				lm.set_shader_parameter("fill_bot", Color("cc0606") if blink_a else Color("ffe428"))
			if tbox and tbox.material is ShaderMaterial:
				var bm := tbox.material as ShaderMaterial
				bm.set_shader_parameter("selected", 1.0)
				bm.set_shader_parameter("glow_col", Color("ff2818") if blink_a else Color("ffe838"))
		else:
			if lbl and lbl.material is ShaderMaterial:
				var lm := lbl.material as ShaderMaterial
				lm.set_shader_parameter("fill_top", Color("ffffff"))
				lm.set_shader_parameter("fill_bot", Color("ffa410"))
			if tbox and tbox.material is ShaderMaterial:
				(tbox.material as ShaderMaterial).set_shader_parameter("selected", 0.0)
		if _countdown <= 0.0:
			_accept_current()

	# Keyboard / Gamepad accept & back
	if Input.is_action_just_pressed("menu_accept"):
		if screen == Screen.DISCLAIMER and _screen_t >= 0.4:
			transition_to(Screen.STUDIO_LOGO)
		elif screen == Screen.STUDIO_LOGO and _screen_t >= 0.3:
			transition_to(Screen.TITLE)
		elif screen == Screen.TITLE:
			if Game.credits == 0:
				_on_insert_coin()
			else:
				_play_start()
		elif screen == Screen.HIGH_SCORES:
			_on_insert_coin(true)
		elif screen == Screen.CUSTOM:
			transition_to(Screen.COURSE)
		elif screen in [Screen.MODE, Screen.COURSE, Screen.CAR, Screen.TRANS]:
			_accept_current()
	elif Input.is_action_just_pressed("menu_back"):
		_go_back()


func _set_focus(idx: int) -> void:
	if idx == _focus_idx and _cards.size() > 0:
		return
	_focus_idx = clampi(idx, 0, maxi(0, _cards.size() - 1))
	Audio.sfx("ui_move", -2.0)
	Haptics.ui_tick()
	for i in _cards.size():
		ArcadeStyle.set_selected(_cards[i], i == _focus_idx, _card_glows[i])
	if screen == Screen.CAR:
		Game.car_index = _focus_idx
		_refresh_car_info()
	elif screen == Screen.MODE:
		Game.mode = _focus_idx
	elif screen == Screen.COURSE:
		Game.track_index = _focus_idx
	elif screen == Screen.TRANS:
		Game.manual = (_focus_idx == 1)
	if _arrow_lbl and _focus_idx < _cards.size():
		var c: Control = _cards[_focus_idx]
		_arrow_lbl.position.x = c.position.x + c.size.x * 0.5 - 12.0


func _accept_current() -> void:
	if _transitioning:
		return
	Audio.sfx("ui_select", 0.0)
	Haptics.pulse(40, 0.7, 2)
	match screen:
		Screen.MODE:
			Game.mode = _focus_idx
			if Game.mode == Game.Mode.ARCADE:
				Game.reset_arcade_run()
				transition_to(Screen.COURSE)
			elif Game.mode == Game.Mode.CUSTOM:
				transition_to(Screen.CUSTOM)
			else:
				transition_to(Screen.COURSE)
		Screen.COURSE:
			Game.track_index = _focus_idx
			transition_to(Screen.CAR)
		Screen.CAR:
			Game.car_index = _focus_idx
			transition_to(Screen.TRANS)
		Screen.TRANS:
			_confirm_trans(_focus_idx == 1)


func _go_back() -> void:
	if _transitioning:
		return
	Audio.sfx("ui_back", -2.0)
	Haptics.ui_tick()
	match screen:
		Screen.MODE, Screen.SETTINGS, Screen.HIGH_SCORES, Screen.RESULTS:
			transition_to(Screen.TITLE)
		Screen.CUSTOM:
			transition_to(Screen.MODE)
		Screen.COURSE:
			transition_to(Screen.CUSTOM if Game.mode == Game.Mode.CUSTOM else Screen.MODE)
		Screen.CAR:
			transition_to(Screen.COURSE)
		Screen.TRANS:
			transition_to(Screen.CAR)


func _on_insert_coin(go_title := false) -> void:
	Game.insert_credit()
	Audio.sfx("coin_in", 0.0)
	Audio.voice("vo_coin")
	Haptics.pulse(35, 0.85, 2)
	_coin_flash_t = 1.4
	if go_title:
		transition_to(Screen.TITLE)
	else:
		_screen_t = 0.0
		_show_screen_immediate(Screen.TITLE)
		_coin_flash_t = 1.4
		if _coin_flash_lbl:
			_coin_flash_lbl.visible = true


func _play_start() -> void:
	if Game.credits <= 0:
		_on_insert_coin()
		return
	Game.credits = maxi(0, Game.credits - 1)
	Game.reset_arcade_run()
	Audio.sfx("ui_start", 0.0)
	Haptics.pulse(45, 0.75, 2)
	transition_to(Screen.MODE)


# ---------------------------------------------------------------- shared chrome
func _make_header(title: String, show_timer := true) -> void:
	var back := ArcadeStyle.make_button("< BACK", Vector2(86, 28),
		Color("d02828"), Color("8e1218"), Color("48080c"), 10, true, false, Color("ff9020"))
	back.position = Vector2(10, 30)
	back.pressed.connect(_go_back)
	_container.add_child(back)

	var plaque := ArcadeStyle.make_panel(Vector2(304, 34),
		Color("f02424"), Color("b81014"), Color("6c0608"), true, true, Color("ffd428"))
	plaque.position = Vector2(168, 27)
	_container.add_child(plaque)

	var lbl := ArcadeStyle.make_label(title, 17, Color.WHITE, Color("ffdc3c"), 4, true)
	lbl.position = Vector2(168, 26)
	lbl.size = Vector2(304, 34)
	_container.add_child(lbl)

	if show_timer:
		var tbox := ArcadeStyle.make_panel(Vector2(66, 36),
			Color("1c2030"), Color("0e101c"), Color("060810"), true, false)
		tbox.name = "CountdownBox"
		tbox.position = Vector2(560, 26)
		_container.add_child(tbox)
		var t := ArcadeStyle.make_label("%02d" % int(_countdown), 22, Color("ffffff"), Color("ffa410"), 4, true)
		t.name = "CountdownLbl"
		t.position = Vector2(560, 25)
		t.size = Vector2(66, 36)
		_container.add_child(t)


func _make_console_bar(hint_text: String) -> void:
	var bar := ArcadeStyle.make_panel(Vector2(490, 36),
		Color("2c3446"), Color("181e2c"), Color("0c1018"), true, false)
	bar.position = Vector2(14, 294)
	_container.add_child(bar)

	_wheel_icon = TextureRect.new()
	_wheel_icon.texture = Game.tex("wheel_icon.png")
	_wheel_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wheel_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_wheel_icon.position = Vector2(22, 296)
	_wheel_icon.size = Vector2(32, 32)
	_wheel_icon.pivot_offset = Vector2(16, 16)
	_container.add_child(_wheel_icon)

	var hl := ArcadeStyle.make_label(hint_text, 11, Color("ffffff"), Color("ffdc34"), 3, false, HORIZONTAL_ALIGNMENT_LEFT)
	hl.position = Vector2(64, 294)
	hl.size = Vector2(430, 36)
	_container.add_child(hl)

	var gas := TextureButton.new()
	gas.texture_normal = Game.tex("pedal_gas.png")
	gas.texture_pressed = Game.tex("pedal_gas_pressed.png")
	gas.ignore_texture_size = true
	gas.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	gas.position = Vector2(546, 266)
	gas.size = Vector2(54, 78)
	gas.focus_mode = Control.FOCUS_NONE
	gas.pressed.connect(_accept_current)
	_container.add_child(gas)


# ---------------------------------------------------------------- 0A. DISCLAIMER (BOOT)
func _build_disclaimer() -> void:
	var panel := ArcadeStyle.make_panel(Vector2(540, 268),
		Color("26203c"), Color("141226"), Color("0a0814"), true, true, Color("ffd428"))
	panel.position = Vector2(50, 46)
	_container.add_child(panel)

	var badge := ArcadeStyle.make_panel(Vector2(300, 36),
		Color("d83020"), Color("981414"), Color("4c0608"), true, false, Color("ffd428"))
	badge.position = Vector2(170, 62)
	_container.add_child(badge)

	var hdr := ArcadeStyle.make_label("NOTICE  •  ALPHA BUILD", 15, Color.WHITE, Color("ffe248"), 4, true)
	hdr.position = Vector2(170, 61)
	hdr.size = Vector2(300, 36)
	_container.add_child(hdr)

	var body := Label.new()
	body.text = (
		"THIS GAME WAS BUILT THROUGH VIBE-CODING\n"
		+ "AND IS CURRENTLY IN ALPHA (v0.7.0-alpha).\n\n"
		+ "IT MAY CONTAIN ERRORS, BUGS, AND VISUAL\n"
		+ "OR PHYSICS GLITCHES STILL BEING MAPPED.\n\n"
		+ "THANKS FOR TESTING ARIZONA 500!"
	)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
	body.add_theme_font_size_override("font_size", 14)
	body.add_theme_color_override("font_color", Color("f2f6ff"))
	body.add_theme_color_override("font_outline_color", Color.BLACK)
	body.add_theme_constant_override("outline_size", 3)
	body.position = Vector2(76, 110)
	body.size = Vector2(488, 146)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.add_child(body)

	_disc_cta = ArcadeStyle.make_label("TAP TO CONTINUE", 13, Color("ffe868"), Color("ff9218"), 3, true)
	_disc_cta.position = Vector2(120, 266)
	_disc_cta.size = Vector2(400, 30)
	_container.add_child(_disc_cta)

	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.position = Vector2(0, 0)
	tap.size = Vector2(640, 360)
	tap.pressed.connect(func():
		if _screen_t >= 0.4:
			Audio.sfx("ui_select")
			transition_to(Screen.STUDIO_LOGO))
	_container.add_child(tap)


# ---------------------------------------------------------------- 0B. FROM THE WOODS 16-BIT SPLASH
func _build_studio_logo() -> void:
	_studio_tex = TextureRect.new()
	_studio_tex.texture = Game.tex("from_the_woods_16bit.png", false)
	_studio_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_studio_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_studio_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_studio_tex.position = Vector2(70, 50)
	_studio_tex.size = Vector2(500, 250)
	_studio_tex.pivot_offset = Vector2(250, 125)
	_studio_tex.modulate.a = 0.0
	_container.add_child(_studio_tex)

	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.position = Vector2.ZERO
	tap.size = Vector2(640, 360)
	tap.pressed.connect(func():
		if _screen_t >= 0.3:
			transition_to(Screen.TITLE))
	_container.add_child(tap)


# ---------------------------------------------------------------- 1. TITLE (Fire Energy BG + Daytona Credits)
func _build_title() -> void:
	_title_logo = TextureRect.new()
	_title_logo.texture = Game.tex("title_logo.png")
	_title_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_title_logo.position = Vector2(72, 32)
	_title_logo.size = Vector2(496, 152)
	_title_logo.pivot_offset = Vector2(248, 76)
	var logo_mat := ShaderMaterial.new()
	logo_mat.shader = _sh_shine
	_title_logo.material = logo_mat
	_container.add_child(_title_logo)

	var sub := ArcadeStyle.make_label("FROM THE WOODS  •  ARCADE RACING", 11, Color.WHITE, Color("ffdc34"), 4, true)
	sub.position = Vector2(100, 184)
	sub.size = Vector2(440, 22)
	_container.add_child(sub)

	if Game.credits == 0:
		var coin_b := ArcadeStyle.make_button("TAP HERE TO INSERT CREDITS", Vector2(436, 46),
			Color("ffb420"), Color("e05e0a"), Color("6c1802"), 14, true, true, Color("ffe868"),
			Color.WHITE, Color("fff088"))
		coin_b.position = Vector2(102, 212)
		coin_b.pivot_offset = Vector2(218, 23)
		coin_b.pressed.connect(func(): _on_insert_coin(false))
		_container.add_child(coin_b)
		_coin_btn = coin_b
	else:
		var start_b := ArcadeStyle.make_button(">> START RACE <<", Vector2(316, 46),
			Color("ff4428"), Color("c81414"), Color("6c0608"), 16, true, true, Color("ffd824"),
			Color.WHITE, Color("ffe248"))
		start_b.position = Vector2(102, 212)
		start_b.pressed.connect(_play_start)
		_container.add_child(start_b)

		var add_b := ArcadeStyle.make_button("+ CREDIT", Vector2(114, 46),
			Color("ffb420"), Color("d86408"), Color("682202"), 12, true, false, Color("ffd824"))
		add_b.position = Vector2(424, 212)
		add_b.pressed.connect(func(): _on_insert_coin(false))
		_container.add_child(add_b)

	_coin_flash_lbl = ArcadeStyle.make_label("+1 CREDIT!", 16, Color("fff8a8"), Color("ff9c10"), 4, true)
	_coin_flash_lbl.position = Vector2(220, 194)
	_coin_flash_lbl.size = Vector2(200, 24)
	_coin_flash_lbl.visible = (_coin_flash_t > 0.0)
	_container.add_child(_coin_flash_lbl)

	var b_set := ArcadeStyle.make_button("SETTINGS", Vector2(166, 34),
		Color("2a64e8"), Color("12349e"), Color("081854"), 13, true, false, Color("00e8ff"))
	b_set.position = Vector2(142, 268)
	b_set.pressed.connect(func(): Audio.sfx("ui_select"); Haptics.ui_tick(); transition_to(Screen.SETTINGS))
	_container.add_child(b_set)

	var b_hs := ArcadeStyle.make_button("HIGH SCORES", Vector2(166, 34),
		Color("24a86e"), Color("106844"), Color("063420"), 13, true, false, Color("48ff90"))
	b_hs.position = Vector2(332, 268)
	b_hs.pressed.connect(func(): Audio.sfx("ui_select"); Haptics.ui_tick(); transition_to(Screen.HIGH_SCORES))
	_container.add_child(b_hs)

	var foot_bg := ColorRect.new()
	foot_bg.color = Color(0.04, 0.04, 0.10, 0.68)
	foot_bg.position = Vector2(46, 310)
	foot_bg.size = Vector2(548, 20)
	foot_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.add_child(foot_bg)

	var foot := ArcadeStyle.make_label(
		"CREDITS: %d  |  STEER: %s  |  DIFF: %s  |  SCAN: %s" % [
			Game.credits,
			Game.STEER_NAMES[int(Game.settings.steering)],
			Game.DIFF_NAMES[int(Game.settings.difficulty)],
			Game.SCANLINE_NAMES[int(Game.settings.scanlines)],
		], 10, Color("ffffff"), Color("ffd868") if Game.credits > 0 else Color("b8d2ff"), 3, Game.credits > 0)
	foot.position = Vector2(46, 309)
	foot.size = Vector2(548, 22)
	_container.add_child(foot)


# ---------------------------------------------------------------- 1B. HIGH SCORES (Daytona Attract Loop)
func _build_high_scores() -> void:
	_make_header("HIGH SCORES", false)

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.position = Vector2(20, 68)
	tabs.size = Vector2(600, 28)
	tabs.add_theme_constant_override("separation", 4)
	_container.add_child(tabs)

	_hs_tab_btns.clear()
	for i in TrackData.TRACKS.size():
		var td: Dictionary = TrackData.TRACKS[i]
		var is_cur := (i == _hs_track)
		var tb := ArcadeStyle.make_button(str(td.id).to_upper(), Vector2(114, 26),
			Color("e89810") if is_cur else Color("2a4c98"),
			Color("b85a06") if is_cur else Color("142862"),
			Color("542402") if is_cur else Color("081034"), 10, true, is_cur, Color("ffd824"))
		var tidx := i
		tb.pressed.connect(func():
			_hs_track = tidx
			_hs_cycle_t = 0.0
			_screen_t = 0.0
			Audio.sfx("ui_move")
			_rebuild_hs_content())
		tabs.add_child(tb)
		_hs_tab_btns.append(tb)

	var holder := Control.new()
	holder.name = "HSContent"
	holder.position = Vector2(0, 0)
	holder.size = Vector2(640, 360)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.add_child(holder)

	_rebuild_hs_content()

	var coin_txt := "TAP HERE TO INSERT CREDITS" if Game.credits == 0 else "CREDITS: %d  •  TAP TO PLAY" % Game.credits
	var cta := ArcadeStyle.make_button(coin_txt, Vector2(400, 36),
		Color("ff9218") if Game.credits == 0 else Color("ff3c24"),
		Color("c84408") if Game.credits == 0 else Color("b41010"),
		Color("5c1402"), 12, true, true, Color("ffe248"))
	cta.position = Vector2(120, 294)
	cta.pressed.connect(func():
		if Game.credits == 0:
			_on_insert_coin(true)
		else:
			transition_to(Screen.TITLE))
	_container.add_child(cta)
	_hs_blink_lbl = cta


func _refresh_hs_tabs() -> void:
	for i in _hs_tab_btns.size():
		var tb: Control = _hs_tab_btns[i]
		var is_cur := (i == _hs_track)
		ArcadeStyle.set_selected(tb, is_cur, Color("ffd824"))
		var face := tb.get_node_or_null("Face") as ColorRect
		if face and face.material is ShaderMaterial:
			var fm := face.material as ShaderMaterial
			fm.set_shader_parameter("col_top", Color("e89810") if is_cur else Color("2a4c98"))
			fm.set_shader_parameter("col_mid", Color("b85a06") if is_cur else Color("142862"))
			fm.set_shader_parameter("col_bot", Color("542402") if is_cur else Color("081034"))


func _rebuild_hs_content() -> void:
	_refresh_hs_tabs()
	var holder := _container.get_node_or_null("HSContent")
	if holder == null:
		return
	for c in holder.get_children():
		c.queue_free()

	var td: Dictionary = TrackData.TRACKS[_hs_track]
	var panel := ArcadeStyle.make_panel(Vector2(560, 186),
		Color("1e3470"), Color("101b44"), Color("080e26"), true, false, Color("ffd428"))
	panel.position = Vector2(40, 102)
	holder.add_child(panel)

	var t_lbl := ArcadeStyle.make_label(str(td.name), 15, Color("fff4a8"), Color("ff9818"), 4, true)
	t_lbl.position = Vector2(56, 108)
	t_lbl.size = Vector2(528, 24)
	holder.add_child(t_lbl)

	var raw_tbl := Game.ranking_table(_hs_track, Game.Mode.ARCADE)
	var ranks := ["1ST", "2ND", "3RD", "4TH", "5TH"]
	var rcols := [Color("ffe438"), Color("d8ecff"), Color("ff9a48"), Color("b8d0ff"), Color("98b0e0")]
	for ri in 5:
		var entry_name := str(raw_tbl[ri][0])
		var entry_time := float(raw_tbl[ri][1])
		var ry := 138 + ri * 24
		var rl := ArcadeStyle.make_label(ranks[ri], 13, rcols[ri], rcols[ri].darkened(0.3), 3, ri == 0, HORIZONTAL_ALIGNMENT_LEFT)
		rl.position = Vector2(88, ry)
		rl.size = Vector2(68, 22)
		holder.add_child(rl)

		var nl := ArcadeStyle.make_label(entry_name, 14, Color.WHITE, Color("ffe248") if ri == 0 else Color("a8ccff"), 3, ri == 0)
		nl.position = Vector2(210, ry)
		nl.size = Vector2(140, 22)
		holder.add_child(nl)

		var tl := ArcadeStyle.make_label(Game.format_time(entry_time), 14, Color("72ff94") if ri == 0 else Color.WHITE, Color("20b858") if ri == 0 else Color("9cb8f0"), 3, false, HORIZONTAL_ALIGNMENT_RIGHT)
		tl.position = Vector2(390, ry)
		tl.size = Vector2(154, 22)
		holder.add_child(tl)

	var bl := Game.best_lap(_hs_track)
	var bl_str := Game.format_time(bl) if bl > 0.0 else "--'--\"--"
	var bl_lbl := ArcadeStyle.make_label("BEST LAP:  " + bl_str, 12, Color("ffe868"), Color("ff8c14"), 3, false)
	bl_lbl.position = Vector2(60, 260)
	bl_lbl.size = Vector2(520, 22)
	holder.add_child(bl_lbl)


# ---------------------------------------------------------------- 2. MODE SELECT (4 Cards)
func _build_mode_select() -> void:
	_make_header("GAME MODE")
	var specs := [
		["ARCADE", "5 STAGES • DAYTONA!\n20 CARS • 3-6 LAPS\nBEAT THE CLOCK",
			Color("ff4428"), Color("c81414"), Color("6c0608"), Color("ffd428")],
		["ENDURANCE", "100 LAPS!\n32 CARS • FUEL\nDESTRUCTION ON",
			Color("2c78ff"), Color("1240a8"), Color("081e5a"), Color("00e8ff")],
		["ELIMINATION", "SURVIVAL!\n16 CARS • 15 LAPS\nLAST OUT / LAP",
			Color("c438e8"), Color("78149c"), Color("3c0852"), Color("ff70e8")],
		["CUSTOM", "YOUR RULES!\nLAPS, AI, DAMAGE\n& PIT STOPS FREE",
			Color("24b868"), Color("107840"), Color("063a1e"), Color("ffe248")],
	]
	for i in 4:
		var sp: Array = specs[i]
		var cx := 12 + i * 156
		var is_sel := (i == _focus_idx)
		var btn := ArcadeStyle.make_button("", Vector2(148, 178), sp[2], sp[3], sp[4], 11, true, is_sel, sp[5])
		btn.position = Vector2(cx, 88)
		var idx := i
		btn.pressed.connect(func():
			if _focus_idx == idx:
				_accept_current()
			else:
				_set_focus(idx))
		_container.add_child(btn)
		_cards.append(btn)
		_card_glows.append(sp[5])

		var ttl := ArcadeStyle.make_label(sp[0], 13, Color.WHITE, Color("ffdc38"), 4, is_sel)
		ttl.position = Vector2(cx + 4, 108)
		ttl.size = Vector2(140, 32)
		_container.add_child(ttl)

		var sub := Label.new()
		sub.text = sp[1]
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
		sub.add_theme_font_size_override("font_size", 10)
		sub.add_theme_color_override("font_color", Color.WHITE)
		sub.add_theme_color_override("font_outline_color", Color.BLACK)
		sub.add_theme_constant_override("outline_size", 3)
		sub.position = Vector2(cx + 10, 150)
		sub.size = Vector2(128, 98)
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(sub)

	_make_console_bar("TILT TO CHOOSE  •  STEP ON GAS TO CONFIRM")


# ---------------------------------------------------------------- 2B. CUSTOM RACE MODE
func _build_custom_mode() -> void:
	_make_header("CUSTOM MODE", false)

	var left_vb := _make_settings_column(Vector2(16, 68), "RACE RULES", Color("2c64e8"), 226.0)
	_add_custom_style_row(left_vb)
	_add_custom_laps_row(left_vb)
	_add_custom_opp_row(left_vb)
	_add_cycle_row(left_vb, "DIFFICULTY", Game.DIFF_NAMES, "difficulty", 132.0, 28.0)

	var right_vb := _make_settings_column(Vector2(328, 68), "MODIFIERS", Color("24a86e"), 226.0)
	_add_custom_bool_row(right_vb, "DAMAGE", "damage", "ON", "OFF", func(val: bool):
		if not val:
			Game.custom_cfg.destruction = false
		_show_screen_immediate(Screen.CUSTOM))
	_add_custom_bool_row(right_vb, "DESTRUCTION", "destruction", "ON", "OFF", func(val: bool):
		if val:
			Game.custom_cfg.damage = true
		_show_screen_immediate(Screen.CUSTOM))
	_add_custom_bool_row(right_vb, "PIT STOP", "pit", "ENABLED", "DISABLED")
	_add_custom_bool_row(right_vb, "FUEL", "fuel", "ON", "OFF")

	var go_b := ArcadeStyle.make_button(">> SELECT COURSE >>", Vector2(320, 38),
		Color("ff4428"), Color("c81414"), Color("6c0608"), 14, true, true, Color("ffd824"),
		Color.WHITE, Color("ffe248"))
	go_b.position = Vector2(160, 306)
	go_b.pressed.connect(func():
		Audio.sfx("ui_select")
		Haptics.pulse(40, 0.7, 2)
		transition_to(Screen.COURSE))
	_container.add_child(go_b)


func _add_custom_style_row(parent: VBoxContainer) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(272, 28)
	var l := ArcadeStyle.make_label("STYLE", 10, Color.WHITE, Color("b8d2ff"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var cur := clampi(int(Game.custom_cfg.style), 0, Game.CUSTOM_STYLE_NAMES.size() - 1)
	var b := ArcadeStyle.make_button(str(Game.CUSTOM_STYLE_NAMES[cur]), Vector2(132, 26),
		Color("2c64e8"), Color("123298"), Color("08164c"), 9, false, false)
	b.pressed.connect(func():
		var nxt := (int(Game.custom_cfg.style) + 1) % Game.CUSTOM_STYLE_NAMES.size()
		Game.custom_cfg.style = nxt
		if nxt == 2:
			Game.custom_cfg.fuel = true
		Audio.sfx("ui_move")
		Haptics.ui_tick()
		_show_screen_immediate(Screen.CUSTOM))
	hb.add_child(b)
	parent.add_child(hb)


func _add_custom_laps_row(parent: VBoxContainer) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(272, 28)
	var l := ArcadeStyle.make_label("LAPS", 10, Color.WHITE, Color("b8d2ff"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var cur := clampi(int(Game.custom_cfg.laps_idx), 0, Game.CUSTOM_LAP_OPTS.size() - 1)
	var b := ArcadeStyle.make_button("%d LAPS" % int(Game.CUSTOM_LAP_OPTS[cur]), Vector2(132, 26),
		Color("2c64e8"), Color("123298"), Color("08164c"), 10, false, false)
	b.pressed.connect(func():
		var nxt := (int(Game.custom_cfg.laps_idx) + 1) % Game.CUSTOM_LAP_OPTS.size()
		Game.custom_cfg.laps_idx = nxt
		ArcadeStyle.set_button_text(b, "%d LAPS" % int(Game.CUSTOM_LAP_OPTS[nxt]))
		Audio.sfx("ui_move")
		Haptics.ui_tick())
	hb.add_child(b)
	parent.add_child(hb)


func _add_custom_opp_row(parent: VBoxContainer) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(272, 28)
	var l := ArcadeStyle.make_label("OPPONENTS", 10, Color.WHITE, Color("b8d2ff"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var cur := clampi(int(Game.custom_cfg.opp_idx), 0, Game.CUSTOM_OPP_OPTS.size() - 1)
	var b := ArcadeStyle.make_button("%d CARS" % int(Game.CUSTOM_OPP_OPTS[cur]), Vector2(132, 26),
		Color("2c64e8"), Color("123298"), Color("08164c"), 10, false, false)
	b.pressed.connect(func():
		var nxt := (int(Game.custom_cfg.opp_idx) + 1) % Game.CUSTOM_OPP_OPTS.size()
		Game.custom_cfg.opp_idx = nxt
		ArcadeStyle.set_button_text(b, "%d CARS" % int(Game.CUSTOM_OPP_OPTS[nxt]))
		Audio.sfx("ui_move")
		Haptics.ui_tick())
	hb.add_child(b)
	parent.add_child(hb)


func _add_custom_bool_row(parent: VBoxContainer, label: String, key: String, on_txt: String, off_txt: String, on_change = null) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(272, 28)
	var l := ArcadeStyle.make_label(label, 10, Color.WHITE, Color("b8d2ff"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var on := bool(Game.custom_cfg[key])
	var b := ArcadeStyle.make_button(on_txt if on else off_txt, Vector2(124, 26),
		Color("24a86e") if on else Color("5c3248"),
		Color("106844") if on else Color("341a28"),
		Color("063420") if on else Color("180c12"), 10, false, false)
	b.pressed.connect(func():
		var nxt := not bool(Game.custom_cfg[key])
		Game.custom_cfg[key] = nxt
		Audio.sfx("ui_move")
		Haptics.ui_tick()
		if on_change != null:
			on_change.call(nxt)
		else:
			ArcadeStyle.set_button_text(b, on_txt if nxt else off_txt)
			var face := b.get_node_or_null("Face") as ColorRect
			if face and face.material is ShaderMaterial:
				var fm := face.material as ShaderMaterial
				fm.set_shader_parameter("col_top", Color("24a86e") if nxt else Color("5c3248"))
				fm.set_shader_parameter("col_mid", Color("106844") if nxt else Color("341a28"))
				fm.set_shader_parameter("col_bot", Color("063420") if nxt else Color("180c12")))
	hb.add_child(b)
	parent.add_child(hb)


# ---------------------------------------------------------------- 3. COURSE SELECT
func _build_course_select() -> void:
	_make_header("SELECT COURSE")
	var palettes := [
		["STAGE 1", "DAYTONA", Color("e62824"), Color("9c1012"), Color("480608"), Color("ffd824"), Color("1d6e36")],
		["STAGE 2", "SUNCOAST", Color("2e72ff"), Color("123eb8"), Color("081a58"), Color("ff3020"), Color("1f7a34")],
		["STAGE 3", "CANYON", Color("28c24e"), Color("128430"), Color("064218"), Color("ffd428"), Color("a66c3c")],
		["STAGE 4", "NEON GP", Color("ff7828"), Color("d44010"), Color("6c1a04"), Color("00e8ff"), Color("1c2642")],
		["STAGE 5", "A500 DOME", Color("b438ff"), Color("6c14b4"), Color("32085c"), Color("ff48b0"), Color("2e3446")],
	]
	var n_tracks := mini(TrackData.TRACKS.size(), palettes.size())
	for i in n_tracks:
		var td: Dictionary = TrackData.TRACKS[i]
		var pl: Array = palettes[i]
		var rules_i := Game.get_active_rules(td)
		var laps_i := int(rules_i.laps)
		var cx := 13 + i * 124
		var is_sel := (i == _focus_idx)

		var btn := ArcadeStyle.make_button("", Vector2(118, 86), pl[2], pl[3], pl[4], 11, true, is_sel, pl[5])
		btn.position = Vector2(cx, 78)
		var idx := i
		btn.pressed.connect(func():
			if _focus_idx == idx:
				_accept_current()
			else:
				_set_focus(idx))
		_container.add_child(btn)
		_cards.append(btn)
		_card_glows.append(pl[5])

		var d_lbl := ArcadeStyle.make_label(pl[0], 13, Color.WHITE, Color("e6f2ff"), 4, is_sel)
		d_lbl.position = Vector2(cx + 3, 86)
		d_lbl.size = Vector2(112, 28)
		_container.add_child(d_lbl)

		var l_lbl := ArcadeStyle.make_label("%s" % pl[1], 10, Color("ffe864"), Color("ff9c14"), 3, false)
		l_lbl.position = Vector2(cx + 3, 114)
		l_lbl.size = Vector2(112, 22)
		_container.add_child(l_lbl)

		var v_lbl := ArcadeStyle.make_label("%d LAPS" % laps_i, 9, Color("ffffff"), Color("98d8ff"), 2, false)
		v_lbl.position = Vector2(cx + 3, 136)
		v_lbl.size = Vector2(112, 20)
		_container.add_child(v_lbl)

		var mm_frame := ArcadeStyle.make_panel(Vector2(118, 92), pl[6].lightened(0.18), pl[6], pl[6].darkened(0.45), true, false)
		mm_frame.position = Vector2(cx, 170)
		_container.add_child(mm_frame)

		var mm := _TrackMinimapIcon.new()
		mm.pts = TrackData.bake(i, 12.0).minimap_points(64)
		mm.position = Vector2(cx + 10, 174)
		mm.size = Vector2(98, 64)
		mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(mm)

		var t_rec := ColorRect.new()
		t_rec.color = Color(0.05, 0.06, 0.10, 0.92)
		t_rec.position = Vector2(cx + 3, 240)
		t_rec.size = Vector2(112, 18)
		t_rec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(t_rec)

		var bl := Game.best_lap(i)
		var rec_lbl := Label.new()
		rec_lbl.text = "%s %s" % [str(td.id).to_upper(), Game.format_time(bl) if bl > 0.0 else "--'--"]
		rec_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rec_lbl.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
		rec_lbl.add_theme_font_size_override("font_size", 10)
		rec_lbl.add_theme_color_override("font_color", Color("ffd828"))
		rec_lbl.position = Vector2(cx + 3, 241)
		rec_lbl.size = Vector2(112, 17)
		rec_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(rec_lbl)

	_arrow_lbl = ArcadeStyle.make_label("▲", 16, Color("ffe848"), Color("ff3018"), 3, true)
	var fc: Control = _cards[_focus_idx]
	_arrow_lbl.position = Vector2(fc.position.x + fc.size.x * 0.5 - 12.0, 266)
	_arrow_lbl.size = Vector2(24, 22)
	_container.add_child(_arrow_lbl)

	_make_console_bar("TILT FOR COURSE  •  STEP ON GAS TO SELECT")


# ---------------------------------------------------------------- 4. CAR SELECT (4-car 3D showroom)
func _build_car_select() -> void:
	_make_header("SELECT CAR")

	var badges := [
		["STALLION", "#41 BALANCED", Color("e82020"), Color("9e0e10"), Color("4a0406")],
		["SCORPIO", "#77 TOP SPEED", Color("e89810"), Color("a85a06"), Color("4c2402")],
		["THUNDER", "#42 TORQUE", Color("1e62e8"), Color("0e349e"), Color("06164c")],
		["PHANTOM", "#01 CORNERING", Color("9c28e8"), Color("5c129e"), Color("28064c")],
	]
	for i in 4:
		var bg: Array = badges[i]
		var cx := 16 + i * 154
		var is_sel := (i == _focus_idx)
		var btn := ArcadeStyle.make_button("", Vector2(146, 44), bg[2], bg[3], bg[4], 11, true, is_sel, Color("ffdc28"))
		btn.position = Vector2(cx, 69)
		var idx := i
		btn.pressed.connect(func():
			if _focus_idx == idx:
				_accept_current()
			else:
				_set_focus(idx))
		_container.add_child(btn)
		_cards.append(btn)
		_card_glows.append(Color("ffdc28"))

		var nm := ArcadeStyle.make_label(bg[0], 13, Color.WHITE, Color("ffe048"), 3, is_sel)
		nm.position = Vector2(cx + 4, 71)
		nm.size = Vector2(138, 22)
		_container.add_child(nm)

		var ds := Label.new()
		ds.text = bg[1]
		ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ds.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
		ds.add_theme_font_size_override("font_size", 10)
		ds.add_theme_color_override("font_color", Color("d8ecff"))
		ds.position = Vector2(cx + 4, 93)
		ds.size = Vector2(138, 16)
		ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(ds)

	var frame := ArcadeStyle.make_panel(Vector2(612, 134), Color("283448"), Color("141c2c"), Color("0a0e18"), true, false)
	frame.position = Vector2(14, 118)
	_container.add_child(frame)

	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.position = Vector2(19, 123)
	vpc.size = Vector2(602, 124)
	_container.add_child(vpc)

	_preview_vp = SubViewport.new()
	_preview_vp.size = Vector2i(602, 124)
	_preview_vp.own_world_3d = true
	_preview_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vpc.add_child(_preview_vp)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.08, 0.14, 0.24)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.82, 0.88, 1.0)
	e.ambient_light_energy = 0.95
	env.environment = e
	_preview_vp.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 42, 0)
	sun.light_energy = 1.45
	_preview_vp.add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-22, -135, 0)
	rim.light_color = Color(0.55, 0.85, 1.0)
	rim.light_energy = 0.6
	_preview_vp.add_child(rim)

	var pcam := Camera3D.new()
	pcam.position = Vector3(0.0, 2.35, 10.6)
	pcam.fov = 21.5
	_preview_vp.add_child(pcam)
	pcam.look_at(Vector3(0.0, 0.62, -0.5))
	pcam.current = true

	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80.0, 40.0)
	floor_m.mesh = pm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.13, 0.16, 0.23)
	fmat.roughness = 0.72
	fmat.metallic = 0.12
	floor_m.material_override = fmat
	floor_m.position = Vector3(0, 0.0, -2.0)
	_preview_vp.add_child(floor_m)

	_preview_cars.clear()
	for i in 4:
		var cv := CarVisual.new()
		var liv_idx := Game.livery_choice if i == _focus_idx else 0
		var liv := CarsData.livery_from_array(CarsData.PLAYER_LIVERIES[i][liv_idx])
		cv.build(0, liv)
		var slot_x := (float(i) - 1.5) * 4.4
		var side_sign := -1.0 if slot_x < 0.0 else 1.0
		cv.position = Vector3(slot_x * 0.68, 0.0, 2.2) if i == _focus_idx else Vector3(slot_x, 0.0, -2.0)
		cv.scale = Vector3.ONE * (0.96 if i == _focus_idx else 0.76)
		cv.rotation.y = side_sign * (2.10 if i == _focus_idx else 2.25)
		_preview_vp.add_child(cv)
		_preview_cars.append(cv)

	var info_strip := ArcadeStyle.make_panel(Vector2(490, 34), Color("161c2c"), Color("0e121e"), Color("080a12"), false)
	info_strip.position = Vector2(14, 256)
	_container.add_child(info_strip)

	var stats_box := HBoxContainer.new()
	stats_box.name = "StatsBox"
	stats_box.position = Vector2(22, 260)
	stats_box.size = Vector2(270, 26)
	stats_box.add_theme_constant_override("separation", 8)
	_container.add_child(stats_box)

	var liv_box := HBoxContainer.new()
	liv_box.name = "LivBox"
	liv_box.position = Vector2(304, 260)
	liv_box.size = Vector2(192, 26)
	liv_box.add_theme_constant_override("separation", 5)
	_container.add_child(liv_box)

	_refresh_car_info()
	_make_console_bar("TILT FOR CAR  •  STEP ON GAS TO CONFIRM")


func _refresh_car_info() -> void:
	var stats_box := _container.get_node_or_null("StatsBox")
	if stats_box:
		for c in stats_box.get_children():
			c.queue_free()
		var spec: Dictionary = CarsData.CARS[_focus_idx]
		var snames := ["SPD", "ACC", "GRP", "HND"]
		for si in 4:
			var val: int = spec.bars[si]
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 2)
			var l := Label.new()
			l.text = snames[si]
			l.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
			l.add_theme_font_size_override("font_size", 9)
			l.add_theme_color_override("font_color", Color("ffd828"))
			vb.add_child(l)
			var br := HBoxContainer.new()
			br.add_theme_constant_override("separation", 2)
			for bi in 5:
				var blk := ColorRect.new()
				blk.custom_minimum_size = Vector2(9, 7)
				blk.color = (Color("30ff60") if val >= 4 else Color("ffd824")) if bi < val else Color("242a3c")
				br.add_child(blk)
			vb.add_child(br)
			stats_box.add_child(vb)

	var liv_box := _container.get_node_or_null("LivBox")
	if liv_box:
		for c in liv_box.get_children():
			c.queue_free()
		for li in 4:
			var larr: Array = CarsData.PLAYER_LIVERIES[_focus_idx][li]
			var lcol: Color = CarsData.PALETTE[larr[0]]
			var is_l := (li == Game.livery_choice)
			var lb := ArcadeStyle.make_button("#%d" % int(larr[4]), Vector2(44, 24),
				lcol.lightened(0.25), lcol, lcol.darkened(0.4), 10, false, is_l, Color("ffffff"))
			var lidx := li
			lb.pressed.connect(func():
				Game.livery_choice = lidx
				Audio.sfx("ui_move")
				Haptics.ui_tick()
				_rebuild_hero_livery()
				_refresh_car_info())
			liv_box.add_child(lb)


func _rebuild_hero_livery() -> void:
	if _preview_vp == null or _preview_cars.size() <= _focus_idx:
		return
	var old := _preview_cars[_focus_idx]
	var xf := old.transform
	old.queue_free()
	var cv := CarVisual.new()
	var liv := CarsData.livery_from_array(CarsData.PLAYER_LIVERIES[_focus_idx][Game.livery_choice])
	cv.build(0, liv)
	cv.transform = xf
	_preview_vp.add_child(cv)
	_preview_cars[_focus_idx] = cv


# ---------------------------------------------------------------- 5. TRANSMISSION SELECT
func _build_trans_select() -> void:
	_make_header("TRANSMISSION")
	var opts := [
		["AUTOMATIC", "EASY ARCADE DRIVE\n4-SPEED AUTO SHIFT\nFOCUS ON CORNERS!", false,
			Color("2872ff"), Color("103ea8"), Color("061c54"), Color("00e8ff")],
		["MANUAL 4-SPD", "FULL CONTROL!\n+3% TOP SPEED\nDOWNSHIFT TO DRIFT!", true,
			Color("ff4428"), Color("c41214"), Color("5e0608"), Color("ffd428")],
	]
	for i in 2:
		var o: Array = opts[i]
		var cx := 64 + i * 276
		var is_sel := (i == _focus_idx)
		var btn := ArcadeStyle.make_button("", Vector2(236, 178), o[3], o[4], o[5], 13, true, is_sel, o[6])
		btn.position = Vector2(cx, 88)
		var idx := i
		btn.pressed.connect(func():
			if _focus_idx == idx:
				_accept_current()
			else:
				_set_focus(idx))
		_container.add_child(btn)
		_cards.append(btn)
		_card_glows.append(o[6])

		var t := ArcadeStyle.make_label(o[0], 20, Color.WHITE, Color("ffdc38"), 5, is_sel)
		t.position = Vector2(cx + 8, 108)
		t.size = Vector2(220, 42)
		_container.add_child(t)

		var d := Label.new()
		d.text = o[1]
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		d.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
		d.add_theme_font_size_override("font_size", 14)
		d.add_theme_color_override("font_color", Color.WHITE)
		d.add_theme_color_override("font_outline_color", Color.BLACK)
		d.add_theme_constant_override("outline_size", 3)
		d.position = Vector2(cx + 12, 162)
		d.size = Vector2(212, 82)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(d)

	_make_console_bar("CHOOSE AT / MT  •  STEP ON GAS TO RACE!")


func _confirm_trans(is_manual: bool) -> void:
	Game.manual = is_manual
	Audio.sfx("ui_start", 0.0)
	Audio.voice("vo_manual" if is_manual else "vo_automatic")
	Haptics.green_flag()
	_countdown = 0.0
	start_race_requested.emit()


# ---------------------------------------------------------------- 6. SETTINGS (Clean 2-Column Panels)
func _build_settings() -> void:
	_make_header("SETTINGS", false)

	var left_vb := _make_settings_column(Vector2(16, 66), "CONTROLS & RACE", Color("2c64e8"), 234.0)
	_add_cycle_row(left_vb, "STEERING", Game.STEER_NAMES, "steering")
	_add_sens_row(left_vb)
	_add_bool_row(left_vb, "INVERT TILT", "tilt_invert")
	_add_cycle_row(left_vb, "DIFFICULTY", Game.DIFF_NAMES, "difficulty")
	_add_cycle_row(left_vb, "DESTRUCTION", Game.DESTRUCT_NAMES, "destruction_mode")
	_add_cycle_row(left_vb, "VIBRATION", Game.VIB_NAMES, "vibration")

	var cal := ArcadeStyle.make_button("CALIBRATE TILT", Vector2(272, 22),
		Color("24a86e"), Color("106844"), Color("063420"), 10, true, false, Color("48ff90"))
	cal.pressed.connect(func():
		Game.calibrate_tilt()
		ArcadeStyle.set_button_text(cal, "TILT CALIBRATED!")
		Audio.sfx("ui_select")
		Haptics.ui_tick()
		get_tree().create_timer(1.1).timeout.connect(func():
			if is_instance_valid(cal):
				ArcadeStyle.set_button_text(cal, "CALIBRATE TILT")))
	left_vb.add_child(cal)

	var right_vb := _make_settings_column(Vector2(328, 66), "VIDEO & AUDIO", Color("c83024"), 234.0)
	_add_cycle_row(right_vb, "SCANLINES", Game.SCANLINE_NAMES, "scanlines")
	_add_cycle_row(right_vb, "3D QUALITY", Game.SCALE_NAMES, "render_scale")
	_add_bool_row(right_vb, "SUNRAYS", "sunrays")
	_add_cycle_row(right_vb, "UNITS", ["KM/H", "MPH"], "units")
	_add_vol_row(right_vb, "MUSIC", "music_vol")
	_add_vol_row(right_vb, "SFX", "sfx_vol")

	var hint_bg := ColorRect.new()
	hint_bg.color = Color(0.04, 0.04, 0.10, 0.72)
	hint_bg.position = Vector2(120, 304)
	hint_bg.size = Vector2(400, 18)
	hint_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.add_child(hint_bg)

	var hint := ArcadeStyle.make_label("CHANGES SAVED AUTOMATICALLY", 9, Color("d8e6ff"), Color("8cb2f8"), 2, false)
	hint.position = Vector2(120, 304)
	hint.size = Vector2(400, 18)
	_container.add_child(hint)


func _make_settings_column(pos: Vector2, title: String, accent: Color, panel_h := 234.0) -> VBoxContainer:
	var panel := ArcadeStyle.make_panel(Vector2(296, panel_h),
		Color("202c56"), Color("121836"), Color("080c1e"), true, false, accent)
	panel.position = pos
	_container.add_child(panel)

	var strip := ArcadeStyle.make_panel(Vector2(280, 22),
		accent.lightened(0.18), accent, accent.darkened(0.45), false, false)
	strip.position = pos + Vector2(8, 8)
	_container.add_child(strip)

	var hdr := ArcadeStyle.make_label(title, 11, Color.WHITE, Color("ffe248"), 3, true)
	hdr.position = pos + Vector2(8, 7)
	hdr.size = Vector2(280, 22)
	_container.add_child(hdr)

	var vb := VBoxContainer.new()
	vb.position = pos + Vector2(12, 34)
	vb.size = Vector2(272, panel_h - 40.0)
	vb.add_theme_constant_override("separation", 2)
	_container.add_child(vb)
	return vb


func _add_cycle_row(parent: VBoxContainer, label: String, names: Array, key: String, btn_w := 118.0, row_h := 22.0) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(272, row_h)
	var l := ArcadeStyle.make_label(label, 9, Color.WHITE, Color("b8d2ff"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var cur := int(Game.settings[key]) % names.size()
	var b := ArcadeStyle.make_button(str(names[cur]), Vector2(btn_w, row_h - 1.0),
		Color("2c64e8"), Color("123298"), Color("08164c"), 9, false, false)
	b.pressed.connect(func():
		var nxt := (int(Game.settings[key]) + 1) % names.size()
		Game.settings[key] = nxt
		Game.save_settings()
		ArcadeStyle.set_button_text(b, str(names[nxt]))
		Audio.sfx("ui_move")
		Haptics.ui_tick())
	hb.add_child(b)
	parent.add_child(hb)


func _add_sens_row(parent: VBoxContainer) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(272, 24)
	var l := ArcadeStyle.make_label("TILT SENS.", 9, Color.WHITE, Color("b8d2ff"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var cur := int(Game.settings.tilt_sens_idx) % Game.TILT_SENS_NAMES.size()
	var b := ArcadeStyle.make_button(str(Game.TILT_SENS_NAMES[cur]), Vector2(118, 22),
		Color("2c64e8"), Color("123298"), Color("08164c"), 9, false, false)
	b.pressed.connect(func():
		var nxt := (int(Game.settings.tilt_sens_idx) + 1) % Game.TILT_SENS_NAMES.size()
		Game.settings.tilt_sens_idx = nxt
		Game.settings.tilt_sens = Game.TILT_SENS_VALUES[nxt]
		Game.save_settings()
		ArcadeStyle.set_button_text(b, str(Game.TILT_SENS_NAMES[nxt]))
		Audio.sfx("ui_move")
		Haptics.ui_tick())
	hb.add_child(b)
	parent.add_child(hb)


func _add_bool_row(parent: VBoxContainer, label: String, key: String) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(272, 24)
	var l := ArcadeStyle.make_label(label, 9, Color.WHITE, Color("b8d2ff"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var on := bool(Game.settings[key])
	var b := ArcadeStyle.make_button("ON" if on else "OFF", Vector2(118, 22),
		Color("24a86e") if on else Color("5c3248"),
		Color("106844") if on else Color("341a28"),
		Color("063420") if on else Color("180c12"), 9, false, false)
	b.pressed.connect(func():
		var nxt := not bool(Game.settings[key])
		Game.settings[key] = nxt
		Game.save_settings()
		ArcadeStyle.set_button_text(b, "ON" if nxt else "OFF")
		var face := b.get_node_or_null("Face") as ColorRect
		if face and face.material is ShaderMaterial:
			var fm := face.material as ShaderMaterial
			fm.set_shader_parameter("col_top", Color("24a86e") if nxt else Color("5c3248"))
			fm.set_shader_parameter("col_mid", Color("106844") if nxt else Color("341a28"))
			fm.set_shader_parameter("col_bot", Color("063420") if nxt else Color("180c12"))
		Audio.sfx("ui_move")
		Haptics.ui_tick())
	hb.add_child(b)
	parent.add_child(hb)


func _add_vol_row(parent: VBoxContainer, label: String, key: String) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(272, 24)
	var l := ArcadeStyle.make_label(label, 9, Color.WHITE, Color("b8d2ff"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var b := ArcadeStyle.make_button("%d%%" % int(round(float(Game.settings[key]) * 100.0)), Vector2(118, 22),
		Color("2c64e8"), Color("123298"), Color("08164c"), 9, false, false)
	b.pressed.connect(func():
		var v := float(Game.settings[key]) + 0.2
		if v > 1.05:
			v = 0.0
		Game.settings[key] = snappedf(v, 0.2)
		Game.save_settings()
		ArcadeStyle.set_button_text(b, "%d%%" % int(round(float(Game.settings[key]) * 100.0)))
		Audio.sfx("ui_move"))
	hb.add_child(b)
	parent.add_child(hb)


# ---------------------------------------------------------------- 8. RESULTS & INITIALS
func _build_results() -> void:
	_make_header("RESULTS", false)
	var r := Game.last_result
	var won := bool(r.get("completed", false))
	var is_arc := (int(r.get("mode", -1)) == Game.Mode.ARCADE)
	var has_next_stage := bool(r.get("has_next_stage", false))
	var arcade_champion := bool(r.get("arcade_champion", false))
	var stage_num := int(r.get("stage_num", Game.track_index + 1))
	var total_stages := int(r.get("total_stages", TrackData.TRACKS.size()))

	var head_txt := str(r.get("headline", "FINISH!"))
	if arcade_champion:
		head_txt = "ARIZONA 500 CHAMPION!"
	elif has_next_stage:
		head_txt = "STAGE %d / %d CLEARED!" % [stage_num, total_stages]

	var head := ArcadeStyle.make_label(head_txt, 22,
		Color.WHITE, Color("ffd828") if won else Color("ff4030"), 5, true)
	head.position = Vector2(40, 72)
	head.size = Vector2(560, 40)
	_container.add_child(head)

	var plate := ArcadeStyle.make_panel(Vector2(490, 96), Color("1c2848"), Color("10162e"), Color("080c18"), true, false)
	plate.position = Vector2(75, 118)
	_container.add_child(plate)

	var bl := float(r.get("best_lap", 0.0))
	var stat_txt := "POSITION: P%d / %d\nTIME: %s   |   BEST: %s" % [
		int(r.get("rank", 1)), int(r.get("total_cars", 20)),
		Game.format_time(float(r.get("race_time", 0.0))),
		Game.format_time(bl) if bl > 0.0 else "--'--\"--",
	]
	if arcade_champion:
		stat_txt += "\nALL %d STAGES  •  TOTAL: %s" % [total_stages, Game.format_time(float(r.get("arcade_total_time", Game.arcade_total_time)))]
	elif has_next_stage:
		var nxt_td: Dictionary = TrackData.TRACKS[mini(Game.track_index + 1, TrackData.TRACKS.size() - 1)]
		stat_txt += "\nTOTAL: %s  •  NEXT: %s" % [Game.format_time(float(r.get("arcade_total_time", Game.arcade_total_time))), str(nxt_td.name)]
	elif is_arc and not won:
		stat_txt += "\nREACHED STAGE %d / %d  •  BEST: %d" % [stage_num, total_stages, maxi(Game.best_arcade_stage(), Game.arcade_stages_cleared)]

	var stats := ArcadeStyle.make_label(stat_txt, 12, Color.WHITE, Color("70ff98"), 3, false)
	stats.position = Vector2(85, 122)
	stats.size = Vector2(470, 88)
	_container.add_child(stats)

	if won and not _init_saved and Game.qualifies(int(r.track_index), int(r.mode), float(r.race_time)):
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.position = Vector2(120, 220)
		row.size = Vector2(400, 46)
		row.add_theme_constant_override("separation", 12)
		_container.add_child(row)
		for s_i in 3:
			var si := s_i
			var ch_l := ArcadeStyle.make_label(_initials[si], 18, Color.WHITE, Color("ffd828"), 4, true)
			ch_l.custom_minimum_size = Vector2(36, 36)
			var up_b := ArcadeStyle.make_button("▲", Vector2(32, 32), Color("2864e8"), Color("123498"), Color("081648"), 10, false)
			up_b.pressed.connect(func():
				var code: int = str(_initials[si]).unicode_at(0) + 1
				if code > 90:
					code = 65
				_initials[si] = char(code)
				ch_l.text = _initials[si]
				Audio.sfx("ui_move"))
			row.add_child(up_b); row.add_child(ch_l)
		var save_b := ArcadeStyle.make_button("SAVE", Vector2(94, 34), Color("24a86e"), Color("106844"), Color("063420"), 11, true)
		save_b.pressed.connect(func():
			Game.insert_ranking(int(r.track_index), int(r.mode), "".join(_initials), float(r.race_time))
			_init_saved = true
			_hs_track = int(r.track_index)
			Audio.sfx("jingle_record")
			_show_screen_immediate(Screen.RESULTS))
		row.add_child(save_b)

	if has_next_stage:
		var nxt_b := ArcadeStyle.make_button(">> NEXT STAGE >>", Vector2(214, 40),
			Color("28c24e"), Color("128430"), Color("064218"), 12, true, true, Color("ffe868"))
		nxt_b.position = Vector2(40, 278)
		nxt_b.pressed.connect(func():
			Game.track_index = mini(TrackData.TRACKS.size() - 1, Game.track_index + 1)
			Audio.sfx("ui_start")
			Haptics.green_flag()
			start_race_requested.emit())
		_container.add_child(nxt_b)
	elif Game.credits > 0:
		var again := ArcadeStyle.make_button("RACE AGAIN (1 CR)", Vector2(214, 40),
			Color("ff4428"), Color("c81414"), Color("6c0608"), 11, true, true, Color("ffd824"))
		again.position = Vector2(40, 278)
		again.pressed.connect(func():
			Game.credits = maxi(0, Game.credits - 1)
			if is_arc:
				Game.reset_arcade_run()
			Audio.sfx("ui_start")
			start_race_requested.emit())
		_container.add_child(again)
	else:
		var coin_b := ArcadeStyle.make_button("INSERT CREDIT (+1)", Vector2(214, 40),
			Color("ffb420"), Color("e05e0a"), Color("6c1802"), 11, true, true, Color("ffe868"))
		coin_b.position = Vector2(40, 278)
		coin_b.pressed.connect(func():
			Game.insert_credit()
			Audio.sfx("coin_in")
			Audio.voice("vo_coin")
			Haptics.pulse(35, 0.85, 2)
			_show_screen_immediate(Screen.RESULTS))
		_container.add_child(coin_b)

	var hs_b := ArcadeStyle.make_button("HIGH SCORES", Vector2(160, 40),
		Color("24a86e"), Color("106844"), Color("063420"), 12, true, false)
	hs_b.position = Vector2(268, 278)
	hs_b.pressed.connect(func():
		_hs_track = int(r.get("track_index", 0))
		Audio.sfx("ui_select")
		transition_to(Screen.HIGH_SCORES))
	_container.add_child(hs_b)

	var title_b := ArcadeStyle.make_button("TITLE", Vector2(154, 40),
		Color("2a64e8"), Color("12349e"), Color("081854"), 12, true, false)
	title_b.position = Vector2(442, 278)
	title_b.pressed.connect(func(): Audio.sfx("ui_select"); transition_to(Screen.TITLE))
	_container.add_child(title_b)


# ---------------------------------------------------------------- inline minimap control
class _TrackMinimapIcon extends Control:
	var pts: PackedVector2Array
	func _draw() -> void:
		if pts.size() < 3:
			return
		var poly := PackedVector2Array()
		for p in pts:
			poly.append(Vector2(10, 6) + p * (size - Vector2(20, 12)))
		poly.append(poly[0])
		draw_polyline(poly, Color(0, 0, 0, 0.7), 6.0)
		draw_polyline(poly, Color(1.0, 0.96, 0.85, 0.95), 3.0)
		draw_circle(poly[0], 4.5, Color(1.0, 0.16, 0.14))
		draw_circle(poly[0], 2.2, Color.WHITE)
