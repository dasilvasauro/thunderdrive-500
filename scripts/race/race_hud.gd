class_name RaceHud
extends Control
## 16-bit urgent Daytona-style racing HUD, radial speed lines, minimap,
## rival taunt popup, pit-stop progress bar, touch controls, and pause overlay.

signal shift_up_pressed
signal shift_down_pressed
signal camera_pressed
signal pause_pressed
signal resume_pressed
signal restart_pressed
signal quit_pressed

# Live telemetry updated every frame by RaceScene
var speed_mps := 0.0
var rpm := 0.0
var gear := 1
var position_rank := 1
var total_cars := 20
var lap := 1
var total_laps := 8
var race_time := 0.0
var lap_time := 0.0
var best_lap_t := 0.0
var arcade_timer := 45.0
var show_arcade_timer := true
var tire_health := 1.0
var body_health := 1.0
var fuel := 1.0
var draft_level := 0.0
var in_pit := false
var pit_progress := 0.0
var pit_hint := false
var elim_warning := false

var minimap_pts: PackedVector2Array
var car_dots: Array = [] # [{uv: Vector2, kind: int}] 0=ai, 1=rival, 2=player

# Transient banners
var _banner_text := ""
var _banner_sub := ""
var _banner_color := Color.YELLOW
var _banner_timer := 0.0
var _rival_name := ""
var _rival_taunt := ""
var _rival_portrait := 0
var _rival_timer := 0.0
var _pulse_t := 0.0

var _portraits_tex: Texture2D
var _pause_panel: Control
var _touch_layer: Control
var _touch_steer_left: Control
var _touch_steer_right: Control
var _touch_shift_up: Control
var _touch_shift_dn: Control
var _active_touches := {} # finger_id -> action string


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portraits_tex = Game.tex("portraits.png", false)
	_build_touch_controls()
	_build_pause_panel()
	Game.settings_changed.connect(_refresh_touch_visibility)
	_refresh_touch_visibility()


func show_banner(text: String, sub := "", col := Color(1.0, 0.92, 0.1), dur := 1.8) -> void:
	_banner_text = text
	_banner_sub = sub
	_banner_color = col
	_banner_timer = dur


func show_rival_taunt(rname: String, taunt: String, portrait_idx: int) -> void:
	_rival_name = rname
	_rival_taunt = taunt
	_rival_portrait = portrait_idx
	_rival_timer = 3.0


func set_paused(p: bool) -> void:
	_pause_panel.visible = p
	_touch_layer.visible = not p


func _process(delta: float) -> void:
	_pulse_t += delta
	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
	if _rival_timer > 0.0:
		_rival_timer = maxf(0.0, _rival_timer - delta)
	queue_redraw()


func _draw() -> void:
	var sz := size
	var font := Game.pixel_font
	if font == null:
		return

	# 1. Radial speed lines when going fast (> 220 km/h)
	if bool(Game.settings.speed_fx) and speed_mps > 58.0:
		var intensity := clampf((speed_mps - 58.0) / 36.0, 0.0, 1.0)
		var center := sz * 0.5
		for i in 18:
			var ang := float(i) * (TAU / 18.0) + sin(_pulse_t * 25.0 + float(i) * 1.7) * 0.06
			var inner := lerpf(sz.x * 0.48, sz.x * 0.30, intensity)
			var outer := sz.x * 0.62
			var p0 := center + Vector2(cos(ang), sin(ang)) * inner
			var p1 := center + Vector2(cos(ang), sin(ang)) * outer
			var col := Color(1.0, 0.96, 0.85, intensity * 0.32) if draft_level < 0.25 else Color(0.35, 0.92, 1.0, intensity * 0.45)
			draw_line(p0, p1, col, 1.5)

	# 2. Top-Left: LAP & TIME (classic Daytona layout)
	_draw_text(font, Vector2(12, 18), "LAP", 8, Color(1.0, 0.85, 0.15))
	_draw_text(font, Vector2(12, 34), "%d/%d" % [lap, total_laps], 14, Color.WHITE)
	_draw_text(font, Vector2(12, 48), "TIME " + Game.format_time(race_time), 8, Color(0.95, 0.95, 0.95))
	if best_lap_t > 0.0:
		_draw_text(font, Vector2(12, 60), "BEST " + Game.format_time(best_lap_t), 7, Color(0.4, 1.0, 0.55))

	# 3. Top-Center: TIME LEFT (Arcade) or MODE STATUS + Tachometer Arc
	var cx := sz.x * 0.5
	if show_arcade_timer:
		var t_col := Color(1.0, 0.2, 0.15) if (arcade_timer < 10.0 and fmod(_pulse_t, 0.35) < 0.18) else Color(1.0, 0.92, 0.1)
		_draw_text_centered(font, Vector2(cx, 14), "TIME", 7, Color(1.0, 0.5, 0.1))
		_draw_text_centered(font, Vector2(cx, 35), "%02d" % maxi(0, int(ceil(arcade_timer))), 20, t_col)
	elif Game.mode == Game.Mode.ELIMINATION:
		var warn := elim_warning and fmod(_pulse_t, 0.3) < 0.15
		_draw_text_centered(font, Vector2(cx, 16), "ELIMINATION", 8, Color(1.0, 0.2, 0.2) if warn else Color(1.0, 0.85, 0.15))
		_draw_text_centered(font, Vector2(cx, 30), "DANGER!" if elim_warning else "SURVIVE", 10, Color(1.0, 0.15, 0.15) if elim_warning else Color(0.3, 1.0, 0.5))
	else:
		_draw_text_centered(font, Vector2(cx, 16), "ENDURANCE 100", 8, Color(0.4, 0.9, 1.0))
		_draw_text_centered(font, Vector2(cx, 30), "FUEL %d%%" % int(fuel * 100.0), 9, Color(1.0, 0.3, 0.2) if fuel < 0.2 else Color.WHITE)

	# 16-bit Tachometer Bar + Speed + Gear right below timer
	var bar_w := 148.0
	var bar_x := cx - bar_w * 0.5
	var bar_y := 42.0
	draw_rect(Rect2(bar_x - 2, bar_y - 2, bar_w + 4, 10), Color(0, 0, 0, 0.75))
	var segs := 18
	var lit := int(clampf(rpm, 0.0, 1.0) * float(segs))
	for i in segs:
		var sx := bar_x + float(i) * (bar_w / float(segs))
		var col := Color(0.18, 0.2, 0.25)
		if i < lit:
			if i >= 14:
				col = Color(1.0, 0.15, 0.1)
			elif i >= 10:
				col = Color(1.0, 0.82, 0.08)
			else:
				col = Color(0.15, 0.92, 0.35)
		draw_rect(Rect2(sx + 1, bar_y, (bar_w / float(segs)) - 2, 6), col)

	# Speed & Gear readout
	var spd_str := Game.speed_text(speed_mps) + " " + Game.speed_unit()
	_draw_text_centered(font, Vector2(cx - 18, 64), spd_str, 10, Color(0.95, 0.98, 1.0))
	# Gear badge
	var gx := cx + 52.0
	draw_rect(Rect2(gx - 10, 50, 22, 18), Color(0.1, 0.1, 0.15, 0.85))
	draw_rect(Rect2(gx - 10, 50, 22, 18), Color(1.0, 0.8, 0.1), false, 1.5)
	_draw_text_centered(font, Vector2(gx + 1, 64), str(gear), 12, Color(1.0, 0.9, 0.15))

	if draft_level > 0.25:
		_draw_text_centered(font, Vector2(cx, 78), ">> SLIPSTREAM! <<", 8, Color(0.3, 0.95, 1.0))

	# 4. Top-Right: POSITION box (iconic Daytona giant metallic position plate!)
	var px := sz.x - 98.0
	draw_rect(Rect2(px, 8, 86, 44), Color(0.12, 0.14, 0.22, 0.85))
	draw_rect(Rect2(px, 8, 86, 44), Color(0.92, 0.92, 0.96), false, 2.0)
	_draw_text_centered(font, Vector2(px + 43, 19), "POSITION", 7, Color(1.0, 0.85, 0.2))
	var pos_col := Color(1.0, 0.92, 0.1) if position_rank == 1 else (Color(0.3, 1.0, 0.45) if position_rank <= 3 else Color(1.0, 0.35, 0.15))
	_draw_text_centered(font, Vector2(px + 30, 44), "%02d" % position_rank, 18, pos_col)
	_draw_text(font, Vector2(px + 54, 44), "/%d" % total_cars, 8, Color.WHITE)

	# Condition bars (TIRES & BODY) below Position
	_draw_cond_bar(font, Vector2(px, 58), "TIRE", tire_health)
	_draw_cond_bar(font, Vector2(px, 70), "BODY", body_health)

	# 5. Minimap (right side, below condition)
	if minimap_pts.size() > 2:
		var mm_rect := Rect2(sz.x - 86.0, 88.0, 74.0, 74.0)
		draw_rect(mm_rect, Color(0.0, 0.0, 0.0, 0.45))
		draw_rect(mm_rect, Color(0.5, 0.6, 0.8, 0.6), false, 1.0)
		var poly := PackedVector2Array()
		for pt in minimap_pts:
			poly.append(mm_rect.position + Vector2(6, 6) + pt * (mm_rect.size - Vector2(12, 12)))
		poly.append(poly[0])
		draw_polyline(poly, Color(0.85, 0.88, 0.95, 0.9), 2.5)
		for dot in car_dots:
			var p: Vector2 = mm_rect.position + Vector2(6, 6) + dot.uv * (mm_rect.size - Vector2(12, 12))
			if dot.kind == 2:
				draw_circle(p, 3.5, Color(1.0, 0.15, 0.15))
				draw_circle(p, 2.0, Color.WHITE)
			elif dot.kind == 1:
				draw_circle(p, 2.8, Color(1.0, 0.85, 0.1))
			else:
				draw_circle(p, 1.8, Color(0.35, 0.8, 1.0))

	# 6. Pit Stop Prompt / Progress Bar
	if in_pit:
		var bw := 220.0
		var bx := cx - bw * 0.5
		var by := sz.y * 0.79
		draw_rect(Rect2(bx - 6, by - 22, bw + 12, 42), Color(0.05, 0.06, 0.12, 0.88))
		draw_rect(Rect2(bx - 6, by - 22, bw + 12, 42), Color(1.0, 0.85, 0.1), false, 2.0)
		_draw_text_centered(font, Vector2(cx, by - 6), "PIT CREW SERVICE!", 9, Color(1.0, 0.92, 0.1))
		draw_rect(Rect2(bx, by + 2, bw, 10), Color(0.2, 0.2, 0.25))
		draw_rect(Rect2(bx, by + 2, bw * clampf(pit_progress, 0.0, 1.0), 10), Color(0.15, 1.0, 0.35))
	elif pit_hint and fmod(_pulse_t, 0.5) < 0.3:
		_draw_text_centered(font, Vector2(cx, sz.y * 0.27), "<< PIT LANE OPEN (LEFT) <<", 9, Color(1.0, 0.85, 0.1))

	# 7. Rival Taunt Popup (OutRun-style bust + dialogue on left, below CAM/II buttons)
	if _rival_timer > 0.0:
		var rx := 12.0
		var ry := 94.0
		draw_rect(Rect2(rx, ry, 210, 48), Color(0.08, 0.04, 0.14, 0.9))
		draw_rect(Rect2(rx, ry, 210, 48), Color(1.0, 0.25, 0.25), false, 2.0)
		if _portraits_tex:
			var src := Rect2(float(_rival_portrait % 6) * 128.0, 0.0, 128.0, 128.0)
			draw_texture_rect_region(_portraits_tex, Rect2(rx + 4, ry + 4, 40, 40), src)
		_draw_text(font, Vector2(rx + 50, ry + 16), _rival_name, 8, Color(1.0, 0.9, 0.1))
		_draw_text(font, Vector2(rx + 50, ry + 32), _rival_taunt, 6, Color.WHITE)

	# 8. Center Arcade Banner (ROLLING START / GO! / TIME EXTENDED / FINAL LAP / ELIMINATED)
	if _banner_timer > 0.0:
		var blink := fmod(_pulse_t, 0.24) < 0.16 or _banner_timer > 0.5
		if blink:
			_draw_text_centered(font, Vector2(cx, sz.y * 0.38), _banner_text, 18, _banner_color)
			if _banner_sub != "":
				_draw_text_centered(font, Vector2(cx, sz.y * 0.38 + 20), _banner_sub, 9, Color.WHITE)


func _draw_cond_bar(font: Font, pos: Vector2, label: String, val: float) -> void:
	_draw_text(font, pos + Vector2(0, 8), label, 6, Color(0.85, 0.88, 0.95))
	var bx := pos.x + 32.0
	draw_rect(Rect2(bx, pos.y + 1, 54, 7), Color(0.1, 0.1, 0.15, 0.8))
	var col := Color(0.2, 0.95, 0.35) if val > 0.55 else (Color(1.0, 0.8, 0.1) if val > 0.28 else Color(1.0, 0.2, 0.15))
	draw_rect(Rect2(bx + 1, pos.y + 2, 52.0 * clampf(val, 0.0, 1.0), 5), col)


func _draw_text(font: Font, pos: Vector2, text: String, fsize: int, col: Color) -> void:
	draw_string(font, pos + Vector2(2, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0, 0, 0, 0.85))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _draw_text_centered(font: Font, pos: Vector2, text: String, fsize: int, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	_draw_text(font, Vector2(pos.x - w * 0.5, pos.y), text, fsize, col)


# ---------------------------------------------------------------- touch controls & pause
func _build_touch_controls() -> void:
	_touch_layer = Control.new()
	_touch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_touch_layer)

	# Small top utility buttons (CAM & PAUSE)
	var btn_cam := _make_btn("CAM", Rect2(12, 68, 42, 18), Color(0.15, 0.25, 0.45, 0.75))
	btn_cam.pressed.connect(func(): camera_pressed.emit())
	_touch_layer.add_child(btn_cam)

	var btn_pause := _make_btn("II", Rect2(58, 68, 28, 18), Color(0.35, 0.15, 0.2, 0.75))
	btn_pause.pressed.connect(func(): pause_pressed.emit())
	_touch_layer.add_child(btn_pause)

	# Pedals (bottom right = GAS, bottom left/right-inner = BRAKE)
	var gas := _make_pedal("GAS", Color(0.1, 0.75, 0.25, 0.42), "gas")
	gas.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gas.offset_left = -82; gas.offset_top = -104; gas.offset_right = -12; gas.offset_bottom = -14
	_touch_layer.add_child(gas)

	var brk := _make_pedal("BRK", Color(0.85, 0.15, 0.15, 0.42), "brake")
	brk.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	brk.offset_left = -152; brk.offset_top = -78; brk.offset_right = -90; brk.offset_bottom = -14
	_touch_layer.add_child(brk)

	# Touch steer buttons (shown when steering == TOUCH)
	_touch_steer_left = _make_pedal("<", Color(0.2, 0.45, 0.9, 0.42), "left")
	_touch_steer_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_touch_steer_left.offset_left = 12; _touch_steer_left.offset_top = -84; _touch_steer_left.offset_right = 76; _touch_steer_left.offset_bottom = -14
	_touch_layer.add_child(_touch_steer_left)

	_touch_steer_right = _make_pedal(">", Color(0.2, 0.45, 0.9, 0.42), "right")
	_touch_steer_right.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_touch_steer_right.offset_left = 84; _touch_steer_right.offset_top = -84; _touch_steer_right.offset_right = 148; _touch_steer_right.offset_bottom = -14
	_touch_layer.add_child(_touch_steer_right)

	# Manual gear shift paddles (shown when Game.manual == true)
	_touch_shift_up = _make_btn("G+", Rect2(0, 0, 48, 36), Color(0.95, 0.65, 0.05, 0.55))
	_touch_shift_up.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_touch_shift_up.offset_left = -64; _touch_shift_up.offset_top = -152; _touch_shift_up.offset_right = -12; _touch_shift_up.offset_bottom = -112
	_touch_shift_up.pressed.connect(func(): shift_up_pressed.emit())
	_touch_layer.add_child(_touch_shift_up)

	_touch_shift_dn = _make_btn("G-", Rect2(0, 0, 48, 36), Color(0.95, 0.35, 0.05, 0.55))
	_touch_shift_dn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_touch_shift_dn.offset_left = 12; _touch_shift_dn.offset_top = -152; _touch_shift_dn.offset_right = 64; _touch_shift_dn.offset_bottom = -112
	_touch_shift_dn.pressed.connect(func(): shift_down_pressed.emit())
	_touch_layer.add_child(_touch_shift_dn)


func _refresh_touch_visibility() -> void:
	var show_steer := (int(Game.settings.steering) == 1) or not Game.has_tilt()
	if _touch_steer_left:
		_touch_steer_left.visible = show_steer
		_touch_steer_right.visible = show_steer
	if _touch_shift_up:
		_touch_shift_up.visible = Game.manual
		_touch_shift_dn.visible = Game.manual


func _make_btn(txt: String, r: Rect2, bg: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.position = r.position
	b.size = r.size
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(1, 1, 1, 0.7)
	sb.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	return b


func _make_pedal(txt: String, bg: Color, tag: String) -> Control:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(1, 1, 1, 0.75)
	sb.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var lbl := Label.new()
	lbl.text = txt
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(lbl)
	p.gui_input.connect(func(ev: InputEvent): _on_pedal_input(ev, tag))
	return p


func _on_pedal_input(ev: InputEvent, tag: String) -> void:
	if ev is InputEventScreenTouch:
		var st := ev as InputEventScreenTouch
		if st.pressed:
			_active_touches[st.index] = tag
		else:
			_active_touches.erase(st.index)
		_recompute_touch_axes()
	elif ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_active_touches[-1] = tag
			else:
				_active_touches.erase(-1)
			_recompute_touch_axes()


func _recompute_touch_axes() -> void:
	var gas := 0.0
	var brk := 0.0
	var st := 0.0
	for k in _active_touches:
		match _active_touches[k]:
			"gas": gas = 1.0
			"brake": brk = 1.0
			"left": st -= 1.0
			"right": st += 1.0
	Game.touch_throttle = gas
	Game.touch_brake = brk
	Game.touch_steer = clampf(st, -1.0, 1.0)


func _build_pause_panel() -> void:
	_pause_panel = ColorRect.new()
	_pause_panel.color = Color(0, 0, 0, 0.72)
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_panel.visible = false
	add_child(_pause_panel)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -110; box.offset_top = -70; box.offset_right = 110; box.offset_bottom = 70
	box.add_theme_constant_override("separation", 10)
	_pause_panel.add_child(box)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.1))
	box.add_child(title)

	for pair in [["RESUME", func(): resume_pressed.emit()],
			["CALIBRATE TILT", func(): Game.calibrate_tilt(); show_banner("TILT CENTERED", "", Color.CYAN, 1.0)],
			["RESTART RACE", func(): restart_pressed.emit()],
			["QUIT TO MENU", func(): quit_pressed.emit()]]:
		var b := _make_btn(pair[0], Rect2(0, 0, 220, 24), Color(0.16, 0.22, 0.42, 0.95))
		b.custom_minimum_size = Vector2(220, 26)
		b.pressed.connect(pair[1])
		box.add_child(b)
