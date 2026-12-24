extends Node
## Phase 5 scripted live-window validation driver (NOT human play).
## Launches the real main menu -> game scene in a rendered window (DISPLAY=:0),
## injects key/mouse events through Input.parse_input_event, drives the player and
## bots, captures screenshots and measures frame pacing / memory / physics timing.
## Run:  DISPLAY=:0 godot --path . res://tools/live_validate.tscn -- --out=/tmp/p5_live --bots=4
## Output: <out>/live_log.txt, <out>/live_summary.json, <out>/live_*.png

const OUT_DEFAULT := "/tmp/p5_live"
const BOTS_DEFAULT := 4
const LANE_FEET := Vector3(-165.0, 0.0, -109.0)  # ac_desert cell (165,109), floor 0, clear xp18.5/xn20/yp18.5/yn29 (incl. mapmodels)
const LANE_YAW := 90.0
const ANIM_NAMES := {0: "IDLE", 1: "RUN", 2: "ATTACK", 3: "PAIN", 4: "JUMP", 11: "CROUCH_IDLE", 12: "CROUCH_WALK", 13: "CROUCH_ATTACK", 14: "CROUCH_PAIN", 16: "DEATH", 17: "LYING_DEAD"}

var out_dir := OUT_DEFAULT
var want_bots := BOTS_DEFAULT
var want_size := Vector2i(1920, 1080)
var log_lines: Array[String] = []
var frames_ms: Array[float] = []
var _exclude_frames := 0
var _game_started_at_ms := 0

var gs: Node
var p: Player
var map: ACMap
var use_events := false
var _held: Dictionary = {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--bots="):
			want_bots = int(a.substr(7))
		elif a.begins_with("--size="):
			var sp := a.substr(7).split("x")
			if sp.size() == 2:
				want_size = Vector2i(int(sp[0]), int(sp[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	if want_size == Vector2i(1920, 1080):
		get_window().mode = Window.MODE_FULLSCREEN
	else:
		get_window().size = want_size
	# Detach this driver from the current-scene slot so change_scene_to_file() does not free it.
	get_tree().current_scene = null
	call_deferred("_run")


func _process(delta: float) -> void:
	if gs == null:
		return
	if _exclude_frames > 0:
		_exclude_frames -= 1
		return
	frames_ms.append(delta * 1000.0)


func _log(ev: String, d: Dictionary) -> void:
	var s: String = "LV|" + ev + "|" + JSON.stringify(d)
	log_lines.append(s)
	print(s)


func _run() -> void:
	_log("driver_start", {"note": "scripted live-window validation, not human play", "out": out_dir, "bots": want_bots, "size": want_size, "engine": Engine.get_version_info().get("string", "")})
	# --- real main menu -> game via injected Enter key -------------------------
	var err: int = get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	if get_window().has_method("move_to_foreground"):
		get_window().call("move_to_foreground")
	await get_tree().process_frame
	var cs: Node = get_tree().current_scene
	_log("menu_loaded", {"err": err, "scene": (cs.scene_file_path if cs != null else ""), "win_size": get_window().size, "viewport": get_viewport().get_visible_rect().size})
	await _snap("live_00_menu")
	await _grim("live_screen_menu")
	var t_menu := Time.get_ticks_msec()
	_key_event(KEY_ENTER, true)
	await get_tree().process_frame
	_key_event(KEY_ENTER, false)
	var started := false
	for i in 360:
		await get_tree().process_frame
		cs = get_tree().current_scene
		if cs != null and cs.get("player") != null:
			started = true
			break
	if not started:
		_log("menu_enter_failed", {"waited_ms": Time.get_ticks_msec() - t_menu})
		get_tree().change_scene_to_file("res://scenes/game.tscn")
		for i in 360:
			await get_tree().process_frame
			cs = get_tree().current_scene
			if cs != null and cs.get("player") != null:
				started = true
				break
	if not started:
		_log("fatal_no_game", {})
		_finish(1)
		return
	_game_started_at_ms = Time.get_ticks_msec()
	gs = get_tree().current_scene
	p = gs.get("player") as Player
	map = gs.get("map") as ACMap
	_log("game_loaded", {"via_menu_enter": started, "ms_since_enter": Time.get_ticks_msec() - t_menu, "scene": gs.scene_file_path, "map": Settings.map_name, "bots": (gs.get("bots") as Array).size(), "win_size": get_window().size, "viewport": get_viewport().get_visible_rect().size, "mouse_mode": Input.mouse_mode, "adapter": RenderingServer.get_video_adapter_name()})
	await _wait_sim(450.0)
	var sp_state := _state()
	_log("spawn_state", sp_state)
	_log("spawn_pick", {"fixspawn_remaining_for_player": int(gs.get("_fixspawn")), "expected_first_spawn_index": 3, "expected_spawn": map.spawns[3]})
	await _snap("live_01_spawn")
	await _grim("live_screen_spawn")
	_log("mem_at_spawn", _mem())
	# Freeze bots while measuring movement deterministically.
	for b in (gs.get("bots") as Array):
		_freeze_bot(b as Bot)
	# Input event -> action mapping probe.
	var map_probe := await _probe_input_mapping()
	use_events = bool(map_probe.get("key_W_forward", false)) and bool(map_probe.get("mouse_left_attack", false))
	_log("input_event_mapping", {"probe": map_probe, "use_events_for_actions": use_events})
	await _movement_tests()
	await _mouse_test()
	await _weapon_tests()
	await _bot_tests()
	await _perf_window()
	var summary := _build_summary()
	_log("summary", summary)
	_write_summary(summary)
	print("LV|DONE")
	get_tree().quit(0)


# ---- small helpers ----------------------------------------------------------

func _wait_sim(ms: float) -> void:
	if gs == null:
		return
	var target: float = float(gs.get("sim_ms")) + ms
	var guard := 0
	while float(gs.get("sim_ms")) < target and guard < 6000:
		guard += 1
		await get_tree().physics_frame


func _wait_msec(ms: float) -> void:
	var until := Time.get_ticks_msec() + int(ms)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _snap(sname: String) -> void:
	_exclude_frames = 4
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = out_dir.path_join(sname + ".png")
	img.save_png(path)
	_log("snapshot", {"name": sname, "path": path, "w": img.get_width(), "h": img.get_height()})


func _grim(sname: String) -> void:
	var path: String = out_dir.path_join(sname + ".png")
	var out: Array = []
	var code: int = OS.execute("grim", [path], out, true)
	_log("grim", {"name": sname, "code": code, "path": path})


func _state() -> Dictionary:
	var m: ACMotion = p.motion
	var o: Vector3 = m.o
	var feet_z: float = o.z - m.eyeheight
	var cx: int = int(floor(o.x))
	var cy: int = int(floor(o.y))
	var fl: float = map.floor_at(cx, cy) if map != null else 0.0
	return {
		"sim": float(gs.get("sim_ms")),
		"x": o.x, "y": o.y, "feet_z": feet_z, "eye_z": o.z, "floor": fl,
		# ACMotion.vel is unitless (1.0 = maxspeed, as in AC physics.cpp); horizontal u/s = vel * maxspeed.
		"vx": m.vel.x * m.maxspeed, "vy": m.vel.y * m.maxspeed, "vz": m.vel.z,
		"yaw": float(p.get("_yaw")), "pitch": float(p.get("_pitch")), "eye": m.eyeheight,
		"onfloor": m.onfloor, "crouch": m.crouching, "timeinair": m.timeinair,
		"alive": p.alive, "health": p.health,
		"gun": p.current_gun, "mag": int(p.mag.get(p.current_gun, 0)), "reserve": int(p.reserve.get(p.current_gun, 0)),
		"switching": int(p.get("_switching_to")), "reloading": bool(p.get("_reloading")),
	}


func _key_event(kc: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc
	ev.physical_keycode = kc
	ev.pressed = pressed
	ev.echo = false
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _key_tap(kc: int) -> void:
	_key_event(kc, true)
	await get_tree().physics_frame
	_key_event(kc, false)
	await get_tree().physics_frame


func _btn_event(button: int, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = Vector2(get_window().size) * 0.5
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _motion_event(dx: float, dy: float) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(dx, dy)
	ev.position = Vector2(get_window().size) * 0.5
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


const ACTION_KEYS := {"forward": KEY_W, "backward": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE, "crouch": KEY_SHIFT, "attack": -1}

func _down(action: String) -> void:
	if _held.get(action, false):
		return
	_held[action] = true
	if use_events:
		if action == "attack":
			_btn_event(MOUSE_BUTTON_LEFT, true)
		else:
			_key_event(int(ACTION_KEYS[action]), true)
	else:
		Input.action_press(action)


func _up(action: String) -> void:
	if not _held.get(action, false):
		return
	_held[action] = false
	if use_events:
		if action == "attack":
			_btn_event(MOUSE_BUTTON_LEFT, false)
		else:
			_key_event(int(ACTION_KEYS[action]), false)
	else:
		Input.action_release(action)


func _release_all() -> void:
	for a in _held.keys():
		if _held[a]:
			_up(str(a))


func _probe_input_mapping() -> Dictionary:
	var out := {"start_mouse_mode": Input.mouse_mode}
	_key_event(KEY_W, true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	out["key_W_forward"] = Input.is_action_pressed("forward")
	_key_event(KEY_W, false)
	await get_tree().physics_frame
	_btn_event(MOUSE_BUTTON_LEFT, true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	out["mouse_left_attack"] = Input.is_action_pressed("attack")
	_btn_event(MOUSE_BUTTON_LEFT, false)
	await get_tree().physics_frame
	_key_event(KEY_D, true)
	await get_tree().physics_frame
	out["key_D_right"] = Input.is_action_pressed("right")
	_key_event(KEY_D, false)
	await get_tree().physics_frame
	return out


func _freeze_bot(b: Bot) -> void:
	b.set_physics_process(false)
	b.set_process(false)
	b.alive = false
	b.respawn_at_ms = 1.0e12
	b.visible = false


func _reset_lane(yaw: float = LANE_YAW) -> void:
	_release_all()
	p.spawn_at({"pos": LANE_FEET, "yaw": yaw})
	p.set("_pitch", 0.0)
	p.call("_apply_view", 1.0)
	await _wait_sim(300.0)


func _hold(keys: Array, dur_ms: float, snap_at: float = -1.0, snap_name: String = "") -> Dictionary:
	for k in keys:
		_down(str(k))
	await get_tree().physics_frame
	var t0: float = float(gs.get("sim_ms"))
	var s0: Dictionary = _state()
	var samples: Array = []
	var snapped := false
	var guard := 0
	while guard < 3000:
		guard += 1
		await get_tree().physics_frame
		var s: Dictionary = _state()
		var el: float = float(s["sim"]) - t0
		samples.append({"t": el, "x": s["x"], "y": s["y"], "fz": s["feet_z"], "vx": s["vx"], "vy": s["vy"], "vz": s["vz"], "onfloor": s["onfloor"]})
		if snap_at >= 0.0 and not snapped and el >= snap_at:
			snapped = true
			await _snap(snap_name)
		if el >= dur_ms:
			break
	var s1: Dictionary = _state()
	for k in keys:
		_up(str(k))
	return {"s0": s0, "s1": s1, "elapsed": float(s1["sim"]) - t0, "samples": samples}


func _move_summary(r: Dictionary, dir: Vector2) -> Dictionary:
	var s0: Dictionary = r["s0"]
	var s1: Dictionary = r["s1"]
	var dx: float = float(s1["x"]) - float(s0["x"])
	var dy: float = float(s1["y"]) - float(s0["y"])
	var el_s: float = maxf(float(r["elapsed"]) / 1000.0, 0.001)
	var samples: Array = r["samples"]
	var max_speed := 0.0
	var prev: Dictionary = samples[0] if samples.size() > 0 else {}
	for smp in samples:
		if not prev.is_empty():
			var dt: float = float(smp["t"]) - float(prev["t"])
			if dt > 0.0:
				var sp: float = Vector2(float(smp["x"]) - float(prev["x"]), float(smp["y"]) - float(prev["y"])).length() / (dt / 1000.0)
				max_speed = maxf(max_speed, sp)
		prev = smp
	# steady speed over last 300 ms of samples
	var st0: Dictionary = samples[0] if samples.size() > 0 else {}
	for smp in samples:
		if float(smp["t"]) >= float(r["elapsed"]) - 250.0:
			st0 = smp
			break
	var st1: Dictionary = samples[samples.size() - 1] if samples.size() > 0 else s1
	var steady := 0.0
	if samples.size() > 1:
		var dt2: float = float(st1["t"]) - float(st0["t"])
		if dt2 > 10.0:
			steady = Vector2(float(st1["x"]) - float(st0["x"]), float(st1["y"]) - float(st0["y"])).length() / (dt2 / 1000.0)
	var disp := Vector2(dx, dy)
	var aligned := disp.dot(dir)
	var dot := 0.0
	if disp.length() > 0.1:
		dot = disp.normalized().dot(dir.normalized())
	return {"dx": dx, "dy": dy, "dist": disp.length(), "along_dir": aligned, "dir_dot": dot, "avg_speed": disp.length() / el_s, "steady_speed": steady, "max_speed": max_speed, "end_x": s1["x"], "end_y": s1["y"], "onfloor": s1["onfloor"], "elapsed_ms": r["elapsed"]}


func _mem() -> Dictionary:
	var d := {"rss_mb": -1.0, "vms_mb": -1.0, "hwm_mb": -1.0, "static_mb": OS.get_static_memory_usage() / 1048576.0, "static_peak_mb": OS.get_static_memory_peak_usage() / 1048576.0}
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f != null:
		while not f.eof_reached():
			var line: String = f.get_line()
			if line.begins_with("VmRSS:"):
				d["rss_mb"] = float(line.split(":")[1].strip_edges().split(" ")[0]) / 1024.0
			elif line.begins_with("VmHWM:"):
				d["hwm_mb"] = float(line.split(":")[1].strip_edges().split(" ")[0]) / 1024.0
			elif line.begins_with("VmSize:"):
				d["vms_mb"] = float(line.split(":")[1].strip_edges().split(" ")[0]) / 1024.0
		f.close()
	return d


func _anim_label(a: Dictionary) -> String:
	if a.is_empty():
		return "NONE"
	var low: int = int(a.get("anim", 0)) & 0xFF
	var nm: String = str(ANIM_NAMES.get(low, "ANIM_%d" % low))
	if int(a.get("anim", 0)) & (1 << 11):
		nm += "|REVERSE"
	if int(a.get("anim", 0)) & (1 << 8):
		nm += "|LOOP"
	if int(a.get("anim", 0)) & (1 << 10):
		nm += "|END"
	return nm


func _frame_stats(arr: Array) -> Dictionary:
	if arr.size() == 0:
		return {}
	var a: Array = arr.duplicate()
	a.sort()
	var sum := 0.0
	var over33 := 0
	var over50 := 0
	for v in a:
		var f: float = float(v)
		sum += f
		if f > 33.4:
			over33 += 1
		if f > 50.0:
			over50 += 1
	var n: int = a.size()
	return {
		"frames": n, "avg_ms": sum / n, "avg_fps": 1000.0 / (sum / n),
		"p50_ms": float(a[int(n * 0.50)]), "p95_ms": float(a[mini(int(n * 0.95), n - 1)]),
		"p99_ms": float(a[mini(int(n * 0.99), n - 1)]), "max_ms": float(a[n - 1]),
		"over_33ms": over33, "over_50ms": over50,
	}


# ---- movement ---------------------------------------------------------------

func _movement_tests() -> void:
	await _reset_lane()
	var base := _state()
	_log("lane_base", base)
	var res := {}
	# forward
	var r: Dictionary = await _hold(["forward"], 1100.0, 600.0, "live_02_forward")
	res["forward"] = _move_summary(r, Vector2(1, 0))
	_log("move_forward", res["forward"])
	await _wait_sim(500.0)
	res["forward"]["stop_speed"] = Vector2(float(_state()["vx"]), float(_state()["vy"])).length()
	# backward
	await _reset_lane()
	r = await _hold(["backward"], 1100.0, 600.0, "live_03_backward")
	res["backward"] = _move_summary(r, Vector2(-1, 0))
	_log("move_backward", res["backward"])
	# strafe right
	await _reset_lane()
	r = await _hold(["right"], 1100.0, 600.0, "live_04_strafe_right")
	res["strafe_right"] = _move_summary(r, Vector2(0, 1))
	_log("move_strafe_right", res["strafe_right"])
	# strafe left
	await _reset_lane()
	r = await _hold(["left"], 1100.0, 600.0, "live_05_strafe_left")
	res["strafe_left"] = _move_summary(r, Vector2(0, -1))
	_log("move_strafe_left", res["strafe_left"])
	# diagonal forward+right
	await _reset_lane()
	r = await _hold(["forward", "right"], 700.0)
	res["diag_fwd_right"] = _move_summary(r, Vector2(1, 1).normalized())
	_log("move_diag_fwd_right", res["diag_fwd_right"])
	# jump while moving
	await _reset_lane()
	_down("forward")
	await _wait_sim(550.0)
	var pre_jump := _state()
	var t0: float = float(gs.get("sim_ms"))
	_down("jump")
	var airborne := false
	var t_leave := 0.0
	var t_land := 0.0
	var s_leave := {}
	var s_land := {}
	var max_h := 0.0
	var apex_snap := false
	var jump_snapped := false
	var airs: Array = []
	var guard := 0
	while guard < 600:
		guard += 1
		await get_tree().physics_frame
		var s := _state()
		var h: float = float(s["feet_z"]) - float(s["floor"])
		if not bool(s["onfloor"]):
			if not airborne:
				airborne = true
				t_leave = float(s["sim"])
				s_leave = s
				_up("jump")
			max_h = maxf(max_h, h)
			airs.append({"t": float(s["sim"]) - t_leave, "h": h, "vz": s["vz"], "dx": float(s["x"]) - float(s_leave["x"]), "dy": float(s["y"]) - float(s_leave["y"])})
			if not jump_snapped and float(s["sim"]) - t_leave >= 100.0:
				jump_snapped = true
				await _snap("live_06_jump")
			if not apex_snap and float(s["vz"]) <= 0.0:
				apex_snap = true
		elif airborne:
			t_land = float(s["sim"])
			s_land = s
			break
		if float(s["sim"]) - t0 > 3000.0:
			break
	_up("forward")
	_up("jump")
	var jump_d := {
		"pre_speed": Vector2(float(pre_jump["vx"]), float(pre_jump["vy"])).length(),
		"airborne": airborne, "max_height": max_h, "air_time_ms": t_land - t_leave if t_land > 0.0 else -1.0,
		"lands_onfloor": (not s_land.is_empty()) and bool(s_land.get("onfloor", false)),
		"land_feet_z": float(s_land.get("feet_z", 0.0)) if not s_land.is_empty() else -1.0,
		"land_floor": float(s_land.get("floor", 0.0)) if not s_land.is_empty() else -1.0,
		"air_horiz_dist": Vector2(float(s_land.get("x", 0.0)) - float(s_leave.get("x", 0.0)), float(s_land.get("y", 0.0)) - float(s_leave.get("y", 0.0))).length() if not s_land.is_empty() and not s_leave.is_empty() else 0.0,
		"samples": airs.size(),
	}
	res["jump_while_moving"] = jump_d
	_log("move_jump_while_moving", jump_d)
	# air control: jump forward, add strafe right in air
	await _reset_lane()
	_down("forward")
	await _wait_sim(650.0)
	var pre_air := _state()
	_down("jump")
	airborne = false
	s_leave = {}
	var air_el := 0.0
	var mid_s := {}
	var land_s := {}
	guard = 0
	while guard < 600:
		guard += 1
		await get_tree().physics_frame
		var s := _state()
		if not bool(s["onfloor"]):
			if not airborne:
				airborne = true
				s_leave = s
				_up("jump")
				_down("right")
			air_el = float(s["sim"]) - float(s_leave["sim"])
			if mid_s.is_empty() and air_el >= 350.0:
				mid_s = s
		elif airborne:
			land_s = s
			break
		if float(s["sim"]) - float(s_leave.get("sim", float(gs.get("sim_ms")))) > 2500.0:
			break
	_up("right")
	_up("forward")
	var air_d := {
		"pre_right_speed": float(pre_air["vy"]),
		"airborne": airborne, "air_time_ms": air_el if land_s.is_empty() else float(land_s["sim"]) - float(s_leave["sim"]),
		"takeoff_vy": float(s_leave.get("vy", 0.0)), "mid_vy": float(mid_s.get("vy", 0.0)) if not mid_s.is_empty() else 0.0,
		"mid_dy": (float(mid_s.get("y", 0.0)) - float(s_leave.get("y", 0.0))) if not mid_s.is_empty() else 0.0,
		"landed": not land_s.is_empty(),
	}
	res["air_control"] = air_d
	_log("move_air_control", air_d)
	# crouch: eye height and crouched speed
	await _reset_lane()
	var eye_stand := float(_state()["eye"])
	_down("crouch")
	await _wait_sim(700.0)
	var s_crouch := _state()
	await _snap("live_07_crouch")
	var cr: Dictionary = await _hold(["forward"], 1200.0)
	var cram := _move_summary(cr, Vector2(1, 0))
	_up("crouch")
	await _wait_sim(800.0)
	var s_after := _state()
	var crouch_d := {
		"eye_stand": eye_stand, "eye_crouched": float(s_crouch["eye"]), "crouching_flag": bool(s_crouch["crouch"]),
		"forward_speed_crouched": cram["steady_speed"], "max_speed_crouched": cram["max_speed"], "dist_crouched": cram["dist"],
		"eye_after_release": float(s_after["eye"]), "crouch_flag_after": bool(s_after["crouch"]),
	}
	res["crouch"] = crouch_d
	_log("move_crouch", crouch_d)
	_release_all()
	_g_write("movement", res)


# ---- mouse look -------------------------------------------------------------

func _mouse_test() -> void:
	await _reset_lane()
	var s0 := _state()
	var has_focus: bool = get_window().has_focus()
	_motion_event(110.0, -55.0)
	await _wait_sim(40.0)
	var s1 := _state()
	var dyaw: float = float(s1["yaw"]) - float(s0["yaw"])
	var dpitch: float = float(s1["pitch"]) - float(s0["pitch"])
	# second motion: reverse yaw and pitch
	_motion_event(-55.0, 27.5)
	await _wait_sim(40.0)
	var s2 := _state()
	var d := {
		"mouse_mode_captured": Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "window_has_focus": has_focus,
		"dx1": 110.0, "dy1": -55.0, "yaw0": s0["yaw"], "pitch0": s0["pitch"], "yaw1": s1["yaw"], "pitch1": s1["pitch"],
		"dyaw1": dyaw, "dpitch1": dpitch, "expected_dyaw1": 110.0 * 3.0 / 33.0, "expected_dpitch1": 55.0 * 3.0 / 33.0,
		"dx2": -55.0, "dy2": 27.5, "dyaw2": float(s2["yaw"]) - float(s1["yaw"]), "dpitch2": float(s2["pitch"]) - float(s1["pitch"]),
	}
	_log("mouse_look", d)


func _g_write(key: String, val: Variant) -> void:
	# accumulate into a global results dict stored via metadata
	var res: Dictionary = get_meta("res", {})
	res[key] = val
	set_meta("res", res)


# ---- weapons ----------------------------------------------------------------

func _weapon_tests() -> void:
	await _reset_lane()
	await _wait_sim(400.0)  # spawn gunwait 200 ms
	var res := {}
	var s0 := _state()
	var mag0: int = int(s0["mag"])
	var pitch0: float = float(s0["pitch"])
	_down("forward")
	await _wait_sim(500.0)
	_down("attack")
	var t0: float = float(gs.get("sim_ms"))
	var flash_seen := false
	var flash_frames := 0
	var snapped := false
	var guard := 0
	while guard < 400:
		guard += 1
		await get_tree().physics_frame
		var fl: MeshInstance3D = null
		if p._slot_info.size() > 0:
			fl = p._slot_info[0].get("flash") as MeshInstance3D
		if fl != null and fl.visible:
			flash_seen = true
			flash_frames += 1
		if not snapped and float(gs.get("sim_ms")) - t0 >= 70.0:
			snapped = true
			await _snap("live_08_fire_moving")
		if float(gs.get("sim_ms")) - t0 >= 420.0:
			break
	_up("attack")
	await _wait_sim(160.0)
	var s1 := _state()
	_up("forward")
	await _wait_sim(300.0)
	res["fire_while_moving"] = {
		"gun": int(s0["gun"]), "mag_before": mag0, "mag_after": int(s1["mag"]), "shots": mag0 - int(s1["mag"]),
		"reserve_before": int(s0["reserve"]), "reserve_after": int(s1["reserve"]),
		"muzzle_flash_visible_frames": flash_frames, "muzzle_flash_seen": flash_seen,
		"pitch_before": pitch0, "pitch_after": float(s1["pitch"]), "recoil_pitch_delta": float(s1["pitch"]) - pitch0,
		"moved_x": float(s1["x"]) - float(s0["x"]), "moved_y": float(s1["y"]) - float(s0["y"]),
		"viewmodel_anim": _vm_anim_info(),
	}
	_log("weapon_fire_while_moving", res["fire_while_moving"])
	# reload (R key event; player _unhandled_input handles KEY_R)
	await _wait_sim(350.0)
	var rb := _state()
	var t_press: float = float(gs.get("sim_ms"))
	_key_event(KEY_R, true)
	await get_tree().physics_frame
	_key_event(KEY_R, false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rs := _state()
	var reload_started := bool(rs["reloading"])
	await _wait_sim(650.0)
	await _snap("live_09_reload")
	var mid_state := _state()
	var mag_mid: int = int(mid_state["mag"])
	var reserve_mid: int = int(mid_state["reserve"])
	var reloading_mid: bool = bool(mid_state["reloading"])
	guard = 0
	while bool(_state()["reloading"]) and guard < 600:
		guard += 1
		await get_tree().physics_frame
	var re := _state()
	res["reload"] = {
		"mag_before": int(rb["mag"]), "reserve_before": int(rb["reserve"]), "reloading_after_press": reload_started,
		"mag_mid": mag_mid, "reserve_mid": reserve_mid, "mag_after": int(re["mag"]), "reserve_after": int(re["reserve"]),
		"reloading_650ms_after_press": reloading_mid, "reload_total_ms": float(gs.get("sim_ms")) - t_press,
	}
	_log("weapon_reload", res["reload"])
	# switching 1/2/4 primary/secondary/melee (and 3 grenade / 5 unbound)
	await _wait_sim(250.0)
	var sw := {}
	sw["switch_to_pistol"] = await _switch_check(KEY_2, WeaponDB.PISTOL, "live_10_pistol")
	sw["switch_to_knife"] = await _switch_check(KEY_4, WeaponDB.KNIFE, "live_11_knife")
	sw["switch_to_primary"] = await _switch_check(KEY_1, WeaponDB.ASSAULT, "live_12_primary")
	var before3: int = int(_state()["gun"])
	await _key_tap(KEY_3)
	await _wait_sim(150.0)
	sw["key3_grenade"] = {"before": before3, "after": int(_state()["gun"]), "selectable": p._is_selectable(WeaponDB.GRENADE)}
	var before5: int = int(_state()["gun"])
	await _key_tap(KEY_5)
	await _wait_sim(150.0)
	sw["key5_unbound"] = {"before": before5, "after": int(_state()["gun"])}
	var before_q: int = int(_state()["gun"])
	await _key_tap(KEY_Q)
	await _wait_sim(700.0)
	sw["quick_switch_Q"] = {"before": before_q, "after": int(_state()["gun"])}
	res["weapon_switch"] = sw
	_log("weapon_switch", sw)
	_g_write("weapons", res)


func _vm_anim_info() -> Dictionary:
	var out := {"slots": p._slots.size()}
	if p._slots.size() > 0 and p._slot_info.size() > 0:
		var info: Dictionary = p._slot_info[0]
		var node: Node3D = info.get("node") as Node3D
		var mi: MeshInstance3D = null
		if node != null:
			for c in node.get_children():
				if c is MeshInstance3D:
					mi = c as MeshInstance3D
					break
		out["current_gun"] = p.current_gun
		out["visible"] = p._slots[0].visible
		out["node_scale"] = node.scale.x if node != null else 0.0
		if mi != null and mi.mesh != null:
			out["aabb_size"] = mi.mesh.get_aabb().size
		var fl: MeshInstance3D = info.get("flash") as MeshInstance3D
		out["flash_visible"] = fl != null and fl.visible
	return out


func _switch_check(keycode: int, want_gun: int, snap_name: String) -> Dictionary:
	var before := _state()
	var t0: float = float(gs.get("sim_ms"))
	await _key_tap(keycode)
	var switched := -1
	var guard := 0
	while guard < 800:
		guard += 1
		await get_tree().physics_frame
		if int(p.current_gun) == want_gun and int(p.get("_switching_to")) < 0:
			switched = 1
			break
		if float(gs.get("sim_ms")) - t0 > 4000.0:
			break
	var s := _state()
	var out := {
		"key": keycode, "want_gun": want_gun, "gun_before": int(before["gun"]), "gun_after": int(s["gun"]),
		"switching_to_after": int(s["switching"]), "completed": switched == 1, "elapsed_ms": float(gs.get("sim_ms")) - t0,
		"mag": int(s["mag"]), "reserve": int(s["reserve"]), "viewmodel": _vm_anim_info(),
	}
	_log("weapon_switch_step", out)
	if snap_name != "":
		await _snap(snap_name)
	await _wait_sim(150.0)
	return out


# ---- bots / combat / death / respawn ---------------------------------------

func _restore_bots() -> void:
	for b in (gs.get("bots") as Array):
		var bb: Bot = b as Bot
		bb.set_physics_process(true)
		bb.set_process(true)
		bb.visible = true
		gs.call("respawn_bot", bb)


func _bot_states() -> Array:
	var out: Array = []
	for b in (gs.get("bots") as Array):
		var bb: Bot = b as Bot
		out.append({"name": bb.bot_name, "team": bb.team, "skin": bb._skin_idx, "alive": bb.alive, "health": bb.health, "pos": [snappedf(bb.position.x, 0.01), snappedf(bb.position.y, 0.01), snappedf(bb.position.z, 0.01)], "anim": _anim_label(bb._cur_anim), "speed": snappedf(Vector2(bb.motion.vel.x, bb.motion.vel.y).length() * bb.motion.maxspeed, 0.01)})
	return out


func _bot_kill_test() -> Dictionary:
	await _wait_sim(900.0)
	_log("bots_active_initial", {"bots": _bot_states()})
	var target: Bot = null
	for b in (gs.get("bots") as Array):
		var bb: Bot = b as Bot
		if bb.alive and ((int(bb.team) & 1) != (int(p.team) & 1)):
			target = bb
			break
	if target == null:
		return {"error": "no_alive_enemy_bot"}
	var placed := await _place_near_bot(target, 6.8)
	if not placed:
		return {"error": "no_clear_spot"}
	# Test hook (bot.gd passive): all bots keep moving/strafing/animating but hold fire, so a
	# nearby second enemy bot cannot kill the scripted player mid-measurement. The player's
	# weapon and the target's PAIN/DEATH states are then the only damage source.
	for b in (gs.get("bots") as Array):
		(b as Bot).passive = true
	# short settle so the bot notices the player and spawn gunwait (200 ms) expires
	await _wait_sim(260.0)
	var placed2 := await _aim_at_bot(target, 1.0)
	var score0: int = int(gs.get("player_score"))
	var health0: int = target.health
	_down("attack")
	var t0: float = float(gs.get("sim_ms"))
	var dead := false
	var min_health: int = health0
	var snap_fire := false
	var snapped_death := false
	var anims_seen: Dictionary = {}
	var guard := 0
	while guard < 600:
		guard += 1
		await get_tree().physics_frame
		_aim_at_bot(target, 0.0)
		min_health = mini(min_health, target.health)
		anims_seen[_anim_label(target._cur_anim)] = true
		if not snap_fire and float(gs.get("sim_ms")) - t0 >= 120.0:
			snap_fire = true
			await _snap("live_13_combat")
		if not target.alive:
			dead = true
			if not snapped_death:
				snapped_death = true
				await _wait_sim(160.0)
				anims_seen[_anim_label(target._cur_anim)] = true
				await _snap("live_14_bot_death")
				break
		if float(gs.get("sim_ms")) - t0 > 2500.0:
			break
	_up("attack")
	for b in (gs.get("bots") as Array):
		(b as Bot).passive = false
	await _wait_sim(100.0)
	return {
		"target": target.bot_name, "team": target.team, "skin": target._skin_idx, "placed": placed2,
		"health_before": health0, "health_after": target.health, "min_health_seen": min_health, "killed": dead,
		"score_before": score0, "score_after": int(gs.get("player_score")), "elapsed_ms": float(gs.get("sim_ms")) - t0,
		"bot_anim_states_seen": anims_seen.keys(), "player_mag_after": int(p.mag.get(p.current_gun, 0)),
	}


func _place_near_bot(bot: Bot, dist: float, k_off: int = 0) -> bool:
	var bf: Vector3 = bot.position
	for kk in 24:
		var k: int = (kk + k_off) % 24
		var ang: float = float(k) * TAU / 24.0
		var dirg := Vector3(cos(ang), 0.0, sin(ang))
		var cand: Vector3 = bf + dirg * dist
		var cell: Vector2i = map.cell_of_pos(cand)
		if not map.is_open(cell.x, cell.y):
			continue
		var fl: float = map.floor_at(cell.x, cell.y)
		if absf(fl - bf.y) > 0.7:
			continue
		var feet := Vector3(cand.x, fl, cand.z)
		# Use the same standing eye height (4.5) and a wider margin than the bot LOS test (0.5)
		# so the placed player is guaranteed visible to the bot, not only shootable by the player.
		var cand_eye_ac := Vector3(-feet.x, -feet.z, feet.y + 4.5)
		var bot_chest: Vector3 = bot.motion.o - Vector3(0.0, 0.0, 1.0)
		if not map.ray_clear(cand_eye_ac, bot_chest, 0.6):
			continue
		if not map.ray_clear(cand_eye_ac, bot.motion.o, 0.6):
			continue
		p.spawn_at({"pos": feet, "yaw": 0.0})
		await get_tree().physics_frame
		_aim_at_bot(bot, 1.0)
		return true
	return false


func _aim_at_bot(bot: Bot, apply_view: float) -> bool:
	if not bot.alive:
		return false
	var target: Vector3 = bot.motion.o - Vector3(0.0, 0.0, 0.9)
	var v: Vector3 = target - p.motion.o
	if v.length() < 0.01:
		return false
	var yaw_deg: float = rad_to_deg(atan2(v.x, -v.y))
	var pitch_deg: float = rad_to_deg(asin(clampf(v.normalized().z, -1.0, 1.0)))
	p.set("_yaw", yaw_deg)
	p.set("_pitch", pitch_deg)
	p.motion.yaw = yaw_deg
	p.motion.pitch = pitch_deg
	if apply_view > 0.0:
		p.call("_apply_view", apply_view)
	return true


func _bot_tests() -> void:
	_restore_bots()
	await _wait_msec(250.0)
	var kill_d := await _bot_kill_test()
	_log("bot_kill", kill_d)
	# let a second bot attack the player and record death / overlay / click respawn
	var attacker: Bot = null
	for b in (gs.get("bots") as Array):
		var bb: Bot = b as Bot
		if bb.alive and ((int(bb.team) & 1) != (int(p.team) & 1)):
			attacker = bb
			break
	for b in (gs.get("bots") as Array):
		(b as Bot).passive = false
	var atk_d := {"attacker": "", "died": false}
	if attacker != null:
		var placed := false
		for koff in [0, 3, 6, 9, 12, 15, 18, 21]:
			placed = await _place_near_bot(attacker, 7.0, koff)
			if not placed:
				continue
			attacker._think_ms = 0.0
			await get_tree().physics_frame
			await get_tree().physics_frame
			if attacker._see_player:
				break
		attacker._burst_pause_ms = 0.0
		attacker._burst_left = 0
		attacker._fire_ms = 0.0
		attacker._think_ms = 0.0
		atk_d["attacker"] = attacker.bot_name
		atk_d["placed"] = placed
		if placed:
			var hp0: int = p.health
			var t0: float = float(gs.get("sim_ms"))
			var snapped_attack := false
			var anims: Dictionary = {}
			var guard := 0
			while guard < 1600:
				guard += 1
				await get_tree().physics_frame
				anims[_anim_label(attacker._cur_anim)] = true
				if not snapped_attack and _anim_label(attacker._cur_anim).begins_with("ATTACK"):
					snapped_attack = true
					await _snap("live_15_bot_attack")
				if not p.alive:
					break
				if float(gs.get("sim_ms")) - t0 > 9000.0:
					break
			atk_d["health_before"] = hp0
			atk_d["health_after"] = p.health
			atk_d["died"] = not p.alive
			atk_d["time_ms"] = float(gs.get("sim_ms")) - t0
			atk_d["bot_anims_seen"] = anims.keys()
			atk_d["attacker_alive"] = attacker.alive
	_log("bot_attack_player", atk_d)
	if p.alive:
		# scripted fallback only to exercise the death overlay + click-to-respawn path
		atk_d["forced_damage_fallback"] = true
		p.take_damage(999, WeaponDB.ASSAULT, "Viper", Vector3.ZERO, false)
		await get_tree().physics_frame
		_log("forced_death", {"alive": p.alive})
	else:
		atk_d["forced_damage_fallback"] = false
	# Phase 7 recording: automatic respawn about 3 s after death (no click needed), dead
	# scoreboard and death camera stay visible meanwhile.
	await _wait_sim(2450.0)
	var dead_state := {"alive": p.alive, "respawn_timer": float(gs.get("player_respawn_timer")), "last_killer": str(gs.get("last_killer")), "scoreboard": (gs.get("hud") as Hud).is_scoreboard_open(), "corpse": gs.get("_corpse") != null}
	await _snap("live_16_dead_deathcam")
	var t_wait0: float = float(gs.get("sim_ms"))
	var respawned := false
	var ms_after_2_45s := -1.0
	for i in 600:
		await get_tree().physics_frame
		if p.alive:
			respawned = true
			ms_after_2_45s = float(gs.get("sim_ms")) - t_wait0
			break
	var rs := _state()
	await _snap("live_17_respawn")
	var respawn_ok: bool = respawned and p.health == 100 and float(gs.get("player_respawn_timer")) <= 0.0
	_log("death_respawn", {"before_wait": dead_state, "auto_respawned": respawned, "respawn_ok": respawn_ok, "alive": p.alive, "pos": [rs["x"], rs["y"], rs["feet_z"]], "yaw": rs["yaw"], "ms_respawn_after_2_45s": ms_after_2_45s, "fallback_damage": atk_d["forced_damage_fallback"]})
	_g_write("bots", {"kill": kill_d, "attack": atk_d, "dead_before_respawn": dead_state, "respawned": respawned, "respawn_ok": respawn_ok, "respawn_state": rs})


func _perf_window() -> void:
	await _wait_msec(600.0)
	_exclude_frames = 0
	frames_ms.clear()
	var wall0 := Time.get_ticks_msec()
	var sim0: float = float(gs.get("sim_ms"))
	var phys0: int = Engine.get_physics_frames()
	await _wait_msec(2400.0)
	var wall1 := Time.get_ticks_msec()
	var sim1: float = float(gs.get("sim_ms"))
	var phys1: int = Engine.get_physics_frames()
	var stats := _frame_stats(frames_ms)
	var perf := {
		"window_ms": wall1 - wall0, "sim_delta_ms": sim1 - sim0, "sim_to_wall_ratio": (sim1 - sim0) / float(maxi(wall1 - wall0, 1)),
		"physics_frames": phys1 - phys0, "frame_stats": stats, "mem_end": _mem(), "bots_active": (gs.get("bots") as Array).size(),
		"player_alive": p.alive, "round_over": bool(gs.get("round_over")),
		"tree_paused": get_tree().paused, "game_paused": bool(gs.get("paused")),
	}
	_log("perf_window", perf)
	_g_write("perf_window", perf)


func _write_summary(summary: Dictionary) -> void:
	var f := FileAccess.open(out_dir.path_join("live_summary.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary, "\t"))
		f.close()


func _build_summary() -> Dictionary:
	var all_stats := _frame_stats(frames_ms)
	var wall_total: float = float(Time.get_ticks_msec() - _game_started_at_ms) / 1000.0
	var res: Dictionary = get_meta("res", {})
	var out := {
		"note": "Scripted live-window run (engine window rendered on DISPLAY=:0; events injected by the driver). Not human play.",
		"engine": Engine.get_version_info().get("string", ""), "adapter": RenderingServer.get_video_adapter_name(),
		"map": Settings.map_name, "bots": (gs.get("bots") as Array).size(),
		"window_size": get_window().size, "viewport_size": get_viewport().get_visible_rect().size,
		"use_events_for_actions": use_events,
		"all_frame_stats": all_stats, "run_wall_s_after_game_load": wall_total,
		"mem_at_end": _mem(),
		"results": res,
	}
	return out


func _finish(code: int) -> void:
	var f := FileAccess.open(out_dir.path_join("live_log.txt"), FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(log_lines) + "\n")
		f.close()
	get_tree().quit(code)
