class_name CarController
extends Node3D
## Arcade stock-car physics & AI controller in spline-relative coordinates (s, lat).
## Supports Automatic & Manual 4-speed shifting, Daytona-style power-slide drifting,
## slipstream drafting, tire wear, wall/car collisions, rolling start, pit stops,
## aggressive named Rivals AI, and rich haptics/audio feedback for the player.

signal shifted(gear: int)
signal pit_started
signal pit_finished
signal collided_car(other: CarController, strength: float)

# Gear top speeds as fraction of car's max speed (4-speed Daytona box)
const GEAR_MAX := [0.0, 0.36, 0.58, 0.79, 1.04]
const GEAR_MIN := [0.0, 0.0, 0.25, 0.46, 0.68]

var track: TrackData.BakedTrack
var spec: Dictionary
var livery: Dictionary
var visual: CarVisual

var is_player := false
var is_rival := false
var rival_data: Dictionary = {}
var driver_name := "PLAYER"
var car_index := 0

# Track progress & position
var s := 0.0            # wrapped position along track [0, track.length)
var total_s := 0.0      # monotonic distance covered since race start
var lap := 1
var lat := 0.0          # lateral offset from centerline (+right, -left)
var heading := 0.0      # yaw error relative to track forward (radians)
var speed := 0.0        # m/s
var drift_angle := 0.0  # visual + physics slip angle (radians)
var gear := 2
var rpm := 0.45         # 0..1 normalized

# Condition (repaired in pit lane)
var tire_health := 1.0  # 1.0 = fresh, 0.0 = worn
var body_health := 1.0  # 1.0 = pristine, 0.0 = damaged
var fuel := 1.0         # used in Endurance mode

# State flags
var rolling_start := true
var eliminated := false
var finished := false
var in_pit := false
var pit_state := 0      # 0=none, 1=approaching box, 2=servicing, 3=exiting
var pit_timer := 0.0
var draft_level := 0.0  # 0..1 slipstream boost
var drift_dir := 0.0    # -1 left drift, +1 right drift, 0 grip
var drift_time := 0.0
var drift_boost_t := 0.0
var on_curb := false
var on_offroad := false
var scraping_wall := false
var backfire_t := 0.0
var _shift_cd := 0.0
var _steer_smooth := 0.0
var _ai_lane := 0.0
var _ai_lane_timer := 0.0
var _ai_skill := 0.95
var _ai_aggr := 0.5
var _ai_pit_lap := 999
var _taunt_cd := 0.0

# Player-only loop audio players
var _snd_eng_low: AudioStreamPlayer
var _snd_eng_high: AudioStreamPlayer
var _snd_screech: AudioStreamPlayer
var _snd_curb: AudioStreamPlayer
var _snd_wind: AudioStreamPlayer
var _snd_scrape: AudioStreamPlayer
var _snd_offroad: AudioStreamPlayer
var _snd_draft: AudioStreamPlayer


func is_drifting() -> bool:
	return drift_dir != 0.0 and absf(drift_angle) > 0.14


func setup(baked: TrackData.BakedTrack, p_car_idx: int, p_livery: Dictionary,
		p_is_player: bool, p_driver_name: String, p_rival: Dictionary = {}, p_grid_frac := -1.0) -> void:
	track = baked
	car_index = p_car_idx
	spec = CarsData.CARS[clampi(p_car_idx, 0, CarsData.CARS.size() - 1)]
	livery = p_livery
	is_player = p_is_player
	driver_name = p_driver_name
	is_rival = not p_rival.is_empty()
	rival_data = p_rival

	visual = CarVisual.new()
	visual.build(int(spec.model), livery, rival_data.name if is_rival else "")
	add_child(visual)

	if not is_player:
		var diff := Game.difficulty()
		var base_pace: float = CarsData.DIFF_PACE[diff]
		if is_rival:
			_ai_skill = base_pace * float(rival_data.skill)
			_ai_aggr = clampf(float(rival_data.aggr) * CarsData.DIFF_AGGR[diff], 0.25, 1.0)
		else:
			# Overlapping 3-tier competitive grid so regular AI cars mix right in with Rivals!
			var tier_roll := p_grid_frac if p_grid_frac >= 0.0 else randf()
			var raw_skill := 0.96
			if tier_roll < 0.28:
				raw_skill = randf_range(0.985, 1.032)
			elif tier_roll < 0.74:
				raw_skill = randf_range(0.940, 0.992)
			else:
				raw_skill = randf_range(0.895, 0.948)
			_ai_skill = base_pace * raw_skill
			_ai_aggr = randf_range(0.22, 0.62) * CarsData.DIFF_AGGR[diff]
		_ai_lane = randf_range(-0.65, 0.65)
		_ai_lane_timer = randf_range(1.5, 5.0)


func _ready() -> void:
	if is_player:
		_setup_player_audio()


func _setup_player_audio() -> void:
	_snd_eng_low = Audio.make_loop(self, "engine_low")
	_snd_eng_high = Audio.make_loop(self, "engine_high")
	_snd_screech = Audio.make_loop(self, "tire_screech")
	_snd_curb = Audio.make_loop(self, "curb_rumble")
	_snd_wind = Audio.make_loop(self, "wind")
	_snd_scrape = Audio.make_loop(self, "scrape_loop")
	_snd_offroad = Audio.make_loop(self, "offroad_loop")
	_snd_draft = Audio.make_loop(self, "slipstream")
	for p in [_snd_eng_low, _snd_eng_high, _snd_screech, _snd_curb, _snd_wind, _snd_scrape, _snd_offroad, _snd_draft]:
		if p and p.stream:
			p.volume_db = -80.0
			p.play()


func stop_audio() -> void:
	for p in [_snd_eng_low, _snd_eng_high, _snd_screech, _snd_curb, _snd_wind, _snd_scrape, _snd_offroad, _snd_draft]:
		if p:
			p.stop()


func place_on_grid(start_s: float, start_lat: float, start_speed: float) -> void:
	s = track.wrap_s(start_s)
	total_s = start_s
	lat = start_lat
	heading = 0.0
	drift_angle = 0.0
	speed = start_speed
	gear = 2
	lap = 1
	_sync_transform(0.0, 0.0, false, 0.0)


func top_speed_mps() -> float:
	var base := float(spec.top) / 3.6
	var wear_pen := lerpf(0.88, 1.0, body_health) * lerpf(0.92, 1.0, tire_health)
	var draft_bonus := draft_level * 6.5 # up to +23 km/h in slipstream!
	var mode_bonus := 1.03 if (is_player and Game.manual) else 1.0 # manual transmission slight edge!
	return (base * wear_pen * mode_bonus) + draft_bonus


func try_shift(dir: int) -> void:
	if not is_player or rolling_start or in_pit or finished:
		return
	var next_g := clampi(gear + dir, 1, 4)
	if next_g == gear:
		return
	var was_down := next_g < gear
	gear = next_g
	backfire_t = 0.14
	_shift_cd = 0.12
	Audio.sfx("shift", -1.0, 0.92 + float(gear) * 0.06)
	if was_down:
		Audio.sfx("backfire", -4.0, randf_range(0.9, 1.1))
		# Daytona downshift drift kick!
		if absf(_steer_smooth) > 0.18 and speed > 30.0:
			drift_dir = signf(_steer_smooth)
			drift_angle = clampf(drift_dir * 0.34, -0.62, 0.62)
	Haptics.shift()
	shifted.emit(gear)


func step_physics(delta: float, all_cars: Array[CarController], player_car: CarController) -> void:
	if eliminated:
		speed = move_toward(speed, 0.0, delta * 35.0)
		_sync_transform(delta, 0.0, true, 0.0)
		return

	if _shift_cd > 0.0:
		_shift_cd -= delta
	if backfire_t > 0.0:
		backfire_t -= delta
	if _taunt_cd > 0.0:
		_taunt_cd -= delta
	if drift_boost_t > 0.0:
		drift_boost_t -= delta

	var sample := track.sample(s)
	var hw: float = sample.width
	var curv: float = sample.curv

	# 1. Rolling start cruise or Finished autopilot
	if rolling_start or finished:
		var target_spd := 42.0 if rolling_start else 36.0
		speed = move_toward(speed, target_spd, delta * 25.0)
		var target_lat := lat
		if finished:
			target_lat = move_toward(lat, 0.0, delta * 4.0)
		heading = lerpf(heading, 0.0, delta * 6.0)
		drift_angle = lerpf(drift_angle, 0.0, delta * 8.0)
		drift_dir = 0.0
		drift_time = 0.0
		_advance_s(speed * delta)
		lat = target_lat
		rpm = clampf(speed / 90.0 + 0.2, 0.25, 0.85)
		_sync_transform(delta, 0.0, false, 0.0)
		if is_player:
			_update_player_audio_and_haptics(delta, 0.0, false)
		return

	# 2. Pit stop state machine (player)
	if in_pit:
		_step_pit(delta)
		return

	# 3. Gather inputs (Player vs AI)
	var throttle := 0.0
	var brake := 0.0
	var steer_in := 0.0

	if is_player:
		throttle = Game.get_throttle()
		brake = Game.get_brake()
		steer_in = Game.get_steer()
		if Game.manual:
			if Input.is_action_just_pressed("shift_up"):
				try_shift(1)
			elif Input.is_action_just_pressed("shift_down"):
				try_shift(-1)
	else:
		var ai := _compute_ai(delta, sample, all_cars, player_car)
		throttle = ai.x
		brake = ai.y
		steer_in = ai.z

	_steer_smooth = lerpf(_steer_smooth, steer_in, clampf(delta * 14.0, 0.0, 1.0))

	# 4. Slipstream / drafting calculation
	var target_draft := 0.0
	for other in all_cars:
		if other == self or other.eliminated or other.in_pit:
			continue
		var ds := other.s - s
		if ds < -track.length * 0.5:
			ds += track.length
		elif ds > track.length * 0.5:
			ds -= track.length
		if ds > 4.5 and ds < 34.0 and absf(other.lat - lat) < 3.0 and speed > 45.0:
			var d_strength := (1.0 - (ds - 4.5) / 29.5) * (1.0 - absf(other.lat - lat) / 3.0)
			target_draft = maxf(target_draft, d_strength)
	draft_level = lerpf(draft_level, target_draft, clampf(delta * 4.0, 0.0, 1.0))

	# 5. Longitudinal acceleration, gears & RPM
	var max_v := top_speed_mps() + (5.5 if drift_boost_t > 0.0 else 0.0)
	var g_max_v: float = max_v * GEAR_MAX[gear]
	var g_min_v: float = max_v * GEAR_MIN[gear]

	# Automatic transmission logic
	if (not is_player) or (not Game.manual):
		if gear < 4 and speed > max_v * (GEAR_MAX[gear] - 0.035):
			gear += 1
			if is_player:
				backfire_t = 0.10
				Audio.sfx("shift", -3.0, 0.92 + float(gear) * 0.06)
				Haptics.shift()
				shifted.emit(gear)
		elif gear > 1 and speed < max_v * (GEAR_MIN[gear] + 0.02):
			gear -= 1
			if is_player:
				Audio.sfx("shift", -5.0, 0.85 + float(gear) * 0.06)
				shifted.emit(gear)

	var accel_rate := 24.0 * float(spec.accel)
	# Torque curve peaks in mid-high RPM of current gear
	var gear_prog := clampf((speed - g_min_v) / maxf(g_max_v - g_min_v, 5.0), 0.0, 1.25)
	var torque := 1.15 - absf(gear_prog - 0.65) * 0.55
	if speed > g_max_v:
		torque = -0.35 # rev limiter!
	if not is_player:
		accel_rate *= _ai_skill

	var accel := throttle * accel_rate * torque + (14.0 if drift_boost_t > 0.0 else 0.0)
	accel -= brake * 52.0
	# Aerodynamic drag + low drift drag (makes powersliding genuinely rewarding!)
	var drag := (speed * speed) * 0.00145 + 1.8
	if on_offroad:
		drag += speed * 0.65
	if absf(drift_angle) > 0.14:
		drag += absf(drift_angle) * speed * 0.045
	speed = clampf(speed + (accel - drag) * delta, 0.0, max_v * 1.08)

	rpm = clampf(0.22 + gear_prog * 0.78, 0.18, 1.04)

	# 6. Player-driven Daytona arcade steering & controllable powerslide/drift!
	var grip := float(spec.grip) * lerpf(0.78, 1.0, tire_health)
	var handling := float(spec.handling)
	var spd_ratio := clampf(speed / 88.0, 0.0, 1.15)
	var bank_sin := sin(sample.bank)
	var bank_grip := 1.0 + absf(bank_sin) * 0.45

	# Direct player steering yaw rate
	var steer_turn := _steer_smooth * (1.75 * handling) * lerpf(1.25, 0.78, spd_ratio)

	# Natural rotation of track frame along curves (zero force on straights!)
	var track_rot := curv * speed * 0.86
	if curv * bank_sin < 0.0:
		# Properly banked corner naturally eases centrifugal outward swing
		track_rot *= (1.0 - absf(bank_sin) * 0.35)

	# Initiate / sustain authentic Daytona powerslide drift
	var brake_drift := (brake > 0.12 and absf(_steer_smooth) > 0.20 and speed > 26.0)
	var corner_drift := (absf(_steer_smooth) > 0.72 and absf(curv) > 0.0024 and speed > 44.0 * grip / bank_grip)
	if drift_dir == 0.0:
		if brake_drift or corner_drift:
			drift_dir = signf(_steer_smooth)
			drift_time = 0.0
	else:
		drift_time += delta
		var steer_into := _steer_smooth * drift_dir
		var target_slip := clampf((0.36 + steer_into * 0.24) * drift_dir, -0.64, 0.64)
		drift_angle = lerpf(drift_angle, target_slip, clampf(delta * 5.2, 0.0, 1.0))
		steer_turn += drift_dir * (0.48 + maxf(0.0, steer_into) * 0.32) * handling
		# Exit cleanly on counter-steer past neutral, straightening on exit, or slowing down
		var exit_counter := steer_into < -0.55
		var exit_straight := (absf(_steer_smooth) < 0.12 and absf(curv) < 0.0018 and brake <= 0.12)
		if exit_counter or exit_straight or speed < 22.0:
			if drift_time > 0.55 and speed > 38.0 and is_player:
				drift_boost_t = 0.65
				Audio.sfx("overtake", -8.0, 1.25)
				Haptics.pulse(35, 0.65, 2)
			drift_dir = 0.0
			drift_time = 0.0

	if drift_dir == 0.0:
		drift_angle = lerpf(drift_angle, 0.0, clampf(delta * 7.5, 0.0, 1.0))

	# Pure heading integration (no auto-driving snap!)
	heading += (steer_turn - track_rot) * delta
	if absf(_steer_smooth) < 0.08 and drift_dir == 0.0:
		heading = lerpf(heading, 0.0, clampf(delta * 2.2, 0.0, 1.0))
	heading = lerpf(heading, clampf(heading, -0.55, 0.55), clampf(delta * 1.6, 0.0, 1.0))
	heading = clampf(heading, -0.82, 0.82)

	# Honest lateral motion directly from car heading & speed
	var lat_vel := sin(heading) * speed
	lat += lat_vel * delta

	# 7. Strict pit lane entry check (ONLY inside open entry mouth before dividing wall!)
	var in_mouth := track.is_pit_entry_mouth(s)
	if is_player and in_mouth:
		if (lat * track.pit_side) > (hw + 0.85):
			_enter_pit()
			return

	# 8. Curbs, off-road & SAFER wall boundaries
	on_curb = absf(curv) > 0.0022 and absf(lat) > (hw - 1.2) and absf(lat) < (hw + 1.6)
	on_offroad = absf(lat) > (hw + 0.8) and not on_curb and not in_mouth
	var wall_limit := hw + 1.35
	scraping_wall = false
	var on_pit_side := (lat * track.pit_side) > 0.0
	var active_limit := (absf(track.pit_lane_center(s)) + 4.5) if (is_player and in_mouth and on_pit_side) else wall_limit
	if absf(lat) > active_limit:
		var hit_side := signf(lat)
		lat = hit_side * active_limit
		var impact := clampf(absf(lat_vel) / 14.0, 0.1, 1.0)
		speed *= (1.0 - impact * 0.16)
		heading *= 0.35
		drift_angle *= 0.4
		drift_dir = 0.0
		scraping_wall = true
		body_health = maxf(0.15, body_health - impact * 0.05)
		if is_player and impact > 0.25:
			Audio.sfx("crash_light", -3.0, randf_range(0.9, 1.1))
			Haptics.crash(impact * 0.65)

	# Tire & fuel wear
	var wear_mult := 1.0 if Game.mode == Game.Mode.ENDURANCE else 0.55
	var wear_rate := (0.0012 + absf(drift_angle) * 0.011 + (0.0035 if on_curb else 0.0)) * wear_mult
	tire_health = maxf(0.15, tire_health - wear_rate * delta)
	if Game.mode == Game.Mode.ENDURANCE:
		fuel = maxf(0.05, fuel - 0.0016 * delta)

	# Advance along track
	_advance_s(cos(heading) * speed * delta)

	# Visual update
	var roll := clampf(-_steer_smooth * 0.08 - drift_angle * 0.16, -0.16, 0.16)
	var pitch := clampf((brake * 0.055) - (throttle * 0.032), -0.055, 0.075)
	_sync_transform(delta, _steer_smooth, brake > 0.15, 0.0, roll, pitch)

	if is_player:
		_update_player_audio_and_haptics(delta, brake, throttle > 0.2)


func _advance_s(ds: float) -> void:
	s = track.wrap_s(s + ds)
	total_s += ds


func _enter_pit() -> void:
	in_pit = true
	pit_state = 1
	pit_timer = 0.0
	Audio.voice("vo_pit_in")
	Haptics.pulse(50, 0.6, 3)
	pit_started.emit()


func _step_pit(delta: float) -> void:
	var target_lat := track.pit_lane_center(s)
	var lift := 0.0
	match pit_state:
		1: # Cruise down pit lane toward the yellow pit box
			speed = move_toward(speed, 24.0, delta * 35.0)
			lat = lerpf(lat, target_lat, clampf(delta * 5.0, 0.0, 1.0))
			heading = lerpf(heading, 0.0, delta * 8.0)
			drift_angle = lerpf(drift_angle, 0.0, delta * 8.0)
			_advance_s(speed * delta)
			var dist_box := track.pit_box_s - s
			if dist_box < -track.length * 0.5:
				dist_box += track.length
			elif dist_box > track.length * 0.5:
				dist_box -= track.length
			if absf(dist_box) < 2.2 or dist_box < 0.0:
				s = track.pit_box_s
				speed = 0.0
				pit_state = 2
				pit_timer = 0.0
				Audio.sfx("jack", -1.0)
				Haptics.pulse(70, 0.85, 4)
		2: # Rapid 2.2s Daytona pit service!
			pit_timer += delta
			var dur := 2.2
			var t := clampf(pit_timer / dur, 0.0, 1.0)
			# Car lifts on jack between 0.18 and 0.78
			if t > 0.18 and t < 0.78:
				lift = 0.24
				if absf(t - 0.28) < delta * 1.1 or absf(t - 0.55) < delta * 1.1:
					Audio.sfx("air_wrench", -2.0, randf_range(0.95, 1.08))
					Haptics.air_wrench()
			tire_health = lerpf(tire_health, 1.0, clampf(delta * 2.5, 0.0, 1.0))
			body_health = lerpf(body_health, 1.0, clampf(delta * 2.5, 0.0, 1.0))
			fuel = lerpf(fuel, 1.0, clampf(delta * 2.5, 0.0, 1.0))
			if pit_timer >= dur:
				tire_health = 1.0
				body_health = 1.0
				fuel = 1.0
				pit_state = 3
				Audio.sfx("pit_go", 0.0)
				Audio.voice("vo_pit_out")
				Haptics.green_flag()
				pit_finished.emit()
		3: # Launch out of pit lane and rejoin track
			speed = move_toward(speed, 56.0, delta * 36.0)
			lat = lerpf(lat, target_lat, clampf(delta * 4.0, 0.0, 1.0))
			_advance_s(speed * delta)
			if track.pit_blend(s) < 0.08:
				in_pit = false
				pit_state = 0
				gear = 3
	rpm = clampf(0.25 + speed / 80.0, 0.22, 0.9)
	_sync_transform(delta, 0.0, pit_state == 2, lift)
	if is_player:
		_update_player_audio_and_haptics(delta, 0.0, pit_state == 3)


func _compute_ai(delta: float, sample: Dictionary, all_cars: Array[CarController], player_car: CarController) -> Vector3:
	# Returns Vector3(throttle, brake, steer)
	var hw: float = sample.width
	_ai_lane_timer -= delta
	if _ai_lane_timer <= 0.0:
		_ai_lane_timer = randf_range(2.2, 5.5)
		_ai_lane = randf_range(-0.62, 0.62)

	var desired_lat := _ai_lane * (hw - 2.2)

	# Rivals actively hunt slipstream or block the player!
	if is_rival and player_car and not player_car.in_pit:
		var ds_p := player_car.s - s
		if ds_p < -track.length * 0.5:
			ds_p += track.length
		elif ds_p > track.length * 0.5:
			ds_p -= track.length
		if ds_p > 5.0 and ds_p < 32.0:
			# Draft behind player to slingshot past!
			desired_lat = player_car.lat
		elif ds_p < -2.0 and ds_p > -18.0 and _ai_aggr > 0.55:
			# Defend / block player's line!
			desired_lat = lerpf(desired_lat, player_car.lat, _ai_aggr * 0.85)
		elif absf(ds_p) <= 4.5 and absf(player_car.lat - lat) < 3.4 and _ai_aggr > 0.85:
			# Aggressive side-by-side squeeze (Mad Dog Kruger style!)
			desired_lat = player_car.lat + signf(lat - player_car.lat) * 2.15

	# Avoid slower cars directly ahead
	for other in all_cars:
		if other == self or other.eliminated or other.in_pit:
			continue
		var ds := other.s - s
		if ds < -track.length * 0.5:
			ds += track.length
		elif ds > track.length * 0.5:
			ds -= track.length
		if ds > 2.0 and ds < 18.0 and absf(other.lat - lat) < 2.6:
			var pass_dir := -1.0 if other.lat > 0.0 else 1.0
			desired_lat = clampf(other.lat + pass_dir * 3.8, -(hw - 2.0), hw - 2.0)

	# Gentle rubber-banding so races stay competitive without gluing rivals to P1-P6!
	var pace_mult := _ai_skill
	if player_car and not player_car.in_pit:
		var gap := total_s - player_car.total_s
		if is_rival:
			if gap > 160.0:
				pace_mult *= 0.96
			elif gap < -120.0:
				pace_mult *= 1.03
		else:
			if gap > 220.0:
				pace_mult *= 0.94
			elif gap < -160.0:
				pace_mult *= 1.02

	# Look ahead for sharp corners to brake appropriately
	var ahead := track.sample(s + 45.0)
	var sharp := maxf(absf(sample.curv), absf(ahead.curv))
	var corner_cap := 98.0
	if sharp > 0.009:
		corner_cap = 54.0
	elif sharp > 0.005:
		corner_cap = 70.0
	var target_spd := top_speed_mps() * pace_mult
	target_spd = minf(target_spd, corner_cap)

	var throttle := 1.0 if speed < target_spd else 0.2
	var brake := clampf((speed - target_spd - 4.0) / 15.0, 0.0, 0.85)
	# Smooth PD heading controller so AI holds racing lines cleanly without snaking
	var desired_heading := clampf((desired_lat - lat) * 0.055, -0.45, 0.45)
	var steer := clampf((desired_heading - heading) * 3.2 + sample.curv * speed * 0.45, -1.0, 1.0)
	return Vector3(throttle, brake, steer)


func _sync_transform(delta: float, steer_v: float, braking: bool, lift_y: float, roll := 0.0, pitch := 0.0) -> void:
	var d := track.sample(s)
	var world_pos: Vector3 = d.pos + d.right * lat + d.up * 0.04
	var b := Basis(d.right, d.up, -d.fwd)
	# Apply heading + bold Daytona visual drift slip angle around track up axis
	var yaw := -(heading + drift_angle * 0.92)
	b = b.rotated(d.up, yaw)
	global_transform = Transform3D(b, world_pos)
	visual.update_visual(delta, speed, steer_v, braking, absf(drift_angle) * 2.1, roll, pitch, lift_y, backfire_t)


func _update_player_audio_and_haptics(delta: float, brake: float, throttling: bool) -> void:
	var sdb := Audio.sfx_db()
	# Dual-layer V8 stock car engine crossfade (low rumble -> high scream)
	var pitch := 0.58 + rpm * 1.15 + float(gear) * 0.07
	if _snd_eng_low and _snd_eng_low.stream:
		_snd_eng_low.pitch_scale = clampf(pitch, 0.45, 2.2)
		_snd_eng_low.volume_db = lerpf(-8.0, -20.0, rpm) + sdb
	if _snd_eng_high and _snd_eng_high.stream:
		_snd_eng_high.pitch_scale = clampf(pitch * 0.92, 0.45, 2.4)
		_snd_eng_high.volume_db = lerpf(-28.0, -5.0, rpm) + sdb

	# Tire screech + Drift haptics
	var drift_i := clampf((absf(drift_angle) - 0.09) * 3.2, 0.0, 1.0) * clampf(speed / 35.0, 0.0, 1.0)
	if _snd_screech and _snd_screech.stream:
		_snd_screech.volume_db = lerpf(-60.0, -8.0, drift_i) + sdb
		_snd_screech.pitch_scale = 0.88 + drift_i * 0.25
	if drift_i > 0.12:
		Haptics.feed(Haptics.Ch.DRIFT, drift_i)

	# Curb rumble + Curb haptics
	var curb_i := clampf(speed / 55.0, 0.2, 1.0) if on_curb else 0.0
	if _snd_curb and _snd_curb.stream:
		_snd_curb.volume_db = (lerpf(-16.0, -4.0, curb_i) if on_curb else -70.0) + sdb
		_snd_curb.pitch_scale = 0.75 + curb_i * 0.65
	if on_curb and speed > 10.0:
		Haptics.feed(Haptics.Ch.CURB, curb_i)

	# Braking haptics
	if brake > 0.12 and speed > 12.0:
		Haptics.feed(Haptics.Ch.BRAKE, brake * clampf(speed / 70.0, 0.25, 1.0))

	# Offroad gravel/grass
	if _snd_offroad and _snd_offroad.stream:
		_snd_offroad.volume_db = (-10.0 if (on_offroad and speed > 6.0) else -70.0) + sdb
	if on_offroad and speed > 8.0:
		Haptics.feed(Haptics.Ch.OFFROAD, clampf(speed / 50.0, 0.3, 1.0))

	# Wall scrape
	if _snd_scrape and _snd_scrape.stream:
		_snd_scrape.volume_db = (-8.0 if (scraping_wall and speed > 8.0) else -70.0) + sdb

	# High-speed wind rush
	var wind_i := clampf((speed - 42.0) / 50.0, 0.0, 1.0)
	if _snd_wind and _snd_wind.stream:
		_snd_wind.volume_db = lerpf(-60.0, -10.0, wind_i) + sdb
		_snd_wind.pitch_scale = 0.8 + wind_i * 0.45

	# Slipstream whoosh & subtle vibration
	if _snd_draft and _snd_draft.stream:
		_snd_draft.volume_db = lerpf(-60.0, -10.0, draft_level) + sdb
	if draft_level > 0.25:
		Haptics.feed(Haptics.Ch.DRAFT, draft_level)

	# Subtle redline vibration
	if rpm > 0.96 and throttling:
		Haptics.feed(Haptics.Ch.LIMITER, 0.8)
