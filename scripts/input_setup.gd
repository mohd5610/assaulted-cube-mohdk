class_name InputSetup
extends RefCounted
## Registers the gameplay InputMap actions once (Godot 4.8 InputMap API).
## Defaults follow AC config/resetbinds.cfg (W forward, S backward, A left, D right,
## LSHIFT crouch, RCTRL jump, MOUSE1 attack, R reload, Q key_prevweapon, LALT key_showmap)
## plus the project's existing conveniences (SPACE jump, C/LCTRL crouch, E/RMB/wheel).

const ACTIONS := {
	"forward": [KEY_W, KEY_UP],
	"backward": [KEY_S, KEY_DOWN],
	"left": [KEY_A, KEY_LEFT],
	"right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE, KEY_CTRL],
	"crouch": [KEY_SHIFT, KEY_C],
	"reload": [KEY_R],
	"prev_weapon": [KEY_Q],
	"next_weapon": [KEY_E],
	"quick_nade": [KEY_G],
	"quick_knife": [],
	"weapon_prev_wheel": [],
	"weapon_next_wheel": [],
	"show_scores": [KEY_TAB],
	"show_map": [KEY_ALT],
	"pause": [KEY_ESCAPE],
	"scope": [],
	"attack": [],
	"slot_1": [KEY_1],
	"slot_2": [KEY_2],
	"slot_3": [KEY_3],
	"slot_4": [KEY_4],
	"slot_5": [KEY_5],
	"slot_6": [KEY_6],
	"slot_7": [KEY_7],
	"slot_8": [KEY_8],
}


static func ensure_actions() -> void:
	for action_name in ACTIONS.keys():
		var an: StringName = StringName(action_name)
		if not InputMap.has_action(an):
			InputMap.add_action(an)
		for keycode in ACTIONS[action_name]:
			_add_key(an, int(keycode))
	# Mouse buttons are physical buttons, zero deadzone.
	for pair in [["attack", MOUSE_BUTTON_LEFT], ["scope", MOUSE_BUTTON_RIGHT], ["quick_knife", MOUSE_BUTTON_MIDDLE]]:
		var an2: StringName = StringName(str(pair[0]))
		if not InputMap.has_action(an2):
			InputMap.add_action(an2)
		var has_mouse := false
		for ev in InputMap.action_get_events(an2):
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == int(pair[1]):
				has_mouse = true
		if not has_mouse:
			var mb := InputEventMouseButton.new()
			mb.button_index = int(pair[1])
			InputMap.action_add_event(an2, mb)


static func _add_key(action: StringName, keycode: int) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == keycode:
			return
	var k := InputEventKey.new()
	k.physical_keycode = keycode
	InputMap.action_add_event(action, k)
