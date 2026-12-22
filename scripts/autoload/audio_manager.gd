extends Node
## "Sfx" autoload: pooled 2D/3D sound players, buses and volume from Game settings.

const SFX_DIR := "res://assets/audio/"
const POOL_2D := 10
const POOL_3D := 24

var _cache: Dictionary = {}
var _missing: Dictionary = {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _next2d := 0
var _next3d := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)
	for i in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 6.0
		p3.max_distance = 60.0
		add_child(p3)
		_pool3d.append(p3)
	apply_volumes()


func _setup_buses() -> void:
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "SFX")
		AudioServer.set_bus_send(AudioServer.get_bus_index("SFX"), "Master")
	if AudioServer.get_bus_index("Music") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Music")
		AudioServer.set_bus_send(AudioServer.get_bus_index("Music"), "Master")


func apply_volumes() -> void:
	if AudioServer.get_bus_index("Master") >= 0:
		var master := float(Game.settings.get("master_vol", 0.8))
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), master <= 0.001)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(maxf(master, 0.0001)))
	if AudioServer.get_bus_index("SFX") >= 0:
		var sfx := float(Game.settings.get("sfx_vol", 1.0))
		AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), sfx <= 0.001)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(sfx, 0.0001)))


func has_sound(sound_name: String) -> bool:
	return _stream(sound_name) != null


func _stream(sound_name: String) -> AudioStream:
	if _cache.has(sound_name):
		return _cache[sound_name]
	if _missing.has(sound_name):
		return null
	var path := SFX_DIR + sound_name + ".ogg"
	if not ResourceLoader.exists(path):
		_missing[sound_name] = true
		push_warning("Sfx: missing sound: " + sound_name)
		return null
	var st: AudioStream = load(path)
	_cache[sound_name] = st
	return st


func play(sound_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var st := _stream(sound_name)
	if st == null or _pool2d.is_empty():
		return
	var p := _pool2d[_next2d]
	_next2d = (_next2d + 1) % _pool2d.size()
	p.stream = st
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func play_at(sound_name: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var st := _stream(sound_name)
	if st == null or _pool3d.is_empty():
		return
	var p := _pool3d[_next3d]
	_next3d = (_next3d + 1) % _pool3d.size()
	p.stream = st
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
