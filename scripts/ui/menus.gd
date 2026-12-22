class_name MenusUI
extends Control
## Flashy, urgent 16-bit Daytona-style arcade menu flow:
## TITLE -> MODE -> COURSE -> CAR & LIVERY (live 3D preview) -> TRANSMISSION (AT/MT) -> RACE -> RESULTS
## plus SETTINGS (Scanlines, Difficulty, Tilt/Touch, Vibration, Audio, Units) and RECORDS.

signal start_race_requested

enum Screen { TITLE, MODE, COURSE, CAR, TRANS, SETTINGS, RECORDS, RESULTS }

var screen: int = Screen.TITLE
var _container: Control
var _bg_rect: TextureRect
var _countdown := 0.0
var _last_tick := -1
var _pulse := 0.0

# 3D car preview showroom
var _preview_vp: SubViewport
var _preview_root: Node3D
var _preview_car: CarVisual
var _preview_angle := 0.0

# Results initials entry
var _initials := ["A", "A", "A"]
var _init_slot := 0
var _init_saved := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.stretch_mode = TextureRect.STRETCH_TILE
	add_child(_bg_rect)

	_container = Control.new()
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_container)

	show_screen(Screen.TITLE)


func show_results() -> void:
	_initials = ["A", "A", "A"]
	_init_slot = 0
	_init_saved = false
	show_screen(Screen.RESULTS)


func show_screen(s: int) -> void:
	screen = s
	_countdown = 0.0
	_last_tick = -1
	_preview_vp = null
	_preview_car = null
	for c in _container.get_children():
		c.queue_free()

	match screen:
		Screen.TITLE:
			_bg_rect.texture = Game.tex("title_bg.png")
			_bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
			Audio.play_music("music_title", 0.5)
			Audio.voice("vo_title")
			_build_title()
		Screen.MODE:
			_set_menu_bg()
			Audio.play_music("music_select", 0.4)
			Audio.voice("vo_select_mode")
			_countdown = 20.0
			_build_mode_select()
		Screen.COURSE:
			_set_menu_bg()
			Audio.play_music("music_select", 0.4)
			Audio.voice("vo_select_course")
			_countdown = 20.0
			_build_course_select()
		Screen.CAR:
			_set_menu_bg()
			Audio.voice("vo_select_car")
			_countdown = 25.0
			_build_car_select()
		Screen.TRANS:
			_set_menu_bg()
			Audio.voice("vo_select_trans")
			_countdown = 15.0
			_build_trans_select()
		Screen.SETTINGS:
			_set_menu_bg()
			_build_settings()
		Screen.RECORDS:
			_set_menu_bg()
			_build_records()
		Screen.RESULTS:
			_set_menu_bg()
			Audio.play_music("music_results", 0.5)
			_build_results()


func _set_menu_bg() -> void:
	_bg_rect.texture = Game.tex("menu_bg.png")
	_bg_rect.stretch_mode = TextureRect.STRETCH_TILE


func _process(delta: float) -> void:
	_pulse += delta
	if _preview_car:
		_preview_angle += delta * 1.15
		_preview_car.rotation.y = _preview_angle

	# Urgent arcade countdown timer on selection screens!
	if _countdown > 0.0:
		_countdown -= delta
		var sec := maxi(0, int(ceil(_countdown)))
		if sec != _last_tick:
			_last_tick = sec
			var lbl := _container.get_node_or_null("CountdownLbl") as Label
			if lbl:
				lbl.text = "TIME %02d" % sec
				lbl.add_theme_color_override("font_color", Color(1.0, 0.2, 0.15) if sec <= 5 else Color(1.0, 0.92, 0.1))
			if sec <= 5 and sec > 0:
				Audio.sfx("ui_tick", -2.0, 1.15)
		if _countdown <= 0.0:
			_auto_advance()

	# Blinking prompt on title screen
	if screen == Screen.TITLE:
		var blink := _container.get_node_or_null("StartBtn") as Control
		if blink:
			blink.modulate = Color(1, 1, 1, 1) if fmod(_pulse, 0.7) < 0.48 else Color(1.0, 0.85, 0.2, 0.7)

	# Keyboard / Gamepad shortcuts
	if Input.is_action_just_pressed("menu_accept"):
		if screen == Screen.TITLE:
			_play_start()
		elif screen == Screen.TRANS:
			_confirm_trans(Game.manual)
	elif Input.is_action_just_pressed("menu_back"):
		_go_back()


func _auto_advance() -> void:
	match screen:
		Screen.MODE: show_screen(Screen.COURSE)
		Screen.COURSE: show_screen(Screen.CAR)
		Screen.CAR: show_screen(Screen.TRANS)
		Screen.TRANS: _confirm_trans(Game.manual)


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
	Haptics.pulse(40, 0.7, 2)
	show_screen(Screen.MODE)


# ---------------------------------------------------------------- helpers
func _make_header(title: String, show_timer := true) -> void:
	var bar := ColorRect.new()
	bar.color = Color(0.06, 0.08, 0.20, 0.92)
	bar.position = Vector2(0, 0)
	bar.size = Vector2(640, 36)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_container.add_child(bar)

	var line := ColorRect.new()
	line.color = Color(1.0, 0.82, 0.1)
	line.position = Vector2(0, 34)
	line.size = Vector2(640, 2)
	line.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_container.add_child(line)

	var back := _btn("< BACK", Color(0.45, 0.12, 0.18), 8)
	back.position = Vector2(8, 6)
	back.size = Vector2(68, 22)
	back.pressed.connect(_go_back)
	_container.add_child(back)

	var lbl := Label.new()
	lbl.text = title
	lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	lbl.offset_top = 10; lbl.offset_bottom = 32
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.15))
	_container.add_child(lbl)

	if show_timer:
		var t := Label.new()
		t.name = "CountdownLbl"
		t.text = "TIME %02d" % int(_countdown)
		t.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		t.offset_left = -96; t.offset_top = 11; t.offset_right = -10; t.offset_bottom = 30
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		t.add_theme_font_size_override("font_size", 10)
		t.add_theme_color_override("font_color", Color(1.0, 0.92, 0.1))
		_container.add_child(t)


func _btn(txt: String, col := Color(0.14, 0.24, 0.56), fsize := 9) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fsize)
	b.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = Color(1.0, 0.88, 0.2)
	sb.set_border_width_all(2)
	sb.content_margin_left = 6; sb.content_margin_right = 6
	sb.content_margin_top = 4; sb.content_margin_bottom = 4
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = col.lightened(0.22)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color(0.95, 0.45, 0.05)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_p)
	return b


func _card_style(selected: bool, accent := Color(1.0, 0.85, 0.1)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.16, 0.34, 0.94) if selected else Color(0.06, 0.08, 0.18, 0.88)
	sb.border_color = accent if selected else Color(0.35, 0.45, 0.7)
	sb.set_border_width_all(3 if selected else 2)
	return sb


# ---------------------------------------------------------------- 1. TITLE
func _build_title() -> void:
	var logo := TextureRect.new()
	logo.texture = Game.tex("title_logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	logo.offset_left = -245; logo.offset_top = 18; logo.offset_right = 245; logo.offset_bottom = 172
	_container.add_child(logo)

	var sub := Label.new()
	sub.text = "ARCADE STOCK CAR RACING"
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.offset_left = -220; sub.offset_top = 180; sub.offset_right = 220; sub.offset_bottom = 198
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 9)
	sub.add_theme_color_override("font_color", Color(1.0, 0.92, 0.25))
	sub.add_theme_color_override("font_outline_color", Color.BLACK)
	sub.add_theme_constant_override("outline_size", 4)
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	sub.add_theme_constant_override("shadow_offset_x", 2)
	sub.add_theme_constant_override("shadow_offset_y", 2)
	_container.add_child(sub)

	var start_b := _btn(">> PRESS START / RACE <<", Color(0.82, 0.14, 0.12), 12)
	start_b.name = "StartBtn"
	start_b.set_anchors_preset(Control.PRESET_CENTER)
	start_b.offset_left = -165; start_b.offset_top = 34; start_b.offset_right = 165; start_b.offset_bottom = 72
	start_b.pressed.connect(_play_start)
	_container.add_child(start_b)

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	row.offset_left = -160; row.offset_top = -82; row.offset_right = 160; row.offset_bottom = -48
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_container.add_child(row)

	var b_set := _btn("SETTINGS", Color(0.14, 0.24, 0.56), 9)
	b_set.custom_minimum_size = Vector2(140, 30)
	b_set.pressed.connect(func(): Audio.sfx("ui_select"); Haptics.ui_tick(); show_screen(Screen.SETTINGS))
	row.add_child(b_set)

	var b_rec := _btn("RECORDS", Color(0.14, 0.36, 0.32), 9)
	b_rec.custom_minimum_size = Vector2(140, 30)
	b_rec.pressed.connect(func(): Audio.sfx("ui_select"); Haptics.ui_tick(); show_screen(Screen.RECORDS))
	row.add_child(b_rec)

	var foot := Label.new()
	foot.text = "CREDIT 99  |  DIFFICULTY: %s  |  SCANLINES: %s" % [
		Game.DIFF_NAMES[int(Game.settings.difficulty)],
		Game.SCANLINE_NAMES[int(Game.settings.scanlines)],
	]
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -22; foot.offset_bottom = -6
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_theme_font_size_override("font_size", 7)
	foot.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	_container.add_child(foot)


# ---------------------------------------------------------------- 2. MODE SELECT
func _build_mode_select() -> void:
	_make_header("SELECT GAME MODE")
	var descs := [
		["ARCADE", "CLASSIC DAYTONA!\n20 CARS • 4-8 LAPS\nBEAT THE CLOCK!", Color(0.85, 0.16, 0.12)],
		["ENDURANCE 100", "MARATHON RACE!\n32 CARS • 100 LAPS\nPIT FOR TIRES & FUEL!", Color(0.12, 0.42, 0.85)],
		["ELIMINATION", "SURVIVAL MODE!\n16 CARS • 15 LAPS\nLAST CAR OUT EACH LAP!", Color(0.72, 0.14, 0.72)],
	]
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_CENTER)
	hbox.offset_left = -295; hbox.offset_top = -95; hbox.offset_right = 295; hbox.offset_bottom = 115
	hbox.add_theme_constant_override("separation", 12)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_container.add_child(hbox)

	for i in 3:
		var d: Array = descs[i]
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(186, 195)
		p.add_theme_stylebox_override("panel", _card_style(Game.mode == i, d[2]))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 10)
		p.add_child(vb)

		var title := Label.new()
		title.text = d[0]
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 11)
		title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.15))
		vb.add_child(title)

		var info := Label.new()
		info.text = d[1]
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.autowrap_mode = TextServer.AUTOWRAP_WORD
		info.size_flags_vertical = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", 7)
		vb.add_child(info)

		var sel := _btn("SELECT", d[2], 9)
		sel.custom_minimum_size = Vector2(140, 32)
		var idx := i
		sel.pressed.connect(func():
			Game.mode = idx
			Audio.sfx("ui_select")
			Haptics.ui_tick()
			show_screen(Screen.COURSE))
		vb.add_child(sel)
		hbox.add_child(p)


# ---------------------------------------------------------------- 3. COURSE SELECT
func _build_course_select() -> void:
	_make_header("SELECT COURSE")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.set_anchors_preset(Control.PRESET_CENTER)
	grid.offset_left = -296; grid.offset_top = -126; grid.offset_right = 296; grid.offset_bottom = 148
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	_container.add_child(grid)

	for i in TrackData.TRACKS.size():
		var td: Dictionary = TrackData.TRACKS[i]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(288, 128)
		card.add_theme_stylebox_override("panel", _card_style(Game.track_index == i))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)

		# Live minimap widget
		var mm := _TrackMinimapIcon.new()
		mm.pts = TrackData.bake(i, 12.0).minimap_points(64)
		mm.custom_minimum_size = Vector2(76, 76)
		hb.add_child(mm)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 4)
		hb.add_child(vb)

		var nm := Label.new()
		nm.text = td.name
		nm.add_theme_font_size_override("font_size", 8)
		nm.add_theme_color_override("font_color", Color(1.0, 0.92, 0.15))
		vb.add_child(nm)

		var sub := Label.new()
		sub.text = td.subtitle
		sub.add_theme_font_size_override("font_size", 7)
		sub.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0))
		vb.add_child(sub)

		var bl := Game.best_lap(i)
		var rec := Label.new()
		rec.text = "BEST: " + (Game.format_time(bl) if bl > 0.0 else "--'--\"--")
		rec.add_theme_font_size_override("font_size", 6)
		vb.add_child(rec)

		var b := _btn("RACE HERE", Color(0.75, 0.16, 0.14), 8)
		var idx := i
		b.pressed.connect(func():
			Game.track_index = idx
			Audio.sfx("ui_select")
			Haptics.ui_tick()
			show_screen(Screen.CAR))
		vb.add_child(b)
		grid.add_child(card)


# ---------------------------------------------------------------- 4. CAR & LIVERY SELECT
func _build_car_select() -> void:
	_make_header("SELECT YOUR CAR")

	# Left: 3D Spinning Showroom Viewport
	var vp_frame := PanelContainer.new()
	vp_frame.position = Vector2(18, 48)
	vp_frame.size = Vector2(288, 200)
	vp_frame.add_theme_stylebox_override("panel", _card_style(true, Color(0.3, 0.85, 1.0)))
	_container.add_child(vp_frame)

	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vpc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vp_frame.add_child(vpc)

	_preview_vp = SubViewport.new()
	_preview_vp.size = Vector2i(280, 192)
	_preview_vp.own_world_3d = true
	_preview_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vpc.add_child(_preview_vp)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.06, 0.09, 0.22)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.8, 1.0)
	e.ambient_light_energy = 0.85
	env.environment = e
	_preview_vp.add_child(env)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, 35, 0)
	light.light_energy = 1.4
	_preview_vp.add_child(light)

	var pcam := Camera3D.new()
	pcam.position = Vector3(0, 2.2, 5.6)
	pcam.fov = 45.0
	_preview_vp.add_child(pcam)
	pcam.look_at(Vector3(0, 0.65, 0))
	pcam.current = true

	# Turntable disc
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.9; cm.bottom_radius = 3.1; cm.height = 0.22
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.16, 0.20, 0.34)
	disc.material_override = dm
	disc.position = Vector3(0, -0.11, 0)
	_preview_vp.add_child(disc)

	_preview_root = Node3D.new()
	_preview_vp.add_child(_preview_root)

	# Right: Car switcher + Livery switcher + Stats + Confirm
	var right := VBoxContainer.new()
	right.position = Vector2(320, 48)
	right.size = Vector2(302, 296)
	right.add_theme_constant_override("separation", 8)
	_container.add_child(right)

	var car_row := HBoxContainer.new()
	car_row.add_theme_constant_override("separation", 6)
	right.add_child(car_row)
	for i in CarsData.CARS.size():
		var cb := _btn(str(i + 1), Color(0.85, 0.2, 0.12) if i == Game.car_index else Color(0.14, 0.22, 0.48), 9)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		cb.pressed.connect(func():
			Game.car_index = idx
			Audio.sfx("ui_move")
			Haptics.ui_tick()
			show_screen(Screen.CAR))
		car_row.add_child(cb)

	var spec: Dictionary = CarsData.CARS[Game.car_index]
	var cname := Label.new()
	cname.text = spec.name
	cname.add_theme_font_size_override("font_size", 13)
	cname.add_theme_color_override("font_color", Color(1.0, 0.92, 0.15))
	right.add_child(cname)

	var cdesc := Label.new()
	cdesc.text = spec.desc
	cdesc.add_theme_font_size_override("font_size", 7)
	cdesc.add_theme_color_override("font_color", Color(0.65, 0.92, 1.0))
	right.add_child(cdesc)

	# Stat bars (ColorRect blocks since PressStart2P lacks ■/□ glyphs)
	var stat_names: Array[String] = ["TOP SPEED", "ACCEL", "GRIP", "HANDLING"]
	for si in 4:
		var val: int = spec.bars[si]
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 4)
		var sl := Label.new()
		sl.text = stat_names[si]
		sl.custom_minimum_size = Vector2(88, 12)
		sl.add_theme_font_size_override("font_size", 7)
		sl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.45) if val >= 4 else Color.WHITE)
		srow.add_child(sl)
		for bi in 5:
			var blk := ColorRect.new()
			blk.custom_minimum_size = Vector2(22, 10)
			if bi < val:
				blk.color = Color(0.25, 1.0, 0.42) if val >= 4 else Color(1.0, 0.88, 0.15)
			else:
				blk.color = Color(0.15, 0.18, 0.3)
			srow.add_child(blk)
		right.add_child(srow)

	# Livery selector (4 liveries per car!)
	var liv_lbl := Label.new()
	liv_lbl.text = "LIVERY PAINT:"
	liv_lbl.add_theme_font_size_override("font_size", 7)
	liv_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	right.add_child(liv_lbl)

	var liv_row := HBoxContainer.new()
	liv_row.add_theme_constant_override("separation", 6)
	right.add_child(liv_row)
	for li in 4:
		var larr: Array = CarsData.PLAYER_LIVERIES[Game.car_index][li]
		var lcol: Color = CarsData.PALETTE[larr[0]]
		var lb := _btn("#%d" % int(larr[4]), lcol, 8)
		if lcol.get_luminance() > 0.55:
			lb.add_theme_color_override("font_color", Color(0.08, 0.08, 0.12))
			lb.add_theme_color_override("font_hover_color", Color(0.08, 0.08, 0.12))
			lb.add_theme_color_override("font_pressed_color", Color.WHITE)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lidx := li
		lb.pressed.connect(func():
			Game.livery_choice = lidx
			Audio.sfx("ui_move")
			Haptics.ui_tick()
			_rebuild_preview_car())
		liv_row.add_child(lb)

	var go_btn := _btn("CONFIRM CAR >>", Color(0.12, 0.65, 0.22), 11)
	go_btn.custom_minimum_size = Vector2(280, 38)
	go_btn.pressed.connect(func():
		Audio.sfx("ui_select")
		Haptics.ui_tick()
		show_screen(Screen.TRANS))
	right.add_child(go_btn)

	_rebuild_preview_car()


func _rebuild_preview_car() -> void:
	if _preview_root == null:
		return
	for c in _preview_root.get_children():
		c.queue_free()
	var spec: Dictionary = CarsData.CARS[Game.car_index]
	var liv := CarsData.livery_from_array(CarsData.PLAYER_LIVERIES[Game.car_index][Game.livery_choice])
	_preview_car = CarVisual.new()
	_preview_car.build(int(spec.model), liv)
	_preview_root.add_child(_preview_car)


# ---------------------------------------------------------------- 5. TRANSMISSION SELECT (AT vs MT)
func _build_trans_select() -> void:
	_make_header("SELECT TRANSMISSION")

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_CENTER)
	hbox.offset_left = -260; hbox.offset_top = -95; hbox.offset_right = 260; hbox.offset_bottom = 120
	hbox.add_theme_constant_override("separation", 24)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_container.add_child(hbox)

	var opts := [
		["AUTOMATIC", "EASY TO DRIVE\nAUTO 4-SPEED\nFOCUS ON STEERING!", false, Color(0.12, 0.48, 0.88)],
		["MANUAL 4-SP", "EXPERT CONTROL!\n+3% TOP SPEED\nDOWNSHIFT DRIFT!", true, Color(0.88, 0.22, 0.10)],
	]
	for o in opts:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(236, 200)
		p.add_theme_stylebox_override("panel", _card_style(Game.manual == o[2], o[3]))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 12)
		p.add_child(vb)

		var t := Label.new()
		t.text = o[0]
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_font_size_override("font_size", 13)
		t.add_theme_color_override("font_color", Color(1.0, 0.92, 0.15))
		vb.add_child(t)

		var d := Label.new()
		d.text = o[1]
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.size_flags_vertical = Control.SIZE_EXPAND_FILL
		d.add_theme_font_size_override("font_size", 8)
		vb.add_child(d)

		var b := _btn("START RACE!", o[3], 11)
		b.custom_minimum_size = Vector2(200, 42)
		var is_man: bool = o[2]
		b.pressed.connect(func(): _confirm_trans(is_man))
		vb.add_child(b)
		hbox.add_child(p)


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
	sc.position = Vector2(60, 46)
	sc.size = Vector2(520, 296)
	_container.add_child(sc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)

	_add_cycle_row(vb, "SCANLINES", Game.SCANLINE_NAMES, "scanlines")
	_add_cycle_row(vb, "DIFFICULTY", Game.DIFF_NAMES, "difficulty")
	_add_cycle_row(vb, "STEERING", Game.STEER_NAMES, "steering")
	_add_cycle_row(vb, "VIBRATION", Game.VIB_NAMES, "vibration")
	_add_cycle_row(vb, "3D QUALITY", Game.SCALE_NAMES, "render_scale")
	_add_cycle_row(vb, "SPEED UNITS", ["KM/H", "MPH"], "units")

	# Music & SFX volume toggles
	_add_vol_row(vb, "MUSIC VOLUME", "music_vol")
	_add_vol_row(vb, "SFX VOLUME", "sfx_vol")

	# Tilt calibrate button
	var cal := _btn("CALIBRATE TILT CENTER", Color(0.15, 0.45, 0.35), 9)
	cal.custom_minimum_size = Vector2(0, 28)
	cal.pressed.connect(func(): Game.calibrate_tilt(); Audio.sfx("ui_select"); Haptics.ui_tick())
	vb.add_child(cal)


func _add_cycle_row(parent: VBoxContainer, label: String, names: Array, key: String) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 9)
	hb.add_child(l)
	var cur := int(Game.settings[key]) % names.size()
	var b := _btn(str(names[cur]), Color(0.16, 0.28, 0.62), 9)
	b.custom_minimum_size = Vector2(150, 26)
	b.pressed.connect(func():
		var nxt := (int(Game.settings[key]) + 1) % names.size()
		Game.settings[key] = nxt
		Game.save_settings()
		b.text = str(names[nxt])
		Audio.sfx("ui_move")
		Haptics.ui_tick())
	hb.add_child(b)
	parent.add_child(hb)


func _add_vol_row(parent: VBoxContainer, label: String, key: String) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 9)
	hb.add_child(l)
	var b := _btn("%d%%" % int(round(float(Game.settings[key]) * 100.0)), Color(0.16, 0.28, 0.62), 9)
	b.custom_minimum_size = Vector2(150, 26)
	b.pressed.connect(func():
		var v := float(Game.settings[key]) + 0.2
		if v > 1.05:
			v = 0.0
		Game.settings[key] = snappedf(v, 0.2)
		Game.save_settings()
		b.text = "%d%%" % int(round(float(Game.settings[key]) * 100.0))
		Audio.sfx("ui_move"))
	hb.add_child(b)
	parent.add_child(hb)


# ---------------------------------------------------------------- 7. RECORDS
func _build_records() -> void:
	_make_header("TRACK RECORDS", false)
	var vb := VBoxContainer.new()
	vb.position = Vector2(44, 52)
	vb.size = Vector2(552, 286)
	vb.add_theme_constant_override("separation", 14)
	_container.add_child(vb)

	for i in TrackData.TRACKS.size():
		var td: Dictionary = TrackData.TRACKS[i]
		var bl := Game.best_lap(i)
		var tbl := Game.ranking_table(i, Game.Mode.ARCADE)
		var top_str := "--'--\"--"
		if tbl.size() > 0 and float(tbl[0][1]) > 0.0:
			top_str = "%s  %s" % [str(tbl[0][0]), Game.format_time(float(tbl[0][1]))]
		var lbl := Label.new()
		lbl.text = "%-20s  BEST LAP: %-9s  #1: %s" % [
			td.name,
			Game.format_time(bl) if bl > 0.0 else "--'--\"--",
			top_str,
		]
		lbl.add_theme_font_size_override("font_size", 7)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.2) if i % 2 == 0 else Color.WHITE)
		vb.add_child(lbl)


# ---------------------------------------------------------------- 8. RESULTS & INITIALS
func _build_results() -> void:
	_make_header("RACE RESULTS", false)
	var r := Game.last_result
	var vb := VBoxContainer.new()
	vb.position = Vector2(70, 50)
	vb.size = Vector2(500, 290)
	vb.add_theme_constant_override("separation", 10)
	_container.add_child(vb)

	var head := Label.new()
	head.text = str(r.get("headline", "FINISH!"))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 16)
	head.add_theme_color_override("font_color", Color(1.0, 0.92, 0.15) if r.get("completed", false) else Color(1.0, 0.25, 0.2))
	vb.add_child(head)

	var stats := Label.new()
	var bl := float(r.get("best_lap", 0.0))
	stats.text = "POSITION: P%d / %d\nTOTAL TIME: %s\nBEST LAP: %s" % [
		int(r.get("rank", 1)), int(r.get("total_cars", 20)),
		Game.format_time(float(r.get("race_time", 0.0))),
		Game.format_time(bl) if bl > 0.0 else "--'--\"--",
	]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_font_size_override("font_size", 10)
	vb.add_child(stats)

	# Arcade 3-letter name entry if completed and qualifies!
	if r.get("completed", false) and not _init_saved and Game.qualifies(int(r.track_index), int(r.mode), float(r.race_time)):
		var nl := Label.new()
		nl.text = "NEW HIGH SCORE! ENTER INITIALS:"
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.add_theme_font_size_override("font_size", 8)
		nl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.55))
		vb.add_child(nl)

		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 12)
		vb.add_child(row)
		for s_i in 3:
			var col_box := VBoxContainer.new()
			var up_b := _btn("^", Color(0.2, 0.3, 0.6), 8)
			var ch_l := Label.new()
			ch_l.text = _initials[s_i]
			ch_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ch_l.add_theme_font_size_override("font_size", 14)
			var dn_b := _btn("v", Color(0.2, 0.3, 0.6), 8)
			var si := s_i
			up_b.pressed.connect(func():
				var code: int = str(_initials[si]).unicode_at(0) + 1
				if code > 90: code = 65
				_initials[si] = char(code)
				ch_l.text = _initials[si]
				Audio.sfx("ui_move"))
			dn_b.pressed.connect(func():
				var code: int = str(_initials[si]).unicode_at(0) - 1
				if code < 65: code = 90
				_initials[si] = char(code)
				ch_l.text = _initials[si]
				Audio.sfx("ui_move"))
			col_box.add_child(up_b); col_box.add_child(ch_l); col_box.add_child(dn_b)
			row.add_child(col_box)

		var save_b := _btn("SAVE SCORE", Color(0.15, 0.65, 0.25), 9)
		save_b.pressed.connect(func():
			Game.insert_ranking(int(r.track_index), int(r.mode), "".join(_initials), float(r.race_time))
			_init_saved = true
			Audio.sfx("jingle_record")
			show_screen(Screen.RESULTS))
		vb.add_child(save_b)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 14)
	vb.add_child(btns)

	var again := _btn("RACE AGAIN", Color(0.82, 0.16, 0.14), 10)
	again.custom_minimum_size = Vector2(160, 34)
	again.pressed.connect(func(): Audio.sfx("ui_start"); start_race_requested.emit())
	btns.add_child(again)

	var title_b := _btn("TITLE MENU", Color(0.16, 0.26, 0.56), 10)
	title_b.custom_minimum_size = Vector2(160, 34)
	title_b.pressed.connect(func(): Audio.sfx("ui_select"); show_screen(Screen.TITLE))
	btns.add_child(title_b)


# ---------------------------------------------------------------- inline minimap control
class _TrackMinimapIcon extends Control:
	var pts: PackedVector2Array
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.12, 0.9))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.4, 0.6, 0.9), false, 1.5)
		if pts.size() < 3:
			return
		var poly := PackedVector2Array()
		for p in pts:
			poly.append(Vector2(8, 8) + p * (size - Vector2(16, 16)))
		poly.append(poly[0])
		draw_polyline(poly, Color(1.0, 0.9, 0.15), 2.5)
		draw_circle(poly[0], 3.5, Color(1.0, 0.2, 0.15))
