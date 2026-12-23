class_name RaceScene
extends Node3D
## Complete race scene: rolling start, 3 game modes (Arcade, Endurance 100, Elimination),
## 16-32 cars with guaranteed unique liveries, 6 aggressive OutRun-style named rivals,
## pit lane service, car-to-car collisions, dynamic speed-FOV camera, and HUD.

signal race_finished(result: Dictionary)
signal restart_requested
signal quit_requested
signal demo_coin_inserted
signal demo_finished

var demo_mode := false
var demo_track_index := -1
var rules: Dictionary = {}

var track: TrackData.BakedTrack
var builder: TrackBuilder
var hud: RaceHud
var cam: Camera3D
var cars: Array[CarController] = []
var player: CarController

var _crowd_snd: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()

# Race state
var total_laps := 8
var race_time := 0.0
var lap_start_time := 0.0
var best_lap_time := 0.0
var arcade_timer := 48.0
var _next_cp_idx := 0
var _rolling_t := 3.6
var _rolling_stage := 0
var _started := false
var _ended := false
var _end_delay := 0.0
var _paused := false
var _last_rank := 1
var _elim_next_lap := 2
var _cam_shake := 0.0
var _cam_mode := 0
var _cam_fwd_smooth := Vector3.FORWARD
var _cam_up_smooth := Vector3.UP
var _cam_pos_smooth := Vector3.ZERO
var _cam_look_smooth := Vector3.ZERO
var _sparks: Array = [] # [{mi, mat, vel, life, max_life, ground_y, thick}]
var _impact_flashes: Array = [] # [{sp, mat, life, max_life, base_px}]
var _pair_hit_cd := {} # "i_j" -> float
var _debris: Array = [] # [{node, vel, rot_vel, life, max_life, ground_y, bounced}]
var _fireballs: Array = [] # [{mi, mat, vel, life, max_life, start_s, end_s, kind}]
var _shockwaves: Array = [] # [{mi, mat, life, max_life}]
var _exp_lights: Array = [] # [{light, base_energy, life, max_life, peak_col, mid_col, end_col, rise_spd}]
var _exp_decals: Array = [] # [{mi, mat, life, max_life, kind, base_a}]
var _exp_sub_blasts: Array = [] # [{delay, pos, fwd, speed, gy, is_human}]
var _exp_flash_rect: ColorRect = null
var _exp_flash_alpha := 0.0
var _exp_core_tex: ImageTexture
var _exp_fire_tex: ImageTexture
var _exp_smoke_tex: ImageTexture
var _wreck_pos := Vector3.ZERO
var _wreck_fwd := Vector3.FORWARD
var _spark_mesh: ArrayMesh
var _flare_tex: Texture2D
var _scrape_spark_cd := 0.0
var _minimap_pts: PackedVector2Array
var _sunrays_mat: ShaderMaterial
const MAX_PIT_CARS := 3

var _pit_alert_lap := -1
var _pit_urgency := 0
var _pit_slots: Array = [null, null, null]
var _ai_pit_entry_cd := 0.0
var _pit_reject_cd := 0.0
var _song_title := ""
var _song_timer := 0.0

# Demo / Attract Mode director state
var _demo_t := 0.0
var _demo_cam_idx := 0
var _demo_cam_t := 0.0
var _demo_anchor := Vector3.ZERO
var _demo_focus: CarController = null
var _demo_overlay: Control = null
var _demo_cam_lbl: Label = null
var _demo_cta_btn: Control = null
var _demo_pulse := 0.0


func get_pit_count() -> int:
	var cnt := 0
	for sl in _pit_slots:
		if sl != null and is_instance_valid(sl) and not (sl as CarController).destroyed:
			cnt += 1
	return cnt


func is_pit_full() -> bool:
	return get_pit_count() >= MAX_PIT_CARS


func request_pit_slot(car: CarController) -> int:
	if car == null:
		return -1
	for i in MAX_PIT_CARS:
		if _pit_slots[i] == car:
			return i
	var is_human := car.is_player and not car.is_cpu_demo
	if (not is_human) and _ai_pit_entry_cd > 0.0:
		return -1
	var order: Array = [1, 0, 2] if is_human else [0, 2, 1]
	for idx in order:
		var occ = _pit_slots[idx]
		if occ == null or not is_instance_valid(occ) or (occ as CarController).destroyed:
			_pit_slots[idx] = car
			if not is_human:
				_ai_pit_entry_cd = 1.6
			return idx
	return -1


func release_pit_slot(car: CarController) -> void:
	for i in MAX_PIT_CARS:
		if _pit_slots[i] == car:
			_pit_slots[i] = null


func notify_pit_full_reject() -> void:
	if _pit_reject_cd <= 0.0:
		_pit_reject_cd = 1.8
		Audio.sfx("ui_tick", 0.0, 0.72)
		Haptics.crash(0.35)
		if hud:
			hud.show_banner("BOX CHEIO (%d/%d)!" % [MAX_PIT_CARS, MAX_PIT_CARS], "SIGA NA PISTA!", Color(1.0, 0.22, 0.16), 1.4)


func _ready() -> void:
	var active_track_idx := demo_track_index if (demo_mode and demo_track_index >= 0) else Game.track_index
	_rng.seed = int(Time.get_ticks_msec()) ^ (active_track_idx * 7919)
	_flare_tex = Game.tex("flare.png")
	_init_explosion_textures()
	_spark_mesh = _build_spark_mesh()
	_cam_mode = int(Game.settings.camera)

	var flash_layer := CanvasLayer.new()
	flash_layer.layer = 6
	add_child(flash_layer)
	_exp_flash_rect = ColorRect.new()
	_exp_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exp_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exp_flash_rect.color = Color(1.0, 0.88, 0.58, 0.0)
	flash_layer.add_child(_exp_flash_rect)

	# 1. Bake track & build 3D world
	track = TrackData.bake(active_track_idx, 4.0)
	var player_liv := CarsData.livery_from_array(CarsData.PLAYER_LIVERIES[Game.car_index][Game.livery_choice])

	builder = TrackBuilder.new()
	builder.build(track, player_liv.c1)
	add_child(builder)

	# 2. Configure active rules (or pure CPU demo!)
	if demo_mode:
		rules = {
			"style": 0,
			"laps": 99,
			"grid_size": 20,
			"damage_enabled": false,
			"destruction_enabled": false,
			"pit_enabled": false,
			"fuel_enabled": false,
			"timer_enabled": false,
			"elimination": false,
		}
		_started = true
		_rolling_t = 0.0
	else:
		rules = Game.get_active_rules(track.def)

	var grid_size := int(rules.grid_size)
	total_laps = int(rules.laps)
	arcade_timer = float(track.def.start_time) * CarsData.DIFF_TIME[Game.difficulty()] if bool(rules.timer_enabled) else 999.0
	_song_title = str(track.def.get("song_title", ""))
	_song_timer = 4.5 if (not demo_mode and _song_title != "") else 0.0

	# 3. Spawn unique-livery spread-out grid
	_spawn_grid(grid_size, player_liv)

	# 4. Camera (tight zero-lag Daytona USA framing!)
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.25
	cam.far = 1600.0
	add_child(cam)
	cam.make_current()
	_cam_fwd_smooth = -player.global_transform.basis.z
	_cam_up_smooth = player.global_transform.basis.y
	_cam_pos_smooth = player.global_position - _cam_fwd_smooth * 3.7 + _cam_up_smooth * 2.08
	_cam_look_smooth = player.global_position + _cam_fwd_smooth * 16.0 + _cam_up_smooth * 0.88

	# 4b. Volumetric sunrays overlay (strictly BELOW HUD!)
	var ray_layer := CanvasLayer.new()
	ray_layer.layer = 5
	add_child(ray_layer)
	var ray_rect := ColorRect.new()
	ray_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ray_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sunrays_mat = ShaderMaterial.new()
	_sunrays_mat.shader = load("res://shaders/sunrays.gdshader")
	_sunrays_mat.set_shader_parameter("intensity", 0.0)
	_sunrays_mat.set_shader_parameter("ray_col", Color("ffbe78") if track.def.theme == "twilight" else (Color("ffe0a2") if track.def.theme == "canyon" else Color("fff2c4")))
	ray_rect.material = _sunrays_mat
	ray_layer.add_child(ray_rect)

	# 5. HUD overlay (hidden during Demo mode)
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)
	hud = RaceHud.new()
	_minimap_pts = track.minimap_points(96)
	hud.minimap_pts = _minimap_pts
	hud.total_laps = total_laps
	hud.total_cars = grid_size
	hud.show_arcade_timer = bool(rules.timer_enabled)
	hud.show_fuel = bool(rules.fuel_enabled)
	hud.show_damage = bool(rules.damage_enabled)
	hud.is_elimination = bool(rules.elimination)
	hud.song_title = _song_title
	hud.song_timer = _song_timer
	if Game.mode == Game.Mode.ARCADE:
		hud.mode_title = "ARCADE • FASE %d/%d" % [Game.track_index + 1, TrackData.TRACKS.size()]
	elif Game.mode == Game.Mode.ENDURANCE:
		hud.mode_title = "ENDURANCE 100"
	elif Game.mode == Game.Mode.CUSTOM:
		hud.mode_title = "PERSONALIZADO"
	else:
		hud.mode_title = "CORRIDA LIVRE"
	hud.shift_up_pressed.connect(func(): player.try_shift(1))
	hud.shift_down_pressed.connect(func(): player.try_shift(-1))
	hud.camera_pressed.connect(_cycle_camera)
	hud.pause_pressed.connect(func(): _set_paused(not _paused))
	hud.resume_pressed.connect(func(): _set_paused(false))
	hud.restart_pressed.connect(func(): _cleanup(); restart_requested.emit())
	hud.quit_pressed.connect(func(): _cleanup(); quit_requested.emit())
	canvas.add_child(hud)
	if demo_mode:
		hud.visible = false
		_build_demo_overlay()
		_pick_demo_camera(0)

	# 6. Ambient stadium crowd + Rock race music
	_crowd_snd = Audio.make_loop(self, "crowd_loop")
	if _crowd_snd and _crowd_snd.stream:
		_crowd_snd.volume_db = Audio.sfx_db() - (22.0 if demo_mode else 16.0)
		_crowd_snd.play()
	Audio.play_music(track.def.music, 0.5)
	if not demo_mode:
		Audio.voice("vo_rolling")
		hud.show_banner("LARGADA LANÇADA!", track.def.name, Color(1.0, 0.92, 0.1), 1.4)
	_last_rank = cars.size()


func _spawn_grid(grid_size: int, player_liv: Dictionary) -> void:
	var used_keys := {}
	var used_nums := {}
	if not demo_mode:
		CarsData.register(player_liv, used_keys, used_nums)
	for rv in CarsData.RIVALS:
		var rliv := CarsData.livery_from_array(rv.liv)
		CarsData.register(rliv, used_keys, used_nums)

	var player_slot := -1 if demo_mode else mini(grid_size - 2, maxi(3, int(grid_size * 0.72)))
	var rival_slots := {}
	var rival_fracs := [0.05, 0.19, 0.35, 0.50, 0.66, 0.82]
	for ri in mini(CarsData.RIVALS.size(), rival_fracs.size()):
		var sl := clampi(int(round(float(rival_fracs[ri]) * float(grid_size - 1))), 0, grid_size - 1)
		if sl == player_slot:
			sl = mini(grid_size - 1, sl + 1)
		while rival_slots.has(sl) and sl < grid_size - 1:
			sl += 1
		if not rival_slots.has(sl) and sl != player_slot:
			rival_slots[sl] = ri

	var lead_s := 180.0 if demo_mode else -60.0
	var base_hw := float(track.sample(lead_s).width)
	var lanes: Array = [-7.6, 0.0, 7.6] if base_hw >= 13.5 else [-5.8, 5.8]
	var name_idx := 0
	for slot in grid_size:
		var row := slot / lanes.size()
		var col := slot % lanes.size()
		var start_s := lead_s - float(row) * 24.0 - float(col) * 6.5 + _rng.randf_range(-5.0, 5.0)
		var start_lat := float(lanes[col])
		var gfrac := float(slot) / float(maxi(1, grid_size - 1))

		var car := CarController.new()
		car.pit_manager = self
		if demo_mode:
			car.is_cpu_demo = true
		if slot == player_slot:
			car.setup(track, Game.car_index, player_liv, true, "PILOTO", {}, gfrac, rules)
			player = car
		elif rival_slots.has(slot):
			var rv: Dictionary = CarsData.RIVALS[rival_slots[slot]]
			var rliv := CarsData.livery_from_array(rv.liv, true)
			car.setup(track, int(rv.car), rliv, false, rv.name, rv, gfrac, rules)
		else:
			var ai_model := _rng.randi_range(0, CarsData.CARS.size() - 1)
			var ai_liv := CarsData.generate_unique_livery(_rng, used_keys, used_nums)
			var dname: String = CarsData.DRIVER_NAMES[name_idx % CarsData.DRIVER_NAMES.size()]
			name_idx += 1
			car.setup(track, ai_model, ai_liv, false, dname, {}, gfrac, rules)

		add_child(car)
		var init_spd := (66.0 + _rng.randf_range(-4.0, 6.0)) if demo_mode else 42.0
		car.place_on_grid(start_s, start_lat, init_spd)
		if demo_mode:
			car.rolling_start = false
			car.gear = 3
		cars.append(car)

	if demo_mode:
		player = cars[0]
		_demo_focus = cars[mini(2, cars.size() - 1)]


func _build_demo_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)

	_demo_overlay = Control.new()
	_demo_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_demo_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_demo_overlay)

	# Full-screen invisible tap catcher to insert credit and exit demo immediately
	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tap.pressed.connect(_on_demo_tap)
	_demo_overlay.add_child(tap)

	# Top-left live broadcast badge
	var badge := ArcadeStyle.make_panel(Vector2(256, 42),
		Color("d82424"), Color("8e1014"), Color("480608"), true, false, Color("ffd428"))
	badge.position = Vector2(14, 12)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demo_overlay.add_child(badge)

	var title := ArcadeStyle.make_label("MODO DEMO  •  " + str(track.def.id).to_upper(), 11, Color.WHITE, Color("ffe248"), 3, true, HORIZONTAL_ALIGNMENT_LEFT)
	title.position = Vector2(24, 16)
	title.size = Vector2(236, 18)
	_demo_overlay.add_child(title)

	_demo_cam_lbl = ArcadeStyle.make_label("CÂMERA: TRANSMISSÃO", 8, Color("ffd868"), Color("ff8c18"), 2, false, HORIZONTAL_ALIGNMENT_LEFT)
	_demo_cam_lbl.position = Vector2(24, 33)
	_demo_cam_lbl.size = Vector2(236, 16)
	_demo_overlay.add_child(_demo_cam_lbl)

	# Top-right credits chip
	var cr_bg := ArcadeStyle.make_panel(Vector2(118, 28),
		Color("1a2444"), Color("0e1428"), Color("060812"), true, false, Color("ffd428"))
	cr_bg.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cr_bg.offset_left = -132; cr_bg.offset_top = 14; cr_bg.offset_right = -14; cr_bg.offset_bottom = 42
	cr_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demo_overlay.add_child(cr_bg)

	var cr_lbl := ArcadeStyle.make_label("CRÉDITOS: %d" % Game.credits, 10, Color("ffe868"), Color("ff9218"), 2, false)
	cr_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cr_lbl.offset_left = -132; cr_lbl.offset_top = 14; cr_lbl.offset_right = -14; cr_lbl.offset_bottom = 42
	_demo_overlay.add_child(cr_lbl)

	# Pulsing centered Insert Coin CTA at bottom
	_demo_cta_btn = ArcadeStyle.make_button("TOQUE PARA INSERIR CRÉDITOS", Vector2(360, 40),
		Color("ffb420"), Color("e05e0a"), Color("6c1802"), 13, true, true, Color("ffe868"),
		Color.WHITE, Color("fff088"))
	_demo_cta_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_demo_cta_btn.offset_left = -180; _demo_cta_btn.offset_top = -54; _demo_cta_btn.offset_right = 180; _demo_cta_btn.offset_bottom = -14
	_demo_cta_btn.pivot_offset = Vector2(180, 20)
	_demo_cta_btn.pressed.connect(_on_demo_tap)
	_demo_overlay.add_child(_demo_cta_btn)


func _on_demo_tap() -> void:
	if not demo_mode:
		return
	Game.insert_credit()
	Audio.sfx("coin_in", 0.0)
	Audio.voice("vo_coin")
	Haptics.pulse(35, 0.85, 2)
	_cleanup()
	demo_coin_inserted.emit()


func _cycle_camera() -> void:
	if demo_mode:
		return
	_cam_mode = (_cam_mode + 1) % 4
	Game.settings.camera = _cam_mode
	var names := ["PERSEGUIÇÃO", "DISTANTE", "CÂMERA CAPÔ", "PARA-CHOQUE"]
	hud.show_banner(names[_cam_mode], "", Color.CYAN, 0.8)


func _set_paused(p: bool) -> void:
	if demo_mode:
		return
	_paused = p
	hud.set_paused(p)
	if p:
		Haptics.stop_all()


func _cleanup() -> void:
	Haptics.stop_all()
	if player:
		player.stop_audio()
	if _crowd_snd:
		_crowd_snd.stop()


func _process(delta: float) -> void:
	if demo_mode:
		_demo_pulse += delta
		_demo_t += delta
		_demo_cam_t += delta
		if _demo_cta_btn:
			var s_mul := 1.0 + sin(_demo_pulse * 5.2) * 0.035
			_demo_cta_btn.scale = Vector2(s_mul, s_mul)
		if Input.is_action_just_pressed("menu_accept"):
			_on_demo_tap()
			return
		if _demo_t >= 22.0:
			_cleanup()
			demo_finished.emit()
			return
		if _demo_cam_t >= 4.5:
			_demo_cam_t = 0.0
			_pick_demo_camera((_demo_cam_idx + 1) % 4)
	else:
		if Input.is_action_just_pressed("pause") and not _ended:
			_set_paused(not _paused)
		if Input.is_action_just_pressed("view") and not _paused:
			_cycle_camera()
		if _paused:
			return

	var dt := minf(delta, 0.05)

	if _ai_pit_entry_cd > 0.0:
		_ai_pit_entry_cd = maxf(0.0, _ai_pit_entry_cd - dt)
	if _pit_reject_cd > 0.0:
		_pit_reject_cd = maxf(0.0, _pit_reject_cd - dt)
	if _song_timer > 0.0:
		_song_timer = maxf(0.0, _song_timer - dt)
	for psi in MAX_PIT_CARS:
		var occ = _pit_slots[psi]
		if occ != null and (not is_instance_valid(occ) or not (occ as CarController).in_pit or (occ as CarController).destroyed):
			_pit_slots[psi] = null

	# 1. Rolling start countdown (3 - 2 - 1 - BANDEIRA VERDE!)
	if not _started and not demo_mode:
		_rolling_t -= dt
		if _rolling_t <= 2.6 and _rolling_stage == 0:
			_rolling_stage = 1
			builder.set_start_lights(1)
			Audio.sfx("beep_count", 0.0, 0.95)
			Audio.voice("vo_get_ready")
			Haptics.countdown_beep()
			hud.show_banner("3", "PREPARE-SE!", Color(1.0, 0.2, 0.15), 0.85)
		elif _rolling_t <= 1.7 and _rolling_stage == 1:
			_rolling_stage = 2
			builder.set_start_lights(2)
			Audio.sfx("beep_count", 0.0, 1.0)
			Haptics.countdown_beep()
			hud.show_banner("2", "", Color(1.0, 0.55, 0.1), 0.85)
		elif _rolling_t <= 0.8 and _rolling_stage == 2:
			_rolling_stage = 3
			builder.set_start_lights(3)
			Audio.sfx("beep_count", 0.0, 1.05)
			Haptics.countdown_beep()
			hud.show_banner("1", "", Color(1.0, 0.9, 0.1), 0.78)
		elif _rolling_t <= 0.0:
			_started = true
			builder.set_start_lights(4)
			Audio.sfx("beep_go", 1.0)
			Audio.voice("vo_go")
			Haptics.green_flag()
			hud.show_banner("VAI! VAI! VAI!", "BANDEIRA VERDE!", Color(0.2, 1.0, 0.3), 1.4)
			for c in cars:
				c.rolling_start = false

	# 2. Step all cars
	for c in cars:
		c.step_physics(dt, cars, player)

	# 3. Decay pair hit cooldowns & resolve elastic car-to-car arcade collisions
	var dead_keys := []
	for pk in _pair_hit_cd:
		_pair_hit_cd[pk] = float(_pair_hit_cd[pk]) - dt
		if float(_pair_hit_cd[pk]) <= 0.0:
			dead_keys.append(pk)
	for pk in dead_keys:
		_pair_hit_cd.erase(pk)

	if _started:
		_resolve_car_collisions()

	# 3b. Check car destruction trigger for ALL cars (player & AI!)
	if (not demo_mode) and bool(rules.get("destruction_enabled", false)):
		for c in cars:
			if (not c.destroyed) and c.body_health <= 0.001:
				if c.is_player and _ended:
					continue
				_trigger_car_destruction(c)

	# 4. Race timer, laps, checkpoints & mode rules
	if not demo_mode:
		if _started and not _ended:
			race_time += dt
			_update_race_progress(dt)
		elif _ended:
			_end_delay -= dt
			if _end_delay <= 0.0:
				_finish_to_results()

	# 6. Wall-scrape sparks, explosion debris/fireballs, camera, scenery & HUD
	if (not demo_mode) and player and (not player.destroyed) and player.scraping_wall and player.speed > 18.0 and _scrape_spark_cd <= 0.0:
		_scrape_spark_cd = 0.035
		var side_sign := signf(player.lat)
		var pb := player.global_transform.basis
		var sp_pos := player.global_position + pb.x * (side_sign * 1.05) + pb.y * 0.42
		var b_vel := (-pb.z) * player.speed
		_spawn_sparks(sp_pos, _rng.randi_range(2, 4), b_vel, -pb.x * side_sign, 0.45, player.global_position.y + 0.08)
	elif _scrape_spark_cd > 0.0:
		_scrape_spark_cd -= dt

	_update_sparks(dt)
	_update_explosion_fx(dt)
	_update_camera(dt)
	if not demo_mode:
		_update_hud()
	builder.update_scenery(dt, cam.global_position, _ended and not player.destroyed, _pit_urgency, is_pit_full())


func _resolve_car_collisions() -> void:
	var n := cars.size()
	for i in n:
		var a := cars[i]
		if a.eliminated or a.in_pit or a.destroyed:
			continue
		for j in range(i + 1, n):
			var b := cars[j]
			if b.eliminated or b.in_pit or b.destroyed:
				continue
			var ds := b.s - a.s
			if ds < -track.length * 0.5:
				ds += track.length
			elif ds > track.length * 0.5:
				ds -= track.length
			if absf(ds) < 4.55:
				var dlat := b.lat - a.lat
				if absf(dlat) < 2.15:
					var sep_sign := 1.0 if dlat >= 0.0 else -1.0
					if absf(dlat) < 0.05:
						sep_sign = -1.0 if a.lat > b.lat else 1.0
					var ma := float(a.spec.mass)
					var mb := float(b.spec.mass)
					var inv_sum := 1.0 / (ma + mb)

					# Full 1.04x mass-weighted lateral separation so cars never glue together!
					var push_lat := (2.18 - absf(dlat)) * 1.04 * sep_sign
					a.lat -= push_lat * (mb * inv_sum)
					b.lat += push_lat * (ma * inv_sum)

					# Elastic lateral rebound impulse + subtle yaw nudge
					var a_lvel := sin(a.heading) * a.speed + a.lat_bump_vel
					var b_lvel := sin(b.heading) * b.speed + b.lat_bump_vel
					var closing_lat := maxf(0.0, (a_lvel - b_lvel) * sep_sign)
					var sep_imp := clampf(closing_lat * 0.65 + 4.5, 4.5, 13.0)
					a.lat_bump_vel -= sep_sign * sep_imp * (mb * inv_sum)
					b.lat_bump_vel += sep_sign * sep_imp * (ma * inv_sum)
					a.heading = clampf(a.heading - sep_sign * 0.055, -0.82, 0.82)
					b.heading = clampf(b.heading + sep_sign * 0.055, -0.82, 0.82)

					# Rear-end forward shunt (car behind slows, car ahead gets pushed!)
					var dv := b.speed - a.speed
					if absf(ds) > 2.25:
						var rel_v := (a.speed - b.speed) * (1.0 if ds > 0.0 else -1.0)
						if rel_v > 0.0:
							var shunt := clampf(rel_v * 0.55, 2.5, 16.0)
							if ds > 0.0: # b is ahead of a
								a.speed = maxf(0.0, a.speed - shunt * (mb * inv_sum))
								b.speed = b.speed + shunt * (ma * inv_sum) * 0.65
							else: # a is ahead of b
								b.speed = maxf(0.0, b.speed - shunt * (ma * inv_sum))
								a.speed = a.speed + shunt * (mb * inv_sum) * 0.65

					var pair_key := "%d_%d" % [i, j]
					if _pair_hit_cd.has(pair_key):
						continue
					_pair_hit_cd[pair_key] = 0.22

					var impact := clampf((absf(dv) + closing_lat * 1.4 + absf(push_lat) * 3.0) / 20.0, 0.15, 1.0)
					if not demo_mode:
						var zone_a := "right" if b.lat >= a.lat else "left"
						var zone_b := "left" if b.lat >= a.lat else "right"
						if absf(ds) > 2.4:
							zone_a = "front" if ds > 0.0 else "rear"
							zone_b = "rear" if ds > 0.0 else "front"
						a.apply_zone_damage(zone_a, impact * (0.015 if a.is_player else 0.022))
						b.apply_zone_damage(zone_b, impact * (0.015 if b.is_player else 0.022))

					if (not demo_mode) and (a.is_player or b.is_player):
						var other := b if a.is_player else a
						_cam_shake = maxf(_cam_shake, impact * 0.60)
						Audio.sfx("crash_heavy" if impact > 0.62 else "crash_light", -2.0, randf_range(0.9, 1.15))
						Haptics.bump(impact)
						var c_pos := (a.global_position + b.global_position) * 0.5 + Vector3(0, 0.62, 0)
						var b_vel := (-player.global_transform.basis.z) * player.speed
						var nrm := (a.global_position - b.global_position)
						nrm.y = 0.0
						nrm = nrm.normalized() if nrm.length_squared() > 0.001 else Vector3.UP
						var gy := (a.global_position.y + b.global_position.y) * 0.5 + 0.08
						_spawn_sparks(c_pos, int(lerpf(14.0, 28.0, impact)), b_vel, nrm, impact, gy)
						if other.is_rival and other._taunt_cd <= 0.0:
							other._taunt_cd = 10.0
							var taunts: Array = other.rival_data.taunts
							hud.show_rival_taunt(other.rival_data.name, taunts[_rng.randi_range(0, taunts.size() - 1)], int(other.rival_data.portrait))


func _init_explosion_textures() -> void:
	# 1. Blinding white-yellow starburst core texture
	var c_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var d := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var ray := 0.85 + 0.15 * absf(cos(ang * 4.0))
			var core := exp(-((d / 0.28) * (d / 0.28)))
			var halo := exp(-((d / 0.62) * (d / 0.62))) * 0.72 * ray
			var a := clampf((core + halo) * (1.0 - smoothstep(0.75, 1.0, d)), 0.0, 1.0)
			var col := Color(1.0, 0.99, 0.86).lerp(Color(1.0, 0.64, 0.16), clampf(d * 1.15, 0.0, 1.0))
			c_img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	_exp_core_tex = ImageTexture.create_from_image(c_img)

	# 2. Puffy billowing organic fire cloud texture (overlapping rounded puffs — no star/petal lobes!)
	var f_rng := RandomNumberGenerator.new()
	f_rng.seed = 91827
	var f_puffs: Array[Vector4] = [] # (cx, cy, radius, heat_boost)
	f_puffs.append(Vector4(0.0, 0.0, 0.56, 1.0))
	for pi in 12:
		var pa := float(pi) / 12.0 * TAU + f_rng.randf_range(-0.28, 0.28)
		var pr := f_rng.randf_range(0.18, 0.42)
		var rad := f_rng.randf_range(0.30, 0.44)
		f_puffs.append(Vector4(cos(pa) * pr, sin(pa) * pr, rad, f_rng.randf_range(0.55, 0.92)))
	var f_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var d_edge := sqrt(dx * dx + dy * dy)
			var density := 0.0
			var heat := 0.0
			for p in f_puffs:
				var px := dx - p.x
				var py := dy - p.y
				var pd := sqrt(px * px + py * py) / p.z
				if pd < 1.0:
					var w := (1.0 - pd * pd)
					w = w * w
					density += w * 0.72
					heat = maxf(heat, w * p.w)
			# Soft edge clip so nothing hits the texture border
			var border := 1.0 - smoothstep(0.58, 0.98, d_edge)
			density *= border
			var a := clampf(smoothstep(0.04, 0.62, density), 0.0, 1.0) * (1.0 - smoothstep(0.68, 1.0, d_edge))
			var h_val := clampf(heat * 1.18 - d_edge * 0.42, 0.0, 1.0)
			var c: Color
			if h_val > 0.62:
				c = Color(1.0, 0.68, 0.14).lerp(Color(1.0, 0.98, 0.78), (h_val - 0.62) / 0.38)
			elif h_val > 0.25:
				c = Color(0.95, 0.26, 0.04).lerp(Color(1.0, 0.68, 0.14), (h_val - 0.25) / 0.37)
			else:
				c = Color(0.82, 0.14, 0.02).lerp(Color(0.95, 0.26, 0.04), h_val / 0.25)
			c.a = a
			f_img.set_pixel(x, y, c)
	_exp_fire_tex = ImageTexture.create_from_image(f_img)

	# 3. Lumpy billowing charcoal/dark-gray smoke plume texture (overlapping rounded puffs)
	var s_rng := RandomNumberGenerator.new()
	s_rng.seed = 44713
	var s_puffs: Array[Vector4] = []
	s_puffs.append(Vector4(0.0, 0.02, 0.56, 0.85))
	for pi in 11:
		var pa := float(pi) / 11.0 * TAU + s_rng.randf_range(-0.30, 0.30)
		var pr := s_rng.randf_range(0.16, 0.42)
		var rad := s_rng.randf_range(0.32, 0.46)
		s_puffs.append(Vector4(cos(pa) * pr, sin(pa) * pr, rad, s_rng.randf_range(0.45, 1.0)))
	var s_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var d_edge := sqrt(dx * dx + dy * dy)
			var density := 0.0
			var ridge := 0.0
			for p in s_puffs:
				var px := dx - p.x
				var py := dy - p.y
				var pd := sqrt(px * px + py * py) / p.z
				if pd < 1.0:
					var w := (1.0 - pd * pd)
					density += w * w * 0.72
					ridge = maxf(ridge, w * p.w)
			var border := 1.0 - smoothstep(0.56, 0.98, d_edge)
			density *= border
			var a := clampf(smoothstep(0.04, 0.65, density) * 0.84, 0.0, 0.84) * (1.0 - smoothstep(0.65, 1.0, d_edge))
			var top_lit := clampf(0.55 - dy * 0.38, 0.22, 0.95)
			var g := lerpf(0.10, 0.30, ridge * top_lit)
			s_img.set_pixel(x, y, Color(g * 1.08, g * 0.96, g * 0.90, a))
	_exp_smoke_tex = ImageTexture.create_from_image(s_img)


func _make_puff_tex(inner: Color, mid: Color, outer: Color) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var d := sqrt(dx * dx + dy * dy)
			var c: Color
			if d < 0.35:
				c = inner.lerp(mid, d / 0.35)
			elif d < 0.78:
				c = mid.lerp(outer, (d - 0.35) / 0.43)
			else:
				c = outer
				c.a = lerpf(outer.a, 0.0, clampf((d - 0.78) / 0.22, 0.0, 1.0))
			if d > 1.0:
				c.a = 0.0
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _spawn_explosion_burst(exp_pos: Vector3, exp_fwd: Vector3, spd: float, gy: float, scale_mul := 1.0, is_primary := true) -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)

	# Dynamic OmniLight3D illuminating surrounding asphalt, walls, cars & mountains!
	var main_light := OmniLight3D.new()
	main_light.position = exp_pos + Vector3(0.0, 3.2 * scale_mul, 0.0)
	main_light.light_color = Color(1.0, 0.90, 0.56)
	main_light.light_energy = 16.0 * scale_mul
	main_light.omni_range = 68.0 * scale_mul
	main_light.omni_attenuation = 1.15
	main_light.shadow_enabled = false
	add_child(main_light)
	_exp_lights.append({
		"light": main_light,
		"base_energy": 16.0 * scale_mul,
		"life": 1.75 if is_primary else 0.95,
		"max_life": 1.75 if is_primary else 0.95,
		"peak_col": Color(1.0, 0.95, 0.68),
		"mid_col": Color(1.0, 0.48, 0.08),
		"end_col": Color(0.82, 0.14, 0.02),
		"rise_spd": 3.2,
	})

	if is_primary:
		# Fast intense ground-flash bounce light
		var g_light := OmniLight3D.new()
		g_light.position = exp_pos + Vector3(0.0, 1.0, 0.0)
		g_light.light_color = Color(1.0, 0.96, 0.78)
		g_light.light_energy = 12.0
		g_light.omni_range = 38.0
		g_light.omni_attenuation = 1.3
		g_light.shadow_enabled = false
		add_child(g_light)
		_exp_lights.append({
			"light": g_light,
			"base_energy": 12.0,
			"life": 0.48,
			"max_life": 0.48,
			"peak_col": Color(1.0, 0.98, 0.85),
			"mid_col": Color(1.0, 0.65, 0.18),
			"end_col": Color(0.95, 0.28, 0.04),
			"rise_spd": 0.4,
		})

		# Ground blast decals: soft feathered charred scorch + additive golden-orange light pool
		var scorch_mi := MeshInstance3D.new()
		var sc_qm := QuadMesh.new(); sc_qm.size = Vector2(18.0, 18.0)
		scorch_mi.mesh = sc_qm
		var sc_mat := StandardMaterial3D.new()
		sc_mat.albedo_texture = _make_puff_tex(Color(0.04, 0.03, 0.02, 0.76), Color(0.06, 0.04, 0.03, 0.34), Color(0.08, 0.05, 0.03, 0.0))
		sc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sc_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.86)
		scorch_mi.material_override = sc_mat
		scorch_mi.position = Vector3(exp_pos.x, gy + 0.04, exp_pos.z)
		scorch_mi.rotation.x = -PI * 0.5
		add_child(scorch_mi)
		_exp_decals.append({"mi": scorch_mi, "mat": sc_mat, "life": 4.6, "max_life": 4.6, "kind": 0, "base_a": 0.86})

		var pool_mi := MeshInstance3D.new()
		var pl_qm := QuadMesh.new(); pl_qm.size = Vector2(28.0, 28.0)
		pool_mi.mesh = pl_qm
		var pl_mat := StandardMaterial3D.new()
		pl_mat.albedo_texture = _exp_core_tex
		pl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pl_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		pl_mat.albedo_color = Color(1.0, 0.62, 0.14, 0.84)
		pool_mi.material_override = pl_mat
		pool_mi.position = Vector3(exp_pos.x, gy + 0.06, exp_pos.z)
		pool_mi.rotation.x = -PI * 0.5
		add_child(pool_mi)
		_exp_decals.append({"mi": pool_mi, "mat": pl_mat, "life": 1.15, "max_life": 1.15, "kind": 1, "base_a": 0.84})

	# Layer A: Blinding additive core flashes (kind = 2)
	var core_n := 3 if is_primary else 1
	for _k in core_n:
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _exp_core_tex
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(1.0, 0.96, 0.78, 0.98)
		mi.material_override = mat
		mi.position = exp_pos + Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.9, 2.2) * scale_mul, _rng.randf_range(-0.6, 0.6))
		add_child(mi)
		var life := _rng.randf_range(0.28, 0.44)
		_fireballs.append({
			"mi": mi, "mat": mat,
			"vel": exp_fwd * (spd * 0.06) + Vector3(0.0, _rng.randf_range(1.5, 4.0), 0.0),
			"life": life, "max_life": life,
			"start_s": _rng.randf_range(4.6, 6.8) * scale_mul,
			"end_s": _rng.randf_range(15.0, 20.0) * scale_mul,
			"kind": 2,
		})

	# Layer B: Dense volumetric turbulent fireballs overlapping into one roaring plume (kind = 0)
	var fire_n := 20 if is_primary else 8
	for k in fire_n:
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _exp_fire_tex
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.96, 0.88, 0.98)
		mi.material_override = mat
		var ang := (TAU / float(fire_n)) * float(k) + _rng.randf_range(-0.22, 0.22)
		var out_spd := _rng.randf_range(0.7, 3.6) * scale_mul
		var up_spd := _rng.randf_range(4.2, 12.2) * scale_mul
		mi.position = exp_pos + Vector3(cos(ang) * 0.75, _rng.randf_range(0.6, 2.0), sin(ang) * 0.75) * scale_mul
		add_child(mi)
		var life := _rng.randf_range(0.95, 1.75) if is_primary else _rng.randf_range(0.65, 1.15)
		_fireballs.append({
			"mi": mi, "mat": mat,
			"vel": exp_fwd * (spd * 0.08) + Vector3(cos(ang) * out_spd, up_spd, sin(ang) * out_spd),
			"life": life, "max_life": life,
			"start_s": _rng.randf_range(4.8, 6.8) * scale_mul,
			"end_s": _rng.randf_range(10.2, 14.2) * scale_mul,
			"kind": 0,
		})

	# Layer C: Bright additive surging inner flame tongues (kind = 3)
	var tongue_n := 10 if is_primary else 4
	for k in tongue_n:
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _exp_fire_tex
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(1.0, 0.88, 0.42, 0.92)
		mi.material_override = mat
		var ang := (TAU / float(tongue_n)) * float(k) + _rng.randf_range(-0.28, 0.28)
		var out_spd := _rng.randf_range(0.8, 3.8) * scale_mul
		var up_spd := _rng.randf_range(8.5, 19.0) * scale_mul
		mi.position = exp_pos + Vector3(cos(ang) * 0.65, _rng.randf_range(0.8, 2.0), sin(ang) * 0.65) * scale_mul
		add_child(mi)
		var life := _rng.randf_range(0.55, 1.10)
		_fireballs.append({
			"mi": mi, "mat": mat,
			"vel": exp_fwd * (spd * 0.06) + Vector3(cos(ang) * out_spd, up_spd, sin(ang) * out_spd),
			"life": life, "max_life": life,
			"start_s": _rng.randf_range(2.6, 4.0) * scale_mul,
			"end_s": _rng.randf_range(6.4, 10.2) * scale_mul,
			"kind": 3,
		})

	# Layer D: Towering billowing dark smoke plumes (kind = 1)
	var smoke_n := 22 if is_primary else 6
	for k in smoke_n:
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _exp_smoke_tex
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 1.0, 1.0, 0.88)
		mi.material_override = mat
		var ang := (TAU / float(smoke_n)) * float(k) + _rng.randf_range(-0.25, 0.25)
		var out_spd := _rng.randf_range(2.0, 8.2) * scale_mul
		mi.position = exp_pos + Vector3(cos(ang) * 1.15, _rng.randf_range(1.4, 3.2), sin(ang) * 1.15) * scale_mul
		add_child(mi)
		var life := _rng.randf_range(2.2, 3.8)
		_fireballs.append({
			"mi": mi, "mat": mat,
			"vel": exp_fwd * (spd * 0.07) + Vector3(cos(ang) * out_spd, _rng.randf_range(8.0, 19.5) * scale_mul, sin(ang) * out_spd),
			"life": life, "max_life": life,
			"start_s": _rng.randf_range(4.2, 6.2) * scale_mul,
			"end_s": _rng.randf_range(11.5, 17.5) * scale_mul,
			"kind": 1,
		})

	# Sparks geyser
	_spawn_sparks(exp_pos + Vector3(0, 0.8, 0), 75 if is_primary else 25, exp_fwd * (spd * 0.24), Vector3.UP, 1.0, gy)


func _trigger_car_destruction(car: CarController) -> void:
	release_pit_slot(car)
	car.destroyed = true
	car.eliminated = true
	car.body_health = 0.0
	car.dmg_front = 0.0
	car.dmg_rear = 0.0
	car.dmg_left = 0.0
	car.dmg_right = 0.0
	car.stop_audio()
	if car.visual:
		car.visual.visible = false
	var exp_pos := car.global_position
	var exp_fwd := -car.global_transform.basis.z
	var gy := exp_pos.y + 0.08
	var is_human := car.is_player and not car.is_cpu_demo
	var dist := 0.0 if is_human else (player.global_position.distance_to(exp_pos) if player else 999.0)
	var flash_a := 0.46 if (is_human or dist < 25.0) else clampf(lerpf(0.46, 0.0, (dist - 25.0) / 165.0), 0.0, 0.46)
	_exp_flash_alpha = maxf(_exp_flash_alpha, flash_a)

	if is_human:
		_wreck_pos = exp_pos
		_wreck_fwd = exp_fwd
		Audio.sfx("firework_boom", 2.0, 0.52)
		Audio.sfx("crash_heavy", 1.5, 0.68)
		Audio.sfx("backfire", 0.0, 0.60)
		Audio.sfx("eliminated", -1.0, 0.85)
		Haptics.crash(1.0)
		_cam_shake = 2.6
	else:
		var attn := clampf(1.0 - dist / 240.0, 0.0, 1.0)
		if attn > 0.08:
			var db_off := lerpf(-18.0, 0.0, attn)
			Audio.sfx("firework_boom", db_off, 0.60)
			Audio.sfx("crash_heavy", db_off - 2.0, 0.72)
			_cam_shake = maxf(_cam_shake, attn * 1.35)
			if attn > 0.45:
				Haptics.crash(attn * 0.60)

	# 1. Main voluminous multi-layer lit explosion burst
	_spawn_explosion_burst(exp_pos, exp_fwd, car.speed, gy, 1.0, true)

	# 2. Queue 2 secondary staggered sub-explosions!
	for sub_d in [0.18, 0.36]:
		var off := Vector3(_rng.randf_range(-2.5, 2.5), _rng.randf_range(0.4, 1.8), _rng.randf_range(-2.5, 2.5))
		_exp_sub_blasts.append({
			"delay": float(sub_d),
			"pos": exp_pos + off,
			"fwd": exp_fwd,
			"speed": car.speed * 0.5,
			"gy": gy,
			"is_human": is_human,
		})

	# 3. Three expanding shockwave rings (2 horizontal + 1 tilted ring expanding up to 24m!)
	for k in 3:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.84
		tm.outer_radius = 1.0
		tm.rings = 24
		tm.ring_segments = 6
		ring.mesh = tm
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rmat.albedo_color = Color(1.0, 0.58, 0.14, 0.92) if k == 0 else (Color(1.0, 0.90, 0.42, 0.86) if k == 1 else Color(1.0, 0.72, 0.25, 0.78))
		ring.material_override = rmat
		ring.position = exp_pos + Vector3(0, 0.3 + float(k) * 0.85, 0)
		if k == 2:
			ring.rotation = Vector3(deg_to_rad(38.0), _rng.randf_range(0.0, TAU), deg_to_rad(22.0))
		add_child(ring)
		var rlife := 0.68 + float(k) * 0.26
		_shockwaves.append({"mi": ring, "mat": rmat, "life": rlife, "max_life": rlife, "end_sc": 24.0 if k == 2 else 20.0})

	# 4. Eighteen flying tumbling 3D car parts (first 6 major parts burn & trail smoke!)
	var c1: Color = car.livery.c1
	var c2: Color = car.livery.c2
	var c3: Color = car.livery.c3
	var metal := Color(0.18, 0.20, 0.24)
	var tire_tex := Game.tex("car_tire.png", true)

	var part_specs := [
		["box", Vector3(1.55, 0.16, 1.45), c1, Vector3(0, 0.95, -1.2)],      # hood
		["box", Vector3(1.38, 0.14, 1.50), c2, Vector3(0, 1.38, 0.1)],       # roof
		["box", Vector3(1.88, 0.28, 0.14), c2, Vector3(0, 1.05, 2.2)],       # NASCAR spoiler
		["box", Vector3(0.16, 0.62, 1.45), c1, Vector3(-0.98, 0.66, 0.0)],   # left door
		["box", Vector3(0.16, 0.62, 1.45), c1, Vector3(0.98, 0.66, 0.0)],    # right door
		["box", Vector3(0.82, 0.62, 0.92), Color("ff6418"), Vector3(0, 0.68, -1.0)], # glowing engine block
		["box", Vector3(1.82, 0.36, 0.44), c3, Vector3(0, 0.48, -2.2)],      # front bumper
		["box", Vector3(1.82, 0.38, 0.40), c3, Vector3(0, 0.50, 2.2)],       # rear bumper
		["wheel", Vector3(0.38, 0.72, 0.72), metal, Vector3(-1.05, 0.40, -1.35)],
		["wheel", Vector3(0.38, 0.72, 0.72), metal, Vector3(1.05, 0.40, -1.35)],
		["wheel", Vector3(0.38, 0.72, 0.72), metal, Vector3(-1.05, 0.40, 1.35)],
		["wheel", Vector3(0.38, 0.72, 0.72), metal, Vector3(1.05, 0.40, 1.35)],
	]
	for _s in 6:
		var sc: Color = [c1, c2, c3, metal][_rng.randi_range(0, 3)]
		part_specs.append(["box", Vector3(_rng.randf_range(0.40, 0.85), 0.14, _rng.randf_range(0.48, 0.98)), sc,
			Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(0.5, 1.2), _rng.randf_range(-1.6, 1.6))])

	var cb := car.global_transform.basis
	var p_i := 0
	for ps in part_specs:
		var pmi := MeshInstance3D.new()
		var pmat := StandardMaterial3D.new()
		pmat.roughness = 0.42
		pmat.metallic = 0.35
		if ps[0] == "wheel":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.38
			cm.bottom_radius = 0.38
			cm.height = 0.36
			cm.radial_segments = 12
			pmi.mesh = cm
			pmat.albedo_texture = tire_tex
			pmat.albedo_color = Color(0.95, 0.95, 0.95)
		else:
			var bm := BoxMesh.new()
			bm.size = ps[1]
			pmi.mesh = bm
			pmat.albedo_color = ps[2]
			if ps[2] == Color("ff6418"):
				pmat.emission_enabled = true
				pmat.emission = Color("ff4808")
				pmat.emission_energy_multiplier = 2.8
		pmi.material_override = pmat
		pmi.position = exp_pos + cb * (ps[3] as Vector3)
		pmi.rotation = Vector3(_rng.randf_range(0, TAU), _rng.randf_range(0, TAU), _rng.randf_range(0, TAU))
		add_child(pmi)
		var ang := (TAU / float(part_specs.size())) * float(p_i) + _rng.randf_range(-0.18, 0.18)
		var is_burning := (p_i < 6)
		p_i += 1
		var rad_spd := _rng.randf_range(9.5, 19.5)
		var up_spd := _rng.randf_range(11.0, 22.0)
		var pvel := exp_fwd * (car.speed * _rng.randf_range(0.18, 0.42)) + Vector3(cos(ang) * rad_spd, up_spd, sin(ang) * rad_spd)
		var rvel := Vector3(_rng.randf_range(-12.0, 12.0), _rng.randf_range(-12.0, 12.0), _rng.randf_range(-12.0, 12.0))
		_debris.append({
			"node": pmi,
			"vel": pvel,
			"rot_vel": rvel,
			"life": _rng.randf_range(3.2, 4.5),
			"max_life": 4.5,
			"ground_y": gy + 0.18,
			"bounced": false,
			"burning": is_burning,
			"trail_cd": 0.0,
		})

	if is_human:
		_trigger_end(false, "CARRO DESTRUÍDO!")
		_end_delay = 4.2
	elif hud:
		hud.show_banner("EXPLOSÃO NA PISTA!", car.driver_name + " DESTRUÍDO!", Color(1.0, 0.36, 0.10), 2.2)


func _update_explosion_fx(dt: float) -> void:
	# 1. Screen illumination flash decay
	if _exp_flash_alpha > 0.0:
		_exp_flash_alpha = maxf(0.0, _exp_flash_alpha - dt * (1.25 + _exp_flash_alpha * 3.5))
	if _exp_flash_rect:
		_exp_flash_rect.color.a = _exp_flash_alpha

	# 2. Secondary staggered sub-explosions
	var sbi := 0
	while sbi < _exp_sub_blasts.size():
		var sb: Dictionary = _exp_sub_blasts[sbi]
		sb.delay = float(sb.delay) - dt
		if float(sb.delay) <= 0.0:
			_spawn_explosion_burst(sb.pos, sb.fwd, float(sb.speed), float(sb.gy), 0.72, false)
			if bool(sb.is_human):
				Audio.sfx("firework_boom", -2.0, _rng.randf_range(0.68, 0.85))
				_cam_shake = maxf(_cam_shake, 1.35)
			_exp_sub_blasts.remove_at(sbi)
			continue
		sbi += 1

	# 3. Dynamic OmniLight3D flicker, color cool-down & rise
	var li := 0
	while li < _exp_lights.size():
		var ld: Dictionary = _exp_lights[li]
		ld.life = float(ld.life) - dt
		if float(ld.life) <= 0.0:
			(ld.light as Node).queue_free()
			_exp_lights.remove_at(li)
			continue
		var lt := clampf(1.0 - float(ld.life) / float(ld.max_life), 0.0, 1.0)
		var lnode: OmniLight3D = ld.light
		lnode.position.y += float(ld.rise_spd) * dt
		var flicker := 0.84 + 0.24 * sin(lt * 46.0) * cos(lt * 29.0)
		var env_curve := (1.0 - smoothstep(0.18, 1.0, lt))
		lnode.light_energy = float(ld.base_energy) * env_curve * flicker
		var pcol: Color = ld.peak_col
		var mcol: Color = ld.mid_col
		var ecol: Color = ld.end_col
		lnode.light_color = pcol.lerp(mcol, clampf(lt * 2.1, 0.0, 1.0)) if lt < 0.48 else mcol.lerp(ecol, (lt - 0.48) / 0.52)
		li += 1

	# 4. Ground scorch & radiant light-pool decals
	var dci := 0
	while dci < _exp_decals.size():
		var dc: Dictionary = _exp_decals[dci]
		dc.life = float(dc.life) - dt
		if float(dc.life) <= 0.0:
			(dc.mi as Node).queue_free()
			_exp_decals.remove_at(dci)
			continue
		var dct := clampf(1.0 - float(dc.life) / float(dc.max_life), 0.0, 1.0)
		var dmat: StandardMaterial3D = dc.mat
		if int(dc.kind) == 1:
			dmat.albedo_color.a = float(dc.base_a) * (1.0 - smoothstep(0.12, 1.0, dct))
		else:
			dmat.albedo_color.a = float(dc.base_a) * (1.0 - smoothstep(0.55, 1.0, dct))
		dci += 1

	# 5. Multi-layer volumetric fireballs, core flashes, inner flame tongues & dark smoke plumes
	var fi := 0
	while fi < _fireballs.size():
		var f: Dictionary = _fireballs[fi]
		f.life -= dt
		if f.life <= 0.0:
			(f.mi as Node).queue_free()
			_fireballs.remove_at(fi)
			continue
		var t := clampf(1.0 - float(f.life) / float(f.max_life), 0.0, 1.0)
		var kind := int(f.kind)
		var vel: Vector3 = f.vel
		vel *= maxf(0.0, 1.0 - (2.2 if kind == 0 else (1.5 if kind == 1 else 2.6)) * dt)
		if kind == 1:
			vel.y += 3.2 * dt
		f.vel = vel
		var mi: MeshInstance3D = f.mi
		mi.position += vel * dt
		var sc := lerpf(float(f.start_s), float(f.end_s), ease(t, 0.42))
		mi.scale = Vector3.ONE * sc
		var mat: StandardMaterial3D = f.mat
		if kind == 0:
			var col := Color(1.0, 0.96, 0.78).lerp(Color(0.95, 0.28, 0.04), clampf(t * 1.25, 0.0, 1.0))
			var fade := 1.0 - smoothstep(0.46, 1.0, t)
			mat.albedo_color = Color(col.r, col.g, col.b, fade * 0.96)
		elif kind == 2:
			var fade_c := 1.0 - smoothstep(0.15, 1.0, t)
			mat.albedo_color = Color(1.0, 0.95, 0.74, fade_c * 0.98)
		elif kind == 3:
			var col3 := Color(1.0, 0.92, 0.48).lerp(Color(1.0, 0.34, 0.04), clampf(t * 1.4, 0.0, 1.0))
			var fade3 := 1.0 - smoothstep(0.28, 1.0, t)
			mat.albedo_color = Color(col3.r, col3.g, col3.b, fade3 * 0.92)
		else:
			mat.albedo_color.a = (1.0 - smoothstep(0.28, 1.0, t)) * 0.86
		fi += 1

	# 6. Expanding shockwave rings
	var si := 0
	while si < _shockwaves.size():
		var sw: Dictionary = _shockwaves[si]
		sw.life -= dt
		if sw.life <= 0.0:
			(sw.mi as Node).queue_free()
			_shockwaves.remove_at(si)
			continue
		var t := clampf(1.0 - float(sw.life) / float(sw.max_life), 0.0, 1.0)
		var mi: MeshInstance3D = sw.mi
		var sc := lerpf(1.0, float(sw.get("end_sc", 20.0)), ease(t, 0.35))
		mi.scale = Vector3(sc, 0.38, sc)
		(sw.mat as StandardMaterial3D).albedo_color.a = (1.0 - t) * 0.88
		si += 1

	# 7. Tumbling debris with burning smoke/ember trails!
	var qm_trail: QuadMesh = null
	var di := 0
	while di < _debris.size():
		var d: Dictionary = _debris[di]
		d.life -= dt
		if d.life <= 0.0:
			(d.node as Node).queue_free()
			_debris.remove_at(di)
			continue
		var vel: Vector3 = d.vel
		vel.y -= 24.0 * dt
		var node: MeshInstance3D = d.node
		node.position += vel * dt
		node.rotation += (d.rot_vel as Vector3) * dt
		if bool(d.get("burning", false)) and float(d.life) > 1.8 and _fireballs.size() < 95:
			d.trail_cd = float(d.get("trail_cd", 0.0)) - dt
			if float(d.trail_cd) <= 0.0:
				d.trail_cd = 0.09
				if qm_trail == null:
					qm_trail = QuadMesh.new(); qm_trail.size = Vector2(1.0, 1.0)
				var is_ember := _rng.randf() < 0.35
				var tmi := MeshInstance3D.new()
				tmi.mesh = qm_trail
				var tmat := StandardMaterial3D.new()
				tmat.albedo_texture = _exp_fire_tex if is_ember else _exp_smoke_tex
				tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				tmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				if is_ember:
					tmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				tmat.albedo_color = Color(1.0, 0.72, 0.24, 0.85) if is_ember else Color(0.9, 0.9, 0.9, 0.65)
				tmi.material_override = tmat
				tmi.position = node.position
				add_child(tmi)
				_fireballs.append({
					"mi": tmi, "mat": tmat,
					"vel": Vector3(0.0, 1.8, 0.0),
					"life": 0.45 if is_ember else 0.95,
					"max_life": 0.45 if is_ember else 0.95,
					"start_s": 0.95, "end_s": 2.4 if is_ember else 3.4,
					"kind": 3 if is_ember else 1,
				})
		var gy: float = d.ground_y
		if node.position.y < gy:
			node.position.y = gy
			if not bool(d.bounced):
				d.bounced = true
				_spawn_sparks(node.position, 4, vel * 0.35, Vector3.UP, 0.45, gy - 0.08)
			vel.y = absf(vel.y) * 0.46
			vel.x *= 0.72
			vel.z *= 0.72
			d.rot_vel = (d.rot_vel as Vector3) * 0.68
		d.vel = vel
		di += 1


func _update_race_progress(dt: float) -> void:
	var alive: Array[CarController] = []
	for c in cars:
		if not c.eliminated:
			alive.append(c)
	alive.sort_custom(func(a: CarController, b: CarController): return a.total_s > b.total_s)

	var p_rank := alive.find(player) + 1
	if p_rank < _last_rank and _last_rank <= alive.size():
		Audio.sfx("overtake", -4.0)
	if p_rank > _last_rank and p_rank >= 2:
		var ahead := alive[p_rank - 2]
		if ahead.is_rival and ahead._taunt_cd <= 0.0:
			ahead._taunt_cd = 12.0
			var taunts: Array = ahead.rival_data.taunts
			Audio.voice("vo_rival")
			hud.show_rival_taunt(ahead.rival_data.name, taunts[_rng.randi_range(0, taunts.size() - 1)], int(ahead.rival_data.portrait))
	_last_rank = p_rank

	var new_lap := maxi(1, int(floor(player.total_s / track.length)) + 1)
	if new_lap > player.lap:
		var this_lap := race_time - lap_start_time
		lap_start_time = race_time
		if player.lap >= 1 and this_lap > 5.0:
			if best_lap_time <= 0.0 or this_lap < best_lap_time:
				best_lap_time = this_lap
			if Game.submit_lap(Game.track_index, this_lap):
				Audio.sfx("jingle_record", -2.0)
				hud.show_banner("NOVO RECORDE DE VOLTA!", Game.format_time(this_lap), Color(0.3, 1.0, 0.9), 2.0)
		player.lap = new_lap
		_next_cp_idx = 0

		if bool(rules.elimination) and alive.size() > 1 and player.lap >= _elim_next_lap:
			_elim_next_lap = player.lap + 1
			var last_car: CarController = alive[-1]
			last_car.eliminated = true
			Audio.sfx("eliminated", 0.0)
			Audio.voice("vo_eliminated")
			if last_car == player:
				_trigger_end(false, "ELIMINADO!")
				return
			else:
				hud.show_banner("ELIMINADO!", last_car.driver_name + " FORA!", Color(1.0, 0.2, 0.2), 2.0)
				if alive.size() - 1 == 1:
					_trigger_end(true, "ÚLTIMO SOBREVIVENTE!")
					return

		if bool(rules.timer_enabled) and player.lap <= total_laps:
			var lap_bonus := float(track.def.cp_time) * float(CarsData.DIFF_TIME[Game.difficulty()])
			arcade_timer = minf(55.0, arcade_timer + lap_bonus)
			Audio.sfx("time_extend", 0.0)
			Audio.voice("vo_time_extended")

		if player.lap > total_laps:
			player.lap = total_laps
			_trigger_end(true, "BANDEIRA QUADRICULADA!")
			return
		elif player.lap == total_laps:
			Audio.sfx("lap", 0.0)
			Audio.voice("vo_final_lap")
			Audio.sfx("crowd_cheer", -4.0)
			hud.show_banner("ÚLTIMA VOLTA!", "ACELERE TUDO!", Color(1.0, 0.85, 0.1), 2.2)
		else:
			Audio.sfx("lap", -2.0)
			hud.show_banner("VOLTA %d / %d" % [player.lap, total_laps], "VOLTA " + Game.format_time(this_lap), Color.WHITE, 1.4)

	if bool(rules.timer_enabled):
		var prev_sec := int(ceil(arcade_timer))
		arcade_timer -= dt
		var cur_sec := int(ceil(arcade_timer))
		if cur_sec < prev_sec and cur_sec <= 5 and cur_sec > 0:
			Audio.sfx("ui_tick", 0.0, 1.25)
			if cur_sec == 5:
				Audio.voice("vo_hurry")
		if _next_cp_idx < track.checkpoints.size():
			var cp_s := track.checkpoints[_next_cp_idx]
			var lap_s := player.total_s - float(player.lap - 1) * track.length
			if lap_s >= cp_s:
				_next_cp_idx += 1
				var bonus := float(track.def.cp_time) * float(CarsData.DIFF_TIME[Game.difficulty()])
				arcade_timer = minf(55.0, arcade_timer + bonus)
				Audio.sfx("time_extend", 0.0)
				Audio.voice("vo_time_extended")
				hud.show_banner("TEMPO ESTENDIDO!", "+%d SEG" % int(bonus), Color(0.2, 1.0, 0.4), 1.6)
		if arcade_timer <= 0.0:
			arcade_timer = 0.0
			_trigger_end(false, "TEMPO ESGOTADO!")


func _trigger_end(won_finish: bool, headline: String) -> void:
	_ended = true
	_end_delay = 3.6
	player.finished = true
	Audio.stop_music(0.4)
	if won_finish:
		Audio.sfx("jingle_finish", 0.0)
		Audio.sfx("crowd_cheer", -2.0)
		Audio.voice("vo_winner" if _last_rank == 1 else "vo_checkered")
		Haptics.checkered()
		hud.show_banner(headline, "CHEGOU EM P%d!" % _last_rank, Color(1.0, 0.92, 0.1), 3.4)
	else:
		Audio.sfx("jingle_gameover", 0.0)
		Audio.voice("vo_time_over" if headline == "TEMPO ESGOTADO!" else "vo_game_over")
		hud.show_banner(headline, "TENTE NOVAMENTE!", Color(1.0, 0.2, 0.15), 3.4)

	var is_arc := (Game.mode == Game.Mode.ARCADE)
	var total_stages := TrackData.TRACKS.size()
	var stage_num := Game.track_index + 1
	var has_next_stage := false
	var arcade_champion := false
	if is_arc and won_finish:
		Game.arcade_stages_cleared = maxi(Game.arcade_stages_cleared, stage_num)
		Game.arcade_total_time += race_time
		Game.submit_arcade_stage(stage_num)
		if Game.track_index < total_stages - 1:
			has_next_stage = true
		else:
			arcade_champion = true
	elif is_arc and not won_finish:
		Game.submit_arcade_stage(Game.arcade_stages_cleared)

	Game.last_result = {
		"completed": won_finish,
		"headline": headline,
		"rank": _last_rank,
		"total_cars": cars.size(),
		"race_time": race_time,
		"best_lap": best_lap_time,
		"track_index": Game.track_index,
		"mode": Game.mode,
		"has_next_stage": has_next_stage,
		"arcade_champion": arcade_champion,
		"stage_num": stage_num,
		"total_stages": total_stages,
		"arcade_total_time": Game.arcade_total_time,
	}


func _finish_to_results() -> void:
	_cleanup()
	race_finished.emit(Game.last_result)


func _build_spark_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.042
	var half_l := 0.5
	var p_tip := Vector3(0.0, 0.0, -half_l)
	var p_tail := Vector3(0.0, 0.0, half_l)
	var p_l := Vector3(-w, 0.0, 0.0)
	var p_r := Vector3(w, 0.0, 0.0)
	st.set_normal(Vector3.UP)
	st.add_vertex(p_tip); st.add_vertex(p_r); st.add_vertex(p_tail)
	st.add_vertex(p_tip); st.add_vertex(p_tail); st.add_vertex(p_l)
	var p_t := Vector3(0.0, w, 0.0)
	var p_b := Vector3(0.0, -w, 0.0)
	st.set_normal(Vector3.RIGHT)
	st.add_vertex(p_tip); st.add_vertex(p_t); st.add_vertex(p_tail)
	st.add_vertex(p_tip); st.add_vertex(p_tail); st.add_vertex(p_b)
	return st.commit()


func _spawn_sparks(pos: Vector3, count: int, base_vel := Vector3.ZERO, burst_dir := Vector3.ZERO, impact := 0.6, ground_y := 0.0) -> void:
	if impact >= 0.25 and _flare_tex:
		var fl := Sprite3D.new()
		fl.texture = _flare_tex
		var base_px := 0.045 + impact * 0.055
		fl.pixel_size = base_px
		fl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		var fmat := StandardMaterial3D.new()
		fmat.albedo_texture = _flare_tex
		fmat.albedo_color = Color(1.0, 0.96, 0.78, 0.95)
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fmat.no_depth_test = false
		fl.material_override = fmat
		fl.position = pos
		add_child(fl)
		_impact_flashes.append({"sp": fl, "mat": fmat, "life": 0.11, "max_life": 0.11, "base_px": base_px})

	for _i in count:
		if _sparks.size() >= 180:
			break
		var mi := MeshInstance3D.new()
		mi.mesh = _spark_mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.98, 0.85)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		mi.position = pos + Vector3(_rng.randf_range(-0.18, 0.18), _rng.randf_range(-0.12, 0.18), _rng.randf_range(-0.18, 0.18))
		add_child(mi)
		var vel := base_vel * _rng.randf_range(0.55, 0.88)
		vel += burst_dir * _rng.randf_range(4.0, 14.0 * maxf(0.35, impact))
		vel += Vector3(_rng.randf_range(-7.0, 7.0), _rng.randf_range(2.5, 9.5 + impact * 5.0), _rng.randf_range(-7.0, 7.0))
		var life := _rng.randf_range(0.24, 0.56)
		_sparks.append({
			"mi": mi,
			"mat": mat,
			"vel": vel,
			"life": life,
			"max_life": life,
			"ground_y": ground_y,
			"thick": _rng.randf_range(0.85, 1.45),
		})


func _update_sparks(dt: float) -> void:
	var i := 0
	while i < _sparks.size():
		var s: Dictionary = _sparks[i]
		s.life -= dt
		if s.life <= 0.0:
			(s.mi as Node).queue_free()
			_sparks.remove_at(i)
			continue
		var vel: Vector3 = s.vel
		vel.y -= 23.0 * dt
		vel *= maxf(0.0, 1.0 - 1.3 * dt)
		var mi: MeshInstance3D = s.mi
		mi.position += vel * dt
		var gy: float = s.ground_y
		if mi.position.y < gy:
			mi.position.y = gy
			vel.y = absf(vel.y) * 0.44
			vel.x *= 0.82
			vel.z *= 0.82
		s.vel = vel

		var spd := vel.length()
		if spd > 0.05:
			var dir := vel / spd
			var up_ref := Vector3.UP if absf(dir.y) < 0.94 else Vector3.RIGHT
			mi.look_at(mi.position + dir, up_ref)
		var th: float = s.thick
		mi.scale = Vector3(th, th, clampf(spd * 0.048, 0.28, 1.9))

		var t := clampf(1.0 - float(s.life) / float(s.max_life), 0.0, 1.0)
		var col: Color
		if t < 0.25:
			col = Color(1.0, 1.0, 0.88).lerp(Color(1.0, 0.82, 0.22), t / 0.25)
		elif t < 0.65:
			col = Color(1.0, 0.82, 0.22).lerp(Color(1.0, 0.40, 0.06), (t - 0.25) / 0.40)
		else:
			col = Color(1.0, 0.40, 0.06).lerp(Color(0.85, 0.12, 0.02), (t - 0.65) / 0.35)
		var fade := 1.0 - smoothstep(0.2, 1.0, t)
		(s.mat as StandardMaterial3D).albedo_color = Color(col.r * fade * 1.4, col.g * fade * 1.4, col.b * fade * 1.4, fade)
		i += 1

	var fi := 0
	while fi < _impact_flashes.size():
		var f: Dictionary = _impact_flashes[fi]
		f.life -= dt
		if f.life <= 0.0:
			(f.sp as Node).queue_free()
			_impact_flashes.remove_at(fi)
			continue
		var ft := clampf(1.0 - float(f.life) / float(f.max_life), 0.0, 1.0)
		var sp: Sprite3D = f.sp
		sp.pixel_size = float(f.base_px) * (1.0 + ft * 0.85)
		var fa := 1.0 - ft
		(f.mat as StandardMaterial3D).albedo_color = Color(1.0 * fa, 0.94 * fa, 0.72 * fa, fa)
		fi += 1


func _pick_demo_camera(idx: int) -> void:
	_demo_cam_idx = idx
	var sorted := cars.duplicate()
	sorted.sort_custom(func(a: CarController, b: CarController): return a.total_s > b.total_s)
	var pick := clampi(_rng.randi_range(1, mini(7, sorted.size() - 1)), 0, sorted.size() - 1)
	_demo_focus = sorted[pick]
	var labels := [
		"CÂMERA: TRANSMISSÃO",
		"CÂMERA: DISPUTA 3/4",
		"CÂMERA: HELICÓPTERO",
		"CÂMERA: CAPÔ AÇÃO",
	]
	if _demo_cam_lbl:
		_demo_cam_lbl.text = labels[_demo_cam_idx]
	if _demo_focus:
		var d_ahead := track.sample(_demo_focus.s + 85.0)
		var side := -1.0 if (_rng.randf() < 0.5) else 1.0
		_demo_anchor = (d_ahead.pos as Vector3) + (d_ahead.right as Vector3) * (side * (float(d_ahead.width) + 6.5)) + Vector3(0, 9.2, 0)


func _update_demo_camera(dt: float) -> void:
	if _demo_focus == null:
		return
	var fc := _demo_focus
	var fb := fc.global_transform.basis
	var fp := fc.global_position
	var fwd := -fb.z
	var right := fb.x
	var up := fb.y
	var desired_pos := fp - fwd * 6.0 + up * 2.5
	var desired_look := fp + fwd * 10.0 + up * 0.8
	var target_fov := 56.0
	match _demo_cam_idx:
		0: # Trackside Broadcast Pan watching pack scream past
			desired_pos = _demo_anchor
			desired_look = fp + up * 0.75
			var dist := clampf(desired_pos.distance_to(fp), 8.0, 95.0)
			target_fov = clampf(lerpf(30.0, 56.0, 1.0 - dist / 95.0), 30.0, 56.0)
		1: # Low rear-3/4 door-to-door battle cam
			desired_pos = fp - fwd * 5.2 + right * 2.85 + up * 1.65
			desired_look = fp + fwd * 12.0 + up * 0.85
			target_fov = 58.0
		2: # Aerial helicopter sweep circling the lead pack
			var sweep := sin(_demo_cam_t * 0.85) * 14.0
			desired_pos = fp - fwd * 18.0 + right * (14.0 + sweep) + Vector3(0, 11.5, 0)
			desired_look = fp + fwd * 8.0 + up * 0.6
			target_fov = 52.0
		3: # Hood/cockpit action cam
			desired_pos = fp + fwd * 0.68 + up * 1.48
			desired_look = fp + fwd * 30.0 + up * 1.05
			target_fov = 68.0
	if _demo_cam_idx == 3:
		cam.global_position = desired_pos
		cam.look_at(desired_look, up)
	elif _demo_cam_idx == 0:
		cam.global_position = desired_pos
		cam.look_at(desired_look, Vector3.UP)
	else:
		cam.global_position = cam.global_position.lerp(desired_pos, clampf(dt * 8.5, 0.0, 1.0))
		cam.look_at(desired_look, Vector3.UP)
	cam.fov = lerpf(cam.fov, target_fov, clampf(dt * 6.0, 0.0, 1.0))
	_update_sunrays(dt)


func _update_camera(dt: float) -> void:
	if demo_mode:
		_update_demo_camera(dt)
		return

	if player.destroyed:
		_cam_shake = maxf(0.0, _cam_shake - dt * 1.6)
		var vib := _cam_shake * 0.35
		var shake_off := Vector3(_rng.randf_range(-vib, vib), _rng.randf_range(-vib, vib), 0.0)
		var target_pos := _wreck_pos - _wreck_fwd * 12.8 + Vector3(0, 5.2, 0)
		cam.global_position = cam.global_position.lerp(target_pos, clampf(dt * 4.2, 0.0, 1.0)) + shake_off
		cam.look_at(_wreck_pos + Vector3(0, 2.2, 0), Vector3.UP)
		cam.fov = lerpf(cam.fov, 66.0, clampf(dt * 4.0, 0.0, 1.0))
		_update_sunrays(dt)
		return

	var b := player.global_transform.basis
	var p := player.global_position
	var fwd := -b.z
	var up := b.y
	var right := b.x

	if player.visual:
		player.visual.visible = (_cam_mode != 3) or (player.in_pit and player.pit_state == 2)

	var d_trk := track.sample(player.s)
	var chase_fwd := (d_trk.fwd as Vector3).lerp(fwd, 0.58).normalized()
	_cam_fwd_smooth = _cam_fwd_smooth.lerp(chase_fwd, clampf(dt * 11.0, 0.0, 1.0)).normalized()
	_cam_up_smooth = _cam_up_smooth.lerp(up, clampf(dt * 9.0, 0.0, 1.0)).normalized()

	var spd_k := clampf(player.speed / 92.0, 0.0, 1.05)
	var desired_pos := Vector3.ZERO
	var desired_look := Vector3.ZERO
	var target_fov := 62.0
	var look_up := _cam_up_smooth

	if player.in_pit and player.pit_state == 2:
		desired_pos = p + fwd * 5.0 - right * 3.4 + up * 2.05
		desired_look = p + up * 0.72
		look_up = up
		target_fov = 58.0
	else:
		match _cam_mode:
			0: # PERSEGUIÇÃO (zero world-space lag — full Daytona car framed close!)
				var dist := lerpf(5.35, 5.65, spd_k)
				desired_pos = p - _cam_fwd_smooth * dist + _cam_up_smooth * 2.38
				desired_look = p + _cam_fwd_smooth * 16.0 + _cam_up_smooth * 0.92
				target_fov = lerpf(62.0, 68.0, spd_k * spd_k) + player.draft_level * 2.5 + (2.0 if player.drift_boost_t > 0.0 else 0.0)
			1: # DISTANTE
				var dist := lerpf(7.20, 7.60, spd_k)
				desired_pos = p - _cam_fwd_smooth * dist + _cam_up_smooth * 3.05
				desired_look = p + _cam_fwd_smooth * 18.0 + _cam_up_smooth * 0.98
				target_fov = lerpf(64.0, 71.0, spd_k * spd_k) + player.draft_level * 2.5
			2: # CAPÔ
				desired_pos = p + fwd * 0.65 + up * 1.48
				desired_look = p + fwd * 30.0 + up * 1.08
				look_up = up
				target_fov = lerpf(64.0, 72.0, spd_k * spd_k)
			3: # PARA-CHOQUE
				desired_pos = p + fwd * 2.58 + up * 0.68
				desired_look = p + fwd * 35.0 + up * 0.72
				look_up = up
				target_fov = lerpf(66.0, 74.0, spd_k * spd_k)

	_cam_shake = maxf(0.0, _cam_shake - dt * 2.5)
	var vib := _cam_shake * 0.28 + (0.04 if player.on_curb else 0.0) + (0.055 if player.on_offroad else 0.0)
	var shake_off := Vector3(_rng.randf_range(-vib, vib), _rng.randf_range(-vib, vib), 0.0)

	cam.global_position = desired_pos + shake_off
	cam.look_at(desired_look, look_up)
	cam.fov = lerpf(cam.fov, target_fov, clampf(dt * 6.0, 0.0, 1.0))

	_update_sunrays(dt)


func _update_sunrays(_dt: float) -> void:
	if _sunrays_mat == null:
		return
	if not bool(Game.settings.get("sunrays", true)) or track.def.theme == "night":
		_sunrays_mat.set_shader_parameter("intensity", 0.0)
		return
	var cam_fwd := -cam.global_transform.basis.z
	var s_dir := builder.sun_dir
	var facing := cam_fwd.dot(s_dir)
	if facing <= 0.12:
		_sunrays_mat.set_shader_parameter("intensity", 0.0)
		return
	var vp_sz := get_viewport().get_visible_rect().size
	if vp_sz.x <= 1.0 or vp_sz.y <= 1.0:
		return
	var screen_pt := cam.unproject_position(cam.global_position + s_dir * 600.0)
	var uv := screen_pt / vp_sz
	var base_i := 0.55 if track.def.theme == "twilight" else (0.48 if track.def.theme == "canyon" else 0.42)
	var inten := smoothstep(0.12, 0.85, facing) * base_i
	_sunrays_mat.set_shader_parameter("aspect", vp_sz.x / vp_sz.y)
	_sunrays_mat.set_shader_parameter("sun_uv", uv)
	_sunrays_mat.set_shader_parameter("intensity", inten)


func _update_hud() -> void:
	hud.speed_mps = player.speed
	hud.rpm = player.rpm
	hud.gear = player.gear
	hud.position_rank = _last_rank
	hud.lap = mini(player.lap, total_laps)
	hud.race_time = race_time
	hud.best_lap_t = best_lap_time
	hud.arcade_timer = arcade_timer
	hud.tire_health = player.tire_health
	hud.body_health = player.body_health
	hud.dmg_front = player.dmg_front
	hud.dmg_rear = player.dmg_rear
	hud.dmg_left = player.dmg_left
	hud.dmg_right = player.dmg_right
	hud.spin_buildup = player.spin_buildup
	hud.spinning_out = (player.spin_timer > 0.0)
	hud.fuel = player.fuel
	hud.draft_level = player.draft_level
	hud.is_drifting = player.is_drifting()
	hud.drift_boost = player.drift_boost_t > 0.0
	hud.in_pit = player.in_pit
	hud.pit_progress = clampf(player.pit_timer / 2.2, 0.0, 1.0) if player.pit_state == 2 else (1.0 if player.pit_state == 3 else 0.0)
	hud.song_title = _song_title
	hud.song_timer = _song_timer
	var pit_cnt := get_pit_count()
	var pit_full_now := (pit_cnt >= MAX_PIT_CARS)
	hud.pit_count = pit_cnt
	hud.pit_max = MAX_PIT_CARS
	hud.pit_full = pit_full_now

	var pit_on := bool(rules.get("pit_enabled", true))
	var dmg_on := bool(rules.get("damage_enabled", true))
	var fuel_on := bool(rules.get("fuel_enabled", false))
	var app_d := track.pit_approach_dist(player.s)
	var in_mouth := pit_on and track.is_pit_entry_mouth(player.s)

	if pit_on and (dmg_on or fuel_on) and not player.destroyed:
		var fuel_v := player.fuel if fuel_on else 1.0
		var body_v := player.body_health if dmg_on else 1.0
		var tire_v := player.tire_health if dmg_on else 1.0
		var min_cond := minf(tire_v, minf(body_v, fuel_v))
		if min_cond < 0.24:
			_pit_urgency = 3
		elif min_cond < 0.40:
			_pit_urgency = 2
		elif min_cond < 0.62:
			_pit_urgency = 1
		else:
			_pit_urgency = 0

		var p_reason := ""
		if _pit_urgency > 0:
			if fuel_on and fuel_v <= tire_v and fuel_v <= body_v:
				p_reason = "COMBUSTÍVEL CRÍTICO!" if _pit_urgency == 3 else "COMBUSTÍVEL BAIXO"
			elif tire_v <= body_v:
				p_reason = "PNEUS CRÍTICOS!" if _pit_urgency == 3 else "PNEUS GASTOS"
			else:
				p_reason = "CARROCERIA CRÍTICA!" if _pit_urgency == 3 else "DANOS NO CARRO"

		hud.pit_urgency = _pit_urgency
		hud.pit_reason = p_reason
		hud.pit_dist_m = maxf(0.0, app_d)
		hud.pit_in_mouth = in_mouth
		hud.pit_hint = (not player.in_pit) and (_pit_urgency >= 1 or pit_full_now) and (in_mouth or (app_d > 0.0 and app_d < 340.0))

		var marker_s := track.wrap_s(track.pit_start + 12.0)
		var d_pe := track.sample(marker_s)
		var pit_wp := track.to_world(marker_s, track.pit_side * (float(d_pe.width) + 3.2), 3.2)
		var show_marker := (_pit_urgency >= 1 and (in_mouth or (app_d > 0.0 and app_d < 420.0))) or (pit_full_now and (in_mouth or (app_d > 0.0 and app_d < 320.0)))
		if (not player.in_pit) and show_marker and not cam.is_position_behind(pit_wp):
			hud.pit_marker_visible = true
			hud.pit_marker_pos = cam.unproject_position(pit_wp)
		else:
			hud.pit_marker_visible = false

		var chime_range := 480.0 if _pit_urgency == 2 else 620.0
		if (not player.in_pit) and _pit_urgency >= 2 and (in_mouth or (app_d > 0.0 and app_d <= chime_range)) and _pit_alert_lap != player.lap:
			_pit_alert_lap = player.lap
			Audio.sfx("ui_tick", -1.0, 1.35 if _pit_urgency >= 3 else 1.1)
			Haptics.ui_tick()
	else:
		_pit_urgency = 0
		hud.pit_urgency = 0
		hud.pit_hint = false
		hud.pit_marker_visible = false

	var alive_count := 0
	for c in cars:
		if not c.eliminated:
			alive_count += 1
	hud.total_cars = maxi(1, alive_count)
	hud.elim_warning = (bool(rules.elimination) and _last_rank >= alive_count)

	var dots := []
	var n_pts := _minimap_pts.size()
	if n_pts > 0:
		for c in cars:
			if c.eliminated:
				continue
			var idx := int(floor((c.s / track.length) * float(n_pts))) % n_pts
			var kind := 2 if c.is_player else (1 if c.is_rival else 0)
			dots.append({"uv": _minimap_pts[idx], "kind": kind})
	hud.car_dots = dots
