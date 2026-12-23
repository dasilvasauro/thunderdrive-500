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
const GEAR_TORQUE := [0.0, 1.35, 1.08, 0.86, 0.68]

var track: TrackData.BakedTrack
var spec: Dictionary
var livery: Dictionary
var visual: CarVisual
var rules: Dictionary = {}

var is_player := false
var is_cpu_demo := false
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
var dmg_front := 1.0
var dmg_rear := 1.0
var dmg_left := 1.0
var dmg_right := 1.0
var fuel := 1.0         # used when fuel_enabled

# State flags
var rolling_start := true
var eliminated := false
var destroyed := false
var finished := false
var in_pit := false
var pit_state := 0      # 0=none, 1=approaching box, 2=servicing, 3=exiting
var pit_timer := 0.0
var draft_level := 0.0  # 0..1 slipstream boost
var drift_dir := 0.0    # -1 left drift, +1 right drift, 0 grip
var drift_time := 0.0
var drift_boost_t := 0.0
var spin_buildup := 0.0 # 0..1 risk of spinning out when overcooking drift
var spin_timer := 0.0   # >0 during active 360° arcade spin-out
var spin_dir := 0.0
var lat_bump_vel := 0.0 # elastic lateral rebound velocity
var _wall_hit_cd := 0.0
var _hard_steer_t := 0.0
var on_curb := false
var on_offroad := false
var scraping_wall := false
var backfire_t := 0.0
var _shift_cd := 0.0
var _steer_smooth := 0.0
var _ai_base_lane := 0.0
var _ai_lane := 0.0
var _ai_lane_timer := 0.0
var _ai_skill := 0.95
var _ai_aggr := 0.5
var _ai_pit_lap := 999
var pit_slot := 1
var pit_manager: Node = null
var _ai_wants_pit := false
var _ai_pit_cd := 0.0
var _ai_pit_thresh := 0.36
var _ai_wear_mult := 1.0
var _wobble_t := 0.0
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


func apply_zone_damage(zone: String, amount: float) -> void:
	if not bool(rules.get("damage_enabled", true)) or destroyed or amount <= 0.0:
		return
	var floor_v := 0.0 if bool(rules.get("destruction_enabled", false)) else 0.15
	body_health = maxf(floor_v, body_health - amount)
	var main_hit := amount * 2.1
	var splash := amount * 0.35
	match zone:
		"front":
			dmg_front = clampf(dmg_front - main_hit, 0.0, 1.0)
			dmg_left = clampf(dmg_left - splash, 0.0, 1.0)
			dmg_right = clampf(dmg_right - splash, 0.0, 1.0)
		"rear":
			dmg_rear = clampf(dmg_rear - main_hit, 0.0, 1.0)
			dmg_left = clampf(dmg_left - splash, 0.0, 1.0)
			dmg_right = clampf(dmg_right - splash, 0.0, 1.0)
		"left":
			dmg_left = clampf(dmg_left - main_hit, 0.0, 1.0)
			dmg_front = clampf(dmg_front - splash, 0.0, 1.0)
			dmg_rear = clampf(dmg_rear - splash, 0.0, 1.0)
		"right":
			dmg_right = clampf(dmg_right - main_hit, 0.0, 1.0)
			dmg_front = clampf(dmg_front - splash, 0.0, 1.0)
			dmg_rear = clampf(dmg_rear - splash, 0.0, 1.0)
		_:
			dmg_front = clampf(dmg_front - amount, 0.0, 1.0)
			dmg_rear = clampf(dmg_rear - amount, 0.0, 1.0)
			dmg_left = clampf(dmg_left - amount, 0.0, 1.0)
			dmg_right = clampf(dmg_right - amount, 0.0, 1.0)


func setup(baked: TrackData.BakedTrack, p_car_idx: int, p_livery: Dictionary,
		p_is_player: bool, p_driver_name: String, p_rival: Dictionary = {}, p_grid_frac := -1.0, p_rules: Dictionary = {}) -> void:
	track = baked
	car_index = p_car_idx
	spec = CarsData.CARS[clampi(p_car_idx, 0, CarsData.CARS.size() - 1)]
	livery = p_livery
	is_player = p_is_player
	driver_name = p_driver_name
	is_rival = not p_rival.is_empty()
	rival_data = p_rival
	rules = p_rules if not p_rules.is_empty() else {
		"damage_enabled": true,
		"destruction_enabled": false,
		"pit_enabled": true,
		"fuel_enabled": false,
	}

	visual = CarVisual.new()
	visual.show_ai_status = (not is_player or is_cpu_demo)
	visual.build(int(spec.model), livery, rival_data.name if is_rival else "")
	add_child(visual)

	if not is_player or is_cpu_demo:
		var diff := Game.difficulty()
		var base_pace: float = CarsData.DIFF_PACE[diff]
		var gf := p_grid_frac if p_grid_frac >= 0.0 else randf()
		if is_rival:
			_ai_skill = base_pace * float(rival_data.skill)
			_ai_aggr = clampf(float(rival_data.aggr) * CarsData.DIFF_AGGR[diff], 0.25, 1.0)
		else:
			# Wide 4-tier skill stratification so the pack genuinely spreads across the circuit
			var raw_skill := 0.94
			if gf < 0.22:
				raw_skill = randf_range(1.03, 1.09)
			elif gf < 0.52:
				raw_skill = randf_range(0.96, 1.02)
			elif gf < 0.80:
				raw_skill = randf_range(0.89, 0.95)
			else:
				raw_skill = randf_range(0.80, 0.88)
			_ai_skill = base_pace * raw_skill
			_ai_aggr = randf_range(0.22, 0.65) * CarsData.DIFF_AGGR[diff]
		_ai_wear_mult = randf_range(0.85, 1.20)
		_ai_pit_thresh = randf_range(0.28, 0.46)
		_ai_base_lane = lerpf(-0.74, 0.74, fmod(gf * 5.37 + 0.17, 1.0))
		_ai_lane = _ai_base_lane
		_ai_lane_timer = randf_range(1.8, 5.2)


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
	var human := is_player and not is_cpu_demo
	var body_pen := lerpf(0.74, 1.0, body_health)
	var front_pen := lerpf(0.90, 1.0, dmg_front)
	var tire_pen := lerpf(0.84, 1.0, tire_health)
	var fuel_pen := 0.78 if (bool(rules.get("fuel_enabled", false)) and fuel <= 0.05) else 1.0
	var draft_bonus := draft_level * 6.8 # up to +24 km/h in slipstream!
	var mode_bonus := 1.03 if (human and Game.manual) else 1.0
	var ai_mult := 1.0 if human else clampf(_ai_skill, 0.78, 1.16)
	return (base * body_pen * front_pen * tire_pen * fuel_pen * mode_bonus * ai_mult) + draft_bonus


func try_shift(dir: int) -> void:
	if not is_player or is_cpu_demo or rolling_start or in_pit or finished or destroyed:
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
		# Daytona downshift drift kick (requires deliberate steer!)
		if absf(_steer_smooth) > 0.24 and speed > 34.0 and spin_timer <= 0.0:
			drift_dir = signf(_steer_smooth)
			drift_angle = clampf(drift_dir * 0.28, -0.54, 0.54)
	Haptics.shift()
	shifted.emit(gear)


func step_physics(delta: float, all_cars: Array[CarController], player_car: CarController) -> void:
	if destroyed:
		speed = 0.0
		return
	if eliminated:
		speed = move_toward(speed, 0.0, delta * 35.0)
		_sync_transform(delta, 0.0, true, 0.0)
		return

	var human := is_player and not is_cpu_demo

	if _shift_cd > 0.0:
		_shift_cd -= delta
	if backfire_t > 0.0:
		backfire_t -= delta
	if _taunt_cd > 0.0:
		_taunt_cd -= delta
	if drift_boost_t > 0.0:
		drift_boost_t -= delta
	if _wall_hit_cd > 0.0:
		_wall_hit_cd -= delta
	if _ai_pit_cd > 0.0:
		_ai_pit_cd = maxf(0.0, _ai_pit_cd - delta)
	_wobble_t += delta
	lat_bump_vel = move_toward(lat_bump_vel, 0.0, delta * 24.0)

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
		spin_buildup = 0.0
		spin_timer = 0.0
		_advance_s(speed * delta)
		lat = target_lat
		rpm = clampf(speed / 90.0 + 0.2, 0.25, 0.85)
		_sync_transform(delta, 0.0, false, 0.0)
		if human:
			_update_player_audio_and_haptics(delta, 0.0, false)
		return

	# 2. Pit stop state machine (shared by human player and AI cars!)
	if in_pit:
		_step_pit(delta)
		return

	var pit_allowed := bool(rules.get("pit_enabled", true))
	var dmg_on := bool(rules.get("damage_enabled", true))
	var fuel_on := bool(rules.get("fuel_enabled", false))
	if (not human) and (not is_cpu_demo) and pit_allowed and (dmg_on or fuel_on):
		var fuel_v := fuel if fuel_on else 1.0
		var body_v := body_health if dmg_on else 1.0
		var tire_v := tire_health if dmg_on else 1.0
		if (not _ai_wants_pit) and _ai_pit_cd <= 0.0 and minf(body_v, minf(tire_v, fuel_v)) < _ai_pit_thresh:
			_ai_wants_pit = true

	# 3. Gather inputs (Human Player vs AI / Demo CPU)
	var throttle := 0.0
	var brake := 0.0
	var steer_in := 0.0

	if human:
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

	_steer_smooth = lerpf(_steer_smooth, steer_in, clampf(delta * 11.5, 0.0, 1.0))

	# 4. Slipstream / drafting calculation
	var target_draft := 0.0
	for other in all_cars:
		if other == self or other.eliminated or other.in_pit or other.destroyed:
			continue
		var ds := other.s - s
		if ds < -track.length * 0.5:
			ds += track.length
		elif ds > track.length * 0.5:
			ds -= track.length
		if ds > 4.5 and ds < 36.0 and absf(other.lat - lat) < 3.1 and speed > 42.0:
			var d_strength := (1.0 - (ds - 4.5) / 31.5) * (1.0 - absf(other.lat - lat) / 3.1)
			target_draft = maxf(target_draft, d_strength)
	draft_level = lerpf(draft_level, target_draft, clampf(delta * 4.0, 0.0, 1.0))

	# 5. Progressive longitudinal acceleration, gears & RPM
	var max_v := top_speed_mps() + (5.5 if drift_boost_t > 0.0 else 0.0)
	var g_max_v: float = max_v * GEAR_MAX[gear]
	var g_min_v: float = max_v * GEAR_MIN[gear]

	if (not human) or (not Game.manual):
		if gear < 4 and speed > max_v * (GEAR_MAX[gear] - 0.035):
			gear += 1
			if human:
				backfire_t = 0.10
				Audio.sfx("shift", -3.0, 0.92 + float(gear) * 0.06)
				Haptics.shift()
				shifted.emit(gear)
		elif gear > 1 and speed < max_v * (GEAR_MIN[gear] + 0.02):
			gear -= 1
			if human:
				Audio.sfx("shift", -5.0, 0.85 + float(gear) * 0.06)
				shifted.emit(gear)

	var body_accel_mult := lerpf(0.68, 1.0, body_health)
	var brake_eff := lerpf(0.62, 1.0, minf(tire_health, dmg_front))
	var accel_rate := (15.0 if human else 16.2 * maxf(0.85, _ai_skill)) * float(spec.accel) * float(GEAR_TORQUE[gear]) * body_accel_mult
	var gear_prog := clampf((speed - g_min_v) / maxf(g_max_v - g_min_v, 5.0), 0.0, 1.25)
	var torque := 1.08 - absf(gear_prog - 0.62) * 0.42
	if speed > g_max_v:
		torque = -0.35

	var accel := throttle * accel_rate * torque + draft_level * 4.2 + (11.0 if drift_boost_t > 0.0 else 0.0)
	accel -= brake * 52.0 * brake_eff
	var drag := (speed * speed) * 0.00090 + 1.10
	if on_offroad:
		drag += speed * 0.65
	if absf(drift_angle) > 0.14:
		drag += absf(drift_angle) * speed * 0.04
	if spin_timer > 0.0:
		speed = move_toward(speed, maxf(18.0, speed * 0.55), delta * 26.0)
	else:
		speed = clampf(speed + (accel - drag) * delta, 0.0, max_v * 1.06)

	rpm = clampf(0.22 + gear_prog * 0.78, 0.18, 1.04)

	# 6. Pure player steering, damage pull/wobble, calm drift & skill-based 360° spin-out!
	var grip := float(spec.grip) * lerpf(0.56, 1.0, tire_health) * lerpf(0.78, 1.0, dmg_rear)
	var handling := float(spec.handling) * lerpf(0.74, 1.0, body_health) * lerpf(0.78, 1.0, tire_health)
	var spd_ratio := clampf(speed / 88.0, 0.0, 1.15)
	var bank_sin := sin(sample.bank)
	var bank_grip := 1.0 + absf(bank_sin) * 0.45

	var visual_spin_yaw := 0.0
	var steer_turn := 0.0
	var track_rot := curv * speed
	if curv * bank_sin < 0.0:
		track_rot *= (1.0 - absf(bank_sin) * 0.28)

	if spin_timer > 0.0:
		spin_timer = maxf(0.0, spin_timer - delta)
		heading = lerpf(heading, 0.0, clampf(delta * 3.0, 0.0, 1.0))
		drift_angle = 0.0
		visual_spin_yaw = spin_dir * (1.0 - spin_timer / 1.15) * TAU
		if spin_timer <= 0.0:
			drift_dir = 0.0
			drift_time = 0.0
			spin_buildup = 0.0
	else:
		steer_turn = _steer_smooth * (1.72 * handling) * lerpf(1.22, 0.78, spd_ratio)

		if human:
			# Damaged suspension pulls toward broken side & shakes wheel below 45% health!
			var align_pull := (dmg_left - dmg_right) * 0.24 * clampf(speed / 36.0, 0.0, 1.0)
			steer_turn += align_pull
			if body_health < 0.45 and speed > 18.0:
				var wob_sev := 0.45 - body_health
				steer_turn += sin(_wobble_t * 17.0) * wob_sev * 0.28
				Haptics.feed(Haptics.Ch.CURB, wob_sev * 0.55)

			if absf(_steer_smooth) > 0.84 and absf(curv) > 0.0032 and speed > 52.0 * grip / bank_grip:
				_hard_steer_t += delta
			else:
				_hard_steer_t = move_toward(_hard_steer_t, 0.0, delta * 3.0)

			var brake_drift := (brake > 0.16 and absf(_steer_smooth) > 0.35 and speed > 32.0)
			var corner_drift := (_hard_steer_t >= 0.30)
			if drift_dir == 0.0:
				spin_buildup = maxf(0.0, spin_buildup - delta * 2.5)
				if brake_drift or corner_drift:
					drift_dir = signf(_steer_smooth)
					drift_time = 0.0
			else:
				drift_time += delta
				var steer_into := _steer_smooth * drift_dir
				var target_slip := clampf((0.30 + steer_into * 0.20) * drift_dir, -0.54, 0.54)
				drift_angle = lerpf(drift_angle, target_slip, clampf(delta * 3.8, 0.0, 1.0))
				steer_turn += drift_dir * (0.38 + maxf(0.0, steer_into) * 0.26) * handling

				# Reckless full-lock throttle without counter-steering builds spin-out faster when damaged!
				if steer_into > 0.78 and throttle > 0.72 and speed > 44.0:
					var tire_risk := maxf(0.0, (0.65 - tire_health) * 1.15) + maxf(0.0, (0.70 - dmg_rear) * 0.85)
					spin_buildup = minf(1.0, spin_buildup + delta * (0.58 + tire_risk))
				else:
					spin_buildup = maxf(0.0, spin_buildup - delta * (1.55 if steer_into < 0.0 else 0.95))

				if spin_buildup >= 1.0:
					spin_timer = 1.15
					spin_dir = drift_dir
					spin_buildup = 0.0
					drift_dir = 0.0
					drift_time = 0.0
					Audio.sfx("crash_light", -4.0, 0.75)
					Haptics.crash(0.7)
				else:
					var exit_counter := steer_into < -0.42
					var exit_straight := (absf(_steer_smooth) < 0.14 and absf(curv) < 0.0018 and brake <= 0.14)
					if exit_counter or exit_straight or speed < 22.0:
						if drift_time > 0.60 and speed > 38.0:
							drift_boost_t = 0.65
							Audio.sfx("overtake", -8.0, 1.25)
							Haptics.pulse(35, 0.65, 2)
						drift_dir = 0.0
						drift_time = 0.0
						_hard_steer_t = 0.0
		else:
			drift_dir = 0.0
			drift_time = 0.0
			spin_buildup = 0.0

		if drift_dir == 0.0:
			drift_angle = lerpf(drift_angle, 0.0, clampf(delta * 7.5, 0.0, 1.0))

		# Honest heading integration (zero auto-centering for player!)
		heading += (steer_turn - track_rot) * delta
		heading = clampf(heading, -0.82, 0.82)

	# Honest lateral motion + elastic bump rebound velocity
	var lat_vel := sin(heading) * speed
	lat += (lat_vel + lat_bump_vel) * delta

	# 7. Strict pit lane entry with MAX_PIT_CARS slot check (shared by player & AI!)
	var in_mouth := pit_allowed and track.is_pit_entry_mouth(s)
	if human and in_mouth and spin_timer <= 0.0:
		if (lat * track.pit_side) > (hw + 3.2) and (heading * track.pit_side) > -0.15:
			var got_slot := 1
			if pit_manager and pit_manager.has_method("request_pit_slot"):
				got_slot = int(pit_manager.request_pit_slot(self))
			if got_slot >= 0:
				pit_slot = got_slot
				_enter_pit()
				return
			else:
				if pit_manager and pit_manager.has_method("notify_pit_full_reject"):
					pit_manager.notify_pit_full_reject()
				lat = track.pit_side * (hw + 0.9)
				lat_bump_vel = -track.pit_side * 6.5
				heading = -track.pit_side * 0.14
	elif (not human) and (not is_cpu_demo) and in_mouth and _ai_wants_pit:
		var ai_slot := -1
		if pit_manager and pit_manager.has_method("request_pit_slot"):
			ai_slot = int(pit_manager.request_pit_slot(self))
		if ai_slot >= 0:
			pit_slot = ai_slot
			_ai_wants_pit = false
			_enter_pit()
			return
		else:
			_ai_pit_cd = 6.0

	# 8. Curbs, off-road & elastic SAFER wall boundaries
	on_curb = absf(curv) > 0.0022 and absf(lat) > (hw - 1.2) and absf(lat) < (hw + 1.6)
	on_offroad = absf(lat) > (hw + 0.8) and not on_curb and not in_mouth
	var wall_limit := hw + 1.35
	scraping_wall = false
	var on_pit_side := (lat * track.pit_side) > 0.0
	var active_limit := (absf(track.pit_lane_center(s)) + 4.5) if (human and in_mouth and on_pit_side) else wall_limit
	if absf(lat) > active_limit:
		var hit_side := signf(lat)
		lat = hit_side * active_limit
		var wall_inward := maxf(0.0, (lat_vel + lat_bump_vel) * hit_side)
		var impact := clampf(wall_inward / 18.0, 0.12, 1.0)
		# Rebound cleanly away from the wall so cars never feel velcroed!
		lat_bump_vel = -hit_side * clampf(wall_inward * 0.55 + 3.8, 3.8, 13.5)
		heading = -hit_side * clampf(absf(heading) * 0.35 + 0.05, 0.05, 0.24)
		speed *= (1.0 - impact * 0.14)
		drift_angle *= 0.35
		drift_dir = 0.0
		spin_buildup = 0.0
		scraping_wall = true
		if _wall_hit_cd <= 0.0:
			_wall_hit_cd = 0.28
			apply_zone_damage("right" if hit_side > 0.0 else "left", impact * 0.016)
			if human and impact > 0.20:
				Audio.sfx("crash_light", -3.0, randf_range(0.9, 1.1))
				Haptics.crash(impact * 0.55)

	# Tire & fuel wear (shared across player & AI cars!)
	var wear_mult := (1.0 if fuel_on else 0.50) * (1.0 if human else _ai_wear_mult)
	var wear_rate := (0.00095 + absf(drift_angle) * 0.0095 + (0.003 if on_curb else 0.0)) * wear_mult
	if dmg_on and not is_cpu_demo:
		tire_health = maxf(0.15, tire_health - wear_rate * delta)
	if fuel_on and not is_cpu_demo:
		fuel = maxf(0.04, fuel - 0.00155 * (1.0 if human else _ai_wear_mult) * delta)

	# Advance along track
	_advance_s(cos(heading) * speed * delta)

	# Visual update
	var roll := clampf(-_steer_smooth * 0.08 - drift_angle * 0.16, -0.16, 0.16)
	var pitch := clampf((brake * 0.055) - (throttle * 0.032), -0.055, 0.075)
	_sync_transform(delta, _steer_smooth, brake > 0.15, 0.0, roll, pitch, visual_spin_yaw)

	if human:
		_update_player_audio_and_haptics(delta, brake, throttle > 0.2)


func _advance_s(ds: float) -> void:
	s = track.wrap_s(s + ds)
	total_s += ds


func _enter_pit() -> void:
	in_pit = true
	pit_state = 1
	pit_timer = 0.0
	spin_buildup = 0.0
	spin_timer = 0.0
	drift_dir = 0.0
	if is_player and not is_cpu_demo:
		Audio.voice("vo_pit_in")
		Haptics.pulse(50, 0.6, 3)
		pit_started.emit()


func _step_pit(delta: float) -> void:
	var human := is_player and not is_cpu_demo
	var stall_s := track.wrap_s(track.pit_box_s + float(pit_slot - 1) * 13.0)
	var target_lat := track.pit_lane_center(s)
	var lift := 0.0
	match pit_state:
		1: # Cruise down pit lane toward the assigned stall (0, 1, or 2)
			speed = move_toward(speed, 24.0, delta * 35.0)
			lat = lerpf(lat, target_lat, clampf(delta * 5.0, 0.0, 1.0))
			heading = lerpf(heading, 0.0, delta * 8.0)
			drift_angle = lerpf(drift_angle, 0.0, delta * 8.0)
			_advance_s(speed * delta)
			var dist_box := stall_s - s
			if dist_box < -track.length * 0.5:
				dist_box += track.length
			elif dist_box > track.length * 0.5:
				dist_box -= track.length
			if absf(dist_box) < 2.2 or dist_box < 0.0:
				s = stall_s
				speed = 0.0
				pit_state = 2
				pit_timer = 0.0
				if human:
					Audio.sfx("jack", -1.0)
					Haptics.pulse(70, 0.85, 4)
		2: # Rapid 2.2s Daytona pit service!
			pit_timer += delta
			var dur := 2.2
			var t := clampf(pit_timer / dur, 0.0, 1.0)
			if t > 0.18 and t < 0.78:
				lift = 0.24
				if human and (absf(t - 0.28) < delta * 1.1 or absf(t - 0.55) < delta * 1.1):
					Audio.sfx("air_wrench", -2.0, randf_range(0.95, 1.08))
					Haptics.air_wrench()
			var repair_k := clampf(delta * 2.5, 0.0, 1.0)
			tire_health = lerpf(tire_health, 1.0, repair_k)
			body_health = lerpf(body_health, 1.0, repair_k)
			dmg_front = lerpf(dmg_front, 1.0, repair_k)
			dmg_rear = lerpf(dmg_rear, 1.0, repair_k)
			dmg_left = lerpf(dmg_left, 1.0, repair_k)
			dmg_right = lerpf(dmg_right, 1.0, repair_k)
			fuel = lerpf(fuel, 1.0, repair_k)
			if pit_timer >= dur:
				tire_health = 1.0
				body_health = 1.0
				dmg_front = 1.0
				dmg_rear = 1.0
				dmg_left = 1.0
				dmg_right = 1.0
				fuel = 1.0
				pit_state = 3
				if human:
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
				_ai_pit_cd = 12.0
				if pit_manager and pit_manager.has_method("release_pit_slot"):
					pit_manager.release_pit_slot(self)
	rpm = clampf(0.25 + speed / 80.0, 0.22, 0.9)
	_sync_transform(delta, 0.0, pit_state == 2, lift)
	if human:
		_update_player_audio_and_haptics(delta, 0.0, pit_state == 3)


func _compute_ai(delta: float, sample: Dictionary, all_cars: Array[CarController], player_car: CarController) -> Vector3:
	var hw: float = sample.width
	_ai_lane_timer -= delta
	if _ai_lane_timer <= 0.0:
		_ai_lane_timer = randf_range(2.2, 5.5)
		_ai_lane = clampf(_ai_base_lane + randf_range(-0.24, 0.24), -0.78, 0.78)

	var desired_lat := _ai_lane * (hw - 2.2)

	# Steer smoothly toward pit entry side when AI needs a stop
	if _ai_wants_pit and not is_cpu_demo:
		var app_d := track.pit_approach_dist(s)
		if app_d >= -40.0 and app_d < 220.0:
			desired_lat = track.pit_side * (hw - 2.0)

	# Rivals hunt slipstream or defend against the human player (skip in Demo mode)
	if (not _ai_wants_pit) and is_rival and player_car and not player_car.is_cpu_demo and not player_car.in_pit and not player_car.destroyed:
		var ds_p := player_car.s - s
		if ds_p < -track.length * 0.5:
			ds_p += track.length
		elif ds_p > track.length * 0.5:
			ds_p -= track.length
		if ds_p > 5.0 and ds_p < 32.0:
			desired_lat = player_car.lat
		elif ds_p < -2.0 and ds_p > -18.0 and _ai_aggr > 0.55:
			desired_lat = lerpf(desired_lat, player_car.lat, _ai_aggr * 0.72)
		elif absf(ds_p) <= 4.5 and absf(player_car.lat - lat) < 3.4 and _ai_aggr > 0.85:
			desired_lat = player_car.lat + signf(lat - player_car.lat) * 2.35

	# Avoid slower cars ahead AND laterally repel nearby cars for genuine pack spread!
	var repulse := 0.0
	for other in all_cars:
		if other == self or other.eliminated or other.in_pit or other.destroyed:
			continue
		var ds := other.s - s
		if ds < -track.length * 0.5:
			ds += track.length
		elif ds > track.length * 0.5:
			ds -= track.length
		if ds > 2.0 and ds < 22.0 and absf(other.lat - lat) < 3.2:
			var pass_dir := -1.0 if other.lat > 0.0 else 1.0
			desired_lat = clampf(other.lat + pass_dir * 4.6, -(hw - 2.0), hw - 2.0)
		elif absf(ds) < 13.0 and absf(other.lat - lat) < 4.0:
			var away := 1.0 if lat >= other.lat else -1.0
			repulse += away * (4.0 - absf(other.lat - lat)) * 1.05
	desired_lat = clampf(desired_lat + repulse, -(hw - 2.0), hw - 2.0)

	# Very mild rubber-banding ONLY for rivals far behind (top_speed_mps already applies _ai_skill!)
	var rb_mult := 1.0
	if (not is_cpu_demo) and player_car and not player_car.is_cpu_demo and not player_car.in_pit:
		var gap := total_s - player_car.total_s
		if is_rival and gap < -260.0:
			rb_mult = 1.025
		elif Game.difficulty() == 0 and gap > 240.0:
			rb_mult = 0.98

	var ahead := track.sample(s + 45.0)
	var sharp := maxf(absf(sample.curv), absf(ahead.curv))
	var corner_cap := 98.0
	if sharp > 0.009:
		corner_cap = 55.0
	elif sharp > 0.005:
		corner_cap = 72.0
	corner_cap *= clampf(_ai_skill, 0.82, 1.14)
	var target_spd := top_speed_mps() * rb_mult
	target_spd = minf(target_spd, corner_cap)

	var throttle := 1.0 if speed < target_spd else 0.2
	var brake := clampf((speed - target_spd - 4.0) / 15.0, 0.0, 0.85)
	var desired_heading := clampf((desired_lat - lat) * 0.055, -0.45, 0.45)
	var steer := clampf((desired_heading - heading) * 3.2 + sample.curv * speed * 0.45, -1.0, 1.0)
	return Vector3(throttle, brake, steer)


func _sync_transform(delta: float, steer_v: float, braking: bool, lift_y: float, roll := 0.0, pitch := 0.0, extra_yaw := 0.0) -> void:
	var d := track.sample(s)
	var world_pos: Vector3 = d.pos + d.right * lat + d.up * 0.04
	var b := Basis(d.right, d.up, -d.fwd)
	var yaw := -(heading + drift_angle * 0.92 + extra_yaw)
	b = b.rotated(d.up, yaw)
	global_transform = Transform3D(b, world_pos)
	var tire_smoke := maxf(absf(drift_angle) * 2.1, 2.2 if spin_timer > 0.0 else 0.0)
	var pit_tag := ""
	if (not is_player or is_cpu_demo):
		if in_pit:
			pit_tag = "IN PIT"
		elif _ai_wants_pit:
			pit_tag = "→ PIT"
	visual.update_visual(delta, speed, steer_v, braking, tire_smoke, roll, pitch, lift_y, backfire_t,
		body_health, tire_health, pit_tag)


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
