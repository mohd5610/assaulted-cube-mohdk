extends Node
## Dev-only Phase 7 visual check driver. Not used by the game.
## DISPLAY=:0 godot --path . res://tools/p7_visual.tscn -- --out=/tmp/p7v [--map=ac_desert] [--size=1280x720]
## It plays scripted events (kill log, big messages, team scores, damage blend, death camera,
## automatic respawn, TAB scoreboard) and saves screenshots. It is not a test.

var _out := "/tmp/p7v"
var _map := "ac_desert"
var _size := Vector2i(1280, 720)
var _pos := ""
var _yaw := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--map="):
			_map = a.substr(6)
		elif a.begins_with("--size="):
			var sp := a.substr(7).split("x")
			if sp.size() == 2:
				_size = Vector2i(int(sp[0]), int(sp[1]))
		elif a.begins_with("--pos="):
			_pos = a.substr(6)
		elif a.begins_with("--yaw="):
			_yaw = a.substr(6)
	Settings.map_name = _map
	var vp := SubViewport.new()
	vp.size = _size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(vp)
	var gs: Node = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	vp.add_child(gs)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	var p: Player = gs.get("player") as Player
	p.set_process_unhandled_input(false)
	for b in (gs.get("bots") as Array):
		(b as Bot).passive = true
		(b as Bot).motion.maxspeed = 0.0
	await get_tree().create_timer(1.2).timeout
	if _pos != "":
		var pp := _pos.split(",")
		if pp.size() == 2:
			var px: float = float(pp[0])
			var py: float = float(pp[1])
			var pfl: float = float(gs.map.floor_at(int(px), int(py))) + 0.05
			p.spawn_at({"pos": Vector3(-px, pfl, -py), "yaw": float(_yaw) if _yaw != "" else 0.0})
			await get_tree().create_timer(0.4).timeout
	await _snap(vp, "alive_plain")
	var bots: Array = gs.get("bots") as Array
	var cla: Array = []
	var rvsf: Array = []
	for b in bots:
		if (int((b as Bot).team) & 1) == 0:
			cla.append(b)
		else:
			rvsf.append(b)
	# Bot-versus-bot kills: team kill (yellow) and normal kill, console only.
	if cla.size() >= 2:
		(cla[1] as Bot).take_damage(1000, WeaponDB.ASSAULT, false)
		gs.call("_on_bot_killed_by_bot", cla[0], cla[1], WeaponDB.ASSAULT, false)
	if cla.size() >= 1 and rvsf.size() >= 1:
		(rvsf[0] as Bot).take_damage(1000, WeaponDB.ASSAULT, false)
		gs.call("_on_bot_killed_by_bot", cla[0], rvsf[0], WeaponDB.ASSAULT, false)
	# Player sniper gib kill: +2 frags, console + big centre message.
	if rvsf.size() >= 2:
		(rvsf[1] as Bot).take_damage(1000, WeaponDB.SNIPER, true)
		gs.call("_on_bot_killed", rvsf[1], WeaponDB.SNIPER, true)
	await get_tree().create_timer(0.4).timeout
	await _snap(vp, "alive_events")
	# Local damage blend (35 damage).
	p.take_damage(35, WeaponDB.ASSAULT, "x", Vector3.ZERO, false)
	await get_tree().process_frame
	await get_tree().process_frame
	await _snap(vp, "damage")
	# Player death by an enemy bot: death camera, scoreboard, big death message.
	var killer_name := ""
	if rvsf.size() > 0:
		killer_name = str((rvsf[0] as Bot).bot_name)
	p.take_damage(70, WeaponDB.ASSAULT, killer_name, Vector3.ZERO, false)
	await get_tree().create_timer(0.4).timeout
	await _snap(vp, "dead_0_4")
	await get_tree().create_timer(0.9).timeout
	await _snap(vp, "dead_1_3")
	await get_tree().create_timer(0.9).timeout
	await _snap(vp, "dead_2_2")
	var t0: float = float(gs.get("sim_ms"))
	while not p.alive and float(gs.get("sim_ms")) - t0 < 4000.0:
		await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout
	await _snap(vp, "respawned")
	# TAB scoreboard while alive.
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_TAB
	ev.keycode = KEY_TAB
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout
	await _snap(vp, "tab")
	var ev2 := InputEventKey.new()
	ev2.physical_keycode = KEY_TAB
	ev2.keycode = KEY_TAB
	ev2.pressed = false
	Input.parse_input_event(ev2)
	print("P7VISUAL alive=", p.alive, " respawn_ms=", int(float(gs.get("sim_ms")) - t0))
	get_tree().quit()


func _snap(vp: SubViewport, tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	img.save_png("%s_%s.png" % [_out, tag])
	print("SNAP ", tag)
