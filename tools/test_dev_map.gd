extends Node
## Headless checks for the temporary development map `dev_test_map`.
## Run: godot --headless --path . res://tools/test_dev_map.tscn
## Prints "DEV PASS"/"DEV FAIL" lines and exits non-zero on any failure.

const CLA_SPAWN_X := 24
const RVSF_SPAWN_X := 104
const SPAWN_YS := [32, 48, 64, 80]

var _fails := 0
var _gs: Node


func _ready() -> void:
	_run()


func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("DEV PASS ", name, " ", detail)
	else:
		_fails += 1
		print("DEV FAIL ", name, " ", detail)


func _wait_physics(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _aim_ac(p: Player, target_ac: Vector3) -> void:
	var eye: Vector3 = p.motion.o
	var d: Vector3 = (target_ac - eye).normalized()
	p._yaw = rad_to_deg(atan2(d.x, -d.y))
	p._pitch = rad_to_deg(asin(clampf(d.z, -1.0, 1.0)))
	p._pitchvel = 0.0


func _run() -> void:
	# ---- A. Settings, map file, geometry (no game scene needed) ----------------
	var default_map: String = str(Settings.map_name)
	_check("dev_settings_use_dev_map", default_map == "dev_test_map" and Settings.DEV_MAP_ONLY and str(Settings.DEV_MAP) == "dev_test_map", "map=%s only=%s" % [default_map, str(Settings.DEV_MAP_ONLY)])
	var m := ACMap.new()
	var loaded: bool = m.load_file("res://assets/maps/dev_test_map.acmap")
	_check("dev_map_loads", loaded and m.ssize == 128 and m.title == "Development Test Map" and m.map_name == "dev_test_map", "loaded=%s ssize=%d title='%s'" % [str(loaded), m.ssize, m.title])
	if not loaded:
		print("DEV SUMMARY fails=", _fails)
		get_tree().quit(1)
		return

	# Light: all cells 128 (neutral white).
	var light_ok: bool = m.load_baked_light()
	var light_min := 255
	var light_max := -1
	if light_ok:
		for i in m.ssize * m.ssize:
			light_min = mini(light_min, int(m.light_r[i]))
			light_max = maxi(light_max, int(m.light_r[i]))
	var cl: Color = m.cell_light(64, 64)
	_check("dev_map_light_neutral", light_ok and light_min == 128 and light_max == 128 and absf(cl.r - 128.0 / 255.0) < 0.01, "ok=%s range=%d..%d cell=%.3f" % [str(light_ok), light_min, light_max, cl.r])

	# Geometry: solid outside 16..111, open interior floor 0 (or 2 on boxes/platform), ceil 16.
	var interior_solid := 0
	var box_cells := 0
	var floor0_cells := 0
	var bad_floor := 0
	var bad_ceil := 0
	var outside_open := 0
	for cy in m.ssize:
		for cx in m.ssize:
			var i: int = cy * m.ssize + cx
			var inside: bool = cx >= 16 and cx <= 111 and cy >= 16 and cy <= 111
			var t: int = int(m.types[i])
			if not inside:
				if t != ACMap.TYPE_SOLID:
					outside_open += 1
				continue
			if t == ACMap.TYPE_SOLID:
				interior_solid += 1
				continue
			if t != ACMap.TYPE_SPACE:
				bad_floor += 1
				continue
			if int(m.ceils[i]) != 16:
				bad_ceil += 1
			var fl: int = int(m.floors[i])
			if fl == 0:
				floor0_cells += 1
			elif fl == 2:
				box_cells += 1
			else:
				bad_floor += 1
	_check("dev_map_flat_floor_and_plain_walls", interior_solid == 52 and box_cells == 204 and floor0_cells == 8960 and bad_floor == 0 and bad_ceil == 0 and outside_open == 0, "interior_solid=%d box_cells=%d floor0=%d bad_floor=%d bad_ceil=%d outside_open=%d" % [interior_solid, box_cells, floor0_cells, bad_floor, bad_ceil, outside_open])

	# Obstacles: 4 low boxes (floor 2), 2 tall walls, 3 solid pillars.
	var obstacles_ok := true
	var box_rects: Array = [[36, 39, 36, 39], [88, 91, 36, 39], [36, 39, 88, 91], [88, 91, 88, 91]]
	for r in box_rects:
		for cy in range(int(r[2]), int(r[3]) + 1):
			for cx in range(int(r[0]), int(r[1]) + 1):
				if not m.is_open(cx, cy) or m.floor_at(cx, cy) != 2.0:
					obstacles_ok = false
	var solid_rects: Array = [[48, 57, 88, 89], [70, 79, 38, 39], [44, 45, 56, 57], [82, 83, 70, 71], [63, 64, 63, 64]]
	for r in solid_rects:
		for cy in range(int(r[2]), int(r[3]) + 1):
			for cx in range(int(r[0]), int(r[1]) + 1):
				if not m.is_solid(cx, cy):
					obstacles_ok = false
	_check("dev_map_obstacles_placed", obstacles_ok)

	# Spawns: 8 in total, 4 CLA (west, yaw 90) and 4 RVSF (east, yaw 270), all on open floor.
	var team0: Array = []
	var team1: Array = []
	for sp in m.spawns:
		if int(sp["team"]) == 0:
			team0.append(sp)
		elif int(sp["team"]) == 1:
			team1.append(sp)
	var spawn_bad := 0
	for sp in m.spawns:
		var sx: int = int(sp["x"])
		var sy: int = int(sp["y"])
		if not m.is_open(sx, sy) or m.floor_at(sx, sy) != 0.0 or m.ceil_at(sx, sy) < 6.0:
			spawn_bad += 1
	var team0_ok := team0.size() == 4
	for sp in team0:
		if int(sp["x"]) != CLA_SPAWN_X or not SPAWN_YS.has(int(sp["y"])) or absf(float(sp["yaw"]) - 90.0) > 0.01:
			team0_ok = false
	var team1_ok := team1.size() == 4
	for sp in team1:
		if int(sp["x"]) != RVSF_SPAWN_X or not SPAWN_YS.has(int(sp["y"])) or absf(float(sp["yaw"]) - 270.0) > 0.01:
			team1_ok = false
	_check("dev_map_spawns_8_balanced", m.spawns.size() == 8 and team0_ok and team1_ok and spawn_bad == 0, "total=%d cla=%d rvsf=%d bad=%d" % [m.spawns.size(), team0.size(), team1.size(), spawn_bad])

	# Items: 9 basic pickups on open cells; akimbo sits on a low box.
	var cnt := {}
	for it in m.items:
		cnt[int(it["type"])] = int(cnt.get(int(it["type"]), 0)) + 1
	_check("dev_map_items_9", m.items.size() == 9 and int(cnt.get(ACMap.ENT_AMMO, 0)) == 2 and int(cnt.get(ACMap.ENT_HEALTH, 0)) == 2 and int(cnt.get(ACMap.ENT_CLIPS, 0)) == 1 and int(cnt.get(ACMap.ENT_GRENADE, 0)) == 1 and int(cnt.get(ACMap.ENT_HELMET, 0)) == 1 and int(cnt.get(ACMap.ENT_ARMOUR, 0)) == 1 and int(cnt.get(ACMap.ENT_AKIMBO, 0)) == 1, str(cnt))
	var items_ok := true
	for it in m.items:
		var ix: int = int(it["x"])
		var iy: int = int(it["y"])
		var it_type: int = int(it["type"])
		if not m.is_open(ix, iy):
			items_ok = false
		if it_type == ACMap.ENT_AKIMBO:
			if m.floor_at(ix, iy) != 2.0:
				items_ok = false
		elif m.floor_at(ix, iy) != 0.0:
			items_ok = false
		for sp in m.spawns:
			if absi(ix - int(sp["x"])) <= 2 and absi(iy - int(sp["y"])) <= 2:
				items_ok = false
	_check("dev_map_items_on_open_cells", items_ok)

	# Materials: 4 simple generated textures (slots 1..4), slot 0 unused.
	var tex_ok := m.texture_paths.size() == 5 and m.texture_path(0) == ""
	var tex_names: Array = []
	for s in range(1, 5):
		var tp: String = m.texture_path(s)
		tex_names.append(tp.get_file())
		if tp == "" or not ResourceLoader.exists(tp) or m.get_texture(s) == null:
			tex_ok = false
	_check("dev_map_textures_present", tex_ok, str(tex_names))
	_check("dev_map_no_mapmodels_clips_ladders", m.mapmodels.is_empty() and m.clips.is_empty() and m.ladders.is_empty() and m.lights.is_empty() and m.resolved_mapmodels.is_empty())

	# World mesh builds from the dev map.
	var wb := WorldBuilder.new()
	var wres: Dictionary = wb.build(m)
	var wroot: Node = wres["root"] as Node
	_check("dev_map_mesh_builds", int(wres["triangles"]) > 1000 and int(wres["textures"]) == 4 and wroot != null, "tri=%d tex=%d" % [int(wres["triangles"]), int(wres["textures"])])
	if wroot != null:
		wroot.free()

	# Bots: grid path goes around the solid pillar (never through solid cells).
	var path: Array[Vector2i] = Pathfinder.find_path(m, Vector2i(44, 50), Vector2i(44, 64), 7000)
	var path_ok: bool = path.size() > 0 and path[path.size() - 1] == Vector2i(44, 64)
	var path_solid := 0
	for c in path:
		if not m.is_walkable(c.x, c.y):
			path_solid += 1
	_check("dev_map_pathfinder_around_pillar", path_ok and path_solid == 0 and path.size() > 14, "len=%d solid=%d" % [path.size(), path_solid])

	# A* step rule: same-floor routes still walk around a box; a +2 step is a costly jump
	# edge, so a goal on the box top is reachable and its path has one +2 step.
	var pbox: Array[Vector2i] = Pathfinder.find_path(m, Vector2i(34, 37), Vector2i(46, 37), 7000)
	var pbox_floor2 := 0
	for c in pbox:
		if m.floor_at(c.x, c.y) > 0.0:
			pbox_floor2 += 1
	var ptop: Array[Vector2i] = Pathfinder.find_path(m, Vector2i(34, 37), Vector2i(37, 37), 7000)
	var ptop_jumps := 0
	var ptop_prev_f: float = m.floor_at(34, 37)
	for c in ptop:
		var cf: float = m.floor_at(c.x, c.y)
		if cf - ptop_prev_f > 1.0:
			ptop_jumps += 1
		ptop_prev_f = cf
	_check("dev_pathfinder_box_detour_and_jump", pbox.size() > 14 and pbox[pbox.size() - 1] == Vector2i(46, 37) and pbox_floor2 == 0 and ptop.size() > 2 and ptop[ptop.size() - 1] == Vector2i(37, 37) and ptop_jumps >= 1, "around_len=%d floor2=%d ontop_len=%d jumps=%d" % [pbox.size(), pbox_floor2, ptop.size(), ptop_jumps])
	# Clearance: wall-adjacent and box-edge cell centres can not hold a 1.1-radius actor.
	_check("dev_pathfinder_wall_clearance", not Pathfinder.standable(m, 87, 16) and Pathfinder.standable(m, 87, 17) and not Pathfinder.standable(m, 35, 37) and Pathfinder.standable(m, 34, 37) and Pathfinder.wall_neighbors(m, 35, 37) > 0 and not Pathfinder.standable(m, 37, 37, 0.0) and Pathfinder.standable(m, 37, 37, 2.0), "wall16=%d stand17=%d boxedge=%d top_from0=%s top_from2=%s" % [Pathfinder.wall_neighbors(m, 87, 16), Pathfinder.wall_neighbors(m, 87, 17), Pathfinder.wall_neighbors(m, 35, 37), str(Pathfinder.standable(m, 37, 37, 0.0)), str(Pathfinder.standable(m, 37, 37, 2.0))])
	var nw_box: Vector2i = Pathfinder.nearest_walkable(m, Vector2i(37, 37), 6, 0.0)
	var nw_wall: Vector2i = Pathfinder.nearest_walkable(m, Vector2i(87, 16), 3, 0.0)
	_check("dev_pathfinder_goals_are_standable_cells", nw_box.x >= 0 and m.floor_at(nw_box.x, nw_box.y) == 0.0 and Pathfinder.standable(m, nw_box.x, nw_box.y, 0.0) and nw_wall == Vector2i(87, 17), "box_goal=%s wall_goal=%s" % [str(nw_box), str(nw_wall)])

	# ---- B. Main menu offers only the dev map while DEV_MAP_ONLY is on --------
	var menu_ok := false
	var menu_detail := "main.tscn missing"
	if ResourceLoader.exists("res://scenes/main.tscn"):
		var menu: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		add_child(menu)
		await get_tree().process_frame
		var names: Array = menu.get("_map_names")
		var opt: OptionButton = menu.get("_map_option") as OptionButton
		menu_ok = names.size() == 1 and str(names[0]) == "dev_test_map" and opt != null and opt.item_count == 1
		menu_detail = "names=%s items=%d" % [str(names), opt.item_count if opt != null else -1]
		menu.queue_free()
		await get_tree().process_frame
	_check("dev_menu_lists_only_dev_map", menu_ok, menu_detail)

	# ---- C. Game scene starts directly on the dev map --------------------------
	Settings.map_name = "dev_test_map"
	Settings.bot_count = 4
	_gs = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(_gs)
	await _wait_physics(5)
	var p: Player = _gs.player
	var bots: Array = _gs.bots
	var gm: ACMap = _gs.map
	_check("dev_game_starts_on_dev_map", gm.map_name == "dev_test_map" and gm.ssize == 128, "map=%s ssize=%d" % [gm.map_name, gm.ssize])
	_check("dev_game_bots4_pickups9", bots.size() == 4 and _gs.pickups.size() == 9, "bots=%d pickups=%d" % [bots.size(), _gs.pickups.size()])
	_check("dev_player_starts_on_cla_spawn", p.alive and int(p.team) == 0 and absf(p.motion.o.x - 24.0) < 0.01 and SPAWN_YS.has(int(floori(p.motion.o.y))) and absf(p.motion.o.z - p.motion.eyeheight) < 0.05 and p.motion.onfloor, "team=%d ac=(%.1f,%.1f) feet=%.2f onfloor=%s" % [int(p.team), p.motion.o.x, p.motion.o.y, p.motion.o.z - p.motion.eyeheight, str(p.motion.onfloor)])

	# Freeze the bots for the player checks.
	for b in bots:
		var bb: Bot = b as Bot
		bb.passive = true
		bb.alive = false
		bb.visible = false
		bb.respawn_at_ms = 1.0e12
		bb.motion.maxspeed = 0.0

	# ---- D. Player movement, mouse look, camera --------------------------------
	p.spawn_at({"pos": Vector3(-24.0, 0.0, -64.0), "yaw": 90.0})
	await _wait_physics(10)
	_check("dev_player_stands_on_flat_floor", p.motion.onfloor and absf(p.motion.o.z - p.motion.eyeheight) < 0.05 and absf(p.motion.o.x - 24.0) < 0.01 and absf(p.motion.o.y - 64.0) < 0.01, "ac=(%.2f,%.2f) feet=%.2f" % [p.motion.o.x, p.motion.o.y, p.motion.o.z - p.motion.eyeheight])
	var x0: float = p.motion.o.x
	Input.action_press("forward")
	await _wait_physics(60)
	# AC vel is a direction/friction vector; real speed = vel * maxspeed.
	var hs: float = Vector2(p.motion.vel.x, p.motion.vel.y).length() * p.motion.maxspeed
	Input.action_release("forward")
	var x1: float = p.motion.o.x
	_check("dev_forward_moves_east_at_walk_speed", x1 - x0 > 2.0 and hs > 12.0 and hs <= 16.05, "dx=%.2f speed=%.2f" % [x1 - x0, hs])
	await _wait_physics(60)
	var stop_speed: float = Vector2(p.motion.vel.x, p.motion.vel.y).length()
	_check("dev_player_stops_after_release", stop_speed < 0.5, "speed=%.2f" % stop_speed)

	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(5)
	var yaw_before: float = p._yaw
	var pitch_before: float = p._pitch
	p._mouse_dx = 33.0
	p._mouse_dy = -12.0
	await _wait_physics(1)
	var dyaw: float = wrapf(p._yaw - yaw_before, -180.0, 180.0)
	_check("dev_mouse_look_yaw_pitch", dyaw > 0.5 and p._pitch > pitch_before + 0.1, "dyaw=%.3f pitch=%.3f" % [dyaw, p._pitch - pitch_before])
	p._apply_view(1.0)
	var cam_fwd: Vector3 = -p.cam.global_basis.z
	var aim_g: Vector3 = Vector3(-p.aim_dir_ac().x, p.aim_dir_ac().z, -p.aim_dir_ac().y)
	_check("dev_camera_matches_aim", cam_fwd.dot(aim_g) > 0.999, "dot=%.4f" % cam_fwd.dot(aim_g))

	# Jump on flat floor: must clear a 2-cube box top, then land again.
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 90.0})
	await _wait_physics(10)
	var fl0: float = p.motion.o.z - p.motion.eyeheight
	Input.action_press("jump")
	await _wait_physics(2)
	Input.action_release("jump")
	var airborne := false
	var max_h := 0.0
	for i in 160:
		await _wait_physics(1)
		if not p.motion.onfloor:
			airborne = true
			max_h = maxf(max_h, p.motion.o.z - p.motion.eyeheight - fl0)
		elif airborne:
			break
	_check("dev_jump_clears_box_height", airborne and max_h > 2.0 and max_h < 3.6 and p.motion.onfloor, "max_h=%.2f onfloor=%s" % [max_h, str(p.motion.onfloor)])

	# ---- E. Collision: wall, box side, box top ---------------------------------
	p.spawn_at({"pos": Vector3(-20.0, 0.0, -64.0), "yaw": 270.0})
	await _wait_physics(10)
	Input.action_press("forward")
	await _wait_physics(120)
	Input.action_release("forward")
	var wx: float = p.motion.o.x
	_check("dev_wall_blocks_player", wx >= 17.0 and wx <= 17.6 and p.motion.onfloor, "ac_x=%.2f (wall face 16.0 + radius 1.1)" % wx)
	await _wait_physics(10)

	p.spawn_at({"pos": Vector3(-31.0, 0.0, -37.0), "yaw": 90.0})
	await _wait_physics(10)
	Input.action_press("forward")
	await _wait_physics(120)
	Input.action_release("forward")
	var bx: float = p.motion.o.x
	var bfeet_z: float = p.motion.o.z - p.motion.eyeheight
	_check("dev_box_blocks_walking", bx >= 34.8 and bx <= 35.4 and absf(bfeet_z) < 0.05 and p.motion.onfloor, "ac_x=%.2f feet=%.2f (box face 36.0 + radius 1.1)" % [bx, bfeet_z])
	await _wait_physics(10)

	p.spawn_at({"pos": Vector3(-37.0, 3.0, -37.0), "yaw": 90.0})
	await _wait_physics(10)
	_check("dev_box_top_supports_player", p.motion.onfloor and absf(p.motion.o.z - p.motion.eyeheight - 2.0) < 0.05 and gm.floor_at_pos(p.motion.godot_feet()) == 2.0 and int(p.team) == 0, "feet=%.2f" % (p.motion.o.z - p.motion.eyeheight))

	# ---- F. Health pickup on the dev map ---------------------------------------
	p.spawn_at({"pos": Vector3(-64.0, 0.0, -40.0), "yaw": 0.0})
	await _wait_physics(2)
	p.health = 50
	await _wait_physics(20)
	var health_left := 0
	for pk in _gs.pickups:
		if int(pk.type) == ACMap.ENT_HEALTH and pk.active:
			health_left += 1
	_check("dev_health_pickup_works", p.health == 83 and health_left == 1, "hp=%d active_health=%d" % [p.health, health_left])

	# ---- G. Bot line of sight: blocked by pillar, clear in the open -------------
	var eb: Bot = bots[1] as Bot  # team 1 (RVSF) bot = enemy of the CLA player
	eb.spawn({"pos": Vector3(-44.5, 0.0, -50.5), "yaw": 180.0})
	await _wait_physics(5)
	eb.passive = true
	p.spawn_at({"pos": Vector3(-44.5, 0.0, -64.5), "yaw": 0.0})
	await _wait_physics(3)
	var los_blocked: bool = not gm.ray_clear(eb.motion.o, p.motion.o, 0.0)
	var bot_fired := false
	for i in 12:
		eb._yaw = 180.0
		eb._pitch = 0.0
		await _wait_physics(10)
		if eb.mag_count < 20:
			bot_fired = true
	_check("dev_bot_cannot_see_through_pillar", los_blocked and eb._target_actor == null and not eb._see_target and not bot_fired and p.health == 100, "blocked=%s target=%s see=%s fired=%s hp=%d" % [str(los_blocked), str(eb._target_actor), str(eb._see_target), str(bot_fired), p.health])

	eb.spawn({"pos": Vector3(-44.5, 0.0, -50.5), "yaw": 90.0})
	p.spawn_at({"pos": Vector3(-52.5, 0.0, -50.5), "yaw": 270.0})
	await _wait_physics(5)
	eb.passive = true
	var seen := false
	for i in 15:
		eb._yaw = 90.0
		eb._pitch = 0.0
		await _wait_physics(10)
		if eb._target_actor == p and eb._see_target:
			seen = true
			break
	_check("dev_bot_sees_player_in_open", seen, "target=%s see=%s d=%.1f" % [str(eb._target_actor), str(eb._see_target), eb.motion.o.distance_to(p.motion.o)])

	# ---- H. Bot navigation: hunts around a solid pillar -------------------------
	p.team = 1  # same team as the bot so it is not an enemy during the walk
	eb.spawn({"pos": Vector3(-44.5, 0.0, -50.5), "yaw": 180.0})
	await _wait_physics(3)
	eb.passive = true
	eb.motion.maxspeed = 22.0
	eb._target_actor = null
	eb._see_target = false
	eb._hunting = true
	eb._hunt_actor = null
	eb._hunt_ac = Vector3(44.5, 64.5, 0.0)
	eb._hunt_started_ms = float(_gs.sim_ms)
	eb._hunt_reached_ms = 0.0
	eb._hunt_look_until_ms = 0.0
	eb._hunt_no_path_ms = 0.0
	eb._last_seen_ms = float(_gs.sim_ms)
	eb.path.clear()
	eb.path_index = 0
	eb.goal_cell = Vector2i(-1, -1)
	eb.repath_ms = 0.0
	var straight_blocked: bool = not gm.ray_clear(Vector3(44.5, 50.5, 4.5), Vector3(44.5, 64.5, 4.5), 0.0)
	var reached := false
	var hit_solid := false
	var nav_ms := 0.0
	for i in 1200:
		await _wait_physics(1)
		var ex: float = eb.motion.o.x
		var ey: float = eb.motion.o.y
		if gm.is_solid(floori(ex - 1.1), floori(ey)) or gm.is_solid(floori(ex + 1.1), floori(ey)) or gm.is_solid(floori(ex), floori(ey - 1.1)) or gm.is_solid(floori(ex), floori(ey + 1.1)):
			hit_solid = true
		if eb._hunt_reached_ms > 0.0:
			reached = true
			nav_ms = float(_gs.sim_ms) - eb._hunt_started_ms
			break
	var nav_end := Vector2(eb.motion.o.x, eb.motion.o.y)
	p.team = 0
	_check("dev_bot_navigates_around_pillar", straight_blocked and reached and not hit_solid, "blocked=%s reached=%s hit_solid=%s end=%s ms=%.0f" % [str(straight_blocked), str(reached), str(hit_solid), str(nav_end), nav_ms])

	# ---- H2. Bot hunting a target on the raised platform (floor +2) -------------
	# A* treats a +2 step as a costly jump edge. The bot runs to the platform edge,
	# jumps up (jump apex 2.94 cubes) and reaches the target on top without ever
	# overlapping a solid cell.
	eb.spawn({"pos": Vector3(-44.5, 0.0, -64.5), "yaw": 90.0})
	p.spawn_at({"pos": Vector3(-24.5, 0.0, -32.5), "yaw": 0.0})
	await _wait_physics(3)
	eb.passive = true
	eb.motion.maxspeed = 22.0
	eb._target_actor = null
	eb._see_target = false
	eb._hunting = true
	eb._hunt_actor = null
	eb._hunt_ac = Vector3(60.5, 64.5, 6.5)
	eb._hunt_started_ms = float(_gs.sim_ms)
	eb._hunt_reached_ms = 0.0
	eb._hunt_look_until_ms = 0.0
	eb._hunt_no_path_ms = 0.0
	eb._last_seen_ms = float(_gs.sim_ms)
	eb.path.clear()
	eb.path_index = 0
	eb.goal_cell = Vector2i(-1, -1)
	eb.repath_ms = 0.0
	var plat_hit := false
	var plat_reached := false
	var plat_max_feet := 0.0
	var plat_end := Vector2.ZERO
	var plat_ms := 0.0
	var jumps_h2: int = eb.jumps_made
	for i in 1600:
		await _wait_physics(1)
		var px: float = eb.motion.o.x
		var py: float = eb.motion.o.y
		plat_max_feet = maxf(plat_max_feet, eb.motion.o.z - eb.motion.eyeheight)
		for ptx in range(floori(px - 1.1), floori(px + 1.1) + 1):
			for pty in range(floori(py - 1.1), floori(py + 1.1) + 1):
				if gm.is_solid(ptx, pty):
					plat_hit = true
		if eb._hunt_reached_ms > 0.0:
			plat_reached = true
			plat_end = Vector2(px, py)
			plat_ms = float(_gs.sim_ms) - eb._hunt_started_ms
			break
	for i in 90:
		await _wait_physics(1)
	var plat_feet: float = eb.motion.o.z - eb.motion.eyeheight
	var plat_cell_floor: float = gm.floor_at_pos(eb.position)
	_check("dev_bot_jumps_onto_platform", plat_reached and not plat_hit and plat_max_feet >= 1.9 and plat_feet > 1.95 and plat_feet < 2.05 and is_equal_approx(plat_cell_floor, 2.0) and eb.motion.onfloor and eb.jumps_made > jumps_h2, "reached=%s hit_solid=%s max_feet=%.2f feet=%.2f floor=%.1f onfloor=%s end=%s jumps=%d ms=%.0f" % [str(plat_reached), str(plat_hit), plat_max_feet, plat_feet, plat_cell_floor, str(eb.motion.onfloor), str(plat_end), eb.jumps_made - jumps_h2, plat_ms])
	eb.motion.maxspeed = 0.0
	eb.passive = true
	eb._hunting = false
	eb._hunt_ac = Vector3.ZERO
	eb._hunt_reached_ms = 0.0
	eb._hunt_look_until_ms = 0.0
	eb.path.clear()
	eb.path_index = 0
	eb.goal_cell = Vector2i(-1, -1)
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 90.0})
	p.team = 0
	await _wait_physics(2)

	# ---- H3. Bot reacts to a shot from behind (pain reaction) -------------------
	# The bot looks east and an enemy 14 cubes behind it is outside its FOV (160 deg)
	# and outside the 10-cube always-detect radius: it does not see the shooter. One
	# hit in the back makes it turn on the visible attacker at once.
	eb.spawn({"pos": Vector3(-32.5, 0.0, -64.5), "yaw": 90.0})
	p.spawn_at({"pos": Vector3(-18.5, 0.0, -64.5), "yaw": 90.0})
	await _wait_physics(3)
	eb.passive = false
	eb.motion.maxspeed = 0.0
	eb.mag_count = 20
	eb.reserve_count = 40
	eb.health = 100
	eb._target_actor = null
	eb._see_target = false
	eb._hunting = true
	eb._hunt_actor = null
	eb._hunt_ac = Vector3(42.5, 64.5, 0.0)
	eb._hunt_started_ms = float(_gs.sim_ms)
	eb._hunt_reached_ms = 0.0
	eb._hunt_look_until_ms = 0.0
	eb._hunt_no_path_ms = 0.0
	eb._last_seen_ms = float(_gs.sim_ms)
	eb.path.clear()
	eb.path_index = 0
	eb.goal_cell = Vector2i(-1, -1)
	eb.repath_ms = 0.0
	for i in 8:
		eb._yaw = 90.0
		eb._pitch = 0.0
		await _wait_physics(1)
	var h3_yaw_err: float = wrapf(eb._yaw - 90.0, -180.0, 180.0)
	var h3_unseen: bool = eb._target_actor == null and not eb._see_target
	_aim_ac(p, eb.motion.o + Vector3(0.0, 0.0, -1.5))
	p._gunwait = 0.0
	p._attacking = true
	p._try_attack()
	p._attacking = false
	await _wait_physics(2)
	_check("dev_bot_reacts_to_shot_from_behind", h3_unseen and absf(h3_yaw_err) < 6.0 and eb._target_actor == p and eb._see_target and eb.health == 78, "unseen=%s yaw_err=%.1f d=%.1f target=%s see=%s hp=%d" % [str(h3_unseen), h3_yaw_err, eb.motion.o.distance_to(p.motion.o), str(eb._target_actor), str(eb._see_target), eb.health])
	eb.passive = true
	eb.motion.maxspeed = 0.0
	eb._target_actor = null
	eb._see_target = false
	eb._hunting = false
	eb._hunt_ac = Vector3.ZERO
	eb._hunt_reached_ms = 0.0
	eb._hunt_look_until_ms = 0.0
	eb._burst_left = 0
	eb._burst_pause_ms = 0.0
	eb._fire_ms = 0.0
	eb.path.clear()
	eb.path_index = 0
	eb.goal_cell = Vector2i(-1, -1)
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 90.0})
	await _wait_physics(2)

	# ---- H4. Bot hears a nearby enemy gunshot and walks toward the sound --------
	# The shooter is 14 cubes behind the bot and outside its FOV, so only the sound
	# tells the bot where to look. One shot to the north (not at the bot) makes the
	# wandering bot head west toward the sound.
	eb.spawn({"pos": Vector3(-32.5, 0.0, -64.5), "yaw": 90.0})
	p.spawn_at({"pos": Vector3(-18.5, 0.0, -64.5), "yaw": 0.0})
	await _wait_physics(3)
	eb.passive = false
	eb.motion.maxspeed = 22.0
	eb.health = 100
	eb.mag_count = 20
	eb.reserve_count = 40
	eb._target_actor = null
	eb._see_target = false
	eb._hunting = false
	eb._hunt_ac = Vector3.ZERO
	eb._investigate_until_ms = -1.0
	eb.path.clear()
	eb.path_index = 0
	eb.goal_cell = Bot.WANDER_GOAL
	eb.strafe_ms = 0.0
	for i in 6:
		eb._yaw = 90.0
		eb._pitch = 0.0
		await _wait_physics(1)
	var h4_seen_before: bool = eb._target_actor != null or eb._see_target
	var h4_x0: float = eb.motion.o.x
	_aim_ac(p, Vector3(18.5, 30.0, 4.0))
	p._gunwait = 0.0
	p._attacking = true
	p._try_attack()
	p._attacking = false
	await _wait_physics(2)
	var h4_heard: bool = eb._investigate_until_ms > float(_gs.sim_ms) and Vector2(eb._investigate_ac.x - 18.5, eb._investigate_ac.y - 64.5).length() < 0.01
	for i in 70:
		await _wait_physics(1)
	var h4_goal_x: int = eb.path[eb.path.size() - 1].x if eb.path.size() > 0 else -1
	var h4_dx: float = eb.motion.o.x - h4_x0
	_check("dev_bot_hears_gunshot_and_investigates", (not h4_seen_before) and h4_heard and h4_dx < -1.5 and h4_goal_x >= 0 and h4_goal_x <= 22, "seen_before=%s heard=%s dx=%.2f goal_x=%d heard_at=%s" % [str(h4_seen_before), str(h4_heard), h4_dx, h4_goal_x, str(eb._investigate_ac)])
	eb.passive = true
	eb.motion.maxspeed = 0.0
	eb._investigate_until_ms = -1.0
	eb._target_actor = null
	eb._see_target = false
	eb._burst_left = 0
	eb._burst_pause_ms = 0.0
	eb._fire_ms = 0.0
	eb.path.clear()
	eb.path_index = 0
	eb.goal_cell = Bot.WANDER_GOAL
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 90.0})
	await _wait_physics(2)

	# ---- H5. Bot picks up a health item when hurt -------------------------------
	var hpk: Pickup = null
	for pk in _gs.pickups:
		if int(pk.type) == ACMap.ENT_HEALTH and pk.active:
			hpk = pk
			break
	if hpk != null:
		eb.spawn({"pos": Vector3(-(float(hpk.x) + 1.5), 0.0, -(float(hpk.y) + 0.5)), "yaw": 0.0})
		await _wait_physics(2)
		eb.passive = false
		eb.motion.maxspeed = 0.0
		eb.health = 40
		eb.reserve_count = 40
		await _wait_physics(4)
		_check("dev_bot_picks_up_health_item", (not hpk.active) and eb.health == 73 and eb.pickups_taken > 0, "active=%s hp=%d picks=%d at=%s" % [str(hpk.active), eb.health, eb.pickups_taken, str(Vector2(eb.motion.o.x, eb.motion.o.y))])
	else:
		_check("dev_bot_picks_up_health_item", false, "no active health pickup found")
	eb.passive = true
	eb.motion.maxspeed = 0.0
	eb._target_actor = null
	eb._see_target = false
	eb.path.clear()
	eb.path_index = 0
	eb.goal_cell = Bot.WANDER_GOAL
	await _wait_physics(2)

	# ---- I. Player firing, kill scoring, reload ---------------------------------
	eb.spawn({"pos": Vector3(-46.0, 0.0, -64.0), "yaw": 180.0})
	await _wait_physics(5)
	eb.passive = true
	eb.motion.maxspeed = 0.0
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 90.0})
	await _wait_physics(5)
	var lane_clear: bool = gm.ray_clear(Vector3(30.0, 64.0, 4.5), Vector3(46.0, 64.0, 4.5), 0.0)
	var score_before: int = int(_gs.player_score)
	var mag_before: int = int(p.mag[WeaponDB.ASSAULT])
	var shots_used := 0
	# Shot spread uses the global RNG; fix the seed so the kill takes the same shots each run.
	seed(1)
	for i in 8:
		if not eb.alive:
			break
		_aim_ac(p, eb.motion.o + Vector3(0.0, 0.0, 0.2))
		p._gunwait = 0.0
		p._attacking = true
		p._try_attack()
		p._attacking = false
		shots_used += 1
		await _wait_physics(1)
	var tf_kill: Array = _gs.team_frags()
	# 5 hits of 22 damage kill (110 >= 100); spread can make 1-3 shots miss the head centre.
	_check("dev_player_gun_kills_bot", lane_clear and p.current_gun == WeaponDB.ASSAULT and mag_before == 20 and not eb.alive and int(eb.health) == 0 and shots_used >= 5 and shots_used <= 8, "clear=%s shots=%d hp=%d alive=%s" % [str(lane_clear), shots_used, int(eb.health), str(eb.alive)])
	_check("dev_player_gun_uses_magazine", int(p.mag[WeaponDB.ASSAULT]) == mag_before - shots_used, "mag=%d" % int(p.mag[WeaponDB.ASSAULT]))
	_check("dev_kill_scores_frag_for_cla", int(_gs.player_score) == score_before + 1 and int(tf_kill[0]) == int(_gs.player_score), "score=%d->%d team0=%d" % [score_before, int(_gs.player_score), int(tf_kill[0])])

	var mag_now: int = int(p.mag[WeaponDB.ASSAULT])
	var res_now: int = int(p.reserve[WeaponDB.ASSAULT])
	var reload_started: bool = p._start_reload(false)
	var mag_after_start: int = int(p.mag[WeaponDB.ASSAULT])
	var res_after_start: int = int(p.reserve[WeaponDB.ASSAULT])
	_check("dev_player_reload_refills_from_reserve", reload_started and p._reloading and mag_after_start == 20 and res_after_start == res_now - (20 - mag_now), "was=%d/%d now=%d/%d" % [mag_now, res_now, mag_after_start, res_after_start])
	await _wait_physics(420)
	_check("dev_player_reload_completes", not p._reloading and int(p.mag[WeaponDB.ASSAULT]) == 20, "reloading=%s mag=%d" % [str(p._reloading), int(p.mag[WeaponDB.ASSAULT])])

	# ---- J. Armour, death by enemy, automatic respawn, team scores --------------
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 90.0})
	await _wait_physics(5)
	p.armour = 100
	p.take_damage(30, WeaponDB.ASSAULT, "", Vector3.ZERO, false)
	_check("dev_armour_absorbs_part_of_damage", p.alive and p.health == 82 and p.armour == 88, "hp=%d armour=%d" % [p.health, p.armour])

	var tf_before: Array = _gs.team_frags()
	var bot_score_before: int = int(_gs.bot_score)
	var deaths_before: int = int(_gs.player_deaths)
	p.take_damage(1000, WeaponDB.ASSAULT, eb.bot_name, Vector3.ZERO, false)
	var tf_died: Array = _gs.team_frags()
	_check("dev_player_dies_from_enemy_fire", not p.alive and p.health == 0 and int(_gs.player_deaths) == deaths_before + 1 and str(_gs.last_killer) == eb.bot_name, "alive=%s hp=%d deaths=%d killer=%s" % [str(p.alive), p.health, int(_gs.player_deaths), str(_gs.last_killer)])
	_check("dev_enemy_kill_scores_rvsf_frag", int(tf_died[1]) == int(tf_before[1]) + 1 and int(_gs.bot_score) == bot_score_before + 1, "team1=%d->%d bot_score=%d->%d" % [int(tf_before[1]), int(tf_died[1]), bot_score_before, int(_gs.bot_score)])
	var t_death: float = float(_gs.sim_ms)
	_check("dev_respawn_timer_3s", absf(float(_gs.player_respawn_timer) - 3.0) < 0.01, "timer=%.2f" % float(_gs.player_respawn_timer))
	while float(_gs.sim_ms) - t_death < 2700.0:
		await _wait_physics(1)
	_check("dev_still_dead_at_2_7s", not p.alive, "alive=%s t=%.0f" % [str(p.alive), float(_gs.sim_ms) - t_death])
	while float(_gs.sim_ms) - t_death < 3400.0 and not p.alive:
		await _wait_physics(1)
	await _wait_physics(5)
	_check("dev_auto_respawn_cla_spawn_3s", p.alive and p.health == 100 and p.armour == 0 and int(p.team) == 0 and absf(p.motion.o.x - 24.0) < 0.05 and SPAWN_YS.has(int(floori(p.motion.o.y))) and p.motion.onfloor, "alive=%s hp=%d team=%d ac=(%.1f,%.1f) t=%.0f" % [str(p.alive), p.health, int(p.team), p.motion.o.x, p.motion.o.y, float(_gs.sim_ms) - t_death])
	var tf_end: Array = _gs.team_frags()
	_check("dev_team_scores_both_teams", int(tf_end[0]) == int(_gs.player_score) and int(tf_end[0]) >= 1 and int(tf_end[1]) >= 1, "cla=%d rvsf=%d player_score=%d" % [int(tf_end[0]), int(tf_end[1]), int(_gs.player_score)])
	_check("dev_hud_and_camera_present", _gs.hud != null and p.cam != null and p.motion.onfloor)

	# ---- K. AC bot skill table (bot_skill.cfg) and menu difficulty mapping ------
	var sd: Array = Bot.SKILL_DATA
	var exp_names: Array = ["best", "good", "medium", "worse", "bad"]
	var exp_fov: Array = [200.0, 160.0, 140.0, 120.0, 110.0]
	var exp_detect: Array = [12.0, 10.0, 8.0, 6.0, 4.0]
	var exp_ax: Array = [[330.0, 355.0], [250.0, 265.0], [190.0, 225.0], [155.0, 170.0], [60.0, 90.0]]
	var exp_ay: Array = [[350.0, 375.0], [260.0, 280.0], [210.0, 240.0], [175.0, 195.0], [80.0, 110.0]]
	var exp_xo: Array = [[15.0, 20.0], [20.0, 25.0], [25.0, 30.0], [30.0, 35.0], [35.0, 40.0]]
	var exp_yo: Array = [[10.0, 15.0], [15.0, 20.0], [20.0, 25.0], [25.0, 30.0], [30.0, 35.0]]
	var exp_att: Array = [[100.0, 400.0], [300.0, 600.0], [500.0, 1100.0], [1200.0, 1600.0], [1500.0, 2000.0]]
	var exp_srch: Array = [[90.0, 120.0], [120.0, 170.0], [180.0, 220.0], [250.0, 300.0], [300.0, 360.0]]
	var exp_pred: Array = [true, true, false, false, false]
	var exp_circ: Array = [true, true, true, false, false]
	var exp_items: Array = [true, true, false, false, false]
	var exp_hear: Array = [75, 60, 40, 30, 15]
	var exp_nx: Array = [0.0, 3.0, 8.0, 15.0, 20.0]
	var exp_nz: Array = [0.0, 6.0, 12.0, 25.0, 35.0]
	var skill_ok: bool = sd.size() == 5 and Bot.SKILL_NAMES == exp_names
	var skill_detail: String = "skills=%d" % sd.size()
	for i in 5:
		var s: Dictionary = sd[i]
		var row_ok: bool = str(s["name"]) == exp_names[i] \
			and is_equal_approx(float(s["fov"]), exp_fov[i]) \
			and is_equal_approx(float(s["always_detect"]), exp_detect[i]) \
			and is_equal_approx(float(s["min_x_aim_speed"]), exp_ax[i][0]) and is_equal_approx(float(s["max_x_aim_speed"]), exp_ax[i][1]) \
			and is_equal_approx(float(s["min_y_aim_speed"]), exp_ay[i][0]) and is_equal_approx(float(s["max_y_aim_speed"]), exp_ay[i][1]) \
			and is_equal_approx(float(s["min_x_aim_offset"]), exp_xo[i][0]) and is_equal_approx(float(s["max_x_aim_offset"]), exp_xo[i][1]) \
			and is_equal_approx(float(s["min_y_aim_offset"]), exp_yo[i][0]) and is_equal_approx(float(s["max_y_aim_offset"]), exp_yo[i][1]) \
			and is_equal_approx(float(s["min_attack_ms"]), exp_att[i][0]) and is_equal_approx(float(s["max_attack_ms"]), exp_att[i][1]) \
			and is_equal_approx(float(s["min_search_ms"]), exp_srch[i][0]) and is_equal_approx(float(s["max_search_ms"]), exp_srch[i][1]) \
			and bool(s["predict"]) == exp_pred[i] and bool(s["circle_strafe"]) == exp_circ[i] and bool(s["search_items_in_combat"]) == exp_items[i] \
			and int(s["hear_volume"]) == exp_hear[i] \
			and is_equal_approx(float(s["noise_x"]), exp_nx[i]) and is_equal_approx(float(s["noise_y"]), exp_nx[i]) and is_equal_approx(float(s["noise_z"]), exp_nz[i])
		if not row_ok:
			skill_ok = false
			skill_detail += " bad_row=%d" % i
	_check("dev_bot_skill_table_matches_bot_skill_cfg", skill_ok, skill_detail)

	Settings.difficulty = 0
	var map_easy: int = Settings.bot_skill_index()
	Settings.difficulty = 1
	var map_normal: int = Settings.bot_skill_index()
	Settings.difficulty = 2
	var map_hard: int = Settings.bot_skill_index()
	_check("dev_difficulty_maps_to_ac_skill", map_easy == 3 and map_normal == 1 and map_hard == 0, "easy=%d normal=%d hard=%d" % [map_easy, map_normal, map_hard])

	Settings.difficulty = 2
	var tb_hard := Bot.new()
	tb_hard.setup(_gs, gm, "SkillHard", 1)
	var tb_hard_nr: int = tb_hard._skill_nr
	var tb_hard_fov: float = float(tb_hard._skill["fov"])
	tb_hard.free()
	Settings.difficulty = 0
	var tb_easy := Bot.new()
	tb_easy.setup(_gs, gm, "SkillEasy", 1)
	var tb_easy_nr: int = tb_easy._skill_nr
	var tb_easy_fov: float = float(tb_easy._skill["fov"])
	tb_easy.free()
	Settings.difficulty = 1
	_check("dev_bot_setup_uses_difficulty_skill", tb_hard_nr == 0 and is_equal_approx(tb_hard_fov, 200.0) and tb_easy_nr == 3 and is_equal_approx(tb_easy_fov, 120.0), "hard_nr=%d fov=%.0f easy_nr=%d fov=%.0f" % [tb_hard_nr, tb_hard_fov, tb_easy_nr, tb_easy_fov])

	# FOV / always-detect from the skill table: target 11 cubes north of a bot facing east
	# (90 degrees off view). Normal (Good): FOV 160 (half 80) and detect 10 -> unseen.
	# Best: FOV 200 (half 100) and detect 12 -> seen. Bad: FOV 110, detect 4 -> unseen.
	eb.passive = true
	eb.set_skill(1)
	eb.spawn({"pos": Vector3(-44.5, 0.0, -50.5), "yaw": 90.0})
	p.spawn_at({"pos": Vector3(-44.5, 0.0, -39.5), "yaw": 0.0})
	await _wait_physics(3)
	var sk_clear: bool = gm.ray_clear(eb.motion.o, p.motion.o, 0.0)
	eb.set_skill(1)
	var sk_fov_norm: bool = eb._in_fov(p.motion)
	var sk_det_norm: bool = eb._detect_enemy(p, p.motion)
	eb.set_skill(0)
	var sk_fov_best: bool = eb._in_fov(p.motion)
	var sk_det_best: bool = eb._detect_enemy(p, p.motion)
	eb.set_skill(4)
	var sk_det_bad: bool = eb._detect_enemy(p, p.motion)
	_check("dev_bot_skill_changes_fov_and_always_detect", sk_clear and (not sk_fov_norm) and sk_fov_best and (not sk_det_norm) and sk_det_best and (not sk_det_bad), "clear=%s norm_fov=%s norm_det=%s best_fov=%s best_det=%s bad_det=%s dist=%.1f" % [str(sk_clear), str(sk_fov_norm), str(sk_det_norm), str(sk_fov_best), str(sk_det_best), str(sk_det_bad), eb.motion.o.distance_to(p.motion.o)])

	# Aim turn speed per skill: 90 degree yaw error in 50 ms. Best (330-375 deg/s)
	# turns more than 20 degrees; Bad (80-110 deg/s) less than 12 degrees.
	eb.set_skill(0)
	eb._yaw = 0.0
	eb._pitch = 0.0
	eb._aim_to_ideal(90.0, 0.0, 50.0)
	var sk_best_step: float = absf(wrapf(eb._yaw, -180.0, 180.0))
	eb.set_skill(4)
	eb._yaw = 0.0
	eb._pitch = 0.0
	eb._aim_to_ideal(90.0, 0.0, 50.0)
	var sk_bad_step: float = absf(wrapf(eb._yaw, -180.0, 180.0))
	eb.set_skill(1)
	_check("dev_bot_skill_changes_aim_speed", sk_best_step > 20.0 and sk_bad_step > 0.0 and sk_bad_step < 12.0 and sk_best_step > sk_bad_step * 2.5, "best_step=%.2f bad_step=%.2f" % [sk_best_step, sk_bad_step])

	# ---- L. Human-like bot behaviour (docs/BOT_HUMAN_REPORT.md) -----------------
	# (1) Aim error: starts large on acquire, converges to the skill floor, and jumps
	# up when the target reverses its strafe.
	eb.set_skill(1)  # Good
	eb.passive = true
	eb.spawn({"pos": Vector3(-44.5, 0.0, -50.5), "yaw": 90.0})
	p.team = 0
	p.spawn_at({"pos": Vector3(-52.5, 0.0, -50.5), "yaw": 270.0})
	await _wait_physics(3)
	p.motion.vel = Vector3.ZERO
	eb.motion.vel = Vector3.ZERO
	var hum_floor: float = float(eb._skill["aim_floor_deg"])
	eb._reset_aim_error()
	var hum_init_amp: float = eb._err_yaw_amp
	var hum_t: float = float(_gs.sim_ms)
	for i in 600:
		hum_t += 5.0
		eb._update_aim_error(hum_t, 5.0, p.motion)
	var hum_settled: float = absf(eb._err_yaw_amp - hum_floor)
	_check("dev_bot_aim_error_converges", hum_init_amp > hum_floor * 2.0 and hum_settled < hum_floor * 0.25 and eb._err_yaw_amp >= hum_floor - 0.001, "init=%.2f settled=%.2f floor=%.2f" % [hum_init_amp, eb._err_yaw_amp, hum_floor])
	eb._reset_aim_error()
	eb._err_yaw_amp = hum_floor
	eb._last_target_lat = 0.0
	p.motion.vel = Vector3(0.0, 6.0, 0.0)
	eb._update_aim_error(hum_t + 5.0, 5.0, p.motion)
	eb._err_yaw_amp = hum_floor
	p.motion.vel = Vector3(0.0, -6.0, 0.0)
	eb._update_aim_error(hum_t + 10.0, 5.0, p.motion)
	var hum_jump: float = eb._err_yaw_amp
	p.motion.vel = Vector3.ZERO
	_check("dev_bot_aim_error_jumps_on_strafe_reverse", hum_jump > hum_floor + 0.2, "floor=%.2f after_reverse=%.2f" % [hum_floor, hum_jump])

	# (2) Tracking lag: with Good skill (140 ms) the aim point is where the target was
	# 140 ms ago (x = 6.0 between samples x=0 at now-200 and x=10 at now-100).
	eb.set_skill(1)
	var hum_now: float = float(_gs.sim_ms)
	eb._track_hist.clear()
	eb._track_hist.append({"ms": hum_now - 200.0, "pos": Vector3(0.0, 0.0, 4.5)})
	eb._track_hist.append({"ms": hum_now - 100.0, "pos": Vector3(10.0, 0.0, 4.5)})
	eb._track_hist.append({"ms": hum_now, "pos": Vector3(20.0, 0.0, 4.5)})
	var hum_lag_pos: Vector3 = eb._get_enemy_pos(p.motion)
	_check("dev_bot_tracks_lagged_position", absf(hum_lag_pos.x - 6.0) < 0.4, "lag_x=%.2f want=6.0 lag_ms=%.0f" % [hum_lag_pos.x, float(eb._skill["track_lag_ms"])])
	eb._track_hist.clear()

	# (3) Burst fire: 120 ms between shots inside a burst, then a pause (>= 150 ms).
	eb.set_skill(1)
	eb.team = 1
	p.team = 0
	eb.spawn({"pos": Vector3(-44.5, 0.0, -50.5), "yaw": 90.0})
	p.spawn_at({"pos": Vector3(-52.5, 0.0, -50.5), "yaw": 270.0})
	await _wait_physics(3)
	eb.passive = false
	eb.motion.maxspeed = 0.0
	eb.mag_count = 20
	eb.reserve_count = 40
	eb.reloading = false
	eb.health = 100
	eb._target_actor = p
	eb._see_target = true
	eb._shoot_ready_ms = 0.0
	eb._burst_left = 0
	eb._burst_pause_ms = 0.0
	eb._fire_ms = 0.0
	eb._strafe_check_ms = 0.0
	var burst_shot_ticks: Array = []
	var prev_mag: int = eb.mag_count
	for i in 600:
		p.health = 100
		p.armour = 0
		await _wait_physics(1)
		if eb.mag_count < prev_mag:
			burst_shot_ticks.append(i)
			prev_mag = eb.mag_count
		if eb.mag_count <= 0:
			break
	eb.passive = true
	var burst_count: int = burst_shot_ticks.size()
	var burst_min_gap: int = 99999
	var burst_max_gap: int = 0
	for j in range(1, burst_count):
		var gap: int = int(burst_shot_ticks[j]) - int(burst_shot_ticks[j - 1])
		burst_min_gap = mini(burst_min_gap, gap)
		burst_max_gap = maxi(burst_max_gap, gap)
	_check("dev_bot_fires_in_bursts_with_pauses", burst_count >= 4 and burst_min_gap >= 22 and burst_min_gap <= 26 and burst_max_gap >= 30, "shots=%d min_gap=%d max_gap=%d ticks=%s" % [burst_count, burst_min_gap, burst_max_gap, str(burst_shot_ticks)])

	# (4) Strafe runs: direction changes over seconds and there are short pauses.
	eb.passive = true
	eb.spawn({"pos": Vector3(-44.5, 0.0, -50.5), "yaw": 90.0})
	await _wait_physics(2)
	seed(4242)
	eb._strafe_active = true
	eb._strafe_check_ms = 0.0
	eb._yaw = 90.0
	var st_flips: int = 0
	var st_pauses: int = 0
	var st_last: float = 1.0
	for i in 900:
		eb._strafe_check_ms -= 5.0
		var sdv: float = eb._combat_strafe_target()
		if is_zero_approx(sdv):
			st_pauses += 1
		else:
			if not is_zero_approx(st_last) and signf(sdv) != signf(st_last):
				st_flips += 1
			st_last = sdv
	_check("dev_bot_strafe_runs_pause_and_change", st_flips >= 2 and st_pauses >= 10, "flips=%d pause_ticks=%d" % [st_flips, st_pauses])
	eb.set_skill(1)
	eb._target_actor = null
	eb._see_target = false

	# ---- M. Aim feel (added): viewmodel look lag and strafe camera roll ---------------
	# The gun trails a fast turn and settles back to rest without changing the aim.
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(5)
	p.motion.vel = Vector3.ZERO
	p._vel = Vector2.ZERO
	p._pitch = 0.0
	p._pitchvel = 0.0
	p._update_viewmodel(0.0)
	var vm_rest_pos: Vector3 = p._slots[0].transform.origin
	var vm_rest_x: Vector3 = p._slots[0].transform.basis.x.normalized()
	var vm_max_shift := 0.0
	var vm_max_twist := 0.0
	for i in 6:
		p._yaw += 3.0
		p._update_viewmodel(0.016)
		vm_max_shift = maxf(vm_max_shift, (p._slots[0].transform.origin - vm_rest_pos).length())
		vm_max_twist = maxf(vm_max_twist, (p._slots[0].transform.basis.x.normalized() - vm_rest_x).length())
	var vm_look_yaw: float = p._vm_look_yaw
	p._update_viewmodel(0.016)
	var vm_look_after1: float = p._vm_look_yaw
	for i in 80:
		p._update_viewmodel(0.016)
	var vm_end_shift: float = (p._slots[0].transform.origin - vm_rest_pos).length()
	var vm_end_twist: float = (p._slots[0].transform.basis.x.normalized() - vm_rest_x).length()
	_check("dev_aim_viewmodel_look_lag_eases", vm_look_yaw > 100.0 and vm_max_shift > 0.004 and vm_max_twist > 0.01 and vm_look_after1 > vm_look_yaw * 0.6 and vm_end_shift < 0.0015 and vm_end_twist < 0.002, "look_yaw=%.1f shift=%.4f twist=%.4f after1=%.1f end_shift=%.5f end_twist=%.5f" % [vm_look_yaw, vm_max_shift, vm_max_twist, vm_look_after1, vm_end_shift, vm_end_twist])

	# Strafing right tilts the view a little (clockwise, negative Z); level again at rest.
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(5)
	p.motion.vel = Vector3.ZERO
	p._vel = Vector2.ZERO
	p._cam_roll = 0.0
	p._update_cam_roll(0.016)
	var roll_rest: float = p._cam_roll
	p._vel = Vector2(1.0, 0.0)
	for i in 30:
		p._update_cam_roll(0.016)
	var roll_strafe: float = p._cam_roll
	p._apply_view(1.0)
	var roll_head: float = p.head.rotation.z
	var roll_cam_fwd: Vector3 = -p.cam.global_basis.z
	var roll_aim_g: Vector3 = Vector3(-p.aim_dir_ac().x, p.aim_dir_ac().z, -p.aim_dir_ac().y)
	p._vel = Vector2.ZERO
	for i in 60:
		p._update_cam_roll(0.016)
	var roll_back: float = p._cam_roll
	p._apply_view(1.0)
	_check("dev_aim_strafe_camera_roll_eases", absf(roll_rest) < 0.0001 and roll_strafe < -0.9 and roll_strafe > -1.2 and absf(roll_head - deg_to_rad(roll_strafe)) < 0.0001 and roll_cam_fwd.dot(roll_aim_g) > 0.999 and absf(roll_back) < 0.02 and absf(p.head.rotation.z) < 0.001, "rest=%.4f strafe=%.3f head_z=%.4f back=%.4f dot=%.5f" % [roll_rest, roll_strafe, roll_head, roll_back, roll_cam_fwd.dot(roll_aim_g)])

	# ---- N. Combat feel (added): camera kick, hit flinch, landing dip ---------------
	# These move the camera for a moment but never change the aim ray (_yaw/_pitch).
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
	var cf_aim0: Vector3 = p.aim_dir_ac()
	var cf_base_x: float = deg_to_rad(p._pitch)
	var cf_base_y: float = PI - deg_to_rad(p._yaw)
	var cf_base_z: float = deg_to_rad(p._cam_roll)
	p._add_cam_kick(0.6, 0.2, -0.3)
	p._apply_view(1.0)
	var cf_view_ok: bool = absf(p.head.rotation.x - (cf_base_x + deg_to_rad(0.6))) < 0.0001 and absf(wrapf(p.head.rotation.y - (cf_base_y - deg_to_rad(0.2)), -PI, PI)) < 0.0001 and absf(p.head.rotation.z - (cf_base_z + deg_to_rad(-0.3))) < 0.0001
	var cf_aim_d: float = p.aim_dir_ac().distance_to(cf_aim0)
	p._update_view_feel(0.016)
	var cf_after1: float = p._cam_kick_pitch
	for i in 80:
		p._update_view_feel(0.016)
	p._apply_view(1.0)
	var cf_back_ok: bool = p._cam_kick_pitch == 0.0 and p._cam_kick_yaw == 0.0 and p._cam_kick_roll == 0.0 and absf(p.head.rotation.x - cf_base_x) < 0.0005 and absf(wrapf(p.head.rotation.y - cf_base_y, -PI, PI)) < 0.0005 and absf(p.head.rotation.z - cf_base_z) < 0.0005
	_check("dev_aim_camera_kick_moves_view_not_aim", cf_view_ok and cf_aim_d < 0.0001 and cf_after1 > 0.3 and cf_after1 < 0.55 and cf_back_ok, "view=%s aim_d=%.5f after1=%.3f back=%s" % [str(cf_view_ok), cf_aim_d, cf_after1, str(cf_back_ok)])
	# Firing the assault rifle adds the gun's kick; a hit flinches the camera; neither moves aim.
	p._fire_gun(WeaponDB.def(WeaponDB.ASSAULT))
	var cf_shot_pitch: float = p._cam_kick_pitch
	var cf_shot_yaw: float = p._cam_kick_yaw
	var cf_shot_roll: float = p._cam_kick_roll
	var cf_shot_aim_d: float = p.aim_dir_ac().distance_to(cf_aim0)
	_check("dev_aim_gunshot_adds_camera_kick", cf_shot_pitch > 0.5 and cf_shot_pitch <= 0.56 and absf(cf_shot_yaw) <= 0.10 and absf(cf_shot_roll) <= 0.225 and cf_shot_aim_d < 0.0001, "pitch=%.3f yaw=%.3f roll=%.3f aim_d=%.5f" % [cf_shot_pitch, cf_shot_yaw, cf_shot_roll, cf_shot_aim_d])
	p._cam_kick_pitch = 0.0
	p._cam_kick_yaw = 0.0
	p._cam_kick_roll = 0.0
	p.take_damage(20, WeaponDB.ASSAULT, "feel_test")
	var cf_flinch: float = p._cam_kick_pitch
	var cf_flinch_aim_d: float = p.aim_dir_ac().distance_to(cf_aim0)
	_check("dev_aim_hit_flinches_camera", cf_flinch > 0.4 and cf_flinch <= 1.0 and p.alive and cf_flinch_aim_d < 0.0001, "flinch=%.3f hp=%d aim_d=%.5f" % [cf_flinch, p.health, cf_flinch_aim_d])
	# Landing dip: air time sets the depth; the spring returns the camera to the eye height.
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(5)
	p.motion.vel = Vector3.ZERO
	p._update_view_feel(0.0)
	p._apply_view(1.0)
	var cf_land_base_y: float = p.head.position.y
	p._apply_landing(250.0)
	var cf_land_small_peak := 0.0
	for i in 12:
		p._update_view_feel(0.016)
		cf_land_small_peak = maxf(cf_land_small_peak, p._land_dip)
	for i in 120:
		p._update_view_feel(0.016)
	var cf_land_small_end: float = absf(p._land_dip)
	p._apply_landing(900.0)
	var cf_land_big_peak := 0.0
	var cf_land_drop := 0.0
	for i in 14:
		p._update_view_feel(0.016)
		cf_land_big_peak = maxf(cf_land_big_peak, p._land_dip)
		p._apply_view(1.0)
		cf_land_drop = maxf(cf_land_drop, cf_land_base_y - p.head.position.y)
	for i in 160:
		p._update_view_feel(0.016)
	p._apply_view(1.0)
	_check("dev_aim_landing_dip_springs_back", cf_land_small_peak > 0.08 and cf_land_small_peak < 0.2 and cf_land_small_end == 0.0 and cf_land_big_peak > 0.38 and cf_land_big_peak < 0.45 and cf_land_big_peak > cf_land_small_peak * 2.0 and absf(cf_land_drop - cf_land_big_peak) < 0.005 and p._land_dip == 0.0 and p._land_dip_vel == 0.0 and absf(p.head.position.y - cf_land_base_y) < 0.001, "small=%.3f big=%.3f drop=%.3f end=%.5f head_dy=%.5f" % [cf_land_small_peak, cf_land_big_peak, cf_land_drop, p._land_dip, p.head.position.y - cf_land_base_y])
	# A real 3-unit drop makes the simulation land the player and dip the camera.
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(5)
	p.motion.o.z += 3.0
	p.motion.vel = Vector3.ZERO
	var cf_fall_peak := 0.0
	for i in 120:
		await _wait_physics(1)
		cf_fall_peak = maxf(cf_fall_peak, p._land_dip)
	_check("dev_aim_real_landing_dips_camera", p.motion.onfloor and cf_fall_peak > 0.08 and cf_fall_peak <= 0.45, "onfloor=%s peak=%.3f dip=%.4f" % [str(p.motion.onfloor), cf_fall_peak, p._land_dip])

	# ---- O. Animation and leaderboard (added) --------------------------------------
	# Round end follows TEAM frags: a teammate's frag that lifts the player's team to the
	# frag limit ends the round with VICTORY, even while the other team is below the limit.
	var o_hud: Hud = _gs.hud as Hud
	var o_gs = _gs
	var o_save_fl: int = int(o_gs.frag_limit)
	var o_save_ps: int = int(o_gs.player_score)
	var o_save_pd: int = int(o_gs.player_deaths)
	var o_save_pt: int = int(o_gs.player.team)
	var o_save_bot_score: Array = []
	var o_save_bot_team: Array = []
	for b in o_gs.bots:
		o_save_bot_score.append(int((b as Bot).score))
		o_save_bot_team.append(int((b as Bot).team))
	o_gs.get_tree().paused = false
	o_gs.round_over = false
	o_hud._end_visible = false
	o_hud._end_panel.visible = false
	o_gs.frag_limit = 20
	o_gs.player.team = 0
	o_gs.player_score = 12
	o_gs.player_deaths = 3
	var o_bots: Array = o_gs.bots
	var o_mate: Bot = o_bots[0] as Bot
	o_mate.team = 0
	o_mate.score = 8
	for i in range(1, o_bots.size()):
		var ob: Bot = o_bots[i] as Bot
		ob.team = 1
		ob.score = 6
	# 1 CLA mate + 3 RVSF bots: CLA = 12 + 9 = 21 after the mate's frag; RVSF = 18.
	o_gs._on_bot_killed_by_bot(o_mate, o_bots[1] as Bot, WeaponDB.ASSAULT, false)
	var o_win_ok: bool = o_gs.round_over and o_hud._end_visible and o_hud._end_panel.visible and o_hud._end_title.text == "VICTORY" and o_hud.end_team_scores() == [21, 18]
	# The leaderboard lists every player once, the local player highlighted, winning team first.
	var o_rows: Array = o_hud.end_board_rows()
	var o_local_seen := 0
	var o_local_ok := false
	var o_mate_ok := false
	for r in o_rows:
		var rr: Dictionary = r
		if bool(rr["local"]):
			o_local_seen += 1
			o_local_ok = int(rr["frags"]) == 12 and int(rr["deaths"]) == 3 and int(rr["team"]) == 0 and str(rr["name"]) == p.player_name
		elif str(rr["name"]) == o_mate.bot_name:
			o_mate_ok = int(rr["frags"]) == 9 and int(rr["team"]) == 0
	var o_board_labels := ""
	for ch in o_hud._end_board.get_children():
		for lab in (ch as Node).get_children():
			if lab is Label:
				o_board_labels += (lab as Label).text + "|"
	var o_board_ok: bool = o_rows.size() == o_bots.size() + 1 and o_local_seen == 1 and o_local_ok and o_mate_ok and o_hud._end_board.get_child_count() == 3 + o_bots.size() + 1 and o_board_labels.find("CLA") >= 0 and o_board_labels.find("21 frags") >= 0 and o_board_labels.find("RVSF") >= 0 and o_board_labels.find("(you)") >= 0 and o_board_labels.find(p.player_name) >= 0
	_check("dev_round_ends_on_team_frag_limit_victory", o_win_ok, "round_over=%s end=%s title=%s teams=%s" % [str(o_gs.round_over), str(o_hud._end_visible), o_hud._end_title.text, str(o_hud.end_team_scores())])
	_check("dev_end_screen_leaderboard_rows", o_board_ok, "rows=%d local=%d labels=%s" % [o_rows.size(), o_local_seen, o_board_labels])
	# Restore the match state, then check the DEFEAT side and that the old all-bot sum no
	# longer ends the round.
	o_gs.get_tree().paused = false
	o_gs.round_over = false
	o_hud._end_visible = false
	o_hud._end_panel.visible = false
	o_hud._messages.clear()
	o_gs.player_score = 5
	o_mate.score = 8
	for i in range(1, o_bots.size()):
		(o_bots[i] as Bot).score = 5
	# bot_score = 8 + 15 = 23 >= 20, but CLA = 14 and RVSF = 15: the round must stay open.
	o_gs._on_bot_killed_by_bot(o_mate, o_bots[1] as Bot, WeaponDB.ASSAULT, false)
	var o_stay_open: bool = not o_gs.round_over and not o_hud._end_visible
	o_gs.player_score = 10
	o_mate.score = 0
	for i in range(1, o_bots.size()):
		(o_bots[i] as Bot).score = 6
	# RVSF = 18 + 2 (gib) = 20 reaches the limit: DEFEAT, RVSF 20 vs CLA 10.
	o_gs._on_bot_killed_by_bot(o_bots[1] as Bot, o_mate, WeaponDB.ASSAULT, true)
	var o_lose_ok: bool = o_gs.round_over and o_hud._end_title.text == "DEFEAT" and o_hud.end_team_scores() == [10, 20]
	_check("dev_round_end_uses_team_frags_not_bot_sum", o_stay_open and o_lose_ok, "stay_open=%s defeat=%s teams=%s" % [str(o_stay_open), str(o_lose_ok), str(o_hud.end_team_scores())])
	# Clean up: close the end screen, unpause, restore scores, teams and frag limit.
	o_gs.get_tree().paused = false
	o_gs.round_over = false
	o_hud._end_visible = false
	o_hud._end_panel.visible = false
	o_hud._messages.clear()
	o_gs.frag_limit = o_save_fl
	o_gs.player_score = o_save_ps
	o_gs.player_deaths = o_save_pd
	o_gs.player.team = o_save_pt
	for i in o_bots.size():
		(o_bots[i] as Bot).score = int(o_save_bot_score[i])
		(o_bots[i] as Bot).team = int(o_save_bot_team[i])

	# Map light bulbs: small warm unshaded bulbs with an additive halo and a floor light pool.
	var o_lights: Node3D = o_gs.world_root.get_node_or_null("MapLights") as Node3D
	var o_bulb_count: int = o_lights.get_child_count() if o_lights != null else 0
	var o_bulb_ok: bool = o_lights != null and o_bulb_count == 8
	var o_bulb_detail := ""
	if o_lights != null:
		for ch in o_lights.get_children():
			var holder: Node3D = ch as Node3D
			var bulb := holder.get_node_or_null("Bulb") as MeshInstance3D
			var sock := holder.get_node_or_null("Socket") as MeshInstance3D
			var halo := holder.get_node_or_null("Halo") as MeshInstance3D
			var pool := holder.get_node_or_null("Pool") as MeshInstance3D
			if bulb == null or sock == null or halo == null or pool == null:
				o_bulb_ok = false
				o_bulb_detail += " missing"
				continue
			var bmat: StandardMaterial3D = bulb.material_override as StandardMaterial3D
			var hmat: StandardMaterial3D = halo.material_override as StandardMaterial3D
			var pmat: StandardMaterial3D = pool.material_override as StandardMaterial3D
			if bmat == null or bmat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or hmat == null or hmat.blend_mode != BaseMaterial3D.BLEND_MODE_ADD or pmat == null or pmat.blend_mode != BaseMaterial3D.BLEND_MODE_ADD:
				o_bulb_ok = false
				o_bulb_detail += " mat"
			if holder.position.y < 15.0 or holder.position.y > 15.6 or holder.position.x < -127.0 or holder.position.x > -0.5 or holder.position.z < -127.0 or holder.position.z > -0.5:
				o_bulb_ok = false
				o_bulb_detail += " pos(%.1f,%.1f,%.1f)" % [holder.position.x, holder.position.y, holder.position.z]
			if absf(pool.position.y + holder.position.y - 0.06) > 0.02:
				o_bulb_ok = false
				o_bulb_detail += " pool_y=%.2f" % (pool.position.y + holder.position.y)
	_check("dev_map_light_bulbs", o_bulb_ok, "bulbs=%d%s" % [o_bulb_count, o_bulb_detail])

	# A respawned pickup pops in (scale 0 -> 1 with a small overshoot) and settles at 1.
	var o_pk: Pickup = o_gs.pickups[0] as Pickup
	o_pk.active = true
	o_pk.visible = true
	o_pk._visual.scale = Vector3.ONE
	o_pk.respawn_pop()
	o_pk._process(0.04)
	var o_pop_small: float = o_pk._visual.scale.x
	o_pk._process(0.12)
	var o_pop_big: float = o_pk._visual.scale.x
	o_pk._process(0.3)
	var o_pop_end: float = o_pk._visual.scale.x
	_check("dev_pickup_respawn_pops", o_pop_small > 0.3 and o_pop_small < 0.78 and o_pop_big > 1.03 and o_pop_big < 1.15 and absf(o_pop_end - 1.0) < 0.0001, "small=%.3f big=%.3f end=%.4f" % [o_pop_small, o_pop_big, o_pop_end])

	# Viewmodel idle breathing: the gun drifts and rolls slightly over time; aim unchanged.
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(5)
	p.current_gun = WeaponDB.ASSAULT
	p.akimbo = false
	p._scoped = false
	p.crouching = false
	p.motion.vel = Vector3.ZERO
	p._vel = Vector2.ZERO
	p._pitch = 0.0
	p._pitchvel = 0.0
	p._now = 1000.0
	p._update_viewmodel(0.016)
	var vb_a: Vector3 = p._slots[0].transform.origin
	var vb_qa: Quaternion = p._slots[0].transform.basis.orthonormalized().get_rotation_quaternion()
	var vb_aim: Vector3 = p.aim_dir_ac()
	p._now = 1000.0 + 1000.0 / (2.0 * Player.VM_BREATH_HZ)
	p._update_viewmodel(0.016)
	var vb_shift: float = (p._slots[0].transform.origin - vb_a).length()
	var vb_qb: Quaternion = p._slots[0].transform.basis.orthonormalized().get_rotation_quaternion()
	var vb_roll: float = (vb_qa.inverse() * vb_qb).get_angle()
	var vb_aim_d: float = p.aim_dir_ac().distance_to(vb_aim)
	_check("dev_viewmodel_idle_breaths", vb_shift > 0.005 and vb_shift < 0.04 and vb_roll > 0.008 and vb_roll < 0.03 and vb_aim_d < 0.0001, "shift=%.4f roll=%.4f aim_d=%.5f" % [vb_shift, vb_roll, vb_aim_d])

	# ---- P. Map bulb light on characters (added) ----------------------------------
	# The map bulbs warm a character that walks under them: bots get a brighter model
	# light plus an additive halo, and the local player's weapon and hands warm up too.
	var p_gs = _gs
	var p_lights: Node3D = p_gs.world_root.get_node_or_null("MapLights") as Node3D
	var p_bulbs: Array = p_gs.bulbs
	var p_b0 := Vector3.ZERO
	if not p_bulbs.is_empty():
		p_b0 = p_bulbs[0] as Vector3
	var p_w_under: float = p_gs.bulb_warmth(Vector3(p_b0.x, 0.0, p_b0.z))
	var p_w_mid: float = p_gs.bulb_warmth(Vector3(p_b0.x + 3.0, 0.0, p_b0.z))
	var p_w_far: float = p_gs.bulb_warmth(Vector3(p_b0.x + 24.0, 0.0, p_b0.z))
	var p_w_above: float = WorldBuilder.bulb_warmth(Vector3(p_b0.x, p_b0.y + 1.0, p_b0.z), p_bulbs)
	_check("dev_bulb_warmth_falloff", p_lights != null and p_bulbs.size() == 8 and p_w_under > 0.999 and p_w_mid > 0.45 and p_w_mid < 0.55 and p_w_far == 0.0 and p_w_above == 0.0, "bulbs=%d under=%.3f mid=%.3f far=%.3f above=%.3f" % [p_bulbs.size(), p_w_under, p_w_mid, p_w_far, p_w_above])
	p_gs.round_over = false
	p_gs.get_tree().paused = false
	var p_bot: Bot = p_gs.bots[0] as Bot
	var p_bot_save: Vector3 = p_bot.position
	p_bot.alive = true
	p_bot.position = Vector3(p_b0.x, 0.0, p_b0.z)
	for _i in 10:
		p_bot._process(0.05)
	var p_bot_warm: float = p_bot._bulb_warm
	var p_bot_glow_on: bool = p_bot._bulb_glow != null and p_bot._bulb_glow.visible and p_bot._bulb_glow_mat.albedo_color.a > 0.3
	var p_lit_col: Color = p_bot._mat.get_shader_parameter("light_color") as Color
	var p_lit_bright: bool = p_lit_col.r > 1.4 and p_lit_col.g > 1.3 and p_lit_col.b > 1.05 and p_lit_col.r > p_lit_col.b
	p_bot.position = Vector3(p_b0.x + 24.0, 0.0, p_b0.z)
	for _i in 20:
		p_bot._process(0.1)
	var p_bot_far_warm: float = p_bot._bulb_warm
	var p_bot_far_off: bool = p_bot._bulb_glow != null and not p_bot._bulb_glow.visible and p_bot._bulb_glow_mat.albedo_color.a == 0.0
	p_bot.position = p_bot_save
	p_bot._bulb_warm = 0.0
	if p_bot._bulb_glow != null:
		p_bot._bulb_glow.visible = false
	_check("dev_bot_lights_up_near_bulb", p_bot._has_model and p_bot_warm > 0.9 and p_bot_glow_on and p_lit_bright and p_bot_far_warm < 0.01 and p_bot_far_off, "warm=%.3f glow=%s col=(%.2f,%.2f,%.2f) far=%.3f off=%s" % [p_bot_warm, str(p_bot_glow_on), p_lit_col.r, p_lit_col.g, p_lit_col.b, p_bot_far_warm, str(p_bot_far_off)])
	# Local player: the weapon and hands warm up under a bulb and fade back far from it.
	p.spawn_at({"pos": Vector3(p_b0.x, 0.0, p_b0.z), "yaw": 0.0})
	await _wait_physics(3)
	p.current_gun = WeaponDB.ASSAULT
	p.akimbo = false
	p._scoped = false
	p._rebuild_viewmodel()
	for _i in 10:
		p._update_viewmodel(0.05)
	var p_vm_lit: float = p._vm_lit
	var p_vm_col := Color(0.0, 0.0, 0.0, 1.0)
	if not p._vm_meshes.is_empty():
		p_vm_col = p._vm_meshes[0].get_instance_shader_parameter("bulb_color") as Color
	var p_vm_near_ok: bool = p_vm_lit > 0.9 and not p._vm_meshes.is_empty() and p_vm_col.r > 0.6 and p_vm_col.g > 0.45 and p_vm_col.b > 0.2 and p_vm_col.r > p_vm_col.b
	p.spawn_at({"pos": Vector3(-48.5, 0.0, -48.5), "yaw": 0.0})
	for _i in 30:
		p._update_viewmodel(0.1)
	var p_vm_far_lit: float = p._vm_lit
	var p_vm_far_col := Color(0.0, 0.0, 0.0, 1.0)
	if not p._vm_meshes.is_empty():
		p_vm_far_col = p._vm_meshes[0].get_instance_shader_parameter("bulb_color") as Color
	_check("dev_viewmodel_lights_up_near_bulb", p_vm_near_ok and p_vm_far_lit < 0.01 and p_vm_far_col.r < 0.01 and p_vm_far_col.g < 0.01, "lit=%.3f col=(%.2f,%.2f,%.2f) far_lit=%.3f far_col=(%.2f,%.2f,%.2f)" % [p_vm_lit, p_vm_col.r, p_vm_col.g, p_vm_col.b, p_vm_far_lit, p_vm_far_col.r, p_vm_far_col.g, p_vm_far_col.b])

	# ---- Q. Phase 14: wider bomb, smoke plume, bot animation polish, viewmodel bob ------
	# Blast radius is 16 cubes now (AC EXPDAMRAD was 10).
	_check("dev_bomb_radius_wider", absf(GrenadeProjectile.EXPLOSION_RADIUS - 16.0) < 0.001, "radius=%.1f" % GrenadeProjectile.EXPLOSION_RADIUS)
	# Realistic smoke: puffs burst out, grow, rise, turn from warm to grey and fade away.
	var q_tex: ImageTexture = SmokeFX.cloud_texture()
	var q_smoke: SmokeFX = SmokeFX.spawn(p_gs.world_root, Vector3(-30.0, 0.5, -64.0), GrenadeProjectile.EXPLOSION_RADIUS)
	var q_puffs: int = q_smoke.puffs.size()
	var q_embers: int = q_smoke.embers.size()
	q_smoke._step(0.12)
	var q_vis_early: int = 0
	var q_warm_ok := false
	var q_y0 := 0.0
	var q_s0 := 0.0
	var q_alpha0 := 0.0
	for qp in q_smoke.puffs:
		var qn: MeshInstance3D = qp["node"]
		if qn.visible:
			q_vis_early += 1
			var qc: Color = (qp["mat"] as StandardMaterial3D).albedo_color
			if qc.r > qc.b + 0.08 and qc.a > 0.05:
				q_warm_ok = true
			q_y0 = maxf(q_y0, qn.position.y)
			q_s0 = maxf(q_s0, qn.scale.x)
			q_alpha0 = maxf(q_alpha0, qc.a)
	q_smoke._step(0.9)
	var q_vis_mid: int = 0
	var q_y1 := 0.0
	var q_s1 := 0.0
	var q_alpha1 := 0.0
	for qp in q_smoke.puffs:
		var qn2: MeshInstance3D = qp["node"]
		if qn2.visible:
			q_vis_mid += 1
			var qc2: Color = (qp["mat"] as StandardMaterial3D).albedo_color
			q_y1 = maxf(q_y1, qn2.position.y)
			q_s1 = maxf(q_s1, qn2.scale.x)
			q_alpha1 = maxf(q_alpha1, qc2.a)
	q_smoke._step(7.0)
	var q_done: bool = q_smoke.is_done() and q_smoke.is_queued_for_deletion()
	_check("dev_smoke_plume_rises_expands_fades", q_tex != null and q_puffs >= 20 and q_embers >= 12 and q_vis_early >= 10 and q_warm_ok and q_vis_mid >= 10 and q_y1 > q_y0 + 1.0 and q_s1 > q_s0 * 1.3 and q_alpha1 < q_alpha0 and q_done, "puffs=%d embers=%d early=%d mid=%d y=%.2f->%.2f size=%.2f->%.2f alpha=%.2f->%.2f warm=%s done=%s" % [q_puffs, q_embers, q_vis_early, q_vis_mid, q_y0, q_y1, q_s0, q_s1, q_alpha0, q_alpha1, str(q_warm_ok), str(q_done)])
	# Smooth map light: exact cell value at a cell centre, blended across the border.
	var qm := ACMap.new()
	qm.ssize = 4
	qm.light_ok = true
	qm.light_r = PackedByteArray()
	qm.light_g = PackedByteArray()
	qm.light_b = PackedByteArray()
	qm.light_r.resize(16)
	qm.light_g.resize(16)
	qm.light_b.resize(16)
	for qy in 4:
		for qx in 4:
			var qv: int = 255 if qx >= 1 else 0
			qm.light_r[qy * 4 + qx] = qv
			qm.light_g[qy * 4 + qx] = qv
			qm.light_b[qy * 4 + qx] = qv
	var qs0: float = qm.light_at_pos_smooth(Vector3(-0.5, 0.0, -0.5)).r
	var qs1: float = qm.light_at_pos_smooth(Vector3(-1.5, 0.0, -0.5)).r
	var qsa: float = qm.light_at_pos_smooth(Vector3(-0.8, 0.0, -0.5)).r
	var qsb: float = qm.light_at_pos_smooth(Vector3(-1.0, 0.0, -0.5)).r
	var qsc: float = qm.light_at_pos_smooth(Vector3(-1.2, 0.0, -0.5)).r
	_check("dev_map_light_smooths_between_cells", qs0 < 0.01 and qs1 > 0.99 and absf(qsb - 0.5) < 0.01 and qsa > 0.25 and qsa < 0.35 and qsc > 0.65 and qsc < 0.75, "cell0=%.3f cell1=%.3f border=%.3f a=%.3f c=%.3f" % [qs0, qs1, qsb, qsa, qsc])
	# Bot animation: idle -> short strafe pause holds RUN (no flicker), and the run cycle
	# frame time scales with real ground speed (half speed = about twice the frame time).
	var q_bot: Bot = p_bot
	var q_bot_save_pos: Vector3 = q_bot.position
	q_bot.alive = true
	q_bot.visible = true
	q_bot.health = 100
	q_bot.position = Vector3(-30.0, 0.0, -64.0)
	q_bot.prev_feet = q_bot.position
	q_bot.motion.onfloor = true
	q_bot.motion.timeinair = 0.0
	q_bot.motion.crouching = false
	q_bot.motion.maxspeed = 22.0
	q_bot._lastpain_ms = -100000.0
	q_bot._lastaction_ms = -100000.0
	q_bot._prev_anim = {}
	q_bot._cur_anim = {}
	q_bot._anim_switch_ms = -1.0e9
	q_bot._move = 1.0
	q_bot._strafe = 0.0
	q_bot._move_hold_ms = 0.0
	q_bot._vis_speed = 0.0
	q_bot._vis_lateral = 0.0
	q_bot._update_visual(1000.0, 0.016)
	var q_idle_anim: int = int(q_bot._cur_anim.get("anim", 0)) & 0xFF
	q_bot._move = 0.0
	q_bot._move_hold_ms = 100.0
	q_bot._vis_speed = 0.0
	q_bot._update_visual(1200.0, 0.016)
	var q_hold_anim: int = int(q_bot._cur_anim.get("anim", 0)) & 0xFF
	q_bot._move = 1.0
	q_bot._vis_speed = 11.0
	q_bot._move_hold_ms = 130.0
	q_bot._update_visual(1400.0, 0.016)
	var q_half_speed: float = float(q_bot._cur_anim.get("speed", 0.0))
	q_bot._vis_speed = 22.0
	q_bot._update_visual(1500.0, 0.016)
	var q_full_speed: float = float(q_bot._cur_anim.get("speed", 0.0))
	_check("dev_bot_run_anim_synced", q_idle_anim == Bot.ANIM_IDLE and q_hold_anim == Bot.ANIM_RUN and q_half_speed > q_full_speed * 1.7 and q_half_speed < q_full_speed * 2.3, "idle=%d hold=%d half_ms=%.1f full_ms=%.1f" % [q_idle_anim, q_hold_anim, q_half_speed, q_full_speed])
	# Bot visual polish: strafe lean, forward lean, run bob, recoil kick, landing dip, contact
	# shadow on the floor and smooth light on the model.
	q_bot._vis_speed = 22.0
	q_bot._vis_lateral = 22.0
	q_bot._move_hold_ms = 130.0
	q_bot._move = 1.0
	q_bot._recoil = 1.0
	q_bot._land_off = 0.0
	q_bot._land_vel = 0.0
	q_bot._vis_lean = 0.0
	q_bot._vis_lean_fwd = 0.0
	q_bot._vis_bob = 0.0
	q_bot._vis_light = Color(0.2, 0.2, 0.2)
	q_bot._vis_light_init = true
	q_bot._vis_yaw = q_bot.motion.yaw
	q_bot._vis_pitch = 0.0
	var q_bob_max := 0.0
	for _qi in 20:
		q_bot._update_visual(2000.0 + float(_qi) * 16.0, 0.016)
		q_bob_max = maxf(q_bob_max, q_bot._vis_bob)
	var q_lean_x: float = q_bot._model.rotation.x
	var q_lean_z: float = q_bot._model.rotation.z
	var q_recoil_after: float = q_bot._recoil
	var q_floor: float = p_gs.map.floor_at_pos(q_bot.position)
	var q_shadow_on: bool = q_bot._shadow != null and q_bot._shadow.visible and absf(q_bot._shadow.global_position.y - (q_floor + 0.035)) < 0.03 and absf(q_bot._shadow.global_position.x - q_bot.position.x) < 0.1
	q_bot._trigger_landing(600.0)
	q_bot._update_visual(2500.0, 0.03)
	var q_land: float = q_bot._land_off
	for _qi in 40:
		q_bot._update_visual(2600.0 + float(_qi) * 16.0, 0.016)
	var q_light_mid: float = q_bot._vis_light.r
	var q_light_target: float = p_gs.map.light_at_pos_smooth(q_bot.position).r
	var q_light_col: Color = q_bot._mat.get_shader_parameter("light_color") as Color
	var q_light_ok: bool = absf(q_light_mid - q_light_target) < 0.02 and q_light_col.r > 0.3
	_check("dev_bot_visual_polish", q_lean_x < -0.02 and q_lean_z > 0.015 and q_recoil_after < 0.05 and q_bob_max > 0.005 and q_shadow_on and q_land > 0.01 and q_light_ok, "lean_x=%.3f lean_z=%.3f recoil=%.3f bob=%.3f shadow=%s land=%.3f light=%.3f/%.3f col=%.2f" % [q_lean_x, q_lean_z, q_recoil_after, q_bob_max, str(q_shadow_on), q_land, q_light_mid, q_light_target, q_light_col.r])
	q_bot.position = q_bot_save_pos
	q_bot.prev_feet = q_bot_save_pos
	# Dead bots hide the contact shadow.
	q_bot.alive = false
	q_bot._update_visual(3400.0, 0.016)
	var q_shadow_dead: bool = q_bot._shadow != null and not q_bot._shadow.visible
	q_bot.alive = true
	_check("dev_bot_shadow_off_when_dead", q_shadow_dead)
	# Viewmodel movement bob: the gun moves while walking and the aim stays the same.
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 0.0})
	await _wait_physics(3)
	p.current_gun = WeaponDB.ASSAULT
	p.akimbo = false
	p._scoped = false
	p.crouching = false
	p._rebuild_viewmodel()
	p.motion.vel = Vector3.ZERO
	p._vel = Vector2.ZERO
	p._onfloor = true
	p._pitch = 0.0
	p._pitchvel = 0.0
	p._now = 3000.0
	p._vm_bob_amt = 0.0
	p._vm_bob_phase = 0.0
	p._update_viewmodel(0.016)
	var qb_base: Vector3 = p._slots[0].transform.origin
	var qb_aim: Vector3 = p.aim_dir_ac()
	p._vel = Vector2(1.0, 0.0)
	var qb_max := 0.0
	for _qi in 30:
		p._update_viewmodel(0.016)
		qb_max = maxf(qb_max, (p._slots[0].transform.origin - qb_base).length())
	var qb_aim_d: float = p.aim_dir_ac().distance_to(qb_aim)
	_check("dev_viewmodel_move_bobs", p._vm_bob_amt > 0.9 and p._vm_bob_phase > 1.0 and qb_max > 0.006 and qb_max < 0.35 and qb_aim_d < 0.0001, "amt=%.3f phase=%.2f shift=%.4f aim_d=%.5f" % [p._vm_bob_amt, p._vm_bob_phase, qb_max, qb_aim_d])

	# ---- R. Character brightness: dark AC skins are lifted before the map light --------
	# The room is bright but the AC bot and weapon skins are very dark (mean sRGB about 0.10),
	# so the character shaders lift the dark tones with a gamma curve + gain. Check the real
	# bot and weapon skins become clearly visible, and all model shaders have the lift.
	var q_char := _char_lift_stats("res://assets/models/playermodels/CLA/01_redvest.jpg", MD2Loader.SHADER_CODE, "CHAR")
	var q_hud := _char_lift_stats("res://assets/models/weapons/assault/skin_weapon.jpg", MD3Loader.HUD_SHADER, "HUD")
	var q_mod_ok: bool = MD3Loader.MODEL_SHADER.find("MODEL_GAMMA") >= 0 and MD3Loader.MODEL_SHADER.find("pow(max(c.rgb") >= 0 and MD3Loader.MODEL_SHADER_DOUBLE.find("MODEL_GAMMA") >= 0 and MD3Loader.MODEL_SHADER_DOUBLE.find("pow(max(c.rgb") >= 0
	_check("dev_character_skins_lifted_from_dark", q_char["ok"] and q_char["code_ok"] and q_char["plain"] < 0.13 and q_char["lifted"] > 0.26 and q_char["lifted"] < 0.60 and q_hud["ok"] and q_hud["code_ok"] and q_hud["plain"] < 0.13 and q_hud["lifted"] > 0.20 and q_hud["lifted"] < 0.55 and q_mod_ok, "bot plain=%.3f lifted=%.3f (g=%.2f gain=%.2f) hud plain=%.3f lifted=%.3f (g=%.2f gain=%.2f) model=%s" % [q_char["plain"], q_char["lifted"], q_char["gamma"], q_char["gain"], q_hud["plain"], q_hud["lifted"], q_hud["gamma"], q_hud["gain"], str(q_mod_ok)])

	# ---- S. Light gore: a dark red blood splat when a character gets shot ---------------
	# Direct effect: dark red splat patches and droplets come out, grow, move, fade and free.
	var s_blood: BloodFX = BloodFX.spawn(p_gs.world_root, Vector3(-30.0, 3.0, -64.0), Vector3(0.0, 0.0, -1.0), 1.0)
	var s_puffs: int = s_blood.puffs.size() if s_blood != null else 0
	var s_drops: int = s_blood.drops.size() if s_blood != null else 0
	var s_group_ok: bool = s_blood != null and s_blood.is_in_group("blood_fx") and p_gs.world_root.get_node_or_null("BloodSplat") != null and BloodFX.splat_texture() != null
	var s_scale_a := 0.0
	var s_scale_b := 0.0
	var s_col_ok := false
	var s_drop_red := false
	var s_moved := 0.0
	if s_blood != null:
		s_blood._step(0.04)
		for sg_p in s_blood.puffs:
			var sg_n: MeshInstance3D = sg_p["node"]
			if sg_n.visible:
				s_scale_a = maxf(s_scale_a, sg_n.scale.x)
				var sg_c: Color = (sg_p["mat"] as StandardMaterial3D).albedo_color
				s_col_ok = sg_c.r > 0.2 and sg_c.r < 0.75 and sg_c.g < 0.1 and sg_c.b < 0.1 and sg_c.r > sg_c.g * 3.0 and sg_c.a > 0.05
		for sg_d in s_blood.drops:
			var sg_dn: MeshInstance3D = sg_d["node"]
			if sg_dn.visible:
				s_moved = maxf(s_moved, sg_dn.position.length())
				var sg_dc: Color = (sg_dn.material_override as StandardMaterial3D).albedo_color
				s_drop_red = sg_dc.r > 0.25 and sg_dc.r < 0.7 and sg_dc.g < 0.1 and sg_dc.b < 0.1 and sg_dc.r > sg_dc.g * 3.0
		s_blood._step(0.10)
		for sg_p2 in s_blood.puffs:
			var sg_n2: MeshInstance3D = sg_p2["node"]
			if sg_n2.visible:
				s_scale_b = maxf(s_scale_b, sg_n2.scale.x)
	var s_vis_p: int = s_blood.active_puffs() if s_blood != null else 0
	var s_vis_d: int = s_blood.active_drops() if s_blood != null else 0
	if s_blood != null:
		s_blood._step(3.0)
	var s_done: bool = s_blood != null and s_blood.is_done() and s_blood.is_queued_for_deletion()
	var s_heavy: BloodFX = BloodFX.spawn(p_gs.world_root, Vector3(-30.0, 3.0, -64.0), Vector3(0.0, 0.0, -1.0), 1.45)
	var s_heavy_more: bool = s_heavy != null and s_heavy.puffs.size() > s_puffs and s_heavy.drops.size() > s_drops
	if s_heavy != null:
		s_heavy._step(3.0)
	_check("dev_blood_splat_light_gore", s_group_ok and s_puffs >= 2 and s_puffs <= 4 and s_drops >= 5 and s_drops <= 10 and s_vis_p >= 1 and s_vis_d >= 1 and s_col_ok and s_drop_red and s_moved > 0.05 and s_scale_b > s_scale_a and s_done and s_heavy_more, "puffs=%d drops=%d vis=%d/%d col=%s drop_red=%s moved=%.2f scale=%.2f->%.2f done=%s heavy=%s" % [s_puffs, s_drops, s_vis_p, s_vis_d, str(s_col_ok), str(s_drop_red), s_moved, s_scale_a, s_scale_b, str(s_done), str(s_heavy_more)])
	# A real gunshot on a bot spawns the dark red splat at the hit point and damages the bot.
	q_bot.spawn({"pos": Vector3(-36.0, 0.0, -64.0), "yaw": 90.0})
	q_bot.passive = true
	q_bot.motion.maxspeed = 0.0
	p.spawn_at({"pos": Vector3(-30.0, 0.0, -64.0), "yaw": 90.0})
	await _wait_physics(4)
	var s_before := 0
	for sg_n3 in get_tree().get_nodes_in_group("blood_fx"):
		if not (sg_n3 as Node).is_queued_for_deletion():
			s_before += 1
	var s_hp: int = q_bot.health
	var s_res: Dictionary = p_gs.resolve_gun_shot(p, WeaponDB.ASSAULT, p.motion.o, q_bot.motion.o)
	var s_after := 0
	var s_shot_blood: BloodFX = null
	for sg_n4 in get_tree().get_nodes_in_group("blood_fx"):
		if not (sg_n4 as Node).is_queued_for_deletion():
			s_after += 1
			s_shot_blood = sg_n4 as BloodFX
	var s_hit: bool = bool(s_res["hit_enemy"]) and q_bot.health < s_hp and q_bot.health > 0
	var s_spawned: bool = s_shot_blood != null and s_after == s_before + 1 and s_shot_blood.puffs.size() >= 2 and s_shot_blood.drops.size() >= 5
	if s_shot_blood != null:
		s_shot_blood._step(3.0)
	_check("dev_gunshot_hit_splats_blood", s_hit and s_spawned, "hit=%s hp=%d->%d blood=%d->%d" % [str(bool(s_res["hit_enemy"])), s_hp, q_bot.health, s_before, s_after])
	q_bot.health = 100
	q_bot.alive = true
	q_bot.position = q_bot_save_pos
	q_bot.prev_feet = q_bot_save_pos
	q_bot.passive = true
	q_bot.motion.maxspeed = 0.0

	print("DEV SUMMARY fails=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## Reads a shader's <PREFIX>_GAMMA / <PREFIX>_GAIN constants, applies the same lift to a
## texture and returns the mean display brightness before and after (0..1).
func _char_lift_stats(tex_path: String, code: String, prefix: String) -> Dictionary:
	var out := {"ok": false, "code_ok": false, "plain": 0.0, "lifted": 0.0, "gamma": 0.0, "gain": 0.0}
	var re_g := RegEx.new()
	re_g.compile("const float " + prefix + "_GAMMA = ([0-9.]+);")
	var re_n := RegEx.new()
	re_n.compile("const float " + prefix + "_GAIN = ([0-9.]+);")
	var mg := re_g.search(code)
	var mn := re_n.search(code)
	if mg == null or mn == null:
		return out
	out["gamma"] = float(mg.get_string(1))
	out["gain"] = float(mn.get_string(1))
	out["code_ok"] = code.find("pow(max(c") >= 0
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null:
		return out
	var img: Image = tex.get_image()
	if img == null:
		return out
	img.resize(24, 24, Image.INTERPOLATE_BILINEAR)
	var gamma: float = float(out["gamma"])
	var gain: float = float(out["gain"])
	var sum_plain := 0.0
	var sum_lifted := 0.0
	var cnt := 0
	for y in 24:
		for x in 24:
			var c: Color = img.get_pixel(x, y)
			var lin := c.srgb_to_linear()
			var lift: float = clampf((pow(lin.r, gamma) + pow(lin.g, gamma) + pow(lin.b, gamma)) * gain / 3.0, 0.0, 1.0)
			var lc := Color(lift, lift, lift).linear_to_srgb()
			sum_plain += (c.r + c.g + c.b) / 3.0
			sum_lifted += lc.r
			cnt += 1
	out["plain"] = sum_plain / float(cnt)
	out["lifted"] = sum_lifted / float(cnt)
	out["ok"] = true
	return out
