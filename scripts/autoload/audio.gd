extends Node
## Music (with crossfade), one-shot SFX pool and announcer voice.

const LOOPS := [
	"music_title", "music_select", "music_race1", "music_race2", "music_race3", "music_race4", "music_race5",
	"music_results", "engine_low", "engine_high", "engine_ai", "tire_screech", "curb_rumble",
	"wind", "scrape_loop", "offroad_loop", "crowd_loop", "slipstream",
]

var _cache := {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_current := ""
var _voice: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _fade_t := 0.0
var _fade_len := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_a = AudioStreamPlayer.new()
	_music_b = AudioStreamPlayer.new()
	add_child(_music_a)
	add_child(_music_b)
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func stream(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var st: AudioStream = null
	for ext in ["ogg", "wav"]:
		var path := "res://assets/audio/%s.%s" % [name, ext]
		if ResourceLoader.exists(path):
			st = load(path)
			break
	if st and name in LOOPS:
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		elif st is AudioStreamWAV:
			var w := st as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_end = int(w.get_length() * w.mix_rate)
	_cache[name] = st
	return st


func music_db() -> float:
	return linear_to_db(maxf(0.0001, float(Game.settings.music_vol)))


func sfx_db() -> float:
	return linear_to_db(maxf(0.0001, float(Game.settings.sfx_vol)))


func play_music(name: String, fade := 0.6) -> void:
	if name == _music_current and _music_a.playing:
		return
	_music_current = name
	var st := stream(name)
	# swap: old track fades on B, new starts on A
	var tmp := _music_b
	_music_b = _music_a
	_music_a = tmp
	_music_a.stop()
	if st:
		_music_a.stream = st
		_music_a.volume_db = -60.0 if fade > 0.0 else music_db()
		_music_a.play()
	_fade_t = 0.0
	_fade_len = maxf(fade, 0.01)


func stop_music(fade := 0.5) -> void:
	_music_current = ""
	var tmp := _music_b
	_music_b = _music_a
	_music_a = tmp
	_music_a.stop()
	_fade_t = 0.0
	_fade_len = maxf(fade, 0.01)


func _process(delta: float) -> void:
	if _fade_t < _fade_len:
		_fade_t += delta
		var k := clampf(_fade_t / _fade_len, 0.0, 1.0)
		if _music_a.playing:
			_music_a.volume_db = lerpf(-40.0, music_db(), k)
		if _music_b.playing:
			_music_b.volume_db = lerpf(music_db(), -60.0, k)
			if k >= 1.0:
				_music_b.stop()
	elif _music_a.playing:
		_music_a.volume_db = music_db()


func sfx(name: String, vol_db := 0.0, pitch := 1.0) -> void:
	var st := stream(name)
	if st == null:
		return
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = st
	p.volume_db = vol_db + sfx_db()
	p.pitch_scale = pitch
	p.play()


func voice(name: String) -> void:
	var st := stream(name)
	if st == null:
		return
	_voice.stream = st
	_voice.volume_db = sfx_db() + 2.0
	_voice.play()


## Creates a looping player child of `parent` (used for engines, screech etc).
func make_loop(parent: Node, name: String, positional := false) -> Node:
	var st := stream(name)
	var p: Node
	if positional:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = st
		p3.unit_size = 12.0
		p3.max_distance = 120.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.stream = st
		p = p2
	parent.add_child(p)
	return p
