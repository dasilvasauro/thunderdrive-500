class_name RaceHud
extends Control
## ARIZONA 500 — Authentic Daytona USA arcade racing HUD:
## Curved arc tachometer (0-10 RPM) with sweeping needle, giant outlined gold timer
## and neon green POSITION counter, real metallic GAS & BRAKE racing pedals,
## live rotating steering wheel indicator (TILT primary), rival taunt popup, and pause menu.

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
var dmg_front := 1.0
var dmg_rear := 1.0
var dmg_left := 1.0
var dmg_right := 1.0
var spin_buildup := 0.0
var spinning_out := false
var fuel := 1.0
var show_fuel := false
var show_damage := true
var is_elimination := false
var mode_title := "ENDURANCE 100"
var draft_level := 0.0
var is_drifting := false
var drift_boost := false
var in_pit := false
var pit_progress := 0.0
var pit_hint := false
var pit_urgency := 0 # 0=ok, 1=caution yellow, 2=warning orange, 3=critical red
var pit_reason := ""
var pit_dist_m := 999.0
var pit_in_mouth := false
var pit_marker_visible := false
var pit_marker_pos := Vector2.ZERO
var pit_count := 0
var pit_max := 3
var pit_full := false
var song_title := ""
var song_timer := 0.0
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
var _tex_gas: Texture2D
var _tex_gas_p: Texture2D
var _tex_brk: Texture2D
var _tex_brk_p: Texture2D
var _wheel_tex: Texture2D

var _pause_panel: Control
var _touch_layer: Control
var _gas_rect: TextureRect
var _brk_rect: TextureRect
var _wheel_rect: TextureRect
var _touch_steer_left: Control
var _touch_steer_right: Control
var _touch_shift_up: Control
var _touch_shift_dn: Control
var _active_touches := {} # finger_id -> action string


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portraits_tex = Game.tex("portraits.png", false)
	_tex_gas = Game.tex("pedal_gas.png", false)
	_tex_gas_p = Game.tex("pedal_gas_pressed.png", false)
	_tex_brk = Game.tex("pedal_brake.png", false)
	_tex_brk_p = Game.tex("pedal_brake_pressed.png", false)
	_wheel_tex = Game.tex("wheel_icon.png", false)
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
	# Animate real metallic pedal textures & live steering wheel indicator!
	if _gas_rect:
		var gp := Game.get_throttle() > 0.15
		_gas_rect.texture = _tex_gas_p if gp else _tex_gas
	if _brk_rect:
		var bp := Game.get_brake() > 0.15
		_brk_rect.texture = _tex_brk_p if bp else _tex_brk
	if _wheel_rect:
		_wheel_rect.rotation = lerpf(_wheel_rect.rotation, Game.get_steer() * 0.85, clampf(delta * 14.0, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	var sz := size
	var font: Font = Game.arcade_font if Game.arcade_font else Game.pixel_font
	var pfont: Font = Game.pixel_font
	if font == null:
		return

	# 1. Radial speed lines when going fast (> 210 km/h)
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

	# 2. Top-Left: VOLTA & TEMPO (classic Daytona white boxed lap counter!)
	_draw_outlined(font, Vector2(12, 18), "VOLTA", 11, Color("ffd428"), 3)
	draw_rect(Rect2(12, 22, 54, 24), Color(0.95, 0.96, 0.98, 0.92))
	draw_rect(Rect2(12, 22, 54, 24), Color(0.06, 0.06, 0.1), false, 2.0)
	_draw_outlined(font, Vector2(18, 41), "%d/%d" % [lap, total_laps], 18, Color("101420"), 0)
	_draw_outlined(font, Vector2(12, 59), Game.format_time(race_time), 12, Color.WHITE, 3)
	if best_lap_t > 0.0:
		_draw_outlined(font, Vector2(12, 72), "MELHOR " + Game.format_time(best_lap_t), 9, Color("48ff7c"), 2)

	# 3. Top-Center: Giant Daytona Timer + Curved Arc Tachometer (0..10 RPM!)
	var cx := sz.x * 0.5
	if show_arcade_timer:
		var t_col := Color("ff3020") if (arcade_timer < 10.0 and fmod(_pulse_t, 0.35) < 0.18) else Color("ffd824")
		_draw_centered(font, Vector2(cx, 32), "%02d" % maxi(0, int(ceil(arcade_timer))), 32, t_col, 5)
	elif is_elimination:
		var warn := elim_warning and fmod(_pulse_t, 0.3) < 0.15
		_draw_centered(font, Vector2(cx, 20), "ELIMINAÇÃO", 12, Color("ff3020") if warn else Color("ffd824"), 3)
		_draw_centered(font, Vector2(cx, 36), "PERIGO!" if warn else "SOBREVIVA", 15, Color("ff2828") if warn else Color("48ff7c"), 4)
	else:
		_draw_centered(font, Vector2(cx, 19), mode_title, 12, Color("68e8ff"), 3)
		if show_fuel:
			_draw_centered(font, Vector2(cx, 34), "COMB %d%%" % int(fuel * 100.0), 13, Color("ff4830") if fuel < 0.22 else Color.WHITE, 3)

	# Curved Arc Tachometer (shifted cleanly below timer / COMB readout!)
	var arc_c := Vector2(cx, 146.0)
	var arc_r := 84.0
	var a_start := deg_to_rad(-152.0)
	var a_end := deg_to_rad(-28.0)
	draw_arc(arc_c, arc_r, a_start, a_end, 28, Color(0.05, 0.06, 0.10, 0.72), 8.0)
	var segs := 20
	var rpm_clamped := clampf(rpm, 0.0, 1.0)
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var sa := lerpf(a_start, a_end, t0)
		var ea := lerpf(a_start, a_end, t1) - 0.015
		var col := Color(0.75, 0.85, 0.98)
		if t0 >= 0.78:
			col = Color("ff2a18")
		elif t0 >= 0.56:
			col = Color("ffd418")
		draw_arc(arc_c, arc_r, sa, ea, 2, col, 4.5)
	for n in [0, 5, 6, 7, 8, 9, 10]:
		var ang := lerpf(a_start, a_end, float(n) / 10.0)
		var tp := arc_c + Vector2(cos(ang), sin(ang)) * (arc_r + 12.0)
		_draw_centered(font, tp + Vector2(0, 4), str(n), 8, Color("ffd838") if n >= 7 else Color.WHITE, 2)
	var na := lerpf(a_start, a_end, rpm_clamped)
	var tip := arc_c + Vector2(cos(na), sin(na)) * (arc_r + 2.0)
	var tail := arc_c + Vector2(cos(na), sin(na)) * (arc_r - 22.0)
	draw_line(tail, tip, Color.BLACK, 5.0)
	draw_line(tail, tip, Color("ffe828"), 2.8)

	# Speed & Gear nested inside the lower span of the arc
	var spd_str := Game.speed_text(speed_mps) + " " + Game.speed_unit()
	_draw_centered(font, Vector2(cx - 18.0, 99.0), spd_str, 14, Color.WHITE, 4)
	var gx := cx + 41.0
	draw_rect(Rect2(gx - 11, 84, 22, 20), Color(0.08, 0.1, 0.16, 0.92))
	draw_rect(Rect2(gx - 11, 84, 22, 20), Color("ffd428"), false, 2.0)
	_draw_centered(font, Vector2(gx, 99.5), str(gear), 14, Color("ffe228"), 3)

	if spinning_out:
		var sp_col := Color("ff2820") if fmod(_pulse_t, 0.2) < 0.1 else Color("ffe848")
		_draw_centered(font, Vector2(cx, 114.0), ">> RODANDO! <<", 11, sp_col, 3)
	elif spin_buildup > 0.52:
		var sw_col := Color("ff7818") if fmod(_pulse_t, 0.24) < 0.12 else Color("ffe848")
		_draw_centered(font, Vector2(cx, 114.0), ">> CONTRA-ESTERCE! <<", 10, sw_col, 3)
	elif drift_boost:
		_draw_centered(font, Vector2(cx, 114.0), ">> TURBO DRIFT! <<", 11, Color("ffd824"), 3)
	elif is_drifting:
		_draw_centered(font, Vector2(cx, 114.0), ">> DRIFT! <<", 11, Color("ff8828"), 3)
	elif draft_level > 0.25:
		_draw_centered(font, Vector2(cx, 114.0), ">> VÁCUO! <<", 10, Color("48f0ff"), 3)

	# 4. Top-Right: Giant Daytona neon-green POSIÇÃO counter!
	var px := sz.x - 118.0
	_draw_centered(font, Vector2(px + 54, 15), "POSIÇÃO", 10, Color("ffd828"), 3)
	var pos_col := Color("3cff42") if position_rank <= 5 else (Color("ffe028") if position_rank <= 12 else Color("ff4c24"))
	_draw_outlined(font, Vector2(px + 4, 48), "%02d" % position_rank, 32, pos_col, 5)
	_draw_outlined(font, Vector2(px + 60, 46), "/%d" % total_cars, 18, Color("3cff42") if position_rank <= 5 else Color.WHITE, 4)

	if show_fuel:
		_draw_cond_bar(font, Vector2(px + 10, 58), "COMB", fuel)

	# 5. Minimap (right side, below position/fuel)
	if minimap_pts.size() > 2:
		var mm_y := 86.0 if show_fuel else 74.0
		var mm_rect := Rect2(sz.x - 86.0, mm_y, 74.0, 74.0)
		draw_rect(mm_rect, Color(0.0, 0.0, 0.0, 0.42))
		draw_rect(mm_rect, Color(0.75, 0.85, 0.98, 0.72), false, 1.5)
		var poly := PackedVector2Array()
		for pt in minimap_pts:
			poly.append(mm_rect.position + Vector2(6, 6) + pt * (mm_rect.size - Vector2(12, 12)))
		poly.append(poly[0])
		draw_polyline(poly, Color(0.05, 0.06, 0.08, 0.8), 4.5)
		draw_polyline(poly, Color(0.92, 0.95, 1.0, 0.95), 2.2)
		for dot in car_dots:
			var p: Vector2 = mm_rect.position + Vector2(6, 6) + dot.uv * (mm_rect.size - Vector2(12, 12))
			if dot.kind == 2:
				draw_circle(p, 3.8, Color("ff2020"))
				draw_circle(p, 2.0, Color.WHITE)
			elif dot.kind == 1:
				draw_circle(p, 2.8, Color("ffd818"))
			else:
				draw_circle(p, 1.8, Color("48d4ff"))

	# 5b. Classic Daytona USA Bracketed Top-Down Car Damage Miniature (left side below CAM/II)
	if show_damage:
		_draw_car_condition_widget(font, Rect2(12.0, 100.0, 66.0, 86.0))

	# 6. Pit Stop Progress Bar & Multi-Tier Urgency Alerts!
	if in_pit:
		var bw := 220.0
		var bx := cx - bw * 0.5
		var by := sz.y * 0.78
		draw_rect(Rect2(bx - 6, by - 22, bw + 12, 42), Color(0.05, 0.06, 0.12, 0.9))
		draw_rect(Rect2(bx - 6, by - 22, bw + 12, 42), Color("ffd824"), false, 2.5)
		_draw_centered(font, Vector2(cx, by - 5), "SERVIÇO DE BOX!", 13, Color("ffe228"), 3)
		draw_rect(Rect2(bx, by + 2, bw, 10), Color(0.18, 0.2, 0.26))
		draw_rect(Rect2(bx, by + 2, bw * clampf(pit_progress, 0.0, 1.0), 10), Color("28ff58"))
	elif pit_urgency >= 1 or (pit_full and (pit_in_mouth or pit_dist_m <= 280.0)):
		var eff_urg := 3 if pit_full else pit_urgency
		var freq := 2.8 if eff_urg == 1 else (5.5 if eff_urg == 2 else 10.0)
		var blink_on := fmod(_pulse_t * freq, 1.0) < 0.65
		var urg_col := Color("ffd818") if eff_urg == 1 else (Color("ff6a08") if eff_urg == 2 else (Color("ff2020") if blink_on else Color("ffe868")))
		var bg_col := Color(0.08, 0.07, 0.03, 0.88) if eff_urg == 1 else (Color(0.14, 0.05, 0.02, 0.90) if eff_urg == 2 else Color(0.24, 0.02, 0.02, 0.95))

		if eff_urg == 3 and blink_on:
			var cr := Rect2(px + 6, 72 if show_fuel else 58, 104, 12)
			draw_rect(cr, Color(0.32, 0.02, 0.02, 0.92))
			draw_rect(cr, Color("ff2820"), false, 1.5)
			_draw_centered(font, Vector2(px + 58, cr.position.y + 9), ("BOX %d/%d!" % [pit_count, pit_max]) if pit_full else "BOX CRÍTICO!", 8, Color("ffe848"), 2)

		var alert_range := 340.0 if eff_urg == 1 else (480.0 if eff_urg == 2 else 620.0)
		var center_banner_on := _banner_timer <= 0.0 and (pit_in_mouth or pit_dist_m <= alert_range)

		if pit_marker_visible:
			var mp := Vector2(clampf(pit_marker_pos.x, 90.0, sz.x - 90.0), clampf(pit_marker_pos.y, 44.0, sz.y - 96.0))
			var bob := sin(_pulse_t * freq * TAU) * 4.0
			if not (pit_full and center_banner_on):
				var box_w := 134.0 if pit_full else 84.0
				var box_r := Rect2(mp.x - box_w * 0.5, mp.y - 34 + bob, box_w, 24)
				draw_rect(box_r, bg_col)
				draw_rect(box_r, urg_col, false, 2.5)
				var m_txt := ("BOX CHEIO (%d/%d)!" % [pit_count, pit_max]) if pit_full else ("ENTRE!" if pit_in_mouth else "BOX %dm" % int(round(pit_dist_m)))
				_draw_centered(font, Vector2(mp.x, mp.y - 17 + bob), m_txt, 10 if pit_full else 11, urg_col, 3)
			var tri := PackedVector2Array([
				Vector2(mp.x - 9, mp.y - 9 + bob),
				Vector2(mp.x + 9, mp.y - 9 + bob),
				Vector2(mp.x, mp.y + 4 + bob),
			])
			draw_colored_polygon(tri, Color(0.05, 0.05, 0.08, 0.9))
			var tri_in := PackedVector2Array([
				Vector2(mp.x - 6, mp.y - 8 + bob),
				Vector2(mp.x + 6, mp.y - 8 + bob),
				Vector2(mp.x, mp.y + 1 + bob),
			])
			draw_colored_polygon(tri_in, urg_col)

		if center_banner_on:
			var bw2 := 272.0
			var bx2 := cx - bw2 * 0.5
			var by2 := 120.0
			draw_rect(Rect2(bx2, by2, bw2, 36), bg_col)
			draw_rect(Rect2(bx2, by2, bw2, 36), urg_col if blink_on else urg_col.darkened(0.35), false, 2.5)
			var arrow_shift := fmod(_pulse_t * (5.0 + float(eff_urg) * 3.0), 3.0)
			var arrows := "!!!" if pit_full else ("<<<" if arrow_shift < 1.0 else ("<< " if arrow_shift < 2.0 else " <<"))
			_draw_outlined(font, Vector2(bx2 + 8, by2 + 17), arrows, 13, urg_col, 3)
			var headline := ("BOX CHEIO (%d/%d)!" % [pit_count, pit_max]) if pit_full else ("BOX RECOMENDADO" if eff_urg == 1 else ("ENTRE NO BOX!" if eff_urg == 2 else "BOX URGENTE!"))
			_draw_centered(font, Vector2(cx + 10, by2 + 16), headline, 12, urg_col, 3)
			var d_str := "ENTRE AGORA!" if pit_in_mouth else "%dm" % int(round(pit_dist_m))
			var sub_txt := ("AGUARDE NA PISTA • %s" % d_str) if pit_full else ("%s • BOX %d/%d • %s" % [pit_reason, pit_count, pit_max, d_str])
			_draw_centered(font, Vector2(cx + 10, by2 + 30), sub_txt, 8, Color.WHITE, 2)

	# 6b. Brief Rock Music Track Badge ("♫ ROLLING THUNDER 500") right-aligned below minimap
	if song_timer > 0.0 and song_title != "":
		var s_alpha := clampf(song_timer, 0.0, 1.0)
		var stxt := "♫ " + song_title
		var sw := maxf(136.0, font.get_string_size(stxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 18.0)
		var sy := (86.0 if show_fuel else 74.0) + 80.0
		var sr := Rect2(sz.x - 12.0 - sw, sy, sw, 18.0)
		draw_rect(sr, Color(0.05, 0.06, 0.14, 0.84 * s_alpha))
		draw_rect(sr, Color(1.0, 0.82, 0.18, 0.92 * s_alpha), false, 1.5)
		_draw_centered(font, Vector2(sr.get_center().x, sr.position.y + 12.5), stxt, 8, Color(1.0, 0.94, 0.45, s_alpha), 2)

	# 7. Rival Taunt Popup (placed cleanly beside CONDIÇÃO car miniature!)
	if _rival_timer > 0.0:
		var rx := 84.0 if show_damage else 12.0
		var ry := 100.0
		draw_rect(Rect2(rx, ry, 214, 48), Color(0.06, 0.04, 0.14, 0.92))
		draw_rect(Rect2(rx, ry, 214, 48), Color("ff3020"), false, 2.5)
		if _portraits_tex:
			var src := Rect2(float(_rival_portrait % 6) * 128.0, 0.0, 128.0, 128.0)
			draw_texture_rect_region(_portraits_tex, Rect2(rx + 4, ry + 4, 40, 40), src)
		_draw_outlined(font, Vector2(rx + 50, ry + 18), _rival_name, 12, Color("ffe228"), 3)
		var tfont: Font = Game.condensed_font if Game.condensed_font else pfont
		_draw_outlined(tfont, Vector2(rx + 50, ry + 36), _rival_taunt, 10, Color.WHITE, 2)

	# 8. Center Arcade Banner
	if _banner_timer > 0.0:
		var blink := fmod(_pulse_t, 0.24) < 0.16 or _banner_timer > 0.5
		if blink:
			_draw_centered(font, Vector2(cx, sz.y * 0.42), _banner_text, 26, _banner_color, 5)
			if _banner_sub != "":
				_draw_centered(font, Vector2(cx, sz.y * 0.42 + 24), _banner_sub, 13, Color.WHITE, 3)


func _dmg_col(v: float) -> Color:
	if v > 0.68:
		return Color("28f858")
	if v > 0.38:
		return Color("ffe020")
	if v > 0.18:
		return Color("ff7418")
	return Color("ff2020") if fmod(_pulse_t * 7.5, 1.0) < 0.55 else Color("ff9090")


func _draw_car_condition_widget(font: Font, r: Rect2) -> void:
	draw_rect(r, Color(0.04, 0.06, 0.12, 0.72))

	# Crisp Daytona-style corner L-brackets
	var bc := Color("b8f0ff")
	var bl := 9.0
	var bw := 2.0
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	draw_line(Vector2(x0, y0), Vector2(x0 + bl, y0), bc, bw)
	draw_line(Vector2(x0, y0), Vector2(x0, y0 + bl), bc, bw)
	draw_line(Vector2(x1, y0), Vector2(x1 - bl, y0), bc, bw)
	draw_line(Vector2(x1, y0), Vector2(x1, y0 + bl), bc, bw)
	draw_line(Vector2(x0, y1), Vector2(x0 + bl, y1), bc, bw)
	draw_line(Vector2(x0, y1), Vector2(x0, y1 - bl), bc, bw)
	draw_line(Vector2(x1, y1), Vector2(x1 - bl, y1), bc, bw)
	draw_line(Vector2(x1, y1), Vector2(x1, y1 - bl), bc, bw)

	_draw_centered(font, Vector2(r.get_center().x, y0 + 13.0), "CONDIÇÃO", 8, Color("d8f4ff"), 2)

	# Top-down NASCAR stock car vector silhouette (front UP)
	var cc := Vector2(r.get_center().x, y0 + 50.0)
	var out_c := Color(0.04, 0.04, 0.08, 0.95)
	var tire_c := _dmg_col(tire_health)

	# 4 corner tires
	for tp in [
		Rect2(cc.x - 16.5, cc.y - 19.0, 4.5, 11.0),
		Rect2(cc.x + 12.0, cc.y - 19.0, 4.5, 11.0),
		Rect2(cc.x - 16.5, cc.y + 8.0, 4.5, 11.0),
		Rect2(cc.x + 12.0, cc.y + 8.0, 4.5, 11.0),
	]:
		draw_rect(tp, tire_c)
		draw_rect(tp, out_c, false, 1.0)

	# Front hood / nose polygon
	var p_front := PackedVector2Array([
		Vector2(cc.x - 9.5, cc.y - 25.0),
		Vector2(cc.x + 9.5, cc.y - 25.0),
		Vector2(cc.x + 12.5, cc.y - 17.5),
		Vector2(cc.x + 11.5, cc.y - 8.5),
		Vector2(cc.x - 11.5, cc.y - 8.5),
		Vector2(cc.x - 12.5, cc.y - 17.5),
	])
	draw_colored_polygon(p_front, _dmg_col(dmg_front))
	draw_polyline(p_front + PackedVector2Array([p_front[0]]), out_c, 1.2)

	# Rear trunk / spoiler polygon
	var p_rear := PackedVector2Array([
		Vector2(cc.x - 11.5, cc.y + 9.0),
		Vector2(cc.x + 11.5, cc.y + 9.0),
		Vector2(cc.x + 12.5, cc.y + 19.5),
		Vector2(cc.x + 9.5, cc.y + 25.5),
		Vector2(cc.x - 9.5, cc.y + 25.5),
		Vector2(cc.x - 12.5, cc.y + 19.5),
	])
	draw_colored_polygon(p_rear, _dmg_col(dmg_rear))
	draw_polyline(p_rear + PackedVector2Array([p_rear[0]]), out_c, 1.2)

	# Left fender / door zone
	var p_left := PackedVector2Array([
		Vector2(cc.x - 12.5, cc.y - 14.0),
		Vector2(cc.x - 6.0, cc.y - 8.5),
		Vector2(cc.x - 6.0, cc.y + 9.0),
		Vector2(cc.x - 12.5, cc.y + 14.5),
	])
	draw_colored_polygon(p_left, _dmg_col(dmg_left))
	draw_polyline(p_left + PackedVector2Array([p_left[0]]), out_c, 1.2)

	# Right fender / door zone
	var p_right := PackedVector2Array([
		Vector2(cc.x + 12.5, cc.y - 14.0),
		Vector2(cc.x + 6.0, cc.y - 8.5),
		Vector2(cc.x + 6.0, cc.y + 9.0),
		Vector2(cc.x + 12.5, cc.y + 14.5),
	])
	draw_colored_polygon(p_right, _dmg_col(dmg_right))
	draw_polyline(p_right + PackedVector2Array([p_right[0]]), out_c, 1.2)

	# Center roof + tinted glass
	var p_roof := Rect2(cc.x - 6.0, cc.y - 4.5, 12.0, 9.5)
	draw_rect(p_roof, _dmg_col(body_health))
	draw_rect(p_roof, out_c, false, 1.2)
	draw_rect(Rect2(cc.x - 7.0, cc.y - 8.5, 14.0, 4.0), Color("16263c"))
	draw_rect(Rect2(cc.x - 7.0, cc.y + 5.0, 14.0, 4.0), Color("16263c"))
	draw_line(Vector2(cc.x - 11.0, cc.y + 23.0), Vector2(cc.x + 11.0, cc.y + 23.0), Color.WHITE, 1.4)


func _draw_cond_bar(font: Font, pos: Vector2, label: String, val: float) -> void:
	_draw_outlined(font, pos + Vector2(0, 8), label, 8, Color("e6eeff"), 2)
	var bx := pos.x + 32.0
	draw_rect(Rect2(bx, pos.y + 1, 58, 7), Color(0.08, 0.1, 0.16, 0.85))
	var col := _dmg_col(val)
	draw_rect(Rect2(bx + 1, pos.y + 2, 56.0 * clampf(val, 0.0, 1.0), 5), col)


func _draw_outlined(font: Font, pos: Vector2, text: String, fsize: int, col: Color, outline := 3) -> void:
	if outline > 0:
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, outline, Color(0.04, 0.04, 0.08, 0.96))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _draw_centered(font: Font, pos: Vector2, text: String, fsize: int, col: Color, outline := 3) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	_draw_outlined(font, Vector2(pos.x - w * 0.5, pos.y), text, fsize, col, outline)


# ---------------------------------------------------------------- real metallic pedals & touch controls
func _build_touch_controls() -> void:
	_touch_layer = Control.new()
	_touch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_touch_layer)

	# Physical beveled CAM & PAUSE utility buttons
	var btn_cam := ArcadeStyle.make_button("CAM", Vector2(46, 20), Color("2862d8"), Color("143688"), Color("081844"), 9, false)
	btn_cam.position = Vector2(12, 76)
	btn_cam.pressed.connect(func(): camera_pressed.emit())
	_touch_layer.add_child(btn_cam)

	var btn_pause := ArcadeStyle.make_button("II", Vector2(28, 20), Color("c82828"), Color("841216"), Color("440608"), 9, false)
	btn_pause.position = Vector2(62, 76)
	btn_pause.pressed.connect(func(): pause_pressed.emit())
	_touch_layer.add_child(btn_pause)

	# Realistic metallic GAS pedal (bottom-right)
	_gas_rect = TextureRect.new()
	_gas_rect.texture = _tex_gas
	_gas_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gas_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_gas_rect.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_gas_rect.offset_left = -82; _gas_rect.offset_top = -124; _gas_rect.offset_right = -14; _gas_rect.offset_bottom = -8
	_gas_rect.mouse_filter = Control.MOUSE_FILTER_PASS
	_gas_rect.gui_input.connect(func(ev: InputEvent): _on_pedal_input(ev, "gas"))
	_touch_layer.add_child(_gas_rect)

	# Realistic metallic BRAKE pedal (bottom-left in TILT mode; next to GAS in TOUCH mode)
	_brk_rect = TextureRect.new()
	_brk_rect.texture = _tex_brk
	_brk_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_brk_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_brk_rect.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_brk_rect.offset_left = 14; _brk_rect.offset_top = -100; _brk_rect.offset_right = 110; _brk_rect.offset_bottom = -10
	_brk_rect.mouse_filter = Control.MOUSE_FILTER_PASS
	_brk_rect.gui_input.connect(func(ev: InputEvent): _on_pedal_input(ev, "brake"))
	_touch_layer.add_child(_brk_rect)

	# Live rotating steering wheel indicator at bottom-center (primary TILT mode!)
	_wheel_rect = TextureRect.new()
	_wheel_rect.texture = _wheel_tex
	_wheel_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wheel_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_wheel_rect.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_wheel_rect.offset_left = -22; _wheel_rect.offset_top = -48; _wheel_rect.offset_right = 22; _wheel_rect.offset_bottom = -4
	_wheel_rect.pivot_offset = Vector2(22, 22)
	_wheel_rect.modulate = Color(1, 1, 1, 0.72)
	_wheel_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_layer.add_child(_wheel_rect)

	# Touch steer buttons (only shown when user switches Steering -> TOUCH)
	_touch_steer_left = _make_steer_btn("<", "left")
	_touch_steer_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_touch_steer_left.offset_left = 12; _touch_steer_left.offset_top = -82; _touch_steer_left.offset_right = 76; _touch_steer_left.offset_bottom = -12
	_touch_layer.add_child(_touch_steer_left)

	_touch_steer_right = _make_steer_btn(">", "right")
	_touch_steer_right.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_touch_steer_right.offset_left = 84; _touch_steer_right.offset_top = -82; _touch_steer_right.offset_right = 148; _touch_steer_right.offset_bottom = -12
	_touch_layer.add_child(_touch_steer_right)

	# Manual gear shift paddles (shown when Game.manual == true)
	_touch_shift_up = ArcadeStyle.make_button("G+", Vector2(54, 34), Color("ffaa14"), Color("d86808"), Color("702c00"), 13, false)
	_touch_shift_up.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_touch_shift_up.offset_left = -74; _touch_shift_up.offset_top = -164; _touch_shift_up.offset_right = -20; _touch_shift_up.offset_bottom = -130
	_touch_shift_up.pressed.connect(func(): shift_up_pressed.emit())
	_touch_layer.add_child(_touch_shift_up)

	_touch_shift_dn = ArcadeStyle.make_button("G-", Vector2(54, 34), Color("ff6414"), Color("c83008"), Color("641200"), 13, false)
	_touch_shift_dn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_touch_shift_dn.offset_left = 20; _touch_shift_dn.offset_top = -142; _touch_shift_dn.offset_right = 74; _touch_shift_dn.offset_bottom = -108
	_touch_shift_dn.pressed.connect(func(): shift_down_pressed.emit())
	_touch_layer.add_child(_touch_shift_dn)


func _refresh_touch_visibility() -> void:
	var touch_mode := (int(Game.settings.steering) == 1)
	if _touch_steer_left:
		_touch_steer_left.visible = touch_mode
		_touch_steer_right.visible = touch_mode
	if _wheel_rect:
		_wheel_rect.visible = not touch_mode
	if _brk_rect:
		if touch_mode:
			_brk_rect.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			_brk_rect.offset_left = -172; _brk_rect.offset_top = -96; _brk_rect.offset_right = -90; _brk_rect.offset_bottom = -12
		else:
			_brk_rect.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
			_brk_rect.offset_left = 14; _brk_rect.offset_top = -100; _brk_rect.offset_right = 110; _brk_rect.offset_bottom = -10
	if _touch_shift_up:
		_touch_shift_up.visible = Game.manual
		_touch_shift_dn.visible = Game.manual


func _make_steer_btn(txt: String, tag: String) -> Control:
	var p := ArcadeStyle.make_panel(Vector2(64, 70), Color("3674e8"), Color("1844a8"), Color("0c1e58"), true, false)
	p.modulate = Color(1, 1, 1, 0.78)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var l := ArcadeStyle.make_label(txt, 22, Color.WHITE, Color("9ce8ff"), 4, false)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.add_child(l)
	p.gui_input.connect(func(ev: InputEvent): _on_pedal_input(ev, tag))
	return p


func _input(ev: InputEvent) -> void:
	if _active_touches.is_empty():
		return
	if ev is InputEventScreenTouch:
		var st := ev as InputEventScreenTouch
		if not st.pressed and _active_touches.has(st.index):
			_active_touches.erase(st.index)
			_recompute_touch_axes()
	elif ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _active_touches.has(-1):
			_active_touches.erase(-1)
			_recompute_touch_axes()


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

	var frame := ArcadeStyle.make_panel(Vector2(260, 210), Color("223058"), Color("101836"), Color("080c1c"), true, false)
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.offset_left = -130; frame.offset_top = -105; frame.offset_right = 130; frame.offset_bottom = 105
	_pause_panel.add_child(frame)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -112; box.offset_top = -88; box.offset_right = 112; box.offset_bottom = 88
	box.add_theme_constant_override("separation", 8)
	_pause_panel.add_child(box)

	var title := ArcadeStyle.make_label("PAUSADO", 20, Color.WHITE, Color("ffd824"), 4, true)
	box.add_child(title)

	for pair in [["CONTINUAR", func(): resume_pressed.emit()],
			["CALIBRAR SENSOR", func(): Game.calibrate_tilt(); show_banner("SENSOR CALIBRADO", "", Color.CYAN, 1.0)],
			["REINICIAR CORRIDA", func(): restart_pressed.emit()],
			["SAIR AO MENU", func(): quit_pressed.emit()]]:
		var b := ArcadeStyle.make_button(pair[0], Vector2(224, 30), Color("2c64e8"), Color("123298"), Color("08164c"), 11, true)
		b.pressed.connect(pair[1])
		box.add_child(b)
