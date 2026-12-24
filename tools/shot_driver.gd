extends Node
## Dev-only screenshot driver. Not used by the game.
## godot --path . res://tools/shot.tscn -- --map=ac_desert --out=/tmp/a.png --wait=5 [--yaw=180 --pitch=0 --cell=x,y] [--size=1280x720]

var _map := "ac_desert"
var _out := "/tmp/shot.png"
var _wait := 5.0
var _yaw := ""
var _pitch := ""
var _cell := ""
var _pos := ""
var _bots := -1
var _size := Vector2i(1280, 720)
var _fps := 60
var _botdemo := ""
var _botidx := 0
var _fire := false
var _fire_shot := -1
var _gun := -1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			_map = a.substr(6)
		elif a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--wait="):
			_wait = float(a.substr(7))
		elif a.begins_with("--yaw="):
			_yaw = a.substr(6)
		elif a.begins_with("--pitch="):
			_pitch = a.substr(8)
		elif a.begins_with("--cell="):
			_cell = a.substr(7)
		elif a.begins_with("--pos="):
			_pos = a.substr(6)
		elif a.begins_with("--bots="):
			_bots = int(a.substr(7))
		elif a.begins_with("--size="):
			var sp := a.substr(7).split("x")
			if sp.size() == 2:
				_size = Vector2i(int(sp[0]), int(sp[1]))
		elif a.begins_with("--fps="):
			_fps = int(a.substr(6))
		elif a.begins_with("--botdemo="):
			_botdemo = a.substr(10)
		elif a.begins_with("--botidx="):
			_botidx = int(a.substr(9))
		elif a == "--fire":
			_fire = true
		elif a.begins_with("--shot="):
			_fire_shot = int(a.substr(7))
		elif a.begins_with("--gun="):
			_gun = int(a.substr(6))
	Settings.map_name = _map
	if _bots >= 0:
		Settings.bot_count = _bots
	var vp := SubViewport.new()
	vp.size = _size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(vp)
	var gs: Node = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	vp.add_child(gs)
	# Dev tool only: do not capture the desktop mouse or apply real mouse motion to
	# the posed screenshot player; keep renders deterministic.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	if _botdemo != "":
		# Demo mode: freeze every live bot so nobody shoots the player during the wait.
		for b in (gs.get("bots") as Array):
			var bb: Bot = b as Bot
			bb.alive = false
			bb.respawn_at_ms = 1.0e12
			bb.visible = false
			bb.set_process(false)
	var p: Player = gs.get("player") as Player
	if p != null:
		p.set_process_unhandled_input(false)
		if _pos != "":
			# Exact AC x,y coordinates (used to match a live AC 1.3.0.2 reference frame).
			var pp := _pos.split(",")
			if pp.size() == 2:
				var px := float(pp[0])
				var py := float(pp[1])
				var pfl: float = gs.map.floor_at(int(floor(px)), int(floor(py)))
				var sp3 := {"pos": Vector3(-px, pfl, -py), "yaw": float(_yaw) if _yaw != "" else 0.0}
				p.spawn_at(sp3)
		elif _cell != "":
			var parts := _cell.split(",")
			if parts.size() == 2:
				var cx := float(parts[0])
				var cy := float(parts[1])
				var sp2 := {"pos": Vector3(-cx, gs.map.floor_at(int(cx), int(cy)), -cy), "yaw": 0.0, "cell": Vector2i(int(cx), int(cy))}
				p.spawn_at(sp2)
		await get_tree().process_frame
		if _yaw != "":
			p.set("_yaw", float(_yaw))
		if _pitch != "":
			p.set("_pitch", float(_pitch))
		if _gun >= 0:
			p.set("current_gun", _gun)
			if _gun == WeaponDB.AKIMBO:
				p.set("akimbo", true)
			if int((p.mag as Dictionary).get(_gun, 0)) <= 0:
				(p.mag as Dictionary)[_gun] = 8
			p.call("_rebuild_viewmodel")
	await get_tree().create_timer(_wait).timeout
	if _botdemo != "":
		_apply_botdemo(gs, p)
	if p != null and (_fire or _fire_shot >= 0):
		# Test-only: fire one shot shortly before the capture so the shoot anim/muzzle flash show.
		if _fire_shot >= 0:
			p.set("current_gun", _fire_shot)
			if int(p.mag.get(_fire_shot, 0)) <= 0:
				p.mag[_fire_shot] = 8
			p.call("_rebuild_viewmodel")
		var m0: int = int(p.mag.get(p.current_gun, 0))
		Input.action_press("attack")
		for _k in 30:
			await get_tree().physics_frame
			await get_tree().process_frame
			if int(p.mag.get(p.current_gun, 0)) < m0:
				break
		Input.action_release("attack")
		await get_tree().process_frame
		if not p._slot_info.is_empty():
			var fl: MeshInstance3D = p._slot_info[0].get("flash") as MeshInstance3D
			print("FIRE gun=", p.current_gun, " la=", p.get("_lastaction"), " now=", p.get("_now"), " mass=", p.mag.get(p.current_gun, 0), " flash=", (fl != null and fl.visible), " fpos=", (fl.global_position if fl != null else Vector3.ZERO), " camz=", p.cam.global_position.z)
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	img.save_png(_out)
	print("SHOT ", _out, " ", img.get_width(), "x", img.get_height())
	get_tree().quit()


## Dev-only: pose one bot in front of the player to check the AC renderclient states.
func _apply_botdemo(gs: Node, p: Player) -> void:
	if p == null:
		return
	var bots: Array = gs.get("bots") as Array
	if bots.is_empty():
		return
	var bot: Bot = bots[clampi(_botidx, 0, bots.size() - 1)] as Bot
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	# Pick a clear 8-cube lane from the player's spawn so no wall hides the model.
	var feet: Vector3 = p.motion.godot_feet()
	var best_yaw: float = float(p.get("_yaw"))
	for k in 24:
		var yaw_try: float = float(k) * 15.0
		var yr_try: float = deg_to_rad(yaw_try)
		var f_try := Vector3(-sin(yr_try), 0.0, cos(yr_try))
		var ok := true
		for d in [1.5, 3.0, 4.5, 6.0, 7.0, 8.0]:
			var q: Vector3 = feet + f_try * d
			var c: Vector2i = gs.map.cell_of_pos(q)
			if not gs.map.is_open(c.x, c.y) or absf(gs.map.floor_at(c.x, c.y) - feet.y) > 0.7 or gs.map.ceil_at(c.x, c.y) - feet.y < 5.2:
				ok = false
				break
		if ok:
			var a_ac: Vector3 = Vector3(-(feet.x + f_try.x * 0.4), -(feet.z + f_try.z * 0.4), feet.y + 2.5)
			var b_ac: Vector3 = Vector3(-(feet.x + f_try.x * 8.0), -(feet.z + f_try.z * 8.0), feet.y + 2.5)
			if gs.map.ray_clear(a_ac, b_ac, 0.1):
				best_yaw = yaw_try
				break
	p.set("_yaw", best_yaw)
	p.set("_pitch", 0.0)
	p.call("_apply_view", 1.0)
	var yr: float = deg_to_rad(best_yaw)
	var fwd := Vector3(-sin(yr), 0.0, cos(yr))
	var bfeet: Vector3 = feet + fwd * 7.5
	bot.spawn({"pos": feet, "yaw": best_yaw + 180.0})
	bot.motion.set_from_feet_godot(bfeet)
	bot.position = bfeet
	bot.visible = true
	bot.passive = true
	bot.motion.maxspeed = 22.0
	var now: float = float(gs.get("sim_ms"))
	var eval_t: float = now
	bot._lastpain_ms = -100000.0
	bot._lastaction_ms = -100000.0
	bot._move = 0.0
	bot._strafe = 0.0
	bot.motion.onfloor = true
	bot.motion.timeinair = 0.0
	bot.motion.crouching = false
	match _botdemo:
		"run":
			bot._move = 1.0
			eval_t = now + 160.0
		"runback":
			bot._move = -1.0
			eval_t = now + 160.0
		"attack":
			bot._lastaction_ms = now
			eval_t = now + 70.0
		"jump":
			bot.motion.onfloor = false
			bot.motion.timeinair = 200.0
		"crouch":
			bot.motion.crouching = true
		"pain":
			bot._lastpain_ms = now - 20.0
			eval_t = now + 40.0
		"death":
			bot.take_damage(999, WeaponDB.ASSAULT, false)
			eval_t = now + 120.0
		"lying":
			bot.take_damage(999, WeaponDB.ASSAULT, false)
			eval_t = now + 2600.0
	if _botdemo == "lying" or _botdemo == "death":
		p.set("_pitch", -14.0)
		p.call("_apply_view", 1.0)
	bot._cur_anim = {}
	bot._prev_anim = {}
	bot._last_render_ms = -1.0e9
	bot._update_visual(eval_t)
	var cam_fwd: Vector3 = -p.cam.global_basis.z
	var to_bot: Vector3 = (bot.position - p.cam.global_position).normalized()
	print("BOTDEMO ", _botdemo, " team=", bot.team, " skin=", bot._skin_idx, " pyaw=", p.get("_yaw"), " byaw=", bot.motion.yaw, " pos=", bot.position, " camdot=", snappedf(cam_fwd.dot(to_bot), 0.001), " vis=", bot._model.visible, " light=", gs.map.light_at_pos(bot.position))
