class_name MenusUI
extends Control
## ARIZONA 500 — Authentic Sega Daytona USA 16-bit arcade menus:
## Animated checkered/rainbow Bayer-dithered backgrounds, physical 3D beveled riveted buttons,
## shimmering chrome/gold gradient outlined typography, tilt-to-select horizontal card carousels,
## 4-car horizontal 3D Daytona showroom, and physical GAS pedal confirm button!

signal start_race_requested

enum Screen { TITLE, MODE, COURSE, CAR, TRANS, SETTINGS, RECORDS, RESULTS }

var screen: int = Screen.TITLE
var _bg_host: Control
var _container: Control
var _countdown := 0.0
var _last_tick := -1
var _pulse := 0.0

# Tilt-to-select horizontal navigation state
var _focus_idx := 0
var _tilt_cd := 0.0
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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_host = Control.new()
	_bg_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_host)

	_container = Control.new()
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_container)

	show_screen(Screen.TITLE)


func show_results() -> void:
	_initials = ["A", "A", "A"]
	_init_saved = false
	show_screen(Screen.RESULTS)


func _clear_bg() -> void:
	for c in _bg_host.get_children():
		c.queue_free()


func _set_arcade_bg(c_top: Color, c_mid: Color, c_bot: Color, checkers := true) -> void:
	_clear_bg()
	_bg_host.add_child(ArcadeStyle.make_bg(c_top, c_mid, c_bot, checkers))


func show_screen(s: int) -> void:
	screen = s
	_countdown = 0.0
	_last_tick = -1
	_tilt_cd = 0.25
	_cards.clear()
	_card_glows.clear()
	_wheel_icon = null
	_arrow_lbl = null
	_preview_vp = null
	_preview_cars.clear()
	for c in _container.get_children():
		c.queue_free()

	match screen:
		Screen.TITLE:
			_clear_bg()
			var bg := TextureRect.new()
			bg.texture = Game.tex("title_bg.png")
			bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			bg.stretch_mode = TextureRect.STRETCH_SCALE
			_bg_host.add_child(bg)
			Audio.play_music("music_title", 0.5)
			Audio.voice("vo_title")
			_build_title()
		Screen.MODE:
			_set_arcade_bg(Color("162666"), Color("281652"), Color("100c2c"))
			_focus_idx = Game.mode
			Audio.play_music("music_select", 0.4)
			Audio.voice("vo_select_mode")
			_countdown = 20.0
			_build_mode_select()
		Screen.COURSE:
			# Iconic Daytona bright metallic blue/white/gold Circuit Select feel!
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
		Screen.RECORDS:
			_set_arcade_bg(Color("102a46"), Color("0e3a3e"), Color("081422"))
			_build_records()
		Screen.RESULTS:
			_set_arcade_bg(Color("2e1a4a"), Color("4a1834"), Color("160a22"))
			Audio.play_music("music_results", 0.5)
			_build_results()


func _process(delta: float) -> void:
	_pulse += delta
	if _tilt_cd > 0.0:
		_tilt_cd -= delta

	# Live rotating steering wheel icon on selection screens
	var raw_tilt := Game.get_tilt_raw()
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

	# Tilt-to-select + keyboard Left/Right carousel navigation!
	if _cards.size() > 1 and screen in [Screen.MODE, Screen.COURSE, Screen.CAR, Screen.TRANS]:
		var dir := 0
		if Input.is_action_just_pressed("steer_left"):
			dir = -1
		elif Input.is_action_just_pressed("steer_right"):
			dir = 1
		elif _tilt_cd <= 0.0 and absf(raw_tilt) > 0.34:
			dir = 1 if raw_tilt > 0.0 else -1
			_tilt_cd = 0.36
		if dir != 0:
			_set_focus((_focus_idx + dir + _cards.size()) % _cards.size())

	# Urgent arcade countdown timer on selection screens!
	if _countdown > 0.0:
		_countdown -= delta
		var sec := maxi(0, int(ceil(_countdown)))
		if sec != _last_tick:
			_last_tick = sec
			var lbl := _container.get_node_or_null("CountdownLbl") as Label
			if lbl:
				lbl.text = "%02d" % sec
				if sec <= 5:
					lbl.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
				else:
					lbl.add_theme_color_override("font_color", Color.WHITE)
			if sec <= 5 and sec > 0:
				Audio.sfx("ui_tick", -2.0, 1.15)
		if _countdown <= 0.0:
			_accept_current()

	# Keyboard / Gamepad accept & back
	if Input.is_action_just_pressed("menu_accept"):
		if screen == Screen.TITLE:
			_play_start()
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
	Audio.sfx("ui_select", 0.0)
	Haptics.pulse(40, 0.7, 2)
	match screen:
		Screen.MODE:
			Game.mode = _focus_idx
			show_screen(Screen.COURSE)
		Screen.COURSE:
			Game.track_index = _focus_idx
			show_screen(Screen.CAR)
		Screen.CAR:
			Game.car_index = _focus_idx
			show_screen(Screen.TRANS)
		Screen.TRANS:
			_confirm_trans(_focus_idx == 1)


func _go_back() -> void:
	Audio.sfx("ui_back", -2.0)
	Haptics.ui_tick()
	match screen:
		Screen.MODE, Screen.SETTINGS, Screen.RECORDS, Screen.RESULTS:
			show_screen(Screen.TITLE)
		Screen.COURSE:
			show_screen(Screen.MODE)
		Screen.CAR:
			show_screen(Screen.COURSE)
		Screen.TRANS:
			show_screen(Screen.CAR)


func _play_start() -> void:
	Audio.sfx("ui_start", 0.0)
	Haptics.pulse(45, 0.75, 2)
	show_screen(Screen.MODE)


# ---------------------------------------------------------------- shared chrome chrome
func _make_header(title: String, show_timer := true) -> void:
	# Back physical button (top-left)
	var back := ArcadeStyle.make_button("< BACK", Vector2(78, 28),
		Color("d02828"), Color("8e1218"), Color("48080c"), 11, true, false, Color("ff9020"))
	back.position = Vector2(10, 30)
	back.pressed.connect(_go_back)
	_container.add_child(back)

	# Iconic red/gold Daytona centered header plaque
	var plaque := ArcadeStyle.make_panel(Vector2(290, 34),
		Color("f02424"), Color("b81014"), Color("6c0608"), true, true, Color("ffd428"))
	plaque.position = Vector2(175, 27)
	_container.add_child(plaque)

	var lbl := ArcadeStyle.make_label(title, 18, Color.WHITE, Color("ffdc3c"), 4, true)
	lbl.position = Vector2(175, 26)
	lbl.size = Vector2(290, 34)
	_container.add_child(lbl)

	# Gold boxed arcade countdown timer (top-right)
	if show_timer:
		var tbox := ArcadeStyle.make_panel(Vector2(66, 36),
			Color("1c2030"), Color("0e101c"), Color("060810"), true, false)
		tbox.position = Vector2(560, 26)
		_container.add_child(tbox)
		var t := ArcadeStyle.make_label("%02d" % int(_countdown), 22, Color("ffffff"), Color("ffa410"), 4, true)
		t.name = "CountdownLbl"
		t.position = Vector2(560, 25)
		t.size = Vector2(66, 36)
		_container.add_child(t)


func _make_console_bar(hint_text: String) -> void:
	# Bottom metallic console with live tilting wheel icon + physical GAS pedal confirm!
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

	var hl := ArcadeStyle.make_label(hint_text, 12, Color("ffffff"), Color("ffdc34"), 3, false, HORIZONTAL_ALIGNMENT_LEFT)
	hl.position = Vector2(64, 294)
	hl.size = Vector2(430, 36)
	_container.add_child(hl)

	# Physical metallic GAS pedal on bottom-right = CONFIRM / ACCEPT!
	var gas := TextureButton.new()
	gas.texture_normal = Game.tex("pedal_gas.png")
	gas.texture_pressed = Game.tex("pedal_gas_pressed.png")
	gas.ignore_texture_size = true
	gas.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	gas.position = Vector2(538, 258)
	gas.size = Vector2(60, 86)
	gas.focus_mode = Control.FOCUS_NONE
	gas.pressed.connect(_accept_current)
	_container.add_child(gas)


# ---------------------------------------------------------------- 1. TITLE
func _build_title() -> void:
	# Scrolling checkered bars at top & bottom over title_bg
	var top_chk := ArcadeStyle.make_bg(Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), true)
	top_chk.size = Vector2(640, 36)
	top_chk.clip_contents = true
	top_chk.material = null
	var chk_tex := Game.tex("checker.png")
	for row_y in [0, 344]:
		var strip := TextureRect.new()
		strip.texture = chk_tex
		strip.stretch_mode = TextureRect.STRETCH_TILE
		strip.position = Vector2(0, row_y)
		strip.size = Vector2(640, 16)
		_container.add_child(strip)

	var logo := TextureRect.new()
	logo.texture = Game.tex("title_logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.position = Vector2(72, 18)
	logo.size = Vector2(496, 158)
	_container.add_child(logo)

	var sub := ArcadeStyle.make_label("DAYTONA-SPIRIT ARCADE RACING", 12, Color.WHITE, Color("ffdc34"), 4, true)
	sub.position = Vector2(120, 178)
	sub.size = Vector2(400, 22)
	_container.add_child(sub)

	var start_b := ArcadeStyle.make_button(">> PRESS START / RACE <<", Vector2(340, 48),
		Color("ff4428"), Color("c81414"), Color("6c0608"), 17, true, true, Color("ffd824"),
		Color.WHITE, Color("ffe248"))
	start_b.position = Vector2(150, 212)
	start_b.pressed.connect(_play_start)
	_container.add_child(start_b)

	var b_set := ArcadeStyle.make_button("SETTINGS", Vector2(154, 34),
		Color("2a64e8"), Color("12349e"), Color("081854"), 13, true, false, Color("00e8ff"))
	b_set.position = Vector2(156, 272)
	b_set.pressed.connect(func(): Audio.sfx("ui_select"); Haptics.ui_tick(); show_screen(Screen.SETTINGS))
	_container.add_child(b_set)

	var b_rec := ArcadeStyle.make_button("RECORDS", Vector2(154, 34),
		Color("24a86e"), Color("106844"), Color("063420"), 13, true, false, Color("48ff90"))
	b_rec.position = Vector2(330, 272)
	b_rec.pressed.connect(func(): Audio.sfx("ui_select"); Haptics.ui_tick(); show_screen(Screen.RECORDS))
	_container.add_child(b_rec)

	var foot := ArcadeStyle.make_label(
		"CREDIT 99  |  STEER: %s  |  DIFF: %s  |  SCANLINES: %s" % [
			Game.STEER_NAMES[int(Game.settings.steering)],
			Game.DIFF_NAMES[int(Game.settings.difficulty)],
			Game.SCANLINE_NAMES[int(Game.settings.scanlines)],
		], 9, Color("e6eeff"), Color("9cb8f0"), 3, false)
	foot.position = Vector2(0, 322)
	foot.size = Vector2(640, 20)
	_container.add_child(foot)


# ---------------------------------------------------------------- 2. MODE SELECT (horizontal riveted cards)
func _build_mode_select() -> void:
	_make_header("SELECT GAME MODE")
	var specs := [
		["ARCADE", "CLASSIC DAYTONA!\n20 CARS • 4-8 LAPS\nBEAT THE CLOCK",
			Color("ff4428"), Color("c81414"), Color("6c0608"), Color("ffd428")],
		["ENDURANCE 100", "MARATHON RACE!\n32 CARS • 100 LAPS\nPIT TIRES & FUEL",
			Color("2c78ff"), Color("1240a8"), Color("081e5a"), Color("00e8ff")],
		["ELIMINATION", "SURVIVAL MODE!\n16 CARS • 15 LAPS\nLAST OUT EACH LAP",
			Color("c438e8"), Color("78149c"), Color("3c0852"), Color("ff70e8")],
	]
	for i in 3:
		var sp: Array = specs[i]
		var cx := 26 + i * 200
		var is_sel := (i == _focus_idx)
		var btn := ArcadeStyle.make_button("", Vector2(188, 178), sp[2], sp[3], sp[4], 12, true, is_sel, sp[5])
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

		var ttl := ArcadeStyle.make_label(sp[0], 17, Color.WHITE, Color("ffdc38"), 4, is_sel)
		ttl.position = Vector2(cx + 8, 106)
		ttl.size = Vector2(172, 34)
		_container.add_child(ttl)

		var sub := Label.new()
		sub.text = sp[1]
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sub.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
		sub.add_theme_font_size_override("font_size", 13)
		sub.add_theme_color_override("font_color", Color.WHITE)
		sub.add_theme_color_override("font_outline_color", Color.BLACK)
		sub.add_theme_constant_override("outline_size", 3)
		sub.position = Vector2(cx + 12, 152)
		sub.size = Vector2(164, 92)
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(sub)

	_make_console_bar("STEER / TILT TO CHOOSE  •  TAP GAS TO START")


# ---------------------------------------------------------------- 3. COURSE SELECT (Daytona horizontal riveted plates!)
func _build_course_select() -> void:
	_make_header("CIRCUIT SELECT")
	var palettes := [
		["BEGINNER", "SHORT × 8 LAPS", Color("2e72ff"), Color("123eb8"), Color("081a58"), Color("ff3020"), Color("1f7a34")],
		["ADVANCED", "ROAD × 4 LAPS", Color("28c24e"), Color("128430"), Color("064218"), Color("ffd428"), Color("a66c3c")],
		["EXPERT", "NIGHT × 4 LAPS", Color("ff7828"), Color("d44010"), Color("6c1a04"), Color("00e8ff"), Color("1c2642")],
		["PRO 500", "OVAL × 6 LAPS", Color("b438ff"), Color("6c14b4"), Color("32085c"), Color("ff48b0"), Color("2e3446")],
	]
	for i in 4:
		var td: Dictionary = TrackData.TRACKS[i]
		var pl: Array = palettes[i]
		var cx := 14 + i * 155
		var is_sel := (i == _focus_idx)

		# Riveted Daytona Difficulty Sign-Plate
		var btn := ArcadeStyle.make_button("", Vector2(148, 86), pl[2], pl[3], pl[4], 12, true, is_sel, pl[5])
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

		var d_lbl := ArcadeStyle.make_label(pl[0], 17, Color.WHITE, Color("e6f2ff"), 4, is_sel)
		d_lbl.position = Vector2(cx + 4, 86)
		d_lbl.size = Vector2(140, 34)
		_container.add_child(d_lbl)

		var l_lbl := ArcadeStyle.make_label(pl[1], 11, Color("ffe864"), Color("ff9c14"), 3, false)
		l_lbl.position = Vector2(cx + 4, 126)
		l_lbl.size = Vector2(140, 26)
		_container.add_child(l_lbl)

		# Colored terrain minimap tile right below the plate (like Daytona Circuit Select!)
		var mm_frame := ArcadeStyle.make_panel(Vector2(148, 92), pl[6].lightened(0.18), pl[6], pl[6].darkened(0.45), true, false)
		mm_frame.position = Vector2(cx, 170)
		_container.add_child(mm_frame)

		var mm := _TrackMinimapIcon.new()
		mm.pts = TrackData.bake(i, 12.0).minimap_points(64)
		mm.position = Vector2(cx + 10, 174)
		mm.size = Vector2(128, 66)
		mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(mm)

		# Track name + RECORD strip
		var t_rec := ColorRect.new()
		t_rec.color = Color(0.05, 0.06, 0.10, 0.92)
		t_rec.position = Vector2(cx + 4, 240)
		t_rec.size = Vector2(140, 18)
		t_rec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(t_rec)

		var bl := Game.best_lap(i)
		var rec_lbl := Label.new()
		rec_lbl.text = "%s  %s" % [str(td.id).to_upper(), Game.format_time(bl) if bl > 0.0 else "--'--"]
		rec_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rec_lbl.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
		rec_lbl.add_theme_font_size_override("font_size", 11)
		rec_lbl.add_theme_color_override("font_color", Color("ffd828"))
		rec_lbl.position = Vector2(cx + 4, 241)
		rec_lbl.size = Vector2(140, 17)
		rec_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(rec_lbl)

	# Glowing focus indicator arrow beneath active card
	_arrow_lbl = ArcadeStyle.make_label("▲", 16, Color("ffe848"), Color("ff3018"), 3, true)
	var fc: Control = _cards[_focus_idx]
	_arrow_lbl.position = Vector2(fc.position.x + fc.size.x * 0.5 - 12.0, 266)
	_arrow_lbl.size = Vector2(24, 22)
	_container.add_child(_arrow_lbl)

	_make_console_bar("STEER / TILT COURSE  •  GAS TO CHOOSE")


# ---------------------------------------------------------------- 4. CAR SELECT (4-car horizontal 3D showroom!)
func _build_car_select() -> void:
	_make_header("CAR SELECT")

	# 4 horizontal riveted badge plates across top (reference image 5!)
	var badges := [
		["STALLION", "#41 BALANCED", Color("e82020"), Color("9e0e10"), Color("4a0406")],
		["SCORPIO", "#77 TOP SPEED", Color("e89810"), Color("a85a06"), Color("4c2402")],
		["THUNDER", "#42 TORQUE", Color("1e62e8"), Color("0e349e"), Color("06164c")],
		["PHANTOM", "#01 GRIP", Color("9c28e8"), Color("5c129e"), Color("28064c")],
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

	# Full-width 3D Showroom displaying ALL 4 sculpted Daytona stock cars lined up!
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

	# Wide showroom floor extending cleanly edge-to-edge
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

	# Build ALL 4 exact Daytona cars aligned beneath their badge columns!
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

	# Stat bars + Livery Paint row right below showroom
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
	_make_console_bar("STEER TO SELECT CAR  •  GAS TO ACCEPT")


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
		["AUTOMATIC", "EASY ARCADE DRIVE\nAUTO 4-SPEED BOX\nFOCUS ON STEERING!", false,
			Color("2872ff"), Color("103ea8"), Color("061c54"), Color("00e8ff")],
		["MANUAL 4-SP", "EXPERT CONTROL!\n+3% TOP SPEED\nDOWNSHIFT DRIFT!", true,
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

		var t := ArcadeStyle.make_label(o[0], 22, Color.WHITE, Color("ffdc38"), 5, is_sel)
		t.position = Vector2(cx + 8, 108)
		t.size = Vector2(220, 42)
		_container.add_child(t)

		var d := Label.new()
		d.text = o[1]
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		d.add_theme_font_override("font", Game.condensed_font if Game.condensed_font else Game.pixel_font)
		d.add_theme_font_size_override("font_size", 15)
		d.add_theme_color_override("font_color", Color.WHITE)
		d.add_theme_color_override("font_outline_color", Color.BLACK)
		d.add_theme_constant_override("outline_size", 3)
		d.position = Vector2(cx + 12, 162)
		d.size = Vector2(212, 82)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_container.add_child(d)

	_make_console_bar("STEER AT / MT  •  GAS TO RACE!")


func _confirm_trans(is_manual: bool) -> void:
	Game.manual = is_manual
	Audio.sfx("ui_start", 0.0)
	Audio.voice("vo_manual" if is_manual else "vo_automatic")
	Haptics.green_flag()
	_countdown = 0.0
	start_race_requested.emit()


# ---------------------------------------------------------------- 6. SETTINGS
func _build_settings() -> void:
	_make_header("SETTINGS", false)
	var sc := ScrollContainer.new()
	sc.position = Vector2(72, 74)
	sc.size = Vector2(496, 250)
	_container.add_child(sc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)

	_add_cycle_row(vb, "STEERING", Game.STEER_NAMES, "steering")
	_add_bool_row(vb, "INVERT TILT", "tilt_invert")
	_add_cycle_row(vb, "SCANLINES", Game.SCANLINE_NAMES, "scanlines")
	_add_cycle_row(vb, "DIFFICULTY", Game.DIFF_NAMES, "difficulty")
	_add_cycle_row(vb, "VIBRATION", Game.VIB_NAMES, "vibration")
	_add_cycle_row(vb, "3D QUALITY", Game.SCALE_NAMES, "render_scale")
	_add_cycle_row(vb, "SPEED UNITS", ["KM/H", "MPH"], "units")
	_add_vol_row(vb, "MUSIC VOLUME", "music_vol")
	_add_vol_row(vb, "SFX VOLUME", "sfx_vol")

	var cal := ArcadeStyle.make_button("CALIBRATE TILT CENTER", Vector2(476, 32),
		Color("24a86e"), Color("106844"), Color("063420"), 12, true, false)
	cal.pressed.connect(func(): Game.calibrate_tilt(); Audio.sfx("ui_select"); Haptics.ui_tick())
	vb.add_child(cal)


func _add_cycle_row(parent: VBoxContainer, label: String, names: Array, key: String) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(476, 30)
	var l := ArcadeStyle.make_label(label, 12, Color.WHITE, Color("b8d2ff"), 3, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var cur := int(Game.settings[key]) % names.size()
	var b := ArcadeStyle.make_button(str(names[cur]), Vector2(150, 28),
		Color("2c64e8"), Color("123298"), Color("08164c"), 11, true, false)
	b.pressed.connect(func():
		var nxt := (int(Game.settings[key]) + 1) % names.size()
		Game.settings[key] = nxt
		Game.save_settings()
		ArcadeStyle.set_button_text(b, str(names[nxt]))
		Audio.sfx("ui_move")
		Haptics.ui_tick())
	hb.add_child(b)
	parent.add_child(hb)


func _add_bool_row(parent: VBoxContainer, label: String, key: String) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(476, 30)
	var l := ArcadeStyle.make_label(label, 12, Color.WHITE, Color("b8d2ff"), 3, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var b := ArcadeStyle.make_button("ON" if bool(Game.settings[key]) else "OFF", Vector2(150, 28),
		Color("2c64e8"), Color("123298"), Color("08164c"), 11, true, false)
	b.pressed.connect(func():
		Game.settings[key] = not bool(Game.settings[key])
		Game.save_settings()
		ArcadeStyle.set_button_text(b, "ON" if bool(Game.settings[key]) else "OFF")
		Audio.sfx("ui_move")
		Haptics.ui_tick())
	hb.add_child(b)
	parent.add_child(hb)


func _add_vol_row(parent: VBoxContainer, label: String, key: String) -> void:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(476, 30)
	var l := ArcadeStyle.make_label(label, 12, Color.WHITE, Color("b8d2ff"), 3, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var b := ArcadeStyle.make_button("%d%%" % int(round(float(Game.settings[key]) * 100.0)), Vector2(150, 28),
		Color("2c64e8"), Color("123298"), Color("08164c"), 11, true, false)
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


# ---------------------------------------------------------------- 7. RECORDS
func _build_records() -> void:
	_make_header("TRACK RECORDS", false)
	for i in TrackData.TRACKS.size():
		var td: Dictionary = TrackData.TRACKS[i]
		var bl := Game.best_lap(i)
		var tbl := Game.ranking_table(i, Game.Mode.ARCADE)
		var top_str := "--'--\"--"
		if tbl.size() > 0 and float(tbl[0][1]) > 0.0:
			top_str = "%s  %s" % [str(tbl[0][0]), Game.format_time(float(tbl[0][1]))]
		var row := ArcadeStyle.make_panel(Vector2(560, 44),
			Color("22345e"), Color("121e3e"), Color("0a1024"), true, false)
		row.position = Vector2(40, 82 + i * 56)
		_container.add_child(row)
		var lbl := ArcadeStyle.make_label(
			"%s   •   BEST LAP: %s   •   #1: %s" % [
				td.name,
				Game.format_time(bl) if bl > 0.0 else "--'--\"--",
				top_str,
			], 12, Color.WHITE, Color("ffdc34") if i % 2 == 0 else Color("80e8ff"), 3, false)
		lbl.position = Vector2(48, 84 + i * 56)
		lbl.size = Vector2(544, 40)
		_container.add_child(lbl)


# ---------------------------------------------------------------- 8. RESULTS & INITIALS
func _build_results() -> void:
	_make_header("RACE RESULTS", false)
	var r := Game.last_result
	var won := bool(r.get("completed", false))
	var head := ArcadeStyle.make_label(str(r.get("headline", "FINISH!")), 24,
		Color.WHITE, Color("ffd828") if won else Color("ff4030"), 5, true)
	head.position = Vector2(60, 72)
	head.size = Vector2(520, 40)
	_container.add_child(head)

	var plate := ArcadeStyle.make_panel(Vector2(440, 96), Color("1c2848"), Color("10162e"), Color("080c18"), true, false)
	plate.position = Vector2(100, 118)
	_container.add_child(plate)

	var bl := float(r.get("best_lap", 0.0))
	var stats := ArcadeStyle.make_label(
		"POSITION: P%d / %d\nTIME: %s   |   BEST: %s" % [
			int(r.get("rank", 1)), int(r.get("total_cars", 20)),
			Game.format_time(float(r.get("race_time", 0.0))),
			Game.format_time(bl) if bl > 0.0 else "--'--\"--",
		], 14, Color.WHITE, Color("70ff98"), 3, false)
	stats.position = Vector2(110, 124)
	stats.size = Vector2(420, 84)
	_container.add_child(stats)

	if won and not _init_saved and Game.qualifies(int(r.track_index), int(r.mode), float(r.race_time)):
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.position = Vector2(120, 222)
		row.size = Vector2(400, 48)
		row.add_theme_constant_override("separation", 12)
		_container.add_child(row)
		for s_i in 3:
			var si := s_i
			var ch_l := ArcadeStyle.make_label(_initials[si], 18, Color.WHITE, Color("ffd828"), 4, true)
			ch_l.custom_minimum_size = Vector2(36, 36)
			var up_b := ArcadeStyle.make_button("▲", Vector2(32, 32), Color("2864e8"), Color("123498"), Color("081648"), 10, false)
			up_b.pressed.connect(func():
				var code: int = str(_initials[si]).unicode_at(0) + 1
				if code > 90: code = 65
				_initials[si] = char(code)
				ch_l.text = _initials[si]
				Audio.sfx("ui_move"))
			row.add_child(up_b); row.add_child(ch_l)
		var save_b := ArcadeStyle.make_button("SAVE", Vector2(88, 34), Color("24a86e"), Color("106844"), Color("063420"), 12, true)
		save_b.pressed.connect(func():
			Game.insert_ranking(int(r.track_index), int(r.mode), "".join(_initials), float(r.race_time))
			_init_saved = true
			Audio.sfx("jingle_record")
			show_screen(Screen.RESULTS))
		row.add_child(save_b)

	var again := ArcadeStyle.make_button("RACE AGAIN", Vector2(190, 40),
		Color("ff4428"), Color("c81414"), Color("6c0608"), 14, true, true, Color("ffd824"))
	again.position = Vector2(120, 276)
	again.pressed.connect(func(): Audio.sfx("ui_start"); start_race_requested.emit())
	_container.add_child(again)

	var title_b := ArcadeStyle.make_button("TITLE MENU", Vector2(190, 40),
		Color("2a64e8"), Color("12349e"), Color("081854"), 14, true, false)
	title_b.position = Vector2(330, 276)
	title_b.pressed.connect(func(): Audio.sfx("ui_select"); show_screen(Screen.TITLE))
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
