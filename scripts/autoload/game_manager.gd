extends Node
## "Game" autoload: global state, settings, input map, shared match references.

signal state_changed(state: int)
signal settings_changed
signal announce(text: String, color: Color)
signal kill_feed(text: String, color: Color)

enum State { MENU, PLAYING, PAUSED, MATCH_OVER }

const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_SENS := 0.0022
const CROSSHAIRS := [
	"default", "dot", "dot_wide", "cube", "lines", "o", "o_dot", "o_x",
	"red_dot", "star", "teammate", "tri_dot"
]
const DEFAULTS := {
	"player_name": "Player",
	"mouse_sens": 1.0,
	"fov": 100.0,
	"master_vol": 0.8,
	"sfx_vol": 1.0,
	"crosshair": "default",
	"show_fps": false,
	"invert_y": false,
	"auto_reload": true,
	"primary": "assault",
}

var settings: Dictionary = {}
var state: int = State.MENU

# Shared match references (set by Main, cleared on quit to menu).
var main = null
var player = null
var bots: Array = []
var combatants: Array = []
var arena = null
var effects = null
var flags = null
var pickups: Array = []
var mode: Dictionary = {}
var map_def: Dictionary = {}
var team_scores: Array = [0, 0]
var match_time: float = 0.0
var net_enabled: bool = false  # phase-2 flag, always false offline


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	setup_input_map()


# ---------------------------------------------------------------- settings

func load_settings() -> void:
	settings = DEFAULTS.duplicate(true)
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for k in DEFAULTS.keys():
			if cf.has_section_key("settings", k):
				var v = cf.get_value("settings", k)
				var d = DEFAULTS[k]
				if typeof(v) == typeof(d):
					settings[k] = v
				elif typeof(d) == TYPE_FLOAT and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT):
					settings[k] = float(v)
	_sanitize_settings()


func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("settings", k, settings[k])
	cf.save(SETTINGS_PATH)


func _sanitize_settings() -> void:
	var nm := str(settings.get("player_name", "Player")).strip_edges().replace("\n", " ").replace("\t", " ")
	if nm.length() > 16:
		nm = nm.substr(0, 16)
	if nm == "":
		nm = "Player"
	settings["player_name"] = nm
	settings["mouse_sens"] = clampf(float(settings.get("mouse_sens", 1.0)), 0.2, 5.0)
	settings["fov"] = clampf(float(settings.get("fov", 100.0)), 65.0, 130.0)
	settings["master_vol"] = clampf(float(settings.get("master_vol", 0.8)), 0.0, 1.0)
	settings["sfx_vol"] = clampf(float(settings.get("sfx_vol", 1.0)), 0.0, 1.0)
	if not (str(settings.get("crosshair", "default")) in CROSSHAIRS):
		settings["crosshair"] = "default"
	if not (str(settings.get("primary", "assault")) in Weapons.PRIMARY_KEYS):
		settings["primary"] = "assault"
	for k in ["show_fps", "invert_y", "auto_reload"]:
		settings[k] = bool(settings.get(k, DEFAULTS[k]))


func set_setting(key: String, value) -> void:
	if not DEFAULTS.has(key):
		return
	if settings.get(key) == value:
		return
	settings[key] = value
	_sanitize_settings()
	settings_changed.emit()
	var s = get_node_or_null("/root/Sfx")
	if s != null:
		s.apply_volumes()
	save_settings()


# ---------------------------------------------------------------- state / helpers

func set_state(s: int) -> void:
	if state == s:
		return
	state = s
	state_changed.emit(s)


func are_friends(a, b) -> bool:
	if a == null or b == null or a == b:
		return false
	if not bool(mode.get("team", false)):
		return false
	return int(a.team) == int(b.team)


func is_team_mode() -> bool:
	return bool(mode.get("team", false))


func clear_match_refs() -> void:
	main = null
	player = null
	bots = []
	combatants = []
	arena = null
	effects = null
	flags = null
	pickups = []
	team_scores = [0, 0]
	match_time = 0.0


# ---------------------------------------------------------------- input map

func _add_key_action(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _add_mouse_action(action: String, button: int) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func setup_input_map() -> void:
	_add_key_action("move_forward", [KEY_W, KEY_UP])
	_add_key_action("move_back", [KEY_S, KEY_DOWN])
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("jump", [KEY_SPACE])
	_add_key_action("crouch", [KEY_CTRL, KEY_C, KEY_SHIFT])
	_add_key_action("reload", [KEY_R])
	_add_key_action("weapon_1", [KEY_1])
	_add_key_action("weapon_2", [KEY_2])
	_add_key_action("weapon_3", [KEY_3])
	_add_key_action("weapon_4", [KEY_4])
	_add_key_action("last_weapon", [KEY_Q])
	_add_key_action("quick_nade", [KEY_G])
	_add_key_action("scoreboard", [KEY_TAB])
	_add_key_action("pause", [KEY_ESCAPE])
	_add_mouse_action("fire", MOUSE_BUTTON_LEFT)
	_add_mouse_action("aim", MOUSE_BUTTON_RIGHT)
	_add_mouse_action("weapon_next", MOUSE_BUTTON_WHEEL_DOWN)
	_add_mouse_action("weapon_prev", MOUSE_BUTTON_WHEEL_UP)
