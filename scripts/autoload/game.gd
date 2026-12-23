extends Node
## Global game state: settings, selections, records, controls and shared resources.

signal settings_changed

const SETTINGS_PATH := "user://settings.cfg"
const RECORDS_PATH := "user://records.cfg"

enum Mode { ARCADE, ENDURANCE, ELIMINATION, CUSTOM }
const MODE_NAMES := ["ARCADE", "ENDURANCE 100", "ELIMINAÇÃO", "PERSONALIZADO"]
const DIFF_NAMES := ["FÁCIL", "NORMAL", "DIFÍCIL", "INSANO"]
const SCANLINE_NAMES := ["DESL.", "LEVE", "FORTE"]
const VIB_NAMES := ["DESL.", "BAIXA", "ALTA"]
const STEER_NAMES := ["SENSOR", "TOQUE"]
const SCALE_NAMES := ["50%", "75%", "100%"]
const SCALE_VALUES := [0.5, 0.75, 1.0]
const TILT_SENS_NAMES := ["BAIXA", "NORMAL", "ALTA"]
const TILT_SENS_VALUES := [0.75, 1.0, 1.35]
const DESTRUCT_NAMES := ["PADRÃO END.", "SEMPRE LIG.", "DESLIGADA"]
const CUSTOM_STYLE_NAMES := ["LIVRE", "ARCADE (TEMPO)", "ENDURANCE", "ELIMINAÇÃO"]
const CUSTOM_LAP_OPTS := [3, 5, 8, 12, 20, 50, 100]
const CUSTOM_OPP_OPTS := [5, 10, 15, 19, 25, 31]

const DEFAULT_RANKINGS := [
	[["NOV", 185.40], ["HAY", 188.60], ["RIC", 192.10], ["BRN", 196.20], ["KRU", 200.80]],
	[["NOV", 147.20], ["HAY", 150.10], ["RIC", 153.40], ["BRN", 157.00], ["KRU", 161.20]],
	[["HAY", 91.80], ["NOV", 94.50], ["RIC", 97.40], ["JOE", 100.80], ["BRN", 104.60]],
	[["NOV", 81.40], ["HAY", 84.10], ["RIC", 86.90], ["KRU", 90.20], ["JOE", 93.80]],
	[["RIC", 156.80], ["NOV", 160.20], ["HAY", 163.90], ["BRN", 167.80], ["KRU", 172.40]],
]

var settings := {
	"scanlines": 1,
	"difficulty": 1,
	"steering": 0,
	"tilt_sens": 1.0,
	"tilt_sens_idx": 1,
	"tilt_invert": false,
	"vibration": 2,
	"music_vol": 0.8,
	"sfx_vol": 1.0,
	"render_scale": 1,
	"units": 0,
	"camera": 0,
	"speed_fx": true,
	"sunrays": true,
	"destruction_mode": 0, # 0=padrão ON no Endurance, 1=sempre ligada, 2=desligada
}

var custom_cfg := {
	"style": 0,      # 0=Livre, 1=Arcade Timer, 2=Endurance, 3=Eliminação
	"laps_idx": 2,   # -> 8 voltas
	"opp_idx": 3,    # -> 19 oponentes (20 carros)
	"damage": true,
	"destruction": false,
	"pit": true,
	"fuel": false,
}

# Daytona arcade credits counter (starts at 0 on boot; tap coin zone to insert!)
var credits: int = 0

# Arcade sequential campaign progress
var arcade_stages_cleared: int = 0
var arcade_total_time: float = 0.0

# Current selections (filled by the menu flow)
var mode: int = Mode.ARCADE
var track_index: int = 0
var car_index: int = 0
var livery_choice: int = 0
var manual: bool = false
var last_result: Dictionary = {}

var records := {}  # "best_lap_<track>" -> float, "table_<track>" -> Array of [name, time]

var pixel_font: FontFile
var arcade_font: FontFile
var condensed_font: FontFile
var ui_theme: Theme
var _tex_cache := {}

# ---------------------------------------------------------------- controls
# Touch overlay writes into these; keyboard/gamepad are read from InputMap.
var touch_throttle := 0.0
var touch_brake := 0.0
var touch_steer := 0.0
var _touch_steer_smooth := 0.0
var tilt_center := 0.0
var _tilt_value := 0.0
var _kb_steer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	load_settings()
	load_records()
	pixel_font = load("res://assets/fonts/PressStart2P-Regular.ttf")
	if pixel_font:
		pixel_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		pixel_font.hinting = TextServer.HINTING_NONE
		pixel_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	arcade_font = load("res://assets/fonts/Roboto-BlackItalic.ttf")
	condensed_font = load("res://assets/fonts/RobotoCondensed-Bold.ttf")
	ui_theme = Theme.new()
	ui_theme.default_font = pixel_font
	ui_theme.default_font_size = 8
	get_tree().root.theme = ui_theme
	apply_render_settings()


func _setup_input() -> void:
	var map := {
		"accelerate": [KEY_UP, KEY_W, KEY_X],
		"brake": [KEY_DOWN, KEY_S, KEY_Z],
		"steer_left": [KEY_LEFT, KEY_A],
		"steer_right": [KEY_RIGHT, KEY_D],
		"shift_up": [KEY_E, KEY_SHIFT],
		"shift_down": [KEY_Q, KEY_CTRL],
		"view": [KEY_C, KEY_V],
		"pause": [KEY_ESCAPE, KEY_P],
		"menu_accept": [KEY_ENTER, KEY_SPACE],
		"menu_back": [KEY_BACKSPACE, KEY_ESCAPE],
	}
	for action in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for k in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	var pad := {
		"accelerate": JOY_BUTTON_A, "brake": JOY_BUTTON_B, "shift_up": JOY_BUTTON_RIGHT_SHOULDER,
		"shift_down": JOY_BUTTON_LEFT_SHOULDER, "view": JOY_BUTTON_Y, "pause": JOY_BUTTON_START,
		"menu_accept": JOY_BUTTON_A, "menu_back": JOY_BUTTON_B,
	}
	for action in pad:
		var jb := InputEventJoypadButton.new()
		jb.button_index = pad[action]
		InputMap.action_add_event(action, jb)
	for pair in [["steer_left", -1.0], ["steer_right", 1.0]]:
		var jm := InputEventJoypadMotion.new()
		jm.axis = JOY_AXIS_LEFT_X
		jm.axis_value = pair[1]
		InputMap.action_add_event(pair[0], jm)
	var rt := InputEventJoypadMotion.new()
	rt.axis = JOY_AXIS_TRIGGER_RIGHT
	rt.axis_value = 1.0
	InputMap.action_add_event("accelerate", rt)
	var lt := InputEventJoypadMotion.new()
	lt.axis = JOY_AXIS_TRIGGER_LEFT
	lt.axis_value = 1.0
	InputMap.action_add_event("brake", lt)


func _process(delta: float) -> void:
	# Tilt steering: device roll angle in landscape.
	var g := Input.get_gravity()
	if g.length_squared() < 0.01:
		g = Input.get_accelerometer()
	if g.length_squared() > 0.01:
		var ang := atan2(g.x, sqrt(g.y * g.y + g.z * g.z))
		_tilt_value = lerpf(_tilt_value, ang, clampf(delta * 18.0, 0.0, 1.0))
	var kb := Input.get_axis("steer_left", "steer_right")
	_kb_steer = move_toward(_kb_steer, kb, delta * (6.0 if absf(kb) > absf(_kb_steer) else 9.0))
	var t_rate := 2.6 if absf(touch_steer) > absf(_touch_steer_smooth) else 6.8
	if touch_steer != 0.0 and signf(touch_steer) != signf(_touch_steer_smooth):
		t_rate = 7.5
	_touch_steer_smooth = move_toward(_touch_steer_smooth, touch_steer, delta * t_rate)


func has_tilt() -> bool:
	return Input.get_gravity().length_squared() > 0.01 or Input.get_accelerometer().length_squared() > 0.01


func calibrate_tilt() -> void:
	tilt_center = _tilt_value


func insert_credit() -> void:
	credits = mini(99, credits + 1)


func get_tilt_raw() -> float:
	if not has_tilt():
		return 0.0
	var t := (_tilt_value - tilt_center) / deg_to_rad(24.0) * float(settings.tilt_sens)
	if settings.tilt_invert:
		t = -t
	return clampf(t, -1.0, 1.0)


func get_steer() -> float:
	var s := _kb_steer
	var ts := signf(_touch_steer_smooth) * pow(absf(_touch_steer_smooth), 1.25)
	if absf(ts) > absf(s):
		s = ts
	if settings.steering == 0 and has_tilt():
		var t := (_tilt_value - tilt_center) / deg_to_rad(24.0) * float(settings.tilt_sens)
		if settings.tilt_invert:
			t = -t
		if absf(t) < 0.05:
			t = 0.0
		t = clampf(t, -1.0, 1.0)
		t = signf(t) * pow(absf(t), 1.15)
		if absf(t) > absf(s):
			s = t
	return clampf(s, -1.0, 1.0)


func get_throttle() -> float:
	return maxf(Input.get_action_strength("accelerate"), touch_throttle)


func get_brake() -> float:
	return maxf(Input.get_action_strength("brake"), touch_brake)


func get_active_rules(track_def: Dictionary) -> Dictionary:
	var d_mode := int(settings.get("destruction_mode", 0))
	match mode:
		Mode.ARCADE:
			return {
				"style": 1,
				"laps": int(track_def.arcade_laps),
				"grid_size": 20,
				"damage_enabled": true,
				"destruction_enabled": (d_mode == 1),
				"pit_enabled": true,
				"fuel_enabled": false,
				"timer_enabled": true,
				"elimination": false,
			}
		Mode.ENDURANCE:
			return {
				"style": 2,
				"laps": 100,
				"grid_size": 32,
				"damage_enabled": true,
				"destruction_enabled": (d_mode != 2),
				"pit_enabled": true,
				"fuel_enabled": true,
				"timer_enabled": false,
				"elimination": false,
			}
		Mode.ELIMINATION:
			return {
				"style": 3,
				"laps": 15,
				"grid_size": 16,
				"damage_enabled": true,
				"destruction_enabled": (d_mode == 1),
				"pit_enabled": true,
				"fuel_enabled": false,
				"timer_enabled": false,
				"elimination": true,
			}
		_:
			var st := clampi(int(custom_cfg.style), 0, CUSTOM_STYLE_NAMES.size() - 1)
			var l_idx := clampi(int(custom_cfg.laps_idx), 0, CUSTOM_LAP_OPTS.size() - 1)
			var o_idx := clampi(int(custom_cfg.opp_idx), 0, CUSTOM_OPP_OPTS.size() - 1)
			var dmg_on := bool(custom_cfg.damage)
			return {
				"style": st,
				"laps": int(CUSTOM_LAP_OPTS[l_idx]),
				"grid_size": int(CUSTOM_OPP_OPTS[o_idx]) + 1,
				"damage_enabled": dmg_on,
				"destruction_enabled": dmg_on and bool(custom_cfg.destruction),
				"pit_enabled": bool(custom_cfg.pit),
				"fuel_enabled": bool(custom_cfg.fuel),
				"timer_enabled": (st == 1),
				"elimination": (st == 3),
			}


# ---------------------------------------------------------------- settings
func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("settings", k, settings[k])
	settings.tilt_sens = TILT_SENS_VALUES[clampi(int(settings.tilt_sens_idx), 0, 2)]


func save_settings() -> void:
	settings.tilt_sens = TILT_SENS_VALUES[clampi(int(settings.tilt_sens_idx), 0, 2)]
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("settings", k, settings[k])
	cf.save(SETTINGS_PATH)
	apply_render_settings()
	settings_changed.emit()


func apply_render_settings() -> void:
	var vp := get_tree().root
	vp.scaling_3d_scale = SCALE_VALUES[clampi(int(settings.render_scale), 0, 2)]
	if Engine.has_singleton("Audio") or has_node("/root/Audio"):
		pass


func difficulty() -> int:
	return int(settings.difficulty)


# ---------------------------------------------------------------- records
func load_records() -> void:
	var cf := ConfigFile.new()
	if cf.load(RECORDS_PATH) == OK:
		for k in cf.get_section_keys("records"):
			records[k] = cf.get_value("records", k)


func save_records() -> void:
	var cf := ConfigFile.new()
	for k in records.keys():
		cf.set_value("records", k, records[k])
	cf.save(RECORDS_PATH)


func best_lap(track: int) -> float:
	return float(records.get("best_lap_%d" % track, 0.0))


func submit_lap(track: int, t: float) -> bool:
	var b := best_lap(track)
	if b <= 0.0 or t < b:
		records["best_lap_%d" % track] = t
		save_records()
		return true
	return false


func reset_arcade_run() -> void:
	arcade_stages_cleared = 0
	arcade_total_time = 0.0


func best_arcade_stage() -> int:
	return int(records.get("best_arcade_stage", 0))


func submit_arcade_stage(stage_num: int) -> bool:
	var best := best_arcade_stage()
	if stage_num > best:
		records["best_arcade_stage"] = stage_num
		save_records()
		return true
	return false


func ranking_table(track: int, mode_id: int) -> Array:
	var key := "table_%d_%d" % [track, mode_id]
	var base: Array = DEFAULT_RANKINGS[clampi(track, 0, DEFAULT_RANKINGS.size() - 1)]
	var scale := 1.0
	if mode_id == Mode.ENDURANCE:
		scale = 12.0
	elif mode_id == Mode.ELIMINATION:
		scale = 2.2
	var out := []
	if records.has(key):
		var saved: Array = records[key]
		for i in 5:
			if i < saved.size() and float(saved[i][1]) > 0.0:
				out.append([str(saved[i][0]), float(saved[i][1])])
			else:
				out.append([str(base[i][0]), float(base[i][1]) * scale])
	else:
		for i in 5:
			out.append([str(base[i][0]), float(base[i][1]) * scale])
	return out


func qualifies(track: int, mode_id: int, race_time: float) -> bool:
	if mode_id == Mode.CUSTOM:
		return false
	var tbl := ranking_table(track, mode_id)
	for e in tbl:
		if race_time < float(e[1]):
			return true
	return false


func insert_ranking(track: int, mode_id: int, initials: String, race_time: float) -> void:
	var tbl := ranking_table(track, mode_id).duplicate(true)
	tbl.append([initials, race_time])
	tbl.sort_custom(func(a, b):
		var ta := float(a[1])
		var tb := float(b[1])
		if ta <= 0.0:
			return false
		if tb <= 0.0:
			return true
		return ta < tb)
	tbl.resize(5)
	records["table_%d_%d" % [track, mode_id]] = tbl
	save_records()


# ---------------------------------------------------------------- resources
## Loads a texture; with `mip` true it is rebuilt with mipmaps (for 3D use).
func tex(path: String, mip := false) -> Texture2D:
	var key := path + ("#m" if mip else "")
	if _tex_cache.has(key):
		return _tex_cache[key]
	var full := "res://assets/textures/%s" % path
	if not ResourceLoader.exists(full):
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color.MAGENTA)
		var it := ImageTexture.create_from_image(img)
		_tex_cache[key] = it
		return it
	var t: Texture2D = load(full)
	if mip and t:
		var img2 := t.get_image()
		if img2:
			if img2.is_compressed():
				img2.decompress()
			img2.generate_mipmaps()
			t = ImageTexture.create_from_image(img2)
	_tex_cache[key] = t
	return t


func format_time(t: float, with_ms := true) -> String:
	if t < 0.0:
		t = 0.0
	var m := int(t / 60.0)
	var s := int(t) % 60
	var ms := int(fmod(t, 1.0) * 100.0)
	if with_ms:
		return "%d'%02d\"%02d" % [m, s, ms]
	return "%d'%02d" % [m, s]


func speed_text(mps: float) -> String:
	if int(settings.units) == 1:
		return "%d" % int(mps * 2.23694)
	return "%d" % int(mps * 3.6)


func speed_unit() -> String:
	return "MPH" if int(settings.units) == 1 else "KM/H"
