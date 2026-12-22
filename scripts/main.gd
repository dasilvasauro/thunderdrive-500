extends Node
## Root coordinator: manages MenusUI, RaceScene, and persistent ScanlinesOverlay.

var _menus: MenusUI
var _race: RaceScene
var _scanlines: ScanlinesOverlay
var _first_boot := true
var _demo_track_idx := 0


func _ready() -> void:
	_scanlines = ScanlinesOverlay.new()
	add_child(_scanlines)
	_show_menus(false)


func _show_menus(to_results: bool) -> void:
	if _race:
		_race.queue_free()
		_race = null
	if _menus == null:
		_menus = MenusUI.new()
		_menus.start_race_requested.connect(_start_race)
		_menus.start_demo_requested.connect(_start_demo)
		add_child(_menus)
	_menus.visible = true
	if to_results:
		_menus.show_results()
	elif _first_boot:
		_first_boot = false
		_menus.show_screen(MenusUI.Screen.DISCLAIMER, true)
	else:
		_menus.show_screen(MenusUI.Screen.TITLE, true)


func _start_race() -> void:
	if _menus:
		_menus.queue_free()
		_menus = null
	if _race:
		_race.queue_free()
		_race = null
	_race = RaceScene.new()
	_race.race_finished.connect(func(_res): _show_menus(true))
	_race.restart_requested.connect(_start_race)
	_race.quit_requested.connect(func(): _show_menus(false))
	add_child(_race)


func _start_demo() -> void:
	if _menus:
		_menus.queue_free()
		_menus = null
	if _race:
		_race.queue_free()
		_race = null
	_race = RaceScene.new()
	_race.demo_mode = true
	_race.demo_track_index = _demo_track_idx
	_demo_track_idx = (_demo_track_idx + 1) % TrackData.TRACKS.size()
	_race.demo_coin_inserted.connect(func(): _show_menus(false))
	_race.demo_finished.connect(func(): _show_menus(false))
	add_child(_race)
