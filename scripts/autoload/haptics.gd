extends Node
## Haptic feedback engine.
## One-shot pulses (shift, crash, green flag) plus continuous "channels" that the
## player car feeds every frame (brake, curb, drift, offroad, limiter, slipstream)
## which are turned into rhythmic vibration patterns.

enum Ch { BRAKE, CURB, DRIFT, OFFROAD, LIMITER, DRAFT, ENGINE }

var _levels := {}      # channel -> intensity 0..1 (reset every frame)
var _next_fire := {}   # channel -> time of next pulse
var _busy_until := 0.0
var _busy_prio := 0
var _now := 0.0
var _queue: Array = [] # [time, ms, amp, prio] for patterns
var enabled_on_device := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled_on_device = OS.has_feature("mobile")
	for c in Ch.values():
		_levels[c] = 0.0
		_next_fire[c] = 0.0


func _strength() -> float:
	match int(Game.settings.vibration):
		0: return 0.0
		1: return 0.55
	return 1.0


## Fire a single vibration pulse. Higher priority interrupts lower ones.
func pulse(ms: int, amp: float, prio := 1) -> void:
	var s := _strength()
	if s <= 0.0:
		return
	if _now < _busy_until and prio < _busy_prio:
		return
	_busy_until = _now + ms / 1000.0
	_busy_prio = prio
	if enabled_on_device:
		Input.vibrate_handheld(ms, clampf(amp * s, 0.05, 1.0))


## Pattern: list of [delay_s, ms, amp]
func pattern(p: Array, prio := 2) -> void:
	for e in p:
		_queue.append([_now + float(e[0]), int(e[1]), float(e[2]), prio])


func feed(ch: int, intensity: float) -> void:
	_levels[ch] = maxf(float(_levels[ch]), clampf(intensity, 0.0, 1.0))


func stop_all() -> void:
	_queue.clear()
	for c in Ch.values():
		_levels[c] = 0.0
	if enabled_on_device:
		Input.vibrate_handheld(1, 0.01)


# Convenience one-shots -------------------------------------------------------
func shift() -> void:
	pulse(38, 0.95, 3)

func crash(strength: float) -> void:
	pulse(int(lerpf(60, 260, clampf(strength, 0, 1))), lerpf(0.6, 1.0, clampf(strength, 0, 1)), 5)

func bump(strength: float) -> void:
	pulse(int(lerpf(30, 90, clampf(strength, 0, 1))), lerpf(0.4, 0.85, clampf(strength, 0, 1)), 4)

func ui_tick() -> void:
	pulse(14, 0.35, 0)

func green_flag() -> void:
	pattern([[0.0, 120, 1.0], [0.18, 120, 1.0], [0.36, 320, 1.0]], 6)

func checkered() -> void:
	pattern([[0.0, 80, 1.0], [0.15, 80, 1.0], [0.3, 80, 1.0], [0.5, 400, 0.8]], 6)

func countdown_beep() -> void:
	pulse(60, 0.7, 3)

func air_wrench() -> void:
	pattern([[0.0, 45, 0.7], [0.07, 45, 0.7], [0.14, 45, 0.7], [0.21, 45, 0.7], [0.28, 45, 0.7]], 3)


func _process(delta: float) -> void:
	_now += delta
	# queued pattern pulses
	var i := 0
	while i < _queue.size():
		var e: Array = _queue[i]
		if _now >= float(e[0]):
			pulse(int(e[1]), float(e[2]), int(e[3]))
			_queue.remove_at(i)
		else:
			i += 1
	# continuous channels -> rhythmic pulses (pick strongest each tick)
	var best_ch := -1
	var best_val := 0.0
	for c in Ch.values():
		var v: float = _levels[c]
		if v > 0.01 and _now >= float(_next_fire[c]):
			var weight := v * _weight(c)
			if weight > best_val:
				best_val = weight
				best_ch = c
	if best_ch >= 0:
		var v2: float = _levels[best_ch]
		match best_ch:
			Ch.CURB:
				pulse(24, lerpf(0.55, 1.0, v2), 2)
				_next_fire[best_ch] = _now + lerpf(0.11, 0.045, v2)
			Ch.BRAKE:
				pulse(16, lerpf(0.18, 0.6, v2), 1)
				_next_fire[best_ch] = _now + lerpf(0.09, 0.05, v2)
			Ch.DRIFT:
				pulse(32, lerpf(0.25, 0.7, v2), 1)
				_next_fire[best_ch] = _now + lerpf(0.1, 0.06, v2)
			Ch.OFFROAD:
				pulse(randi_range(18, 40), lerpf(0.35, 0.8, v2) * randf_range(0.7, 1.0), 2)
				_next_fire[best_ch] = _now + randf_range(0.05, 0.12)
			Ch.LIMITER:
				pulse(10, 0.3, 0)
				_next_fire[best_ch] = _now + 0.09
			Ch.DRAFT:
				pulse(8, 0.15 + 0.15 * v2, 0)
				_next_fire[best_ch] = _now + 0.18
			Ch.ENGINE:
				pulse(8, 0.12 + 0.25 * v2, 0)
				_next_fire[best_ch] = _now + lerpf(0.2, 0.07, v2)
	for c in Ch.values():
		_levels[c] = 0.0


func _weight(c: int) -> float:
	match c:
		Ch.CURB: return 1.0
		Ch.OFFROAD: return 0.95
		Ch.DRIFT: return 0.8
		Ch.BRAKE: return 0.7
		Ch.LIMITER: return 0.4
		Ch.DRAFT: return 0.3
	return 0.2
