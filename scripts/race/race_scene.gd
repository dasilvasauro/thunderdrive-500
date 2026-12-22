class_name RaceScene
extends Node3D
## Complete race scene: rolling start, 3 game modes (Arcade, Endurance 100, Elimination),
## 16-32 cars with guaranteed unique liveries, 6 aggressive OutRun-style named rivals,
## pit lane service, car-to-car collisions, dynamic speed-FOV camera, and HUD.

signal race_finished(result: Dictionary)
signal restart_requested
signal quit_requested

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
var _cam_pos_smooth := Vector3.ZERO
var _cam_look_smooth := Vector3.ZERO
var _sparks: Array = [] # [{sp, vel, life}]
var _spark_tex: Texture2D
var _minimap_pts: PackedVector2Array


func _ready() -> void:
	_rng.seed = int(Time.get_ticks_msec()) ^ (Game.track_index * 7919)
	_spark_tex = Game.tex("spark.png")
	_cam_mode = int(Game.settings.camera)

	# 1. Bake track & build 3D world
	track = TrackData.bake(Game.track_index, 4.0)
	var player_liv := CarsData.livery_from_array(CarsData.PLAYER_LIVERIES[Game.car_index][Game.livery_choice])

	builder = TrackBuilder.new()
	builder.build(track, player_liv.c1)
	add_child(builder)

	# 2. Configure mode parameters
	var grid_size := 20
	match Game.mode:
		Game.Mode.ARCADE:
			grid_size = 20
			total_laps = int(track.def.arcade_laps)
			arcade_timer = float(track.def.start_time) * CarsData.DIFF_TIME[Game.difficulty()]
		Game.Mode.ENDURANCE:
			grid_size = 32
			total_laps = 100
			arcade_timer = 999.0
		Game.Mode.ELIMINATION:
			grid_size = 16
			total_laps = 15
			arcade_timer = 999.0

	# 3. Spawn unique-livery grid (Player + 6 Named Rivals + AI field)
	_spawn_grid(grid_size, player_liv)

	# 4. Camera
	cam = Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.25
	cam.far = 1600.0
	add_child(cam)
	cam.make_current()
	_cam_pos_smooth = player.global_position + player.global_transform.basis.z * 6.4 + Vector3(0, 2.45, 0)
	_cam_look_smooth = player.global_position

	# 5. HUD overlay
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)
	hud = RaceHud.new()
	_minimap_pts = track.minimap_points(96)
	hud.minimap_pts = _minimap_pts
	hud.total_laps = total_laps
	hud.total_cars = grid_size
	hud.show_arcade_timer = (Game.mode == Game.Mode.ARCADE)
	hud.shift_up_pressed.connect(func(): player.try_shift(1))
	hud.shift_down_pressed.connect(func(): player.try_shift(-1))
	hud.camera_pressed.connect(_cycle_camera)
	hud.pause_pressed.connect(func(): _set_paused(not _paused))
	hud.resume_pressed.connect(func(): _set_paused(false))
	hud.restart_pressed.connect(func(): _cleanup(); restart_requested.emit())
	hud.quit_pressed.connect(func(): _cleanup(); quit_requested.emit())
	canvas.add_child(hud)

	# 6. Ambient stadium crowd + Rock race music + Rolling Start intro!
	_crowd_snd = Audio.make_loop(self, "crowd_loop")
	if _crowd_snd and _crowd_snd.stream:
		_crowd_snd.volume_db = Audio.sfx_db() - 16.0
		_crowd_snd.play()
	Audio.play_music(track.def.music, 0.5)
	Audio.voice("vo_rolling")
	hud.show_banner("ROLLING START!", track.def.name, Color(1.0, 0.92, 0.1), 1.4)
	_last_rank = cars.size()


func _spawn_grid(grid_size: int, player_liv: Dictionary) -> void:
	var used_keys := {}
	var used_nums := {}
	CarsData.register(player_liv, used_keys, used_nums)
	for rv in CarsData.RIVALS:
		var rliv := CarsData.livery_from_array(rv.liv)
		CarsData.register(rliv, used_keys, used_nums)

	# Place player near back-middle for thrilling arcade overtaking (like Daytona!)
	var player_slot := mini(grid_size - 2, maxi(6, int(grid_size * 0.72)))
	# Distribute the 6 named rivals in the top half of the grid
	var rival_slots := {}
	var rival_positions := [0, 1, 2, 4, 6, 8]
	for ri in mini(CarsData.RIVALS.size(), rival_positions.size()):
		var sl: int = rival_positions[ri]
		if sl == player_slot:
			sl += 1
		if sl < grid_size:
			rival_slots[sl] = ri

	# Starting position is behind start/finish so the pack crosses the gantry on GO!
	var lead_s := -115.0
	var name_idx := 0
	for slot in grid_size:
		var row := slot / 2
		var col := slot % 2
		var start_s := lead_s - float(row) * 9.5 - float(col) * 3.0
		var start_lat := -3.4 if col == 0 else 3.4

		var car := CarController.new()
		if slot == player_slot:
			car.setup(track, Game.car_index, player_liv, true, "PLAYER")
			player = car
		elif rival_slots.has(slot):
			var rv: Dictionary = CarsData.RIVALS[rival_slots[slot]]
			var rliv := CarsData.livery_from_array(rv.liv)
			car.setup(track, int(rv.car), rliv, false, rv.name, rv)
		else:
			var ai_model := _rng.randi_range(0, CarsData.CARS.size() - 1)
			var ai_liv := CarsData.generate_unique_livery(_rng, used_keys, used_nums)
			var dname: String = CarsData.DRIVER_NAMES[name_idx % CarsData.DRIVER_NAMES.size()]
			name_idx += 1
			car.setup(track, ai_model, ai_liv, false, dname)

		add_child(car)
		car.place_on_grid(start_s, start_lat, 42.0)
		cars.append(car)


func _cycle_camera() -> void:
	_cam_mode = (_cam_mode + 1) % 3
	Game.settings.camera = _cam_mode
	var names := ["CHASE CAM", "FAR CAM", "BUMPER CAM"]
	hud.show_banner(names[_cam_mode], "", Color.CYAN, 0.8)


func _set_paused(p: bool) -> void:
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
	if Input.is_action_just_pressed("pause") and not _ended:
		_set_paused(not _paused)
	if Input.is_action_just_pressed("view") and not _paused:
		_cycle_camera()
	if _paused:
		return

	var dt := minf(delta, 0.05)

	# 1. Rolling start countdown (3 - 2 - 1 - GREEN FLAG!)
	if not _started:
		_rolling_t -= dt
		if _rolling_t <= 2.6 and _rolling_stage == 0:
			_rolling_stage = 1
			builder.set_start_lights(1)
			Audio.sfx("beep_count", 0.0, 0.95)
			Audio.voice("vo_get_ready")
			Haptics.countdown_beep()
			hud.show_banner("3", "GET READY!", Color(1.0, 0.2, 0.15), 0.85)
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
			hud.show_banner("GO! GO! GO!", "GREEN FLAG!", Color(0.2, 1.0, 0.3), 1.4)
			for c in cars:
				c.rolling_start = false

	# 2. Step all cars
	for c in cars:
		c.step_physics(dt, cars, player, builder.pit_crew)

	# 3. Car-to-car arcade collisions
	if _started:
		_resolve_car_collisions()

	# 4. Idle pit crew wave when player isn't actively servicing
	if builder.pit_crew and (not player.in_pit or player.pit_state != 2):
		builder.pit_crew.update_service(0.0, dt)

	# 5. Race timer, laps, checkpoints & mode rules
	if _started and not _ended:
		race_time += dt
		_update_race_progress(dt)
	elif _ended:
		_end_delay -= dt
		if _end_delay <= 0.0:
			_finish_to_results()

	# 6. Sparks, camera & scenery
	_update_sparks(dt)
	_update_camera(dt)
	builder.update_scenery(dt, cam.global_position, _ended)
	_update_hud()


func _resolve_car_collisions() -> void:
	var n := cars.size()
	for i in n:
		var a := cars[i]
		if a.eliminated or a.in_pit:
			continue
		for j in range(i + 1, n):
			var b := cars[j]
			if b.eliminated or b.in_pit:
				continue
			var ds := b.s - a.s
			if ds < -track.length * 0.5:
				ds += track.length
			elif ds > track.length * 0.5:
				ds -= track.length
			if absf(ds) < 4.55:
				var dlat := b.lat - a.lat
				if absf(dlat) < 2.15:
					# Push apart smoothly
					var push_lat := (2.18 - absf(dlat)) * 0.52 * (1.0 if dlat >= 0.0 else -1.0)
					var ma := float(a.spec.mass)
					var mb := float(b.spec.mass)
					var inv_sum := 1.0 / (ma + mb)
					a.lat -= push_lat * (mb * inv_sum)
					b.lat += push_lat * (ma * inv_sum)
					# Longitudinal bump transfer
					var dv := b.speed - a.speed
					if absf(ds) > 2.2:
						var avg := (a.speed * ma + b.speed * mb) * inv_sum
						a.speed = lerpf(a.speed, avg, 0.35)
						b.speed = lerpf(b.speed, avg, 0.35)
					var impact := clampf((absf(dv) + absf(push_lat) * 6.0) / 18.0, 0.15, 1.0)
					if a.is_player or b.is_player:
						var other := b if a.is_player else a
						player.body_health = maxf(0.15, player.body_health - impact * 0.05)
						_cam_shake = maxf(_cam_shake, impact * 0.65)
						Audio.sfx("crash_heavy" if impact > 0.6 else "crash_light", -2.0, randf_range(0.9, 1.15))
						Haptics.bump(impact)
						_spawn_sparks((a.global_position + b.global_position) * 0.5 + Vector3(0, 0.7, 0), 6)
						if other.is_rival and other._taunt_cd <= 0.0:
							other._taunt_cd = 10.0
							var taunts: Array = other.rival_data.taunts
							hud.show_rival_taunt(other.rival_data.name, taunts[_rng.randi_range(0, taunts.size() - 1)], int(other.rival_data.portrait))


func _update_race_progress(dt: float) -> void:
	# Compute live ranking sorted by total_s descending
	var alive: Array[CarController] = []
	for c in cars:
		if not c.eliminated:
			alive.append(c)
	alive.sort_custom(func(a: CarController, b: CarController): return a.total_s > b.total_s)

	var p_rank := alive.find(player) + 1
	if p_rank < _last_rank and _last_rank <= alive.size():
		Audio.sfx("overtake", -4.0)
	# Rival overtake taunt check
	if p_rank > _last_rank and p_rank >= 2:
		var ahead := alive[p_rank - 2]
		if ahead.is_rival and ahead._taunt_cd <= 0.0:
			ahead._taunt_cd = 12.0
			var taunts: Array = ahead.rival_data.taunts
			Audio.voice("vo_rival")
			hud.show_rival_taunt(ahead.rival_data.name, taunts[_rng.randi_range(0, taunts.size() - 1)], int(ahead.rival_data.portrait))
	_last_rank = p_rank

	# Lap counting (monotonic total_s >= lap * track.length)
	var new_lap := maxi(1, int(floor(player.total_s / track.length)) + 1)
	if new_lap > player.lap:
		var this_lap := race_time - lap_start_time
		lap_start_time = race_time
		if player.lap >= 1 and this_lap > 5.0:
			if best_lap_time <= 0.0 or this_lap < best_lap_time:
				best_lap_time = this_lap
			if Game.submit_lap(Game.track_index, this_lap):
				Audio.sfx("jingle_record", -2.0)
				hud.show_banner("NEW LAP RECORD!", Game.format_time(this_lap), Color(0.3, 1.0, 0.9), 2.0)
		player.lap = new_lap
		_next_cp_idx = 0

		# Check Elimination mode!
		if Game.mode == Game.Mode.ELIMINATION and alive.size() > 1 and player.lap >= _elim_next_lap:
			_elim_next_lap = player.lap + 1
			var last_car: CarController = alive[-1]
			last_car.eliminated = true
			Audio.sfx("eliminated", 0.0)
			Audio.voice("vo_eliminated")
			if last_car == player:
				_trigger_end(false, "ELIMINATED!")
				return
			else:
				hud.show_banner("ELIMINATED!", last_car.driver_name + " OUT!", Color(1.0, 0.2, 0.2), 2.0)
				if alive.size() - 1 == 1:
					_trigger_end(true, "LAST CAR STANDING!")
					return

		# Check Race Finish!
		if player.lap > total_laps:
			player.lap = total_laps
			_trigger_end(true, "CHECKERED FLAG!")
			return
		elif player.lap == total_laps:
			Audio.sfx("lap", 0.0)
			Audio.voice("vo_final_lap")
			Audio.sfx("crowd_cheer", -4.0)
			hud.show_banner("FINAL LAP!", "PUSH IT TO THE LIMIT!", Color(1.0, 0.85, 0.1), 2.2)
		else:
			Audio.sfx("lap", -2.0)
			hud.show_banner("LAP %d / %d" % [player.lap, total_laps], "LAP " + Game.format_time(this_lap), Color.WHITE, 1.4)

	# Arcade Mode Checkpoints & Countdown Timer
	if Game.mode == Game.Mode.ARCADE:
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
				arcade_timer += bonus
				Audio.sfx("time_extend", 0.0)
				Audio.voice("vo_time_extended")
				hud.show_banner("TIME EXTENDED!", "+%d SEC" % int(bonus), Color(0.2, 1.0, 0.4), 1.6)
		if arcade_timer <= 0.0:
			arcade_timer = 0.0
			_trigger_end(false, "TIME OVER!")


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
		hud.show_banner(headline, "FINISHED P%d!" % _last_rank, Color(1.0, 0.92, 0.1), 3.4)
	else:
		Audio.sfx("jingle_gameover", 0.0)
		Audio.voice("vo_time_over" if headline == "TIME OVER!" else "vo_game_over")
		hud.show_banner(headline, "BETTER LUCK NEXT TIME", Color(1.0, 0.2, 0.15), 3.4)

	Game.last_result = {
		"completed": won_finish,
		"headline": headline,
		"rank": _last_rank,
		"total_cars": cars.size(),
		"race_time": race_time,
		"best_lap": best_lap_time,
		"track_index": Game.track_index,
		"mode": Game.mode,
	}


func _finish_to_results() -> void:
	_cleanup()
	race_finished.emit(Game.last_result)


func _spawn_sparks(pos: Vector3, count: int) -> void:
	for i in count:
		var sp := Sprite3D.new()
		sp.texture = _spark_tex
		sp.pixel_size = 0.028
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.modulate = Color(1.0, 0.9, 0.35)
		sp.position = pos
		add_child(sp)
		_sparks.append({
			"sp": sp,
			"vel": Vector3(_rng.randf_range(-8, 8), _rng.randf_range(3, 10), _rng.randf_range(-8, 8)),
			"life": 0.45,
		})


func _update_sparks(dt: float) -> void:
	var i := 0
	while i < _sparks.size():
		var s: Dictionary = _sparks[i]
		s.life -= dt
		if s.life <= 0.0:
			(s.sp as Node).queue_free()
			_sparks.remove_at(i)
			continue
		s.vel.y -= 24.0 * dt
		(s.sp as Sprite3D).position += s.vel * dt
		(s.sp as Sprite3D).modulate.a = clampf(s.life / 0.45, 0.0, 1.0)
		i += 1


func _update_camera(dt: float) -> void:
	var b := player.global_transform.basis
	var p := player.global_position
	var fwd := -b.z
	var up := b.y
	var right := b.x

	var desired_pos := Vector3.ZERO
	var desired_look := Vector3.ZERO
	if player.in_pit and player.pit_state == 2:
		# Dramatic front-3/4 Pit Crew close-up camera so you watch the crew work!
		desired_pos = p + fwd * 5.8 - right * 4.2 + up * 2.4
		desired_look = p + up * 0.9
	else:
		match _cam_mode:
			0: # Classic Daytona Close Chase
				desired_pos = p - fwd * 6.4 + up * 2.45
				desired_look = p + fwd * 14.0 + up * 1.15
			1: # Far Chase
				desired_pos = p - fwd * 9.2 + up * 3.55
				desired_look = p + fwd * 16.0 + up * 1.2
			2: # Hood / Bumper Cam (insane speed feel!)
				desired_pos = p + fwd * 1.2 + up * 1.28
				desired_look = p + fwd * 25.0 + up * 1.05

	var follow := 18.0 if _cam_mode == 2 else 11.5
	_cam_pos_smooth = _cam_pos_smooth.lerp(desired_pos, clampf(dt * follow, 0.0, 1.0))
	_cam_look_smooth = _cam_look_smooth.lerp(desired_look, clampf(dt * 15.0, 0.0, 1.0))

	# Camera shake on bumps, curbs & extreme speed
	_cam_shake = maxf(0.0, _cam_shake - dt * 2.5)
	var vib := _cam_shake * 0.28 + (0.045 if player.on_curb else 0.0) + (0.06 if player.on_offroad else 0.0)
	var shake_off := Vector3(_rng.randf_range(-vib, vib), _rng.randf_range(-vib, vib), 0.0)

	cam.global_position = _cam_pos_smooth + shake_off
	cam.look_at(_cam_look_smooth, up)

	# Dynamic FOV warp for intense sense of speed! (66° -> 90° at top speed + slipstream!)
	var spd_k := clampf(player.speed / 92.0, 0.0, 1.15)
	var target_fov := lerpf(66.0, 88.0, spd_k * spd_k) + player.draft_level * 5.0
	cam.fov = lerpf(cam.fov, target_fov, clampf(dt * 6.0, 0.0, 1.0))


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
	hud.fuel = player.fuel
	hud.draft_level = player.draft_level
	hud.in_pit = player.in_pit
	hud.pit_progress = clampf(player.pit_timer / 2.2, 0.0, 1.0) if player.pit_state == 2 else (1.0 if player.pit_state == 3 else 0.0)
	hud.pit_hint = (not player.in_pit) and track.pit_blend(player.s) > 0.08 and (player.tire_health < 0.72 or player.body_health < 0.72 or player.fuel < 0.45)

	var alive_count := 0
	for c in cars:
		if not c.eliminated:
			alive_count += 1
	hud.total_cars = alive_count
	hud.elim_warning = (Game.mode == Game.Mode.ELIMINATION and _last_rank >= alive_count)

	# Minimap car dots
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
