extends Node
## Dev validation for the engine-first foundation (200 Hz sim, ACMotion, map coords,
## pickups, hitscan). Run: godot --headless --path . res://tools/test_play.tscn
## Prints "TEST PASS"/"TEST FAIL" lines and exits non-zero on any failure.

var _fails := 0
var _gs: Node


func _ready() -> void:
	_run()


func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("TEST PASS ", name, " ", detail)
	else:
		_fails += 1
		print("TEST FAIL ", name, " ", detail)


func _wait_physics(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _aim_ac(p: Player, target_ac: Vector3) -> void:
	var eye: Vector3 = p.motion.o
	var d: Vector3 = (target_ac - eye).normalized()
	p._yaw = rad_to_deg(atan2(d.x, -d.y))
	p._pitch = rad_to_deg(asin(clampf(d.z, -1.0, 1.0)))
	p._pitchvel = 0.0


func _find_clear_floor_pair(need: int) -> Array:
	# Find a deterministic straight lane on flat floor: the full 3x3 body footprint (AC radius 1.1)
	# for both actors and every cell along the lane must be open, flat, same floor and have
	# >= 5.4 cubes headroom. Otherwise entinmap() can relocate an actor or a wall blocks a shot.
	var m: ACMap = _gs.map
	for cy in range(need + 3, m.ssize - 3):
		for cx in range(3, m.ssize - 3):
			var fl: float = m.floor_at(cx, cy)
			var ok := true
			for yy in range(cy - need - 1, cy + 2):
				for xx in range(cx - 1, cx + 2):
					if not m.is_open(xx, yy):
						ok = false
						break
					var t: int = int(m.types[yy * m.ssize + xx])
					if t == ACMap.TYPE_FHF or t == ACMap.TYPE_CHF or t == ACMap.TYPE_CORNER:
						ok = false
						break
					if absf(m.floor_at(xx, yy) - fl) > 0.01 or m.ceil_at(xx, yy) - fl < 5.4:
						ok = false
						break
				if not ok:
					break
			if not ok:
				continue
			var a := Vector3(cx + 0.5, cy + 0.5, fl + 4.5)
			var b := Vector3(cx + 0.5, cy - need + 0.5, fl + 4.5)
			if m.ray_clear(a, b, 0.5):
				# Return Godot feet positions: T(x,y,z) = (-x, z, -y) -> AC (x, y) maps to Godot (-x, -y).
				return [Vector3(-(cx + 0.5), fl, -(cy + 0.5)), Vector3(-(cx + 0.5), fl, -(cy - need + 0.5)), fl]
	return []


func _make_test_map() -> ACMap:
	var tm := ACMap.new()
	tm.ssize = 8
	tm.waterlevel = -1000
	tm.types.resize(64)
	tm.types.fill(ACMap.TYPE_SPACE)
	tm.floors.resize(64)
	tm.floors.fill(0)
	tm.ceils.resize(64)
	tm.ceils.fill(8)
	tm.vdelta.resize(64)
	tm.vdelta.fill(0)
	tm.tags.resize(64)
	tm.tags.fill(0)
	return tm


## Phase 7 helper: find a walkable 3x3-clear cell whose eye line from a_feet is blocked by
## map geometry. Used to test bot wall occlusion, reacquire and last-known hunting.
func _find_hidden_wall_cell(a_feet: Vector3) -> Dictionary:
	var map: ACMap = _gs.map
	var ax := -a_feet.x
	var ay := -a_feet.z
	var afloor := a_feet.y
	var eye_a := Vector3(ax, ay, afloor + 4.5)
	for cy in range(3, map.ssize - 3):
		for cx in range(3, map.ssize - 3):
			if not map.is_walkable(cx, cy, 5):
				continue
			var fl: float = map.floor_at(cx, cy)
			if absf(fl - afloor) > 12.0:
				continue
			var ok := true
			for yy in range(cy - 1, cy + 2):
				for xx in range(cx - 1, cx + 2):
					if not map.is_open(xx, yy) or absf(map.floor_at(xx, yy) - fl) > 0.01 or map.ceil_at(xx, yy) - fl < 5.4:
						ok = false
						break
				if not ok:
					break
			if not ok:
				continue
			var d: float = Vector2(cx + 0.5 - ax, cy + 0.5 - ay).length()
			if d < 5.0 or d > 26.0:
				continue
			var eye_b := Vector3(cx + 0.5, cy + 0.5, fl + 4.5)
			if map.ray_clear(eye_a, eye_b, 0.0):
				continue
			return {"feet": Vector3(-(cx + 0.5), fl, -(cy + 0.5)), "cell": Vector2i(cx, cy), "dist": d}
	return {}


## Phase 7 helper: surface/shader state of the player's HUD weapon viewmodel.
func _viewmodel_stats(p: Player) -> Dictionary:
	var st := {"meshes": 0, "surfaces": 0, "cull_back": 0, "cull_disabled": 0, "discard": 0, "missing_tex": 0, "bad_mat": 0}
	var stack: Array = []
	for slot in p._slots:
		stack.append(slot)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mesh: Mesh = (n as MeshInstance3D).mesh
			if mesh == null:
				continue
			st["meshes"] = int(st["meshes"]) + 1
			for si in mesh.get_surface_count():
				st["surfaces"] = int(st["surfaces"]) + 1
				var mat: Material = mesh.surface_get_material(si)
				if mat is ShaderMaterial:
					var sm: ShaderMaterial = mat as ShaderMaterial
					if sm.shader == null:
						st["bad_mat"] = int(st["bad_mat"]) + 1
						continue
					var code: String = sm.shader.code
					if code.find("render_mode unshaded, cull_back;") >= 0:
						st["cull_back"] = int(st["cull_back"]) + 1
					if code.find("cull_disabled") >= 0:
						st["cull_disabled"] = int(st["cull_disabled"]) + 1
					if code.find("discard;") >= 0:
						st["discard"] = int(st["discard"]) + 1
					if sm.get_shader_parameter("tex") == null:
						st["missing_tex"] = int(st["missing_tex"]) + 1
				else:
					st["bad_mat"] = int(st["bad_mat"]) + 1
	return st


## Phase 7 helper: ShaderMaterial setup of a loaded MD3 mapmodel.
func _md3_mat_stats(root: Node) -> Dictionary:
	var st := {"surfaces": 0, "back": 0, "double": 0, "cut_085": 0, "cut_0": 0, "missing_tex": 0, "tex_paths": []}
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mesh: Mesh = (n as MeshInstance3D).mesh
			if mesh == null:
				continue
			for si in mesh.get_surface_count():
				st["surfaces"] = int(st["surfaces"]) + 1
				var mat: Material = mesh.surface_get_material(si)
				if mat is ShaderMaterial:
					var sm: ShaderMaterial = mat as ShaderMaterial
					if sm.shader != null:
						var code: String = sm.shader.code
						if code.find("cull_disabled") >= 0:
							st["double"] = int(st["double"]) + 1
						if code.find("render_mode unshaded, cull_back;") >= 0:
							st["back"] = int(st["back"]) + 1
						var c: Variant = sm.get_shader_parameter("alpha_cutoff")
						if c != null:
							if absf(float(c) - 0.85) < 0.001:
								st["cut_085"] = int(st["cut_085"]) + 1
							if absf(float(c)) < 0.001:
								st["cut_0"] = int(st["cut_0"]) + 1
					var tex: Variant = sm.get_shader_parameter("tex")
					if tex == null:
						st["missing_tex"] = int(st["missing_tex"]) + 1
					else:
						var tp: String = (tex as Texture2D).resource_path
						(st["tex_paths"] as Array).append(tp)
	return st


## Phase 7 helper: verify world triangles are front-facing toward their stored normal and
## that every StandardMaterial3D is CULL_BACK with a texture.
func _world_winding_stats(root: Node) -> Dictionary:
	var st := {"tris": 0, "bad": 0, "mats": 0, "mat_bad": 0, "null_tex": 0}
	if root == null:
		return st
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mesh := (n as MeshInstance3D).mesh as ArrayMesh
			if mesh == null:
				continue
			for si in mesh.get_surface_count():
				var mat: Material = mesh.surface_get_material(si)
				if mat is StandardMaterial3D:
					st["mats"] = int(st["mats"]) + 1
					if (mat as StandardMaterial3D).cull_mode != BaseMaterial3D.CULL_BACK:
						st["mat_bad"] = int(st["mat_bad"]) + 1
					if (mat as StandardMaterial3D).albedo_texture == null:
						st["null_tex"] = int(st["null_tex"]) + 1
				var arrays: Array = mesh.surface_get_arrays(si)
				if arrays.size() <= Mesh.ARRAY_NORMAL:
					continue
				var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				for ti in range(0, vs.size() - 2, 3):
					var cr: Vector3 = (vs[ti + 1] - vs[ti]).cross(vs[ti + 2] - vs[ti])
					if cr.length_squared() < 1.0e-12:
						continue
					st["tris"] = int(st["tris"]) + 1
					# Stored normals are compressed by ArrayMesh, and a few twisted FHF/CHF
					# triangles are ~90 deg to their quad normal (dot ~1e-5). Only flag a
					# triangle when its geometric face is clearly away from the viewer side.
					if cr.dot(ns[ti]) > 0.001 * sqrt(cr.length_squared()):
						st["bad"] = int(st["bad"]) + 1
	return st


func _collect_files(dir_path: String, suffix: String, out: Array) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fn: String = da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var full := dir_path.path_join(fn)
			if da.current_is_dir():
				_collect_files(full, suffix, out)
			elif fn.ends_with(suffix):
				out.append(full)
		fn = da.get_next()
	da.list_dir_end()


func _run() -> void:
	# This suite validates the full ac_desert map. dev_test_map has its own suite
	# (tools/test_dev_map.gd), so pin this run to ac_desert while Settings.DEV_MAP_ONLY is on.
	Settings.map_name = "ac_desert"
	_gs = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(_gs)
	await _wait_physics(5)
	var p: Player = _gs.player
	var bots: Array = _gs.bots
	var m: ACMap = _gs.map
	print("TEST start bots=", bots.size(), " pickups=", _gs.pickups.size(), " spawns=", m.spawns.size(), " items=", m.items.size())

	# 1. Clock and architecture.
	var t0: float = float(_gs.sim_ms)
	await _wait_physics(10)
	var dt: float = float(_gs.sim_ms) - t0
	_check("clock_advances_5ms_per_tick", absf(dt - 50.0) <= 0.01, "dt=%.2f" % dt)
	_check("player_motion_on_grid", p.motion != null and p.get_parent() == _gs)
	_check("spawn_active_pickups", _gs.pickups.size() > 0)

	# Keep bots passive while checking player systems.
	for b in bots:
		(b as Bot).passive = true
		(b as Bot).motion.maxspeed = 0.0
	# Remove bots from the test lane by marking them dead but prevent respawn during short test.
	for b in bots:
		(b as Bot).alive = false
		(b as Bot).respawn_at_ms = 1.0e12
		(b as Bot).visible = false

	# 2. AC spawn uses raw entity coordinates then entinmap() snaps to floor.
	var sp0: Dictionary = m.spawns[0]
	var sp_floor: float = m.floor_at(int(sp0["x"]), int(sp0["y"]))
	await _wait_physics(10)
	_check("player_settled_on_floor", p.motion.onfloor, "onfloor=%s eye=%.2f floor=%.2f" % [str(p.motion.onfloor), p.motion.o.z, p.motion.o.z - p.motion.eyeheight])
	_check("player_eyeheight_default", absf(p.eye_height() - 4.5) < 0.001, "eye=%.3f" % p.eye_height())

	# 3. Pickup: AC checkitems coordinates + 500 ms spawn immunity + 250 ms cooldown + respawn.
	var health_pk: Pickup = null
	for pk in _gs.pickups:
		if int(pk.type) == ACMap.ENT_HEALTH and pk.active:
			health_pk = pk
			break
	_check("health_pickup_found", health_pk != null)
	if health_pk != null:
		p.spawn_at({"pos": Vector3(-float(health_pk.x), health_pk.floor_z, -float(health_pk.y)), "yaw": 0.0})
		p.health = 50
		p.armour = 0
		# Still inside spawn immunity (sim just started / spawn just happened).
		_gs._check_pickups()
		var immune_blocked: bool = health_pk.active and p.health == 50
		_check("pickup_spawn_immunity_500ms", immune_blocked, "hp=%d active=%s" % [p.health, str(health_pk.active)])
		_gs._spawn_ms = float(_gs.sim_ms) - 1000.0
		_gs._check_pickups()
		_check("pickup_health_50_to_83", p.health == 83, "hp=%d" % p.health)
		_check("pickup_inactive_after_take", not health_pk.active and not health_pk.visible)
		var delay_s: float = _gs._respawn_time(health_pk.type) as float
		_check("pickup_respawn_delay_np5", absf(health_pk.respawn_at_ms - (float(_gs.sim_ms) + delay_s * 1000.0)) < 0.01, "delay=%.1fs" % delay_s)
		# Cooldown check: re-enable item immediately, pickup must be blocked for 250 ms.
		health_pk.active = true
		health_pk.visible = true
		health_pk.respawn_at_ms = 0.0
		p.health = 50
		_gs._check_pickups()
		_check("pickup_cooldown_250ms", p.health == 50 and health_pk.active)
		await _wait_physics(60)  # 300 ms of ticks
		_gs._check_pickups()
		_check("pickup_after_cooldown", p.health == 83 and not health_pk.active, "hp=%d" % p.health)
		# Respawn tick.
		health_pk.respawn_at_ms = float(_gs.sim_ms)
		await _wait_physics(1)
		_check("pickup_respawns_on_sim_clock", health_pk.active and health_pk.visible)

	# 4. Movement with AC physics: forward reaches ~14-16 cubes/s, collision keeps on floor.
	var pair: Array = _find_clear_floor_pair(7)
	_check("test_lane_found", pair.size() > 0)
	if pair.size() > 0:
		var pfeet: Vector3 = pair[0]
		var bfeet: Vector3 = pair[1]
		var lane_floor: float = float(pair[2])
		p.spawn_at({"pos": pfeet, "yaw": 0.0})
		await _wait_physics(10)
		var ac_y_before: float = p.motion.o.y
		var godot_z_before: float = p.motion.godot_feet().z
		Input.action_press("forward")
		await _wait_physics(60)  # 300 ms
		# AC pl->vel is a normalized direction/friction vector; actual speed = vel * maxspeed.
		var hs: float = Vector2(p.motion.vel.x, p.motion.vel.y).length() * p.motion.maxspeed
		var ac_y_after: float = p.motion.o.y
		var godot_z_after: float = p.motion.godot_feet().z
		Input.action_release("forward")
		_check("forward_speed_near_maxspeed", hs > 12.0 and hs <= 16.01, "speed=%.2f" % hs)
		# yaw 0 forward = AC (0,-1) = Godot +Z.
		_check("forward_moves_ac_minus_y", (ac_y_before - ac_y_after) > 1.0 and (godot_z_after - godot_z_before) > 1.0, "d_ac_y=%.2f d_gz=%.2f" % [ac_y_before - ac_y_after, godot_z_after - godot_z_before])
		var speed_at_release: float = hs
		await _wait_physics(40)
		var stop_speed: float = Vector2(p.motion.vel.x, p.motion.vel.y).length() * p.motion.maxspeed
		# AC ground friction 6: fpsfric = 6/5*20 = 24, vel *= 23/24 each 5 ms tick.
		var expect_stop: float = speed_at_release * pow(23.0 / 24.0, 40.0)
		_check("friction_stops_player", absf(stop_speed - expect_stop) < 0.35 and stop_speed < 4.0, "speed=%.2f expect=%.2f" % [stop_speed, expect_stop])
		_check("stay_on_floor_after_walk", p.motion.onfloor)
		# Mouse sensitivity: 33 px * 3.0 / 33 = 3 degrees.
		var yaw_before: float = p._yaw
		p._mouse_dx = 33.0
		p._mouse_dy = 0.0
		await _wait_physics(2)
		_check("mouse_sensitivity_ac_3deg_per_33px", absf(wrapf(p._yaw - yaw_before, -180.0, 180.0) - 3.0) < 0.01, "dyaw=%.3f" % wrapf(p._yaw - yaw_before, -180.0, 180.0))

		# Camera basis must reproduce the AC view: B = Ry(PI - yaw) * Rx(pitch), T2 world.
		var cam_ok := true
		var right_ok := true
		var worst_fwd := 1.0
		var worst_right := 1.0
		for yaw_t in [0.0, 37.0, 90.0, 180.0, 270.0]:
			for pitch_t in [0.0, 25.0, -15.0]:
				p._yaw = yaw_t
				p._pitch = pitch_t
				p._pitchvel = 0.0
				p._apply_view(1.0)
				var fwd_g: Vector3 = -p.cam.global_basis.z
				var exp_g: Vector3 = _gs._godot_from_ac(p.aim_dir_ac())
				worst_fwd = minf(worst_fwd, fwd_g.dot(exp_g))
				if fwd_g.dot(exp_g) < 0.999:
					cam_ok = false
				var yr: float = deg_to_rad(yaw_t)
				var right_exp: Vector3 = _gs._godot_from_ac(Vector3(cos(yr), sin(yr), 0.0))
				worst_right = minf(worst_right, p.cam.global_basis.x.dot(right_exp))
				if p.cam.global_basis.x.dot(right_exp) < 0.999:
					right_ok = false
		_check("camera_forward_matches_ac_yaw_pitch", cam_ok, "min_dot=%.5f" % worst_fwd)
		_check("camera_right_matches_ac", right_ok, "min_dot=%.5f" % worst_right)

		# Mouse dx>0 must turn toward screen right; mouse dy>0 must look down (AC pitch-).
		p._yaw = 0.0
		p._pitch = 0.0
		p._pitchvel = 0.0
		p._apply_view(1.0)
		var old_right: Vector3 = p.cam.global_basis.x
		p._mouse_dx = 33.0
		p._mouse_dy = 0.0
		await _wait_physics(2)
		p._apply_view(1.0)
		var fwd_after_dx: Vector3 = -p.cam.global_basis.z
		_check("mouse_right_turns_toward_camera_right", fwd_after_dx.dot(old_right) > 0.04, "dot=%.4f yaw=%.2f" % [fwd_after_dx.dot(old_right), p._yaw])
		p._yaw = 0.0
		p._pitch = 0.0
		p._pitchvel = 0.0
		p._mouse_dx = 0.0
		p._mouse_dy = 33.0
		await _wait_physics(2)
		p._apply_view(1.0)
		var fwd_after_dy: Vector3 = -p.cam.global_basis.z
		_check("mouse_down_looks_down", p._pitch < -1.0 and fwd_after_dy.y < -0.04, "pitch=%.2f fy=%.4f" % [p._pitch, fwd_after_dy.y])

		# Jump on flat floor: AC apex 2.943 cubes at ~290 ms, lands at ~600 ms (curtime 5, moveres 10).
		p.spawn_at({"pos": pfeet, "yaw": 0.0})
		await _wait_physics(10)
		var jump_base_z: float = p.motion.o.z - p.motion.eyeheight
		Input.action_press("jump")
		var max_dz := 0.0
		var left_tick := -1
		var land_tick := -1
		for f in 200:
			await get_tree().physics_frame
			if f == 0:
				Input.action_release("jump")
			var fz: float = p.motion.o.z - p.motion.eyeheight
			if not p.motion.onfloor and left_tick < 0:
				left_tick = f + 1
			max_dz = maxf(max_dz, fz - jump_base_z)
			if left_tick > 0 and p.motion.onfloor:
				land_tick = f + 1
				break
		Input.action_release("jump")
		var air_frames: int = (land_tick - left_tick) if land_tick > 0 else -1
		_check("jump_apex_matches_ac_2_94", absf(max_dz - 2.94) < 0.08, "apex=%.3f" % max_dz)
		_check("jump_airtime_matches_ac_600ms", air_frames >= 112 and air_frames <= 126, "air_frames=%d (%d ms)" % [air_frames, air_frames * 5])

		# Crouching blocks jump (AC jumpn: jumpnext = ... && !player1->crouching).
		p.spawn_at({"pos": pfeet, "yaw": 0.0})
		await _wait_physics(10)
		Input.action_press("crouch")
		await _wait_physics(40)
		Input.action_press("jump")
		await _wait_physics(10)
		var crouch_jump_left: bool = not p.motion.onfloor
		Input.action_release("jump")
		Input.action_release("crouch")
		await _wait_physics(40)
		_check("crouch_blocks_jump", not crouch_jump_left)

		# Jump: vel.z positive, leaves floor, lands again.
		Input.action_press("jump")
		await _wait_physics(2)
		Input.action_release("jump")
		var left_floor: bool = not p.motion.onfloor
		await _wait_physics(140)  # 700 ms > AC 200 Hz jump airtime (~585 ms)
		_check("jump_leaves_floor", left_floor)
		_check("jump_lands_back", p.motion.onfloor, "onfloor=%s z=%.2f" % [str(p.motion.onfloor), p.motion.o.z])
		# Crouch: eyeheight moves at 0.6 * maxspeed = 9.6 cubes/s.
		p.spawn_at({"pos": pfeet, "yaw": 0.0})
		await _wait_physics(10)
		Input.action_press("crouch")
		await _wait_physics(20)  # 100 ms -> ~0.96 down = 3.54
		var eh_mid: float = p.eye_height()
		await _wait_physics(40)  # settle to 3.375
		var eh_low: float = p.eye_height()
		Input.action_release("crouch")
		await _wait_physics(50)
		var eh_back: float = p.eye_height()
		_check("crouch_eyeheight_caps_3_375", eh_mid < 4.5 and eh_mid > 3.375 and absf(eh_low - 3.375) < 0.05, "mid=%.3f low=%.3f" % [eh_mid, eh_low])
		_check("stand_eyeheight_back_4_5", absf(eh_back - 4.5) < 0.05, "back=%.3f" % eh_back)

		# 5. Combat through Player._try_attack -> Game.resolve_gun_shot in AC axes.
		var bot: Bot = bots[0] as Bot
		# Phase 7: players are CLA (team 0) and the test target is RVSF (team 1), so kills
		# count as enemy frags (team kills now use AC dokill() rules and cost a frag).
		bot.team = 1
		p.spawn_at({"pos": pfeet, "yaw": 0.0})
		bot.spawn({"pos": bfeet, "yaw": 180.0})
		await _wait_physics(10)
		bot.passive = true
		bot._see_player = false
		bot.motion.maxspeed = 0.0
		var mag_before: int = int(p.mag[WeaponDB.ASSAULT])
		var shots_used := 0
		for i in 8:
			if not bot.alive:
				break
			# Aim at head center (o + 0.2 z) for zone 2.
			_aim_ac(p, bot.motion.o + Vector3(0.0, 0.0, 0.2))
			p._gunwait = 0.0
			p._attacking = true
			p._try_attack()
			p._attacking = false
			shots_used += 1
			await _wait_physics(1)
			print("TEST shot ", i, " bot_hp=", bot.health, " alive=", bot.alive, " zone_score=", _gs.player_score)
		_check("assault_5_headshots_kill", not bot.alive and p.health == 100, "shots=%d hp=%d" % [shots_used, bot.health])
		_check("assault_damage_22_per_shot", shots_used == 5, "shots=%d" % shots_used)
		_check("assault_mag_consumed", int(p.mag[WeaponDB.ASSAULT]) == mag_before - shots_used, "mag=%d" % int(p.mag[WeaponDB.ASSAULT]))
		_check("kill_scored", int(_gs.player_score) == 1, "score=%d" % _gs.player_score)
		var hud: Hud = _gs.hud as Hud
		var last_msg := ""
		if hud._messages.size() > 0:
			last_msg = str((hud._messages[hud._messages.size() - 1] as Dictionary).get("text", ""))
		_check("kill_message", last_msg.find("shredded") >= 0, "msg='%s'" % last_msg)

		# 6. Sniper headshot: x3 damage and gib (only when player shoots).
		bot.spawn({"pos": bfeet, "yaw": 180.0})
		await _wait_physics(10)
		bot.passive = true
		bot.motion.maxspeed = 0.0
		var eye_from: Vector3 = Vector3(p.motion.o.x, p.motion.o.y, p.motion.o.z - 0.2)
		_aim_ac(p, bot.motion.o + Vector3(0.0, 0.0, 0.2))
		var sres: Dictionary = _gs.resolve_gun_shot(p, WeaponDB.SNIPER, eye_from, eye_from + p.aim_dir_ac() * 1000.0)
		_check("sniper_headshot_3x_gib", bool(sres["gib"]) and not bot.alive and int(bot.health) == 0, "hp=%d gib=%s" % [bot.health, str(sres["gib"])])
		_check("gib_scores_2_frags", int(_gs.player_score) == 3, "score=%d" % int(_gs.player_score))

		# 7. Shotgun: 63 rays at close range; damage formula and bot hit.
		# Forward is Godot +Z. Use 3 cubes: > player+bot radii (2.2) so spawn does not relocate,
		# and <= SGDMGDISTB/10 = 5 so the AC close-range bonus applies.
		bot.spawn({"pos": Vector3(pfeet.x, lane_floor, pfeet.z + 3.0), "yaw": 180.0})
		await _wait_physics(5)
		bot.passive = true
		bot.motion.maxspeed = 0.0
		eye_from = Vector3(p.motion.o.x, p.motion.o.y, p.motion.o.z - 0.2)
		var aim_to: Vector3 = bot.motion.o
		var aim_dir: Vector3 = (aim_to - eye_from).normalized()
		var world_targ: Vector3 = _gs.world_aim_ac(eye_from, aim_dir)
		sres = _gs.resolve_gun_shot(p, WeaponDB.SHOTGUN, eye_from, world_targ)
		# AC SGDMGBONUS=65 when from->target eye <= 5 (SGDMGDISTB=50/10); any hit adds >=1.
		_check("shotgun_close_range_hits_bonus", bool(sres["hit_enemy"]) and int(bot.health) <= 34, "hp=%d dmg=%d dist=%.2f" % [int(bot.health), 100 - int(bot.health), eye_from.distance_to(bot.motion.o)])

		# 8. AC map data checks: slopes/signed vdelta, clips/ladders parsed, integer item coords.
		var has_clip := m.clips.size() > 0
		var has_ladder := m.ladders.size() > 0
		_check("map_clips_ladders_parsed", has_clip and has_ladder, "clips=%d ladders=%d" % [m.clips.size(), m.ladders.size()])
		var item_int := m.items.size() > 0 and float(m.items[0]["x"]) == floorf(float(m.items[0]["x"])) and float(m.items[0]["pos"].x) == -float(m.items[0]["x"])
		_check("item_positions_integer_ac", item_int)
		var slope_cells := 0
		var slope_nonzero := 0
		for i in m.types.size():
			if int(m.types[i]) == ACMap.TYPE_FHF or int(m.types[i]) == ACMap.TYPE_CHF:
				slope_cells += 1
				if int(m.vdelta[i]) > 0:
					slope_nonzero += 1
		_check("vdelta_unsigned_slopes_present", slope_cells > 0 and slope_nonzero > 0, "slope_cells=%d nonzero=%d" % [slope_cells, slope_nonzero])
		# Floor/ceil invariant (worldio rldecodecubes clamps floor >= ceil).
		var bad_fc := 0
		for i in m.types.size():
			if int(m.floors[i]) >= int(m.ceils[i]):
				bad_fc += 1
		_check("floor_less_than_ceil_all_cells", bad_fc == 0, "bad=%d" % bad_fc)

		# 9. Phase 2: AC playermodel MD2 pipeline + renderclient animation logic.
		var md2: Dictionary = MD2Loader.get_model("res://assets/models/playermodels/tris.md2", "res://assets/models/playermodels/md2.cfg")
		_check("md2_playermodel_loads", bool(md2.get("ok", false)) and int(md2.get("num_verts", 0)) == 483 and int(md2.get("num_frames", 0)) == 198, str(md2.get("num_verts")) + "/" + str(md2.get("num_frames")))
		_check("md2_tag_head_present", (md2.get("tags", {}) as Dictionary).has("tag_head"))
		var ftex: ImageTexture = md2.get("frames_tex") as ImageTexture
		var fimg: Image = ftex.get_image() if ftex != null else null
		var diff_frames := 0
		if fimg != null:
			for vi in int(md2["num_verts"]):
				if fimg.get_pixel(vi, 0) != fimg.get_pixel(vi, 40):
					diff_frames += 1
		_check("md2_frames_differ_idle_vs_run", diff_frames > 400, "diff=%d" % diff_frames)
		# Frame 0 (idle): feet near 0, head ~5.2 cubes (AC scaleverts mdlscale 155 => 155/1600).
		var am: ArrayMesh = md2["mesh"]
		var v0: PackedVector3Array = am.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var mn_y := 1.0e9
		var mx_y := -1.0e9
		for vv in v0:
			mn_y = minf(mn_y, vv.y)
			mx_y = maxf(mx_y, vv.y)
		_check("md2_scale_matches_ac_scaleverts", absf(mn_y) < 0.2 and mx_y > 4.9 and mx_y < 5.5, "min_y=%.3f max_y=%.3f" % [mn_y, mx_y])
		# Animation table (AC md2.h getdefaultanim) and anpos::setframes.
		var d_idle: Dictionary = bot._default_anim(Bot.ANIM_IDLE, 0)
		var d_run: Dictionary = bot._default_anim(Bot.ANIM_RUN, 0)
		var d_cw: Dictionary = bot._default_anim(Bot.ANIM_CROUCH_WALK, 0)
		var d_death0: Dictionary = bot._default_anim(Bot.ANIM_DEATH, 0)
		var d_death1: Dictionary = bot._default_anim(Bot.ANIM_DEATH, 1)
		var d_lying: Dictionary = bot._default_anim(Bot.ANIM_LYING_DEAD, 0)
		_check("ac_anim_table_frames", int(d_idle["frame"]) == 0 and int(d_idle["range"]) == 40 and int(d_run["frame"]) == 40 and int(d_run["range"]) == 6 and int(d_cw["frame"]) == 154 and int(d_cw["range"]) == 6 and int(d_death0["frame"]) == 178 and int(d_death1["frame"]) == 184 and int(d_lying["frame"]) == 183 and int(d_lying["range"]) == 1, "%d/%d %d/%d death=%d,%d lying=%d/%d" % [int(d_run["frame"]), int(d_run["range"]), int(d_cw["frame"]), int(d_cw["range"]), int(d_death0["frame"]), int(d_death1["frame"]), int(d_lying["frame"]), int(d_lying["range"])])
		var st_run := {"anim": Bot.ANIM_RUN | Bot.ANIM_LOOP, "frame": 40, "range": 6, "speed": 100.0, "basetime": 0.0}
		var fr_mid: Array = bot._anim_frames(st_run, 250.0)
		var fr_wrap: Array = bot._anim_frames(st_run, 550.0)
		_check("anpos_loop_interp", float(fr_mid[0]) == 42.0 and float(fr_mid[1]) == 43.0 and absf(float(fr_mid[2]) - 0.5) < 0.001, "%s" % str(fr_mid))
		_check("anpos_loop_wrap", float(fr_wrap[0]) == 45.0 and float(fr_wrap[1]) == 40.0 and absf(float(fr_wrap[2]) - 0.5) < 0.001, "%s" % str(fr_wrap))
		var st_rev: Dictionary = st_run.duplicate()
		st_rev["anim"] = Bot.ANIM_RUN | Bot.ANIM_LOOP | Bot.ANIM_REVERSE
		var fr_rev: Array = bot._anim_frames(st_rev, 250.0)
		_check("anpos_reverse", float(fr_rev[0]) == 43.0 and float(fr_rev[1]) == 42.0, "%s" % str(fr_rev))
		# Bot uses the real MD2 model and faces its AC yaw: model forward is local -X (T2).
		bot.spawn({"pos": bfeet, "yaw": 180.0})
		await _wait_physics(2)
		bot._update_visual(float(_gs.sim_ms))
		var fwd_bot: Vector3 = bot.basis * Vector3(-1.0, 0.0, 0.0)
		_check("bot_md2_attached", bot._has_model and bot._mat != null, "has=%s" % str(bot._has_model))
		_check("bot_faces_ac_yaw_180", Vector2(fwd_bot.x, fwd_bot.z).normalized().distance_to(Vector2(0.0, -1.0)) < 0.02, "fwd=(%.3f,%.3f)" % [fwd_bot.x, fwd_bot.z])
		var skin_path: String = "res://assets/models/playermodels/CLA/01.jpg"
		_check("bot_skin_asset_present", ResourceLoader.exists(skin_path))
		# 10. Phase 4: AC hudgun MD3 frames, tags and md3.cfg anims/emit.
		# assault/pistol/subgun/carbine/sniper frames are all identical in AC's data (recoil is
		# the weaponmove kick); shotgun (pump), knife (swing) and grenade (throw) really move.
		var wdir: String = "res://assets/models/weapons/assault"
		var wmd: Dictionary = MD3Loader.load_model(wdir + "/tris_high.md3", wdir, "", Color(1, 1, 1), true, true)
		var wtags: Dictionary = wmd.get("tags", {}) as Dictionary
		var mtag: Variant = MD3Loader.sample_tag(wmd["node"], "tag_muzzle", 0, 0, 0.0)
		_check("md3_hudgun_frames_and_tag", bool(wmd.get("ok", false)) and int(wmd.get("frames", 0)) == 16 and wtags.has("tag_muzzle") and mtag != null, "frames=%d tags=%s" % [int(wmd.get("frames", 0)), str(wtags.keys())])
		var wanims: Dictionary = MD3Loader.get_anims(wdir)
		var wemit: Dictionary = MD3Loader.get_emit(wdir)
		var kdir: String = "res://assets/models/weapons/knife"
		var kanims: Dictionary = MD3Loader.get_anims(kdir)
		_check("md3_gun_shoot_anim_cfg", wanims.has("gun shoot") and int(wanims["gun shoot"]["frame"]) == 8 and int(wanims["gun shoot"]["range"]) == 8 and kanims.has("gun shoot") and int(kanims["gun shoot"]["frame"]) == 8 and int(kanims["gun shoot"]["range"]) == 12 and int(wemit.get("arg1", 0)) == 50 and int(wemit.get("arg2", 0)) == 75, "%s %s %s" % [str(wanims.get("gun shoot", {})), str(kanims.get("gun shoot", {})), str(wemit)])
		var sdir: String = "res://assets/models/weapons/shotgun"
		var smd: Dictionary = MD3Loader.load_model(sdir + "/tris_high.md3", sdir, "", Color(1, 1, 1), true, true)
		var snode: Node3D = smd["node"] as Node3D
		var smi: MeshInstance3D = snode.get_child(0) as MeshInstance3D
		var sfr: Array = (smi.get_meta("md3_anim") as Dictionary)["frames"]
		var fa := 8
		var fb := 8
		for f in range(8, mini(8 + 25, sfr.size() - 1)):
			var p1: PackedVector3Array = sfr[f]
			var p2: PackedVector3Array = sfr[f + 1]
			for vi in mini(p1.size(), p2.size()):
				if p1[vi].distance_to(p2[vi]) > 0.05:
					fb = f + 1
					break
			if fb != 8:
				break
		MD3Loader.apply_anim(snode, fa, fa, 0.0)
		var va: PackedVector3Array = (smi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		MD3Loader.apply_anim(snode, fa, fb, 0.5)
		var vb: PackedVector3Array = (smi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var wdiff := 0
		for wi in mini(va.size(), vb.size()):
			if va[wi].distance_to(vb[wi]) > 0.01:
				wdiff += 1
		_check("md3_apply_anim_interpolates", bool(smd.get("ok", false)) and fb != fa and wdiff > 20, "frames %d..%d diff=%d verts=%d" % [fa, fb, wdiff, va.size()])

	# 11. Phase 5: movement authenticity (AC 1.3.0.2 physics.cpp / entities.cpp).
	if not p.alive:
		_gs._respawn_player()
	for b in bots:
		(b as Bot).alive = false
		(b as Bot).respawn_at_ms = 1.0e12
		(b as Bot).visible = false
	var lane2: Array = _find_clear_floor_pair(9)
	_check("phase5_lane_found", lane2.size() > 0)
	if lane2.size() > 0:
		var lo_feet: Vector3 = lane2[0]  # high AC y end (cy + 0.5)
		var hi_feet: Vector3 = lane2[1]  # low AC y end (cy - need + 0.5)
		# Strafe right at yaw 90: physics.cpp dir(right, strafe, -1) => AC +y; camera right must match.
		p.spawn_at({"pos": hi_feet, "yaw": 90.0})
		await _wait_physics(10)
		p._apply_view(1.0)
		var cam_right_r: Vector3 = p.cam.global_basis.x
		var ay0: float = p.motion.o.y
		var gf0: Vector3 = p.motion.godot_feet()
		Input.action_press("right")
		await _wait_physics(60)
		Input.action_release("right")
		var ay1: float = p.motion.o.y
		var disp_r: Vector3 = p.motion.godot_feet() - gf0
		_check("strafe_right_moves_ac_plus_y_yaw90", ay1 - ay0 > 1.0, "d_ac_y=%.2f" % (ay1 - ay0))
		_check("strafe_right_matches_camera_right", disp_r.normalized().dot(cam_right_r) > 0.95, "dot=%.3f" % disp_r.normalized().dot(cam_right_r))
		await _wait_physics(40)
		# Strafe left at yaw 90 from the other end: AC -y (opposite to camera right).
		p.spawn_at({"pos": lo_feet, "yaw": 90.0})
		await _wait_physics(10)
		p._apply_view(1.0)
		var cam_right_l: Vector3 = p.cam.global_basis.x
		var ay2: float = p.motion.o.y
		var gf2: Vector3 = p.motion.godot_feet()
		Input.action_press("left")
		await _wait_physics(60)
		Input.action_release("left")
		var ay3: float = p.motion.o.y
		var disp_l: Vector3 = p.motion.godot_feet() - gf2
		_check("strafe_left_moves_ac_minus_y_yaw90", ay2 - ay3 > 1.0, "d_ac_y=%.2f" % (ay3 - ay2))
		_check("strafe_left_opposes_camera_right", disp_l.normalized().dot(cam_right_l) < -0.95, "dot=%.3f" % disp_l.normalized().dot(cam_right_l))
		await _wait_physics(40)
		# Backward at yaw 0: move=-1 => AC +y (opposite of forward -y).
		p.spawn_at({"pos": hi_feet, "yaw": 0.0})
		await _wait_physics(10)
		var by0: float = p.motion.o.y
		Input.action_press("backward")
		await _wait_physics(60)
		Input.action_release("backward")
		var by1: float = p.motion.o.y
		_check("backward_moves_ac_plus_y", by1 - by0 > 1.0, "d_ac_y=%.2f" % (by1 - by0))
		await _wait_physics(40)
		# Jump while moving and air control (AC air friction 30, strafe in air).
		p.spawn_at({"pos": lo_feet, "yaw": 0.0})
		await _wait_physics(10)
		var floor_z2: float = p.motion.o.z - p.motion.eyeheight
		Input.action_press("forward")
		await _wait_physics(45)
		Input.action_press("jump")
		await _wait_physics(2)
		Input.action_release("jump")
		var airborne := false
		var max_h := 0.0
		var air_strafe_vx := 0.0
		for i in 160:
			await _wait_physics(1)
			if not p.motion.onfloor:
				airborne = true
				max_h = maxf(max_h, p.motion.o.z - p.motion.eyeheight - floor_z2)
				if i < 12:
					Input.action_press("left")
				elif i == 12:
					Input.action_release("left")
					air_strafe_vx = p.motion.vel.x
			elif airborne and i > 10:
				break
		Input.action_release("forward")
		Input.action_release("left")
		_check("jump_while_moving_airborne_and_lands", airborne and max_h > 1.5 and p.motion.onfloor, "max_h=%.2f onfloor=%s" % [max_h, str(p.motion.onfloor)])
		_check("air_strafe_left_moves_ac_minus_x", air_strafe_vx < -0.02, "vx=%.3f" % air_strafe_vx)
		await _wait_physics(20)
		# Ladder: checkitems() LADDER + moveplayer climb (k_up + forward while onladder).
		var ladder_ok := false
		var ladder_diag := "no ladder triggered"
		var dirs: Array = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
		for l in m.ladders:
			var lx: int = int((l["cell"] as Vector2i).x)
			var ly: int = int((l["cell"] as Vector2i).y)
			if not m.is_open(lx, ly):
				continue
			var lf: float = m.floor_at(lx, ly)
			var wall := Vector2i.ZERO
			for d4 in dirs:
				var nx: int = lx + (d4 as Vector2i).x
				var ny: int = ly + (d4 as Vector2i).y
				# The ladder stands against a wall: solid, or a higher floor/ledge cube.
				if not m.in_bounds(nx, ny) or m.is_solid(nx, ny) or m.floor_at(nx, ny) > lf + 0.5:
					wall = d4
					break
			if wall == Vector2i.ZERO:
				continue
			var face_yaw: float = rad_to_deg(atan2(float(wall.y), float(wall.x))) + 90.0
			# Stand in front of the wall: the ladder CLIP column at (lx,ly) blocks closer than
			# radius 1.1, and the ladder trigger is dist < 1.5 from (lx,ly).
			p.spawn_at({"pos": Vector3(-(lx + 0.5 - float(wall.x) * 1.7), lf, -(ly + 0.5 - float(wall.y) * 1.7)), "yaw": face_yaw})
			await _wait_physics(8)
			if not p.motion.onladder:
				ladder_diag = "ladder (%d,%d) not triggered at dist<1.5" % [lx, ly]
				continue
			var lz0: float = p.motion.o.z - p.motion.eyeheight
			Input.action_press("forward")
			await _wait_physics(80)
			Input.action_release("forward")
			var lz1: float = p.motion.o.z - p.motion.eyeheight
			if lz1 - lz0 > 0.8:
				ladder_ok = true
				ladder_diag = "cell=(%d,%d) dz=%.2f" % [lx, ly, lz1 - lz0]
			else:
				ladder_diag = "ladder (%d,%d) onladder but dz=%.2f" % [lx, ly, lz1 - lz0]
			break
		_check("ladder_checkitems_and_climb", ladder_ok, ladder_diag)
		await _wait_physics(20)
		# Respawn (Phase 7 recording): automatic about 3 s after death, no click needed.
		Input.action_release("attack")
		p.spawn_at({"pos": lo_feet, "yaw": 0.0})
		await _wait_physics(10)
		Input.action_press("attack")
		p.take_damage(1000, WeaponDB.ASSAULT, "test", Vector3.ZERO, false)
		var t_death: float = float(_gs.sim_ms)
		_check("death_then_no_autorespawn_before_delay", not p.alive and absf(float(_gs.player_respawn_timer) - 3.0) < 0.01, "alive=%s timer=%.2f" % [str(p.alive), float(_gs.player_respawn_timer)])
		while float(_gs.sim_ms) - t_death < 2700.0:
			await _wait_physics(1)
		_check("dead_after_2_7s_without_click", not p.alive, "alive=%s t=%.0f" % [str(p.alive), float(_gs.sim_ms) - t_death])
		while float(_gs.sim_ms) - t_death < 3400.0 and not p.alive:
			await _wait_physics(1)
		Input.action_release("attack")
		_check("auto_respawn_after_3s_without_click", p.alive and p.health == 100, "alive=%s hp=%d t=%.0f" % [str(p.alive), p.health, float(_gs.sim_ms) - t_death])
	# Corner collision unit checks on a synthetic 8x8 map (physics.cpp collide CORNER).
	var tm: ACMap = _make_test_map()
	var mo := ACMotion.new()
	mo.setup(tm, null, null, true)
	tm.types[2 * 8 + 2] = ACMap.TYPE_CORNER
	tm.types[2 * 8 + 1] = ACMap.TYPE_SOLID
	var ci1: Dictionary = mo._corner_block(2, 2, 1.1, 1.1, 3.1, 3.1, 1, 1, 3, 3, 0.0, 5.4, false)
	_check("corner_mapper_fault_blocks", bool(ci1["blocked"]), str(ci1))
	tm.types[2 * 8 + 1] = ACMap.TYPE_SPACE
	tm.types[2 * 8 + 2] = ACMap.TYPE_CORNER
	var ci2: Dictionary = mo._corner_block(2, 2, -61.0, -61.0, -60.0, -60.0, 1, 1, 2, 2, 0.0, 5.4, true)
	_check("corner_nonsolid_clears_tagclip", not bool(ci2["blocked"]) and not bool(ci2["tagclipped"]), str(ci2))
	tm.types[2 * 8 + 3] = ACMap.TYPE_SOLID
	tm.types[3 * 8 + 2] = ACMap.TYPE_SOLID
	var ci3: Dictionary = mo._corner_block(2, 2, -61.0, -61.0, -60.0, -60.0, 1, 1, 2, 2, 0.0, 5.4, true)
	_check("corner_solid_keeps_tagclip", not bool(ci3["blocked"]) and bool(ci3["tagclipped"]), str(ci3))

	# ---- Phase 6: authenticity additions ------------------------------------
	Input.action_release("attack")
	Input.action_release("quick_knife")
	Input.action_release("quick_nade")
	# Menu label and HUD fixes.
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	_check("p6_menu_tdm_label", main_src.find("SINGLE-PLAYER TEAM DEATHMATCH") >= 0)
	var hud6: Hud = _gs.hud as Hud
	var cimg: Image = null
	if hud6._cross_tex != null:
		cimg = hud6._cross_tex.get_image()
	if cimg != null and cimg.is_compressed():
		cimg.decompress()
	var lit_px := 0
	var corner_a := 1.0
	if cimg != null:
		for yy in cimg.get_height():
			for xx in cimg.get_width():
				if cimg.get_pixel(xx, yy).a > 0.5:
					lit_px += 1
		corner_a = cimg.get_pixel(0, 0).a
	_check("p6_crosshair_alpha_mask", cimg != null and lit_px > 8 and corner_a < 0.01, "lit=%d corner_a=%.2f" % [lit_px, corner_a])
	# Aim feedback (added): per-shot crosshair pulse, hit marker on enemy hits only, kill
	# marker colour, and both timers expire in _process.
	hud6._cross_kick = 0.0
	hud6._hitmark_left = 0.0
	hud6._hitmark_kill = true
	hud6.on_player_shot(false, false, false)
	var af_miss_kick: float = hud6._cross_kick
	var af_miss_hit: float = hud6._hitmark_left
	hud6.on_player_shot(true, false, false)
	var af_hit: float = hud6._hitmark_left
	var af_hit_kill: bool = hud6._hitmark_kill
	hud6._cross_kick = 0.0
	hud6._hitmark_left = 0.0
	hud6.on_player_shot(true, true, false)
	var af_kill_kill: bool = hud6._hitmark_kill
	hud6._process(0.2)
	_check("p10_aim_feedback_pulse_and_hitmarker", af_miss_kick > 0.0 and af_miss_kick <= Hud.CROSS_KICK_TIME and af_miss_hit == 0.0 and af_hit > 0.0 and af_hit <= Hud.HITMARK_TIME and not af_hit_kill and af_kill_kill and hud6._cross_kick == 0.0 and hud6._hitmark_left == 0.0, "miss_kick=%.3f miss_hit=%.3f hit=%.3f kill_col=%s" % [af_miss_kick, af_miss_hit, af_hit, str(af_kill_kill)])
	_check("p6_team_icon_and_radar_loaded", hud6._team_icons != null and hud6._radar_tex != null and hud6._radar_tex.get_width() == m.ssize * Hud.RADAR_TEX_SCALE, "team=%s radar=%s" % [str(hud6._team_icons != null), str(hud6._radar_tex != null)])
	var pk_clock_ok := true
	for pkx in _gs.pickups:
		if pkx.game != _gs:
			pk_clock_ok = false
	_check("p6_pickups_use_sim_clock", pk_clock_ok)
	_check("p6_pickup_nade_cfg_ships", FileAccess.file_exists("res://assets/models/pickups/nade/md3.cfg"))
	# Bot respawn constant (AC: dead >= 5000 ms -> Spawn) and team-filtered spawns.
	_check("p6_bot_respawn_time_5000ms", absf(Bot.RESPAWN_TIME_MS - 5000.0) < 0.01, "%.0f" % Bot.RESPAWN_TIME_MS)
	p.team = 0
	var sp_t0: Dictionary = _gs._pick_spawn(p, 0.0)
	var sp_bot_team: Bot = bots[0] as Bot
	sp_bot_team.team = 1
	var sp_t1: Dictionary = _gs._pick_spawn(sp_bot_team, 0.0)
	_check("p6_team_spawns_filtered_by_team", int(sp_t0.get("team", -1)) == 0 and int(sp_t1.get("team", -1)) == 1, "t0=%s t1=%s" % [str(sp_t0.get("team", -1)), str(sp_t1.get("team", -1))])

	# Combat feel (added): shot kick and hit flinch move the camera for a moment but never
	# the aim ray; both fade back to the aim angles. A landing dips the camera and springs
	# back to the eye height.
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(5)
	p.current_gun = WeaponDB.ASSAULT
	p.akimbo = false
	p._scoped = false
	p.crouching = false
	p._now = float(_gs.sim_ms)
	p._shots = 0
	p.motion.vel = Vector3.ZERO
	p._vel = Vector2.ZERO
	p._pitch = 0.0
	p._pitchvel = 0.0
	p._update_view_feel(0.0)
	p._apply_view(1.0)
	var cf_base_x: float = deg_to_rad(p._pitch)
	var cf_base_z: float = deg_to_rad(p._cam_roll)
	var cf_aim0: Vector3 = p.aim_dir_ac()
	p._add_cam_kick(0.6, 0.0, -0.3)
	p._apply_view(1.0)
	var cf_kick_x: float = p.head.rotation.x - cf_base_x
	var cf_kick_z: float = p.head.rotation.z - cf_base_z
	var cf_aim_d: float = p.aim_dir_ac().distance_to(cf_aim0)
	p._update_view_feel(0.016)
	var cf_after1: float = p._cam_kick_pitch
	for i in 80:
		p._update_view_feel(0.016)
	p._apply_view(1.0)
	var cf_back: float = absf(p.head.rotation.x - cf_base_x) + absf(p.head.rotation.z - cf_base_z)
	p._fire_gun(WeaponDB.def(WeaponDB.ASSAULT))
	var cf_shot_kick: float = p._cam_kick_pitch
	var cf_shot_aim_d: float = p.aim_dir_ac().distance_to(cf_aim0)
	p._cam_kick_pitch = 0.0
	p._cam_kick_yaw = 0.0
	p._cam_kick_roll = 0.0
	p.take_damage(20, WeaponDB.ASSAULT, "feel_test")
	var cf_flinch: float = p._cam_kick_pitch
	var cf_flinch_aim_d: float = p.aim_dir_ac().distance_to(cf_aim0)
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(5)
	var cf_land_base_y: float = p.head.position.y
	p._apply_landing(900.0)
	var cf_land_peak := 0.0
	var cf_land_drop := 0.0
	for i in 14:
		p._update_view_feel(0.016)
		cf_land_peak = maxf(cf_land_peak, p._land_dip)
		p._apply_view(1.0)
		cf_land_drop = maxf(cf_land_drop, cf_land_base_y - p.head.position.y)
	for i in 160:
		p._update_view_feel(0.016)
	p._apply_view(1.0)
	var cf_land_back: float = absf(p.head.position.y - cf_land_base_y)
	_check("p11_camera_kick_flinch_and_landing_dip", absf(cf_kick_x - deg_to_rad(0.6)) < 0.0001 and absf(cf_kick_z - deg_to_rad(-0.3)) < 0.0001 and cf_aim_d < 0.0001 and cf_after1 > 0.3 and cf_after1 < 0.55 and cf_back < 0.0005 and cf_shot_kick > 0.5 and cf_shot_kick <= 0.56 and cf_shot_aim_d < 0.001 and cf_flinch > 0.4 and cf_flinch <= 1.0 and cf_flinch_aim_d < 0.001 and cf_land_peak > 0.38 and cf_land_peak < 0.45 and absf(cf_land_drop - cf_land_peak) < 0.005 and p._land_dip == 0.0 and cf_land_back < 0.001, "kick=%.4f/%.4f aim=%.5f after=%.3f back=%.5f shot=%.3f flinch=%.3f land=%.3f drop=%.3f land_back=%.5f" % [cf_kick_x, cf_kick_z, cf_aim_d, cf_after1, cf_back, cf_shot_kick, cf_flinch, cf_land_peak, cf_land_drop, cf_land_back])

	var pair6: Array = _find_clear_floor_pair(10)
	_check("p6_test_lane_found", pair6.size() > 0)
	if pair6.size() > 0:
		var pf6: Vector3 = pair6[0]
		var bf6: Vector3 = pair6[1]
		var fl6: float = float(pair6[2])
		for b in bots:
			var bb0: Bot = b as Bot
			bb0.passive = true
			bb0.alive = false
			bb0.visible = false
			bb0.respawn_at_ms = 1.0e12
			bb0.motion.maxspeed = 0.0
		# Normal grenade: select, cook/activate (mag--), release after attackdelay, throw anim state.
		p.spawn_at({"pos": pf6, "yaw": 0.0})
		await _wait_physics(10)
		p.mag[WeaponDB.GRENADE] = 2
		p.select_weapon(WeaponDB.GRENADE)
		await _wait_physics(100)
		_check("p6_grenade_selectable_with_mag", p.current_gun == WeaponDB.GRENADE and p._nade_state == Player.GST_NONE and int(p.mag[WeaponDB.GRENADE]) == 2, "gun=%d state=%d mag=%d" % [p.current_gun, p._nade_state, int(p.mag[WeaponDB.GRENADE])])
		Input.action_press("attack")
		await _wait_physics(12)
		_check("p6_grenade_activation_takes_one_mag", p._nade_state == Player.GST_INHAND and int(p.mag[WeaponDB.GRENADE]) == 1 and p._nade_inhand != null, "state=%d mag=%d" % [p._nade_state, int(p.mag[WeaponDB.GRENADE])])
		await _wait_physics(150)
		_check("p6_grenade_held_in_hand_not_thrown", p._nade_state == Player.GST_INHAND and _gs.projectiles.is_empty(), "state=%d proj=%d" % [p._nade_state, _gs.projectiles.size()])
		Input.action_release("attack")
		await _wait_physics(3)
		var threw_proj = _gs.projectiles[0] if _gs.projectiles.size() > 0 else null
		_check("p6_grenade_release_enters_throwing", p._nade_state == Player.GST_THROWING and p._nade_inhand == null and threw_proj != null and threw_proj.owner_actor == p, "state=%d proj=%d" % [p._nade_state, _gs.projectiles.size()])
		_check("p6_grenade_throw_velocity_nonzero", threw_proj != null and threw_proj.vel.length() > 0.1 and threw_proj.state == 1, "vel=%s" % (str(threw_proj.vel) if threw_proj != null else "none"))
		await _wait_physics(70)
		_check("p6_grenade_throwwait_then_keeps_slot_with_mag", p._nade_state == Player.GST_NONE and p.current_gun == WeaponDB.GRENADE and int(p.mag[WeaponDB.GRENADE]) == 1, "gun=%d state=%d mag=%d" % [p.current_gun, p._nade_state, int(p.mag[WeaponDB.GRENADE])])
		# Explosion damage (Phase 14: blast radius 16 cubes, was 10): 200*(1-dist/16).
		# At 12 cubes the bot takes 50 damage (the old radius 10 gave 0 there).
		var eb: Bot = bots[1] as Bot
		eb.spawn({"pos": bf6, "yaw": 180.0})
		await _wait_physics(5)
		eb.passive = true
		eb.motion.maxspeed = 0.0
		eb.health = 100
		if threw_proj != null:
			threw_proj.vel = Vector3.ZERO
			var emid: Vector3 = eb.motion.o + Vector3(0.0, 0.0, -1.9)
			threw_proj.pos = emid + Vector3(12.0, 0.0, 0.0)
			threw_proj.activated_ms = float(_gs.sim_ms) - 1999.0
		await _wait_physics(2)
		_check("p6_grenade_explosion_50_damage_at_12", _gs.projectiles.is_empty() and eb.alive and absi(eb.health - 50) <= 2, "alive=%s hp=%d proj=%d radius=%.1f" % [str(eb.alive), eb.health, _gs.projectiles.size(), GrenadeProjectile.EXPLOSION_RADIUS])
		# Smoke leaves the blast: a SmokeFX plume with puffs and embers is in the world.
		var smoke_after: Array = get_tree().get_nodes_in_group("explosion_smoke")
		var smoke_first: SmokeFX = smoke_after[0] as SmokeFX if not smoke_after.is_empty() else null
		_check("p6_grenade_explosion_smoke_spawns", smoke_first != null and smoke_first.puffs.size() >= 20 and smoke_first.embers.size() >= 12, "plumes=%d puffs=%d embers=%d" % [smoke_after.size(), smoke_first.puffs.size() if smoke_first != null else 0, smoke_first.embers.size() if smoke_first != null else 0])
		# Outside the blast radius: 16.5 cubes away takes no damage.
		eb.health = 100
		var g_far := GrenadeProjectile.new()
		var bmid_far: Vector3 = eb.motion.o + Vector3(0.0, 0.0, -1.9)
		g_far.setup(_gs, m, p, p.player_name, false, bmid_far + Vector3(16.5, 0.0, 0.0), float(_gs.sim_ms))
		g_far.state = 1
		g_far.activated_ms = float(_gs.sim_ms) - 1999.0
		_gs.add_grenade(g_far)
		await _wait_physics(2)
		_check("p6_grenade_beyond_radius_no_damage", eb.alive and eb.health == 100 and _gs.projectiles.is_empty(), "alive=%s hp=%d" % [str(eb.alive), eb.health])
		for sn in get_tree().get_nodes_in_group("explosion_smoke"):
			sn.queue_free()
		# Lethal close explosion: bot dies, player gets exactly 1 frag + gib message.
		eb.alive = true
		eb.visible = true
		eb.spawn({"pos": bf6, "yaw": 180.0})
		await _wait_physics(4)
		eb.passive = true
		var g3 := GrenadeProjectile.new()
		var bmid3: Vector3 = eb.motion.o + Vector3(0.0, 0.0, -1.9)
		g3.setup(_gs, m, p, p.player_name, false, bmid3 + Vector3(4.0, 0.0, 0.0), float(_gs.sim_ms))
		g3.state = 1
		g3.activated_ms = float(_gs.sim_ms) - 1999.0
		_gs.add_grenade(g3)
		var score_before6: int = int(_gs.player_score)
		await _wait_physics(2)
		var kill_msg6 := ""
		if hud6._messages.size() > 0:
			kill_msg6 = str((hud6._messages[hud6._messages.size() - 1] as Dictionary).get("text", ""))
		_check("p6_grenade_kill_one_frag_and_gib_msg", not eb.alive and int(_gs.player_score) == score_before6 + 1 and kill_msg6.find("gib") >= 0, "alive=%s score=%d->%d msg='%s'" % [str(eb.alive), score_before6, int(_gs.player_score), kill_msg6])
		for sn2 in get_tree().get_nodes_in_group("explosion_smoke"):
			sn2.queue_free()
		# Projectile bounce physics settles on the floor (AC movebounceent).
		var gb := GrenadeProjectile.new()
		gb.setup(_gs, m, p, "bounce", false, Vector3(-pf6.x, -pf6.z, fl6 + 2.0), float(_gs.sim_ms))
		gb.vel = Vector3.ZERO
		gb.state = 1
		for _bi in 140:
			gb.tick(float(_gs.sim_ms), 5.0)
		_check("p6_grenade_bounce_rests_on_floor", gb.onfloor and gb.pos.z >= fl6 + GrenadeProjectile.RADIUS - 0.02 and gb.pos.z <= fl6 + 0.5, "onfloor=%s z=%.2f floor=%.2f" % [str(gb.onfloor), gb.pos.z, fl6])
		# Quick knife (MOUSE3 binding action): switches to knife and hits a nearby bot.
		for gx in _gs.projectiles:
			if gx != null:
				gx.destroy_visual()
				gx.exploded = true
		_gs.projectiles.clear()
		p.spawn_at({"pos": pf6, "yaw": 0.0})
		await _wait_physics(10)
		var kb: Bot = bots[2] as Bot
		kb.spawn({"pos": Vector3(pf6.x, fl6, pf6.z + 2.5), "yaw": 180.0})
		await _wait_physics(10)
		kb.passive = true
		kb.motion.maxspeed = 0.0
		kb.health = 100
		var qk_bound: bool = InputMap.action_has_event("quick_knife", InputEventMouseButton.new()) or InputMap.has_action("quick_knife")
		Input.action_press("quick_knife")
		await _wait_physics(10)
		Input.action_release("quick_knife")
		await _wait_physics(130)
		_check("p6_quick_knife_switches_and_hits", qk_bound and p.current_gun == WeaponDB.KNIFE and (not kb.alive or kb.health < 100), "gun=%d hp=%d alive=%s" % [p.current_gun, kb.health, str(kb.alive)])
		# Quick grenade: hold G -> switch, activate, cook; release -> throw and return to previous gun.
		p.spawn_at({"pos": pf6, "yaw": 0.0})
		await _wait_physics(10)
		p.mag[WeaponDB.GRENADE] = 1
		var prev_gun6: int = p.current_gun
		Input.action_press("quick_nade")
		await _wait_physics(240)
		_check("p6_quick_nade_cooks_in_hand", p.current_gun == WeaponDB.GRENADE and p._nade_state == Player.GST_INHAND and int(p.mag[WeaponDB.GRENADE]) == 0, "gun=%d state=%d mag=%d" % [p.current_gun, p._nade_state, int(p.mag[WeaponDB.GRENADE])])
		Input.action_release("quick_nade")
		await _wait_physics(4)
		_check("p6_quick_nade_release_throws", p._nade_state == Player.GST_THROWING and _gs.projectiles.size() == 1, "state=%d proj=%d" % [p._nade_state, _gs.projectiles.size()])
		await _wait_physics(100)
		_check("p6_quick_nade_returns_to_previous_gun", p.current_gun == prev_gun6 and p._nade_state == Player.GST_NONE and int(p.mag[WeaponDB.GRENADE]) == 0, "gun=%d prev=%d state=%d" % [p.current_gun, prev_gun6, p._nade_state])
		# Normal last grenade: throws, then auto-switches to primary after throwwait (no mag).
		for gx in _gs.projectiles:
			if gx != null:
				gx.destroy_visual()
				gx.exploded = true
		_gs.projectiles.clear()
		p.spawn_at({"pos": pf6, "yaw": 0.0})
		await _wait_physics(10)
		p.mag[WeaponDB.GRENADE] = 1
		p.select_weapon(WeaponDB.GRENADE)
		await _wait_physics(100)
		Input.action_press("attack")
		await _wait_physics(140)
		Input.action_release("attack")
		await _wait_physics(4)
		var auto_thrown: bool = p._nade_state == Player.GST_THROWING
		await _wait_physics(75)
		_check("p6_grenade_auto_switch_after_last", auto_thrown and p._nade_state == Player.GST_NONE and p.current_gun == WeaponDB.ASSAULT, "thrown=%s gun=%d state=%d" % [str(auto_thrown), p.current_gun, p._nade_state])
		for gx in _gs.projectiles:
			if gx != null:
				gx.destroy_visual()
				gx.exploded = true
		_gs.projectiles.clear()
		# Bot AI: enemy-team target selection (player is closer but same team), bot-vs-bot fire.
		var ba: Bot = bots[0] as Bot
		var bb: Bot = bots[1] as Bot
		# Clear leftover actors from earlier tests so spawn points are free and deterministic.
		for bsel in bots:
			var bclear: Bot = bsel as Bot
			bclear.passive = true
			bclear.alive = false
			bclear.visible = false
			bclear.respawn_at_ms = 1.0e12
			bclear.motion.maxspeed = 0.0
		ba.team = 0
		bb.team = 1
		p.team = 0
		p.spawn_at({"pos": pf6, "yaw": 0.0})
		ba.spawn({"pos": Vector3(pf6.x, fl6, pf6.z + 3.0), "yaw": 180.0})
		bb.spawn({"pos": Vector3(pf6.x, fl6, pf6.z + 7.0), "yaw": 180.0})
		ba.passive = true
		bb.passive = true
		ba.motion.maxspeed = 0.0
		bb.motion.maxspeed = 0.0
		ba.health = 100
		bb.health = 100
		await _wait_physics(10)
		await _wait_physics(30)
		_check("p6_bot_targets_enemy_ignores_same_team", ba._target_actor == bb and ba._see_target and not ba._see_player, "target=%s see=%s" % [str(ba._target_actor), str(ba._see_target)])
		_check("p6_bot_vs_bot_mutual_visibility", bb._target_actor == ba and bb._see_target, "target=%s ba=%s bb=%s p=%s teams_bb=%d,%d,%d d_ba=%.1f d_p=%.1f pos_ba=%s pos_bb=%s pos_p=%s" % [str(bb._target_actor), str(ba), str(bb), str(p), int(bb.team), int(ba.team), int(p.team), bb.motion.o.distance_to(ba.motion.o), bb.motion.o.distance_to(p.motion.o), str(ba.motion.o), str(bb.motion.o), str(p.motion.o)])
		ba.spawn({"pos": Vector3(pf6.x, fl6, pf6.z + 3.0), "yaw": 0.0}) # faces bb (AC -y)
		bb.spawn({"pos": Vector3(pf6.x, fl6, pf6.z + 7.0), "yaw": 180.0})
		ba.passive = true
		bb.passive = true
		ba.motion.maxspeed = 0.0
		bb.motion.maxspeed = 0.0
		await _wait_physics(5)
		ba.passive = false
		bb.passive = true
		ba.mag_count = 20
		bb.health = 100
		ba._burst_left = 1
		ba._burst_pause_ms = 0.0
		ba._fire_ms = 0.0
		await _wait_physics(10)
		ba.passive = true
		_check("p6_bot_vs_bot_shot_spends_ammo_and_damages", ba.mag_count == 19 and (bb.health < 100 or not bb.alive), "mag=%d hp=%d alive=%s targ=%s bb=%s p_hp=%d pos_ba=%s pos_bb=%s pos_p=%s" % [ba.mag_count, bb.health, str(bb.alive), str(ba._target_actor), str(bb), p.health, str(ba.motion.o), str(bb.motion.o), str(p.motion.o)])
		# Bot reload: not while an enemy is visible with ammo; yes when hidden and mag < 6.
		ba.spawn({"pos": Vector3(pf6.x, fl6, pf6.z + 3.0), "yaw": 180.0})
		bb.spawn({"pos": Vector3(pf6.x, fl6, pf6.z + 7.0), "yaw": 180.0})
		ba.passive = true
		bb.passive = true
		ba.motion.maxspeed = 0.0
		bb.motion.maxspeed = 0.0
		await _wait_physics(10)
		ba.team = 0
		bb.team = 1
		ba.mag_count = 3
		ba.reserve_count = 40
		ba.reloading = false
		ba._think_ms = 0.0
		await _wait_physics(30)
		_check("p6_bot_does_not_reload_with_visible_enemy", not ba.reloading and ba.mag_count == 3, "reloading=%s mag=%d" % [str(ba.reloading), ba.mag_count])
		bb.alive = false
		bb.visible = false
		bb.respawn_at_ms = 1.0e12
		ba._think_ms = 0.0
		await _wait_physics(30)
		_check("p6_bot_reloads_when_no_enemy_low_ammo", ba.reloading, "reloading=%s mag=%d" % [str(ba.reloading), ba.mag_count])
		ba._reload_end_ms = float(_gs.sim_ms) - 1.0
		await _wait_physics(3)
		_check("p6_bot_reload_refills_from_reserve", not ba.reloading and ba.mag_count == 20 and ba.reserve_count == 23, "mag=%d reserve=%d" % [ba.mag_count, ba.reserve_count])
		# Bot death -> respawn timer 5000 ms, then automatic respawn.
		ba.spawn({"pos": Vector3(pf6.x, fl6, pf6.z + 3.0), "yaw": 180.0})
		await _wait_physics(5)
		ba.take_damage(1000, WeaponDB.ASSAULT, false)
		await _wait_physics(1)
		_check("p6_bot_respawn_timer_is_5000ms", not ba.alive and absf((ba.respawn_at_ms - float(_gs.sim_ms)) - 5000.0) < 50.0, "delta=%.1f" % (ba.respawn_at_ms - float(_gs.sim_ms)))
		ba.respawn_at_ms = float(_gs.sim_ms) + 40.0
		await _wait_physics(20)
		_check("p6_bot_respawns_on_timer", ba.alive and ba.health == 100, "alive=%s hp=%d" % [str(ba.alive), ba.health])

	# ------------------------------------------------------------------
	# Phase 7 regression tests: bot LOS/memory, mouse look, crouch, graphics
	# ------------------------------------------------------------------
	for p7bs in bots:
		var p7b: Bot = p7bs as Bot
		p7b.passive = true
		p7b.alive = false
		p7b.visible = false
		p7b.respawn_at_ms = 1.0e12
		p7b.motion.maxspeed = 0.0
	p.visible = true
	var p7_lane: Array = _find_clear_floor_pair(7)
	var p7_hidden: Dictionary = _find_hidden_wall_cell(p7_lane[0]) if p7_lane.size() > 1 else {}
	_check("p7_test_lane_and_wall_found", p7_lane.size() > 1 and not p7_hidden.is_empty(), "hidden=%s" % str(p7_hidden.get("cell", Vector2i(-1, -1))))
	if p7_lane.size() > 1 and not p7_hidden.is_empty():
		var p7a: Vector3 = p7_lane[0]
		var p7c: Vector3 = p7_lane[1]
		var p7h_feet: Vector3 = p7_hidden["feet"]
		var p7bot: Bot = bots[0] as Bot
		p7bot.passive = true
		p7bot.alive = false
		p7bot.visible = false
		p7bot.respawn_at_ms = 1.0e12
		p7bot.motion.maxspeed = 0.0
		p7bot.team = 1
		p.team = 0
		var p7h_ac := Vector3(-p7h_feet.x, -p7h_feet.z, p7h_feet.y + 4.5)
		var p7a_ac := Vector3(-p7a.x, -p7a.z, p7a.y + 4.5)
		var p7yaw_h: float = rad_to_deg(atan2(p7h_ac.x - p7a_ac.x, -(p7h_ac.y - p7a_ac.y)))

		# (1) Wall occlusion: no detection, and no shot even if a target is forced.
		p.spawn_at({"pos": p7h_feet, "yaw": 0.0})
		p7bot.spawn({"pos": p7a, "yaw": p7yaw_h})
		await _wait_physics(5)
		p7bot.passive = false
		p7bot.motion.maxspeed = 0.0
		p7bot.mag_count = 20
		p7bot.reserve_count = 40
		p7bot.health = 100
		p.health = 100
		for p7k in 8:
			p7bot._yaw = p7yaw_h
			p7bot._pitch = 0.0
			await _wait_physics(10)
		var p7_los_blocked: bool = not m.ray_clear(p7bot.motion.o, p.motion.o, 0.0)
		_check("p7_bot_cannot_detect_or_shoot_through_wall", p7_los_blocked and p7bot._target_actor == null and not p7bot._see_target and p7bot.mag_count == 20 and p.health == 100, "blocked=%s target=%s see=%s mag=%d hp=%d" % [str(p7_los_blocked), str(p7bot._target_actor), str(p7bot._see_target), p7bot.mag_count, p.health])
		p7bot._target_actor = p
		p7bot._see_target = true
		p7bot._burst_left = 1
		p7bot._fire_ms = 0.0
		p7bot._shoot_ready_ms = 0.0
		var p7_mag0: int = p7bot.mag_count
		var p7_hp0: int = p.health
		p7bot._shoot()
		_check("p7_bot_shot_blocked_by_wall", p7bot.mag_count == p7_mag0 and p.health == p7_hp0, "mag=%d->%d hp=%d->%d" % [p7_mag0, p7bot.mag_count, p7_hp0, p.health])
		p7bot._target_actor = null
		p7bot._see_target = false
		p7bot._burst_left = 0

		# (2) Acquire visible target, lose behind wall, reacquire when visible again.
		p.spawn_at({"pos": p7c, "yaw": 0.0})
		p7bot.spawn({"pos": p7a, "yaw": 0.0})
		await _wait_physics(5)
		p7bot.passive = true
		p7bot.motion.maxspeed = 0.0
		var p7_acq := false
		for p7k in 12:
			p7bot._yaw = 0.0
			p7bot._pitch = 0.0
			await _wait_physics(10)
			if p7bot._target_actor == p and p7bot._see_target:
				p7_acq = true
				break
		_check("p7_bot_acquires_visible_target", p7_acq, "target=%s see=%s d=%.1f" % [str(p7bot._target_actor), str(p7bot._see_target), p7bot.motion.o.distance_to(p.motion.o)])
		p.spawn_at({"pos": p7h_feet, "yaw": 0.0})
		var p7_lost := false
		for p7k in 10:
			await _wait_physics(5)
			if p7bot._target_actor == null and not p7bot._see_target:
				p7_lost = true
				break
		_check("p7_bot_loses_target_behind_wall", p7_lost and p7bot._hunting and p7bot._has_last_seen, "lost=%s hunting=%s" % [str(p7_lost), str(p7bot._hunting)])
		p.spawn_at({"pos": p7c, "yaw": 0.0})
		var p7_reacq := false
		for p7k in 12:
			p7bot._yaw = 0.0
			p7bot._pitch = 0.0
			await _wait_physics(10)
			if p7bot._target_actor == p and p7bot._see_target:
				p7_reacq = true
				break
		_check("p7_bot_reacquires_after_visibility_regained", p7_reacq, "target=%s see=%s hunting=%s" % [str(p7bot._target_actor), str(p7bot._see_target), str(p7bot._hunting)])

		# (3) Investigate the last-known visible position after losing sight.
		p.spawn_at({"pos": p7c, "yaw": 0.0})
		p7bot.spawn({"pos": p7a, "yaw": 0.0})
		await _wait_physics(5)
		p7bot.passive = true
		p7bot.motion.maxspeed = 0.0
		for p7k in 12:
			p7bot._yaw = 0.0
			p7bot._pitch = 0.0
			await _wait_physics(10)
			if p7bot._target_actor == p and p7bot._see_target:
				break
		var p7_lkp: Vector3 = p7bot._last_seen_ac
		p.spawn_at({"pos": p7h_feet, "yaw": 0.0})
		await _wait_physics(3)
		p.alive = false
		p.visible = false
		p7bot.motion.maxspeed = 22.0
		var p7_goal: Vector3 = p7bot._hunt_ac
		var p7_d0: float = Vector2(p7bot.motion.o.x - p7_goal.x, p7bot.motion.o.y - p7_goal.y).length()
		for p7k in 40:
			await _wait_physics(5)
			if p7bot._hunt_reached_ms > 0.0:
				break
		var p7_d1: float = Vector2(p7bot.motion.o.x - p7_goal.x, p7bot.motion.o.y - p7_goal.y).length()
		_check("p7_bot_investigates_last_known_position", p7bot._hunting and p7bot._hunt_actor == p and p7bot._hunt_ac.distance_to(p7_lkp) < 1.0 and (p7bot._hunt_reached_ms > 0.0 or p7_d1 < p7_d0 - 1.0), "hunting=%s goal=%s lkp=%s d0=%.1f d1=%.1f reached=%s" % [str(p7bot._hunting), str(p7_goal), str(p7_lkp), p7_d0, p7_d1, str(p7bot._hunt_reached_ms)])
		p7bot.passive = true
		p7bot.alive = false
		p7bot.visible = false
		p7bot.respawn_at_ms = 1.0e12
		p7bot.motion.maxspeed = 0.0
		p.visible = true
		p.alive = true

		# (4) Mouse look applies immediately in the same frame, without tick buffering
		# or yaw/pitch smoothing (AC physics.cpp mousemove).
		p.spawn_at({"pos": p7a, "yaw": 0.0})
		await _wait_physics(5)
		p._yaw = 10.0
		p._pitch = 0.0
		p._pitchvel = 0.0
		p._prev_yaw = 10.0
		p._prev_pitch = 0.0
		p._apply_view(1.0)
		var p7_px := 1.0
		var p7_vp := p.get_viewport()
		if p7_vp is Window:
			var p7_vs: Vector2 = p7_vp.get_visible_rect().size
			var p7_ws: Vector2 = Vector2((p7_vp as Window).size)
			if p7_vs.x > 0.0:
				p7_px = p7_ws.x / p7_vs.x
		p._apply_mouse_motion(Vector2(33.0, 0.0))
		var p7_exp_dyaw: float = 33.0 * p7_px * 3.0 / 33.0
		var p7_im_yaw: float = p._yaw
		var p7_im_pitch: float = p._pitch
		p._apply_view(0.35)
		var p7_fwd_now: Vector3 = -p.cam.global_basis.z
		var p7_exp_fwd: Vector3 = _gs._godot_from_ac(p.aim_dir_ac())
		var p7_cam_dot: float = p7_fwd_now.dot(p7_exp_fwd)
		p._apply_mouse_motion(Vector2(-66.0, 33.0))
		var p7_yaw2: float = p._yaw
		var p7_pitch2: float = p._pitch
		p._apply_view(1.0)
		_check("p7_mouse_look_immediate_same_frame", absf(wrapf(p7_im_yaw - 10.0, -180.0, 180.0) - p7_exp_dyaw) < 0.01 and absf(p7_im_pitch) < 0.001 and p._mouse_dx == 0.0 and p._mouse_dy == 0.0 and p7_cam_dot > 0.9999, "yaw=%.4f exp_dyaw=%.4f pitch=%.4f cam_dot=%.5f" % [p7_im_yaw, p7_exp_dyaw, p7_im_pitch, p7_cam_dot])
		var p7_dyaw2: float = wrapf(p7_yaw2 - p7_im_yaw, -180.0, 180.0)
		var p7_exp_dyaw2: float = -66.0 * p7_px * 3.0 / 33.0
		_check("p7_mouse_look_direction_change_same_frame", absf(p7_dyaw2 - p7_exp_dyaw2) < 0.01 and absf(p7_pitch2 - (-33.0 * p7_px * 3.0 / 33.0)) < 0.01, "dyaw=%.4f exp=%.4f pitch=%.4f" % [p7_dyaw2, p7_exp_dyaw2, p7_pitch2])

		# (5) Crouch state mirrors AC player1->crouching (key state, cleared at once on
		# release while eyeheight is still lowering) and recoil pitch integration *0.75.
		p.spawn_at({"pos": p7a, "yaw": 0.0})
		await _wait_physics(5)
		Input.action_press("crouch")
		await _wait_physics(1)
		var p7_c_press: bool = p.crouching
		var p7_c_eye_press: float = p.motion.eyeheight
		Input.action_release("crouch")
		await _wait_physics(1)
		var p7_c_release: bool = p.crouching
		var p7_c_eye_release: float = p.motion.eyeheight
		_check("p7_crouch_state_matches_ac_key_state", p7_c_press and not p7_c_release and p7_c_eye_press > 4.0 and p7_c_eye_release > 4.0, "press=%s eye=%.3f release=%s eye=%.3f" % [str(p7_c_press), p7_c_eye_press, str(p7_c_release), p7_c_eye_release])

		p.spawn_at({"pos": p7a, "yaw": 0.0})
		await _wait_physics(5)
		p.current_gun = WeaponDB.ASSAULT
		p.akimbo = false
		p._scoped = false
		p.crouching = false
		p._now = float(_gs.sim_ms)
		p._shots = 0
		p.motion.vel = Vector3.ZERO
		seed(7)
		p._fire_gun(WeaponDB.def(WeaponDB.ASSAULT))
		var p7_kick_stand: float = p.motion.vel.length()
		p.motion.vel = Vector3.ZERO
		p.crouching = true
		p._shots = 0
		seed(7)
		p._fire_gun(WeaponDB.def(WeaponDB.ASSAULT))
		var p7_kick_crouch: float = p.motion.vel.length()
		p.motion.vel = Vector3.ZERO
		var p7_kick_ratio: float = p7_kick_crouch / maxf(p7_kick_stand, 1.0e-9)
		p.spawn_at({"pos": p7a, "yaw": 0.0})
		await _wait_physics(5)
		Input.action_release("crouch")
		p.motion.pitch = 0.0
		p._pitch = 0.0
		p.motion.pitchvel = 1.0
		p._pitchvel = 1.0
		await _wait_physics(20)
		var p7_pitch_stand: float = p.motion.pitch
		p.spawn_at({"pos": p7a, "yaw": 0.0})
		await _wait_physics(5)
		Input.action_press("crouch")
		await _wait_physics(2)
		p.motion.pitch = 0.0
		p._pitch = 0.0
		p.motion.pitchvel = 1.0
		p._pitchvel = 1.0
		await _wait_physics(20)
		var p7_pitch_crouch: float = p.motion.pitch
		Input.action_release("crouch")
		await _wait_physics(2)
		var p7_pitch_ratio: float = p7_pitch_crouch / maxf(p7_pitch_stand, 1.0e-9)
		_check("p7_crouch_recoil_and_pitch_075_like_ac", p7_kick_stand > 0.0001 and absf(p7_kick_ratio - 0.75) < 0.02 and absf(p7_pitch_ratio - 0.75) < 0.02, "kick=%.6f crouch=%.6f ratio=%.4f pitch=%.3f crouch=%.3f ratio=%.4f" % [p7_kick_stand, p7_kick_crouch, p7_kick_ratio, p7_pitch_stand, p7_pitch_crouch, p7_pitch_ratio])

		# (6) AC has no crouch spread modifier; spread tables match weapon.cpp.
		var p7_spread_ok := true
		var p7_spread_detail := ""
		var p7_spread_table := [[WeaponDB.ASSAULT, 0, 18], [WeaponDB.ASSAULT, 1, 23], [WeaponDB.ASSAULT, 2, 33], [WeaponDB.ASSAULT, 3, 55], [WeaponDB.SUBGUN, 0, 45], [WeaponDB.SUBGUN, 1, 50], [WeaponDB.SUBGUN, 2, 55], [WeaponDB.SUBGUN, 3, 70], [WeaponDB.PISTOL, 0, 53], [WeaponDB.CARBINE, 0, 10], [WeaponDB.SNIPER, 0, 50], [WeaponDB.SHOTGUN, 0, 1], [WeaponDB.KNIFE, 0, 1], [WeaponDB.AKIMBO, 0, 50]]
		for p7sc in p7_spread_table:
			p.current_gun = int(p7sc[0])
			p._shots = int(p7sc[1])
			p._scoped = false
			p.crouching = false
			var p7s0: int = p.current_spread()
			p.crouching = true
			var p7s1: int = p.current_spread()
			if p7s0 != int(p7sc[2]) or p7s1 != int(p7sc[2]):
				p7_spread_ok = false
				p7_spread_detail += " gun%d shots%d=%d/%d want%d" % [int(p7sc[0]), int(p7sc[1]), p7s0, p7s1, int(p7sc[2])]
		p.current_gun = WeaponDB.SNIPER
		p._shots = 0
		p._scoped = true
		p._now = 1000.0
		p._scoped_since = 900.0
		p.crouching = false
		var p7_sn0: int = p.current_spread()
		p.crouching = true
		var p7_sn1: int = p.current_spread()
		p._scoped_since = 800.0
		var p7_sn2: int = p.current_spread()
		_check("p7_weapon_spread_matches_ac_and_crouch_neutral", p7_spread_ok and p7_sn0 == p7_sn1 and p7_sn0 > 1 and p7_sn2 == 1, "sniper=%d/%d->%d%s" % [p7_sn0, p7_sn1, p7_sn2, p7_spread_detail])
		p.current_gun = WeaponDB.ASSAULT
		p._scoped = false
		p._shots = 0
		p.crouching = false

		# (7) HUD weapon viewmodel: all 8 gun models, own depth viewport, cull_back,
		# alpha-tested shader and valid textures; world and camera near plane fixes.
		p.spawn_at({"pos": p7a, "yaw": 0.0})
		await _wait_physics(5)
		var p7_all_guns_ok := true
		var p7_gun_detail := ""
		for p7gi in WeaponDB.ORDER:
			p.current_gun = int(p7gi)
			p.akimbo = int(p7gi) == WeaponDB.AKIMBO
			p.call("_rebuild_viewmodel")
			var p7vst: Dictionary = _viewmodel_stats(p)
			var p7want_slots: int = 2 if int(p7gi) == WeaponDB.AKIMBO else 1
			var p7gok: bool = int(p7vst["meshes"]) >= 1 and int(p7vst["surfaces"]) >= 1 and int(p7vst["cull_back"]) == int(p7vst["surfaces"]) and int(p7vst["cull_disabled"]) == 0 and int(p7vst["discard"]) == int(p7vst["surfaces"]) and int(p7vst["missing_tex"]) == 0 and int(p7vst["bad_mat"]) == 0 and p._slots.size() == p7want_slots
			if not p7gok:
				p7_all_guns_ok = false
				p7_gun_detail += " gun%d slots=%d/%d st=%s" % [int(p7gi), p._slots.size(), p7want_slots, str(p7vst)]
		p.current_gun = WeaponDB.ASSAULT
		p.akimbo = false
		p.call("_rebuild_viewmodel")
		var p7_hud_ok: bool = p._hud_viewport != null and p._hud_viewport.own_world_3d and p._hud_viewport.transparent_bg and p._hud_layer != null and absf(p._hud_cam.fov - 75.0) < 0.01 and absf(p._hud_cam.near - 0.15) < 0.001 and absf(p.cam.near - 0.15) < 0.001
		_check("p7_weapon_hud_surfaces_visible", p7_hud_ok and p7_all_guns_ok, "hud=%s%s" % [str(p7_hud_ok), p7_gun_detail])
		_check("p7_all_8_weapon_models_render", p7_all_guns_ok and WeaponDB.ORDER.size() == 8, "order=%d%s" % [WeaponDB.ORDER.size(), p7_gun_detail])

		var p7_geo := _gs.world_root.find_child("MapGeometry", true, false) as Node3D
		var p7_wst: Dictionary = _world_winding_stats(p7_geo)
		_check("p7_world_faces_front_and_textured", int(p7_wst["tris"]) > 1000 and int(p7_wst["bad"]) == 0 and int(p7_wst["mat_bad"]) == 0 and int(p7_wst["null_tex"]) == 0, str(p7_wst))
		var p7_rep_ok := true
		var p7_rep_detail := ""
		for p7mn in ["ac_desert", "ac_swamp", "ac_africa", "ac_kazemat"]:
			var p7map := ACMap.new()
			var p7_loaded: bool = p7map.load_file("res://assets/maps/" + str(p7mn) + ".acmap")
			var p7wb := WorldBuilder.new()
			var p7res: Dictionary = p7wb.build(p7map)
			var p7root := p7res["root"] as Node3D
			var p7stat: Dictionary = _world_winding_stats(p7root)
			var p7good: bool = p7_loaded and int(p7res["triangles"]) > 500 and int(p7stat["tris"]) > 500 and int(p7stat["bad"]) == 0 and int(p7stat["mat_bad"]) == 0 and int(p7stat["null_tex"]) == 0
			if not p7good:
				p7_rep_ok = false
				p7_rep_detail += " %s=%s" % [str(p7mn), str(p7stat)]
			p7root.free()
		_check("p7_no_world_geometry_errors_on_representative_maps", p7_rep_ok, p7_rep_detail)

		var p7_pt_dir := "res://assets/models/mapmodels/toca/palmtree1"
		var p7_md: Dictionary = MD3Loader.load_model(p7_pt_dir + "/tris.md3", p7_pt_dir, "skin.jpg", Color(1, 1, 1))
		var p7_mst: Dictionary = _md3_mat_stats(p7_md["node"] as Node)
		(p7_md["node"] as Node).free()
		var p7_door_dir := "res://assets/models/mapmodels/toca/doors/1"
		var p7_dmd: Dictionary = MD3Loader.load_model(p7_door_dir + "/tris.md3", p7_door_dir, "skin.jpg", Color(1, 1, 1))
		var p7_dst: Dictionary = _md3_mat_stats(p7_dmd["node"] as Node)
		(p7_dmd["node"] as Node).free()
		var p7_cr_dir := "res://assets/models/mapmodels/ratboy/toca_milkcrate_red"
		var p7_cmd: Dictionary = MD3Loader.load_model(p7_cr_dir + "/../../toca/milkcrate/tris.md3", p7_cr_dir, "skin.jpg", Color(1, 1, 1))
		var p7_cst: Dictionary = _md3_mat_stats(p7_cmd["node"] as Node)
		(p7_cmd["node"] as Node).free()
		var p7_cfg_palm: Dictionary = MD3Loader.get_model_cfg(p7_pt_dir)
		var p7_cfg_door: Dictionary = MD3Loader.get_model_cfg(p7_door_dir)
		var p7_cfg_grass: Dictionary = MD3Loader.get_model_cfg("res://assets/models/mapmodels/toca/plants/grass")
		var p7_cfg_crate: Dictionary = MD3Loader.get_model_cfg(p7_cr_dir)
		var p7_cfg_ok: bool = not bool(p7_cfg_palm["cullface"]) and absf(float(p7_cfg_palm["alphatest"]) - 0.85) < 0.001 and bool(p7_cfg_door["cullface"]) and absf(float(p7_cfg_door["alphatest"])) < 0.001 and not bool(p7_cfg_grass["cullface"]) and absf(float(p7_cfg_grass["alphatest"]) - 0.30) < 0.001 and bool(p7_cfg_grass["vertexlight"]) and bool(p7_cfg_crate["cullface"]) and absf(float(p7_cfg_crate["alphatest"]) - 0.30) < 0.001
		var p7_shader_ok: bool = MD3Loader.MODEL_SHADER.find("cull_back") >= 0 and MD3Loader.MODEL_SHADER.find("discard") >= 0 and MD3Loader.MODEL_SHADER_DOUBLE.find("cull_disabled") >= 0 and MD3Loader.MODEL_SHADER_DOUBLE.find("discard") >= 0 and MD2Loader.SHADER_CODE.find("cull_disabled") < 0 and MD2Loader.SHADER_CODE.find("cull_back") >= 0
		_check("p7_mapmodel_alpha_cull_and_cfg_flags", bool(p7_md["ok"]) and int(p7_mst["double"]) == int(p7_mst["surfaces"]) and int(p7_mst["double"]) >= 1 and int(p7_mst["cut_085"]) >= 1 and int(p7_mst["missing_tex"]) == 0 and bool(p7_dmd["ok"]) and int(p7_dst["back"]) == int(p7_dst["surfaces"]) and int(p7_dst["back"]) >= 1 and int(p7_dst["cut_0"]) >= 1 and int(p7_dst["missing_tex"]) == 0 and p7_cfg_ok and p7_shader_ok, "palm=%s door=%s cfg=%s shader=%s" % [str(p7_mst), str(p7_dst), str(p7_cfg_ok), str(p7_shader_ok)])
		var p7_crate_tex_ok := false
		for p7tp in (p7_cst["tex_paths"] as Array):
			if str(p7tp).ends_with("skin.png"):
				p7_crate_tex_ok = true
		_check("p7_milkcrate_png_skin_imports_and_renders", bool(p7_cmd["ok"]) and int(p7_cst["missing_tex"]) == 0 and int(p7_cst["surfaces"]) >= 1 and p7_crate_tex_ok, str(p7_cst))

		var p7_imps: Array = []
		_collect_files("res://assets", ".import", p7_imps)
		var p7_tex_count := 0
		var p7_tex_mip := 0
		var p7_invalid_other: Array = []
		for p7imp in p7_imps:
			var p7txt: String = FileAccess.get_file_as_string(str(p7imp))
			if p7txt.find('importer="texture"') >= 0:
				p7_tex_count += 1
				if p7txt.find("\nmipmaps/generate=true") >= 0:
					p7_tex_mip += 1
			if p7txt.find("valid=false") >= 0 and not str(p7imp).ends_with("textures/kurt/klite2.jpg.import"):
				p7_invalid_other.append(p7imp)
		_check("p7_texture_mipmaps_and_valid_imports", p7_tex_count >= 700 and p7_tex_mip == p7_tex_count and p7_invalid_other.is_empty(), "textures=%d mip=%d other_invalid=%s" % [p7_tex_count, p7_tex_mip, str(p7_invalid_other)])

	# ---- Phase 7: recording-comparison regression tests ---------------------
	await _p7_video_tests(p, bots)

	# ---- Phase 12: animation and leaderboard (added) ------------------------
	await _p12_tests(p, bots)

	print("TEST SUMMARY fails=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## Phase 7 regression tests: team vest skins, team scores, kill event types, console and
## centre messages, radar markers, scoreboard, FPS label, damage blend, death camera.
func _p7_video_tests(p: Player, bots: Array) -> void:
	var gs: Node = _gs
	var hud7: Hud = gs.hud as Hud
	var BS: String = String.chr(92)
	# (1) Team vest skins: CLA red vests, RVSF blue vests; all 10 skin files exist.
	var skins_ok := true
	var skin_detail := ""
	var teams_seen := {0: 0, 1: 0}
	var skin_i := 0
	for b in bots:
		var bot: Bot = b as Bot
		# Setup team is the bot index parity (game.gd:180). Later combat tests change
		# bot.team, but the skin is fixed when the bot is set up.
		var bt: int = skin_i % 2
		skin_i += 1
		teams_seen[bt] = int(teams_seen[bt]) + 1
		var tex: Texture2D = null
		if bot._mat != null:
			tex = bot._mat.get_shader_parameter("skin_tex") as Texture2D
		var tname: String = "CLA" if bt == 0 else "RVSF"
		var vest: String = "red" if bt == 0 else "blue"
		var want_suffix: String = "%s/%02d_%svest.jpg" % [tname, bot._skin_idx + 1, vest]
		if tex == null or not tex.resource_path.ends_with(want_suffix):
			skins_ok = false
			skin_detail += " %s want %s got %s" % [bot.bot_name, want_suffix, ("null" if tex == null else tex.resource_path)]
	for i in 4:
		if not ResourceLoader.exists("res://assets/models/playermodels/CLA/%02d_redvest.jpg" % (i + 1)):
			skins_ok = false
	for i in 6:
		if not ResourceLoader.exists("res://assets/models/playermodels/RVSF/%02d_bluevest.jpg" % (i + 1)):
			skins_ok = false
	_check("p7_team_vest_skins", skins_ok and int(teams_seen[0]) > 0 and int(teams_seen[1]) > 0, "teams=%s%s" % [str(teams_seen), skin_detail])

	# One bot on the player's team and the bots on the other team (game._actor_team).
	var mate: Bot = null
	var foes: Array = []
	for b in bots:
		var bb: Bot = b as Bot
		if (int(bb.team) & 1) == (int(p.team) & 1):
			if mate == null:
				mate = bb
		else:
			foes.append(bb)

	# (2) Team score = sum of frags of all members (player + bots).
	var saved_pscore: int = int(gs.player_score)
	var saved_bscore: int = int(gs.bot_score)
	var saved_pdeaths: int = int(gs.player_deaths)
	var saved_ptk: int = int(gs.player_teamkills)
	var saved_flimit: int = int(gs.frag_limit)
	var saved_scores: Array = []
	for b in bots:
		saved_scores.append(int((b as Bot).score))
	gs.frag_limit = 9999
	gs.player_score = 5
	for i in bots.size():
		(bots[i] as Bot).score = i + 1
	var exp := [0, 0]
	exp[int(p.team) & 1] += 5
	for i in bots.size():
		exp[int((bots[i] as Bot).team) & 1] += i + 1
	var tf: Array = gs.team_frags()
	_check("p7_team_score_is_sum_of_members", int(tf[0]) == int(exp[0]) and int(tf[1]) == int(exp[1]), "got=%s want=%s" % [str(tf), str(exp)])
	var fp_ok: bool = int(gs._frag_points(WeaponDB.SNIPER, true)) == 2 and int(gs._frag_points(WeaponDB.ASSAULT, true)) == 2 and int(gs._frag_points(WeaponDB.KNIFE, true)) == 2 and int(gs._frag_points(WeaponDB.SHOTGUN, true)) == 1 and int(gs._frag_points(WeaponDB.GRENADE, true)) == 1 and int(gs._frag_points(WeaponDB.SNIPER, false)) == 1
	_check("p7_frag_points_gib_rules", fp_ok, "sniper_gib=%d shotgun_gib=%d grenade_gib=%d" % [int(gs._frag_points(WeaponDB.SNIPER, true)), int(gs._frag_points(WeaponDB.SHOTGUN, true)), int(gs._frag_points(WeaponDB.GRENADE, true))])
	p.spawn_at(gs._pick_spawn(p, 0.0))
	await _wait_physics(4)
	# (3) Kill event types: text, colour, routing, score deltas.
	hud7._console_lines.clear()
	hud7._messages.clear()
	gs.player_score = 0
	gs.bot_score = 0
	gs.player_deaths = 0
	gs.player_teamkills = 0
	var yellow := Color(1.0, 192.0 / 255.0, 64.0 / 255.0)
	var red := Color(1.0, 64.0 / 255.0, 64.0 / 255.0)
	var verb_a: String = gs._kill_verb(WeaponDB.ASSAULT, false)
	var verb_ag: String = gs._kill_verb(WeaponDB.ASSAULT, true)
	var ok_kills := true
	var kd := ""
	if mate != null and foes.size() >= 2:
		for b in bots:
			(b as Bot).score = 0
			(b as Bot).teamkills = 0
			(b as Bot).alive = true
		var foe_a: Bot = foes[0]
		var foe_b: Bot = foes[1]
		# Player gibs an enemy with the sniper: +2, console + big message, yellow.
		var nc: int = hud7._console_lines.size()
		var nm: int = hud7._messages.size()
		gs._on_bot_killed(foe_b, WeaponDB.SNIPER, true)
		var l1: Dictionary = hud7._console_lines[-1]
		if not (gs.player_score == 2 and hud7._console_lines.size() == nc + 1 and hud7._messages.size() == nm + 1 and str(l1["plain"]) == "you %s %s" % [gs._kill_verb(WeaponDB.SNIPER, true), foe_b.bot_name] and (l1["runs"][0]["color"] as Color).is_equal_approx(yellow) and absf(float(hud7._messages[-1]["ttl"]) - 3.0) < 0.001):
			ok_kills = false
			kd += " enemy_gib:%s m=%d" % [str(l1), hud7._messages.size() - nm]
		# Player kills a teammate: -1, teamkills+1, red, console + big message.
		nc = hud7._console_lines.size()
		nm = hud7._messages.size()
		gs._on_bot_killed(mate, WeaponDB.ASSAULT, false)
		l1 = hud7._console_lines[-1]
		if not (gs.player_score == 1 and gs.player_teamkills == 1 and hud7._console_lines.size() == nc + 1 and hud7._messages.size() == nm + 1 and str(l1["plain"]) == "you %s teammate %s" % [verb_a, mate.bot_name] and (l1["runs"][0]["color"] as Color).is_equal_approx(red)):
			ok_kills = false
			kd += " teamkill:%s" % str(l1)
		# Bot kills a teammate: console only, killer score-1 and teamkills+1, yellow.
		nc = hud7._console_lines.size()
		nm = hud7._messages.size()
		gs._on_bot_killed_by_bot(foe_a, foe_b, WeaponDB.ASSAULT, false)
		l1 = hud7._console_lines[-1]
		if not (hud7._console_lines.size() == nc + 1 and hud7._messages.size() == nm and foe_a.score == -1 and foe_a.teamkills == 1 and str(l1["plain"]) == "%s %s teammate %s" % [foe_a.bot_name, verb_a, foe_b.bot_name] and (l1["runs"][0]["color"] as Color).is_equal_approx(yellow)):
			ok_kills = false
			kd += " bot_tk:%s" % str(l1)
		# Bot gibs an enemy: console only, killer +2 (net 1) and bot_score +2.
		nc = hud7._console_lines.size()
		nm = hud7._messages.size()
		gs._on_bot_killed_by_bot(foe_a, mate, WeaponDB.ASSAULT, true)
		l1 = hud7._console_lines[-1]
		if not (hud7._console_lines.size() == nc + 1 and hud7._messages.size() == nm and foe_a.score == 1 and gs.bot_score == 2 and str(l1["plain"]) == "%s %s %s" % [foe_a.bot_name, verb_ag, mate.bot_name]):
			ok_kills = false
			kd += " bot_kill:%s" % str(l1)
		# Bot suicide: console only, "<name> suicided" (no "!"), score-1.
		nc = hud7._console_lines.size()
		nm = hud7._messages.size()
		gs._on_bot_suicided(foe_b)
		l1 = hud7._console_lines[-1]
		if not (hud7._console_lines.size() == nc + 1 and hud7._messages.size() == nm and foe_b.score == -1 and str(l1["plain"]) == "%s suicided" % foe_b.bot_name):
			ok_kills = false
			kd += " bot_sui:%s" % str(l1)
		# Player killed by an enemy: +1 killer/bot_score, death+1, respawn 3 s, big msg.
		gs.player_score = 0
		gs.bot_score = 0
		foe_b.score = 0
		var eye: Vector3 = p.motion.o
		var yaw0: float = p._yaw
		nc = hud7._console_lines.size()
		nm = hud7._messages.size()
		p._die(foe_b.bot_name, WeaponDB.ASSAULT, false)
		var rt_dead: float = float(gs.player_respawn_timer)
		l1 = hud7._console_lines[-1]
		if not (not p.alive and gs.player_deaths == 1 and foe_b.score == 1 and gs.bot_score == 1 and absf(rt_dead - 3.0) < 0.05 and hud7._console_lines.size() == nc + 1 and hud7._messages.size() == nm + 1 and str(l1["plain"]) == "you were %s by %s" % [verb_a, foe_b.bot_name] and (l1["runs"][0]["color"] as Color).is_equal_approx(yellow)):
			ok_kills = false
			kd += " died:%s" % str(l1)
		# Let the frame pass so the HUD layer hides the weapon while dead.
		await _wait_physics(4)
		# Death camera: level, yaw kept, eye height unchanged, slides backward on the floor.
		var dc: Vector3 = p.death_cam_ac()
		var drift: float = Vector2(dc.x - eye.x, dc.y - eye.y).length()
		var yr: float = deg_to_rad(yaw0)
		var dir_dot: float = Vector2(dc.x - eye.x, dc.y - eye.y).dot(Vector2(-sin(yr), cos(yr)))
		p._apply_view(1.0)
		p._update_viewmodel(0.0)
		var cam_ok: bool = absf(dc.z - eye.z) < 0.001 and drift >= 0.0 and drift <= 6.26 and absf(dir_dot - drift) < 0.01 and p.rotation.is_equal_approx(Vector3.ZERO) and absf(p.head.rotation.x) < 0.001 and absf(p.head.rotation.z) < 0.001 and absf(p.head.rotation.y - (PI - yr)) < 0.001 and absf(p.cam.fov - Player.BASE_FOV) < 0.01 and not p._hud_layer.visible and gs._corpse != null
		_check("p7_death_cam_level_backward_and_corpse", cam_ok and p._deathcam_active, "eye=%s dc=%s drift=%.2f dot=%.2f head=%s fov=%.1f hud=%s alive=%s deadcam=%s proc=%s" % [str(eye), str(dc), drift, dir_dot, str(p.head.rotation), p.cam.fov, str(p._hud_layer.visible), str(p.alive), str(p._deathcam_active), str(p.is_processing())])
		# Restore the player.
		p.spawn_at(gs._pick_spawn(p, 0.0))
		gs.set("_player_respawn_at_ms", 0.0)
		gs.player_respawn_timer = 0.0
		gs._remove_corpse()
		await _wait_physics(2)
		# Player killed by a teammate: killer score-1, teamkills+1.
		mate.score = 0
		mate.teamkills = 0
		gs.player_deaths = 0
		p._die(mate.bot_name, WeaponDB.ASSAULT, false)
		l1 = hud7._console_lines[-1]
		if not (mate.score == -1 and mate.teamkills == 1 and str(l1["plain"]) == "you were %s by teammate %s" % [verb_a, mate.bot_name]):
			ok_kills = false
			kd += " died_tk:%s" % str(l1)
		p.spawn_at(gs._pick_spawn(p, 0.0))
		gs.set("_player_respawn_at_ms", 0.0)
		gs.player_respawn_timer = 0.0
		gs._remove_corpse()
		await _wait_physics(2)
		# Player suicide: score-1, "you suicided!".
		gs.player_score = 0
		p._die("", -1, false)
		l1 = hud7._console_lines[-1]
		if not (gs.player_score == -1 and str(l1["plain"]) == "you suicided!"):
			ok_kills = false
			kd += " suicide:%s" % str(l1)
		p.spawn_at(gs._pick_spawn(p, 0.0))
		gs.set("_player_respawn_at_ms", 0.0)
		gs.player_respawn_timer = 0.0
		gs._remove_corpse()
		await _wait_physics(2)
		# Death camera drift: open lane, facing along a clear lane, stays within 6.25 cubes.
		var pair7: Array = _find_clear_floor_pair(6)
		if pair7.size() > 0:
			# yaw 180: AC backward = (-sin 180, cos 180) = (0, -1), down the open lane.
			p.spawn_at({"pos": pair7[0], "yaw": 180.0})
			await _wait_physics(4)
			var e2: Vector3 = p.motion.o
			p._die("", -1, false)
			var d2: Vector3 = p.death_cam_ac()
			var dr2: float = Vector2(d2.x - e2.x, d2.y - e2.y).length()
			_check("p7_death_cam_slides_back_in_open_lane", dr2 > 5.0 and dr2 <= 6.26 and absf(d2.z - e2.z) < 0.001 and d2.y < e2.y, "drift=%.2f e=%s d=%s" % [dr2, str(e2), str(d2)])
			p.spawn_at(gs._pick_spawn(p, 0.0))
			gs.set("_player_respawn_at_ms", 0.0)
			gs.player_respawn_timer = 0.0
			gs._remove_corpse()
			await _wait_physics(2)
	else:
		_check("p7_kill_event_roles", false, "need a team mate and 2 foes")
	_check("p7_kill_event_types", ok_kills, kd)
	_check("p7_player_alive_after_kill_tests", p.alive and p._hud_layer.visible and not p._deathcam_active)

	# (4) AC text colours, console (5 lines, 20 s) and centre messages (3 lines, 3 s).
	hud7._console_lines.clear()
	hud7._messages.clear()
	var parsed: Dictionary = hud7._parse_ac_text(BS + "f3red" + BS + "fr" + BS + "f2yellow" + BS + "f4gray")
	var pruns: Array = parsed["runs"]
	var parse_ok: bool = str(parsed["plain"]) == "redyellowgray" and pruns.size() == 3 and (pruns[0]["color"] as Color).is_equal_approx(red) and (pruns[1]["color"] as Color).is_equal_approx(yellow) and (pruns[2]["color"] as Color).is_equal_approx(Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0))
	_check("p7_ac_colour_codes", parse_ok, str(parsed))
	for i in 7:
		hud7.on_kill_event(BS + "f2line %d" % i, false)
	var vis: Array = hud7.visible_console_lines()
	_check("p7_console_keeps_newest_5_lines", vis.size() == 5 and str(vis[0]["plain"]) == "line 2" and str(vis[4]["plain"]) == "line 6" and hud7._messages.is_empty(), "n=%d first=%s last=%s msgs=%d" % [vis.size(), str(vis[0]["plain"]), str(vis[4]["plain"]), hud7._messages.size()])
	var now7: float = float(gs.sim_ms)
	for l in hud7._console_lines:
		l["ms"] = now7 - 20100.0
	_check("p7_console_20s_expiry", hud7.visible_console_lines().is_empty(), "still=%d" % hud7.visible_console_lines().size())
	hud7._console_lines.clear()
	for i in 5:
		hud7.on_kill_event(BS + "f2msg %d" % i, true)
	_check("p7_hudmsg_player_only_ttl_3s_and_3_lines", hud7._messages.size() == 5 and hud7._console_lines.size() == 5 and absf(float(hud7._messages[4]["ttl"]) - 3.0) < 0.001 and absf(float(hud7._messages[4]["time"]) - 3.0) < 0.001 and int(Hud.HUDMSG_LINES) == 3 and absf(float(Hud.HUDMSG_TTL_MS) - 3000.0) < 0.001 and absf(float(Hud.HUDMSG_BASE_Y) - 1350.0) < 0.01 and absf(float(Hud.HUDMSG_SLIDE) - 450.0) < 0.01, "msgs=%d console=%d" % [hud7._messages.size(), hud7._console_lines.size()])
	hud7._console_lines.clear()
	hud7._messages.clear()

	# (5) Radar markers: self + living and dead same-team mates inside 75 cubes; no enemies.
	var pair8: Array = _find_clear_floor_pair(3)
	if mate != null and foes.size() >= 2:
		var sp8: Dictionary = {"pos": pair8[0], "yaw": 0.0} if pair8.size() > 0 else gs._pick_spawn(p, 0.0)
		p.spawn_at(sp8)
		await _wait_physics(3)
		var pteam7: int = int(p.team) & 1
		var po: Vector3 = p.motion.o
		var f_near: Bot = foes[0]
		var f_far: Bot = foes[1]
		var save_mo: Vector3 = mate.motion.o
		var save_no: Vector3 = f_near.motion.o
		var save_fo: Vector3 = f_far.motion.o
		var save_ma: bool = mate.alive
		var save_na: bool = f_near.alive
		var save_fa: bool = f_far.alive
		mate.motion.o = Vector3(po.x + 10.0, po.y - 5.0, po.z)
		f_near.motion.o = Vector3(po.x + 5.0, po.y + 5.0, po.z)
		f_far.motion.o = Vector3(po.x - 4.0, po.y + 4.0, po.z)
		mate.alive = true
		f_near.alive = true
		f_far.alive = true
		var mk: Array = hud7.radar_markers()
		var self_ok := false
		var mate_ok := false
		var other_ok := true
		for e in mk:
			var nm: String = str(e["name"])
			if str(e["kind"]) == "self":
				self_ok = (e["rel"] as Vector2).length() < 0.001 and int(e["row"]) == 2 and int(e["team"]) == pteam7
			elif nm == mate.bot_name:
				var rel: Vector2 = e["rel"]
				mate_ok = rel.is_equal_approx(Vector2(10.0, -5.0) * 2.4) and int(e["row"]) == pteam7 and int(e["col"]) != 1 and not bool(e["dead"])
			elif nm == f_near.bot_name or nm == f_far.bot_name:
				other_ok = false
		var pulse_ok: bool = absf(hud7._radar_pulse_alpha(true, 0.0) - 0.7) < 0.001 and absf(hud7._radar_pulse_alpha(false, 0.0) - 1.0) < 0.001 and absf(hud7._radar_pulse_alpha(true, 30.0 * PI * 0.5) - 1.2) < 0.001
		_check("p7_radar_markers_self_and_same_team_only", self_ok and mate_ok and other_ok and pulse_ok, "self=%s mate=%s other_ok=%s pulse=%s n=%d" % [str(self_ok), str(mate_ok), str(other_ok), str(pulse_ok), mk.size()])
		# Same-team mate farther than 75 cubes is not drawn.
		mate.motion.o = Vector3(po.x + 200.0, po.y, po.z)
		var mk_far: Array = hud7.radar_markers()
		var far_dropped := true
		for e in mk_far:
			if str(e["name"]) == mate.bot_name:
				far_dropped = false
		_check("p7_radar_markers_exclude_far_mate", far_dropped, "far_dropped=%s" % str(far_dropped))
		# A dead team mate uses the X icon (col 1, dead true).
		mate.motion.o = Vector3(po.x + 10.0, po.y - 5.0, po.z)
		mate.alive = false
		var mk2: Array = hud7.radar_markers()
		var dead_col_ok := false
		for e in mk2:
			if str(e["name"]) == mate.bot_name:
				dead_col_ok = int(e["col"]) == 1 and bool(e["dead"])
		_check("p7_radar_dead_mate_uses_x_icon", dead_col_ok, str(mk2))
		mate.motion.o = save_mo
		f_near.motion.o = save_no
		f_far.motion.o = save_fo
		mate.alive = save_ma
		f_near.alive = save_na
		f_far.alive = save_fa
	else:
		_check("p7_radar_markers_self_and_same_team_only", false, "missing bots")

	# (6) Scoreboard: title, columns, team order, row sort, cn numbering, shows on death and TAB.
	gs.player_score = 4
	gs.player_deaths = 2
	for i in bots.size():
		var sb_b: Bot = bots[i] as Bot
		sb_b.score = (i + 1) % 2
		sb_b.deaths = (i + 1) % 3
	var sb: Dictionary = hud7.scoreboard_rows()
	var tl: int = int(ceil(maxf(gs.time_left(), 0.0)))
	var want_title: String = "\"BTDM\" on map %s, %02d:%02d remaining" % [str(gs.map.map_name), tl / 60, tl % 60]
	var teams: Array = sb["teams"]
	var sb_ok: bool = str(sb["title"]) == want_title and str(sb["columns"]) == str(["frags", "deaths", "cn", "name"]) and teams.size() == 2
	var sb_detail := "title=%s teams=%d" % [str(sb["title"]), teams.size()]
	if teams.size() == 2:
		var t0: Dictionary = teams[0]
		var t1: Dictionary = teams[1]
		var tord: bool = int(t0["frags"]) > int(t1["frags"]) or (int(t0["frags"]) == int(t1["frags"]) and (int(t0["deaths"]) < int(t1["deaths"]) or (int(t0["deaths"]) == int(t1["deaths"]) and int(t0["team"]) < int(t1["team"]))))
		if not tord:
			sb_ok = false
			sb_detail += " team_order"
		for t in teams:
			var tt: Dictionary = t
			if str(tt["name"]) != ("CLA" if int(tt["team"]) == 0 else "RVSF"):
				sb_ok = false
				sb_detail += " team_name"
			var pls: Array = tt["players"]
			var sf := 0
			var sd := 0
			for i in pls.size():
				var pp: Dictionary = pls[i]
				sf += int(pp["frags"])
				sd += int(pp["deaths"])
				if int(pp["team"]) != int(tt["team"]):
					sb_ok = false
				if bool(pp["local"]) and (int(pp["cn"]) != 0 or str(pp["name"]) != p.player_name):
					sb_ok = false
				if not bool(pp["local"]):
					var bi: int = -1
					for k in gs.bots.size():
						if (gs.bots[k] as Bot).bot_name == str(pp["name"]):
							bi = k
					if bi < 0 or int(pp["cn"]) != bi + 1:
						sb_ok = false
						sb_detail += " cn(%s=%d)" % [str(pp["name"]), int(pp["cn"])]
				if i > 0:
					var pv: Dictionary = pls[i - 1]
					var asc: bool = int(pv["frags"]) > int(pp["frags"]) or (int(pv["frags"]) == int(pp["frags"]) and (int(pv["deaths"]) < int(pp["deaths"]) or (int(pv["deaths"]) == int(pp["deaths"]) and int(pv["cn"]) < int(pp["cn"]))))
					if not asc:
						sb_ok = false
						sb_detail += " sort(%s,%s)" % [str(pv["name"]), str(pp["name"])]
			if sf != int(tt["frags"]) or sd != int(tt["deaths"]) or pls.size() != int(tt["count"]):
				sb_ok = false
				sb_detail += " team_sum"
	_check("p7_scoreboard_rows_title_sort_and_cn", sb_ok, sb_detail)
	var was_alive: bool = p.alive
	p.alive = false
	var open_dead: bool = hud7.is_scoreboard_open()
	p.alive = was_alive
	_check("p7_scoreboard_opens_when_dead", open_dead and not hud7.is_scoreboard_open(), "dead=%s alive=%s" % [str(open_dead), str(hud7.is_scoreboard_open())])
	_check("p7_scoreboard_constants", absf(float(Hud.SB_TOP) - 540.0) < 0.01 and absf(float(Hud.SB_WIDTH) - 828.0) < 0.01 and gs.time_left() <= 900.0 and absf(float(gs.TIME_LIMIT) - 900.0) < 0.01, "time_left=%.1f" % gs.time_left())

	# (7) HUD assets, FPS label, layout constants.
	var fps7: String = hud7.fps_text()
	var fps_ok: bool = fps7.begins_with("fps ") and fps7.substr(4).is_valid_int()
	var tex_ok: bool = hud7._ctf_icons != null and hud7._damage_tex != null and hud7._team_icons != null and hud7._radar_icons != null and hud7._compass_base != null and hud7._compass_rose != null and hud7._ctf_icons.get_width() >= 128 and hud7._damage_tex.get_width() >= 256
	var layout_ok: bool = absf(float(Hud.TEAM_SCORE_Y) - 1650.0) < 0.01 and absf(float(Hud.TEAM_SCORE_ICON) - 120.0) < 0.01 and absf(float(Hud.TEAM_BADGE_Y) + 38.0) < 0.01 and absf(float(Hud.RADAR_SIZE) - 360.0) < 0.01 and absf(float(Hud.DAMAGE_ALPHA) - 0.45) < 0.001 and absf(float(Hud.CONSOLE_TTL_MS) - 20000.0) < 0.01 and absf(float(gs.RESPAWN_DELAY) - 3.0) < 0.001
	_check("p7_fps_label_and_hud_assets", fps_ok and tex_ok and layout_ok, "fps=%s tex=%s layout=%s" % [fps7, str(tex_ok), str(layout_ok)])

	# (8) Damage blend timing (renderhud.cpp damageblend): n*7 ms, cap now+3999, 125 ms fade.
	var nowd: float = float(gs.sim_ms)
	hud7._damage_until_ms = 0.0
	hud7._damage_owner = 0
	hud7.on_player_damaged(35, "x")
	var dmg_ok: bool = absf(hud7._damage_until_ms - (nowd + 245.0)) < 0.01 and absf(hud7.damage_fade() - 0.45) < 0.001 and hud7._damage_layer.visible
	hud7._damage_until_ms = nowd + 45.0
	var fade_mid: float = hud7.damage_fade()
	if absf(fade_mid - 0.45 * 45.0 / 125.0) > 0.002:
		dmg_ok = false
	hud7._damage_until_ms = nowd + 3000.0
	hud7.on_player_damaged(100, "x")
	hud7.on_player_damaged(200, "x")
	if absf(hud7._damage_until_ms - (nowd + 3999.0)) > 0.01:
		dmg_ok = false
	hud7._damage_until_ms = nowd - 1.0
	hud7.on_player_damaged(10, "x")
	if absf(hud7._damage_until_ms - (nowd + 70.0)) > 0.01:
		dmg_ok = false
	hud7._damage_until_ms = nowd - 1.0
	var fade_over: float = hud7.damage_fade()
	if fade_over != 0.0:
		dmg_ok = false
	hud7._update_damage_layer()
	_check("p7_damage_blend_timing_and_fade", dmg_ok and not hud7._damage_layer.visible, "fade_mid=%.4f over=%.3f" % [fade_mid, fade_over])

	# Restore the match state the earlier tests were using.
	gs.player_score = saved_pscore
	gs.bot_score = saved_bscore
	gs.player_deaths = saved_pdeaths
	gs.player_teamkills = saved_ptk
	gs.frag_limit = saved_flimit
	for i in bots.size():
		(bots[i] as Bot).score = int(saved_scores[i])


## Phase 12 (added): team-frag round end with the end-screen leaderboard, the paused and
## round-over panel animation, the scoreboard slide-in and button hover scaling.
func _p12_tests(p: Player, bots: Array) -> void:
	var gs: Node = _gs
	var hud12: Hud = gs.hud as Hud
	# Save the state this test changes.
	var saved_fl: int = int(gs.frag_limit)
	var saved_ps: int = int(gs.player_score)
	var saved_pd: int = int(gs.player_deaths)
	var saved_pt: int = int(p.team)
	var saved_scores: Array = []
	var saved_teams: Array = []
	for b in bots:
		saved_scores.append(int((b as Bot).score))
		saved_teams.append(int((b as Bot).team))
	gs.frag_limit = 20
	gs.round_over = false
	gs.get_tree().paused = false
	p.team = 0
	gs.player_score = 12
	gs.player_deaths = 3
	var mate: Bot = bots[0] as Bot
	mate.team = 0
	mate.score = 8
	for i in range(1, bots.size()):
		var fb: Bot = bots[i] as Bot
		fb.team = 1
		fb.score = 6
	hud12._end_visible = false
	hud12._end_panel.visible = false
	hud12._end_panel.modulate.a = 1.0
	# 1 CLA mate + the other bots on RVSF: the mate's frag makes CLA 12 + 9 = 21 >= 20.
	gs._on_bot_killed_by_bot(mate, bots[1] as Bot, WeaponDB.ASSAULT, false)
	var win_ok: bool = gs.round_over and hud12._end_visible and hud12._end_panel.visible and hud12._end_title.text == "VICTORY" and hud12.end_team_scores() == [21, 18]
	var rows: Array = hud12.end_board_rows()
	var local_ok := false
	var mate_ok := false
	for r in rows:
		var rr: Dictionary = r
		if bool(rr["local"]):
			local_ok = int(rr["frags"]) == 12 and int(rr["deaths"]) == 3 and int(rr["team"]) == 0
		elif str(rr["name"]) == mate.bot_name:
			mate_ok = int(rr["frags"]) == 9 and int(rr["team"]) == 0
	var rows_ok: bool = rows.size() == bots.size() + 1 and local_ok and mate_ok and hud12._end_board.get_child_count() == 3 + bots.size() + 1 and hud12._end_you.text.find("CLA") >= 0 and hud12._end_you.text.find("12 frags") >= 0 and hud12._end_sub.text.find("21") >= 0 and hud12._end_sub.text.find("18") >= 0
	_check("p12_team_frag_limit_ends_round_with_victory", win_ok, "round_over=%s title=%s teams=%s" % [str(gs.round_over), hud12._end_title.text, str(hud12.end_team_scores())])
	_check("p12_end_screen_leaderboard", rows_ok, "rows=%d board=%d sub=%s you=%s" % [rows.size(), hud12._end_board.get_child_count(), hud12._end_sub.text, hud12._end_you.text])
	# The round-over panel fades in, scales up and its rows appear one by one while paused.
	await get_tree().create_timer(0.7).timeout
	var end_alpha: float = hud12._end_panel.modulate.a
	var end_scale: float = hud12._end_box.scale.x if hud12._end_box != null else 0.0
	var end_row0: float = (hud12._end_board.get_child(0) as Control).modulate.a if hud12._end_board.get_child_count() > 0 else 0.0
	var end_row_last: float = (hud12._end_board.get_child(hud12._end_board.get_child_count() - 1) as Control).modulate.a if hud12._end_board.get_child_count() > 0 else 0.0
	_check("p12_end_panel_animates_in_while_paused", gs.get_tree().paused and end_alpha >= 0.99 and absf(end_scale - 1.0) < 0.02 and end_row0 >= 0.95 and end_row_last >= 0.95, "paused=%s alpha=%.3f scale=%.3f row0=%.2f last=%.2f" % [str(gs.get_tree().paused), end_alpha, end_scale, end_row0, end_row_last])
	# Close the end screen and restore the match state.
	if hud12._end_tween != null and hud12._end_tween.is_valid():
		hud12._end_tween.kill()
	gs.get_tree().paused = false
	gs.round_over = false
	hud12._end_visible = false
	hud12._end_panel.visible = false
	hud12._end_panel.modulate.a = 1.0
	hud12._messages.clear()
	gs.frag_limit = saved_fl
	gs.player_score = saved_ps
	gs.player_deaths = saved_pd
	p.team = saved_pt
	for i in bots.size():
		(bots[i] as Bot).score = int(saved_scores[i])
		(bots[i] as Bot).team = int(saved_teams[i])
	# Pause panel fades and scales in too; closing hides it at once.
	gs.set_paused(true)
	await get_tree().create_timer(0.45).timeout
	var pause_alpha: float = hud12._pause_panel.modulate.a
	var pause_scale: float = hud12._pause_box.scale.x if hud12._pause_box != null else 0.0
	var pause_ok: bool = gs.get_tree().paused and hud12._pause_panel.visible and pause_alpha >= 0.99 and absf(pause_scale - 1.0) < 0.02
	gs.set_paused(false)
	pause_ok = pause_ok and not gs.get_tree().paused and not hud12._pause_panel.visible
	_check("p12_pause_panel_animates_in", pause_ok, "alpha=%.3f scale=%.3f visible=%s" % [pause_alpha, pause_scale, str(hud12._pause_panel.visible)])
	# Scoreboard slide-in: _sb_anim rises to 1 while open (0.14 s), drops to 0 when closed.
	hud12._sb_anim = 0.0
	var was_alive: bool = p.alive
	p.alive = false
	hud12._process(0.07)
	var sb_mid: float = hud12._sb_anim
	hud12._process(0.2)
	var sb_full: float = hud12._sb_anim
	p.alive = was_alive
	hud12._process(0.05)
	var sb_closed: float = hud12._sb_anim
	_check("p12_scoreboard_slides_in", sb_mid > 0.3 and sb_mid < 0.7 and sb_full >= 0.999 and sb_closed == 0.0, "mid=%.2f full=%.2f closed=%.2f" % [sb_mid, sb_full, sb_closed])
	# Menu buttons (UIStyle.wire_hover_scale): grow under the mouse, dip on press, return.
	var b12 := Button.new()
	UIStyle.style_button(b12, true, Vector2(200, 40))
	b12.size = Vector2(200, 40)
	add_child(b12)
	b12.mouse_entered.emit()
	await get_tree().create_timer(0.16).timeout
	var btn_hover: float = b12.scale.x
	var btn_pivot: Vector2 = b12.pivot_offset
	b12.button_down.emit()
	await get_tree().create_timer(0.14).timeout
	var btn_down: float = b12.scale.x
	b12.button_up.emit()
	b12.mouse_exited.emit()
	await get_tree().create_timer(0.2).timeout
	var btn_rest: float = b12.scale.x
	b12.queue_free()
	_check("p12_button_hover_scale_tween", absf(btn_hover - 1.035) < 0.003 and absf(btn_pivot.x - 100.0) < 1.0 and btn_down < btn_hover and btn_down > 0.97 and absf(btn_rest - 1.0) < 0.003, "hover=%.3f down=%.3f rest=%.3f pivot=%s" % [btn_hover, btn_down, btn_rest, str(btn_pivot)])
