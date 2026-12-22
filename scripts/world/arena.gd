class_name Arena
extends Node3D
## Builds arena geometry, lights, pickups, spawn points and the AStar3D navigation grid.

const WALL_H := 4.6
const CRATE_H := 1.7
const CONTAINER_H := 3.1
const COVER_H := 1.0

var map_def: Dictionary = {}
var cell := 2.0
var cols := 0
var rows := 0
var grid: Array = []
var spawns: Array = [[], []]
var spawn_yaws: Array = [[], []]
var flag_bases: Array = [Vector3.ZERO, Vector3.ZERO]
var has_base: Array = [false, false]
var pickups: Array = []

var _origin := Vector3.ZERO
var _astar: AStar3D = null
var _walkable: Array[Vector2i] = []
var _world_body: StaticBody3D
var _mat_wall: Material


func build(map_def_: Dictionary, mode_: Dictionary) -> void:
	map_def = map_def_
	cell = Maps.CELL
	var layout: Array = map_def.layout
	rows = layout.size()
	cols = str(layout[0]).length()
	_origin = Vector3(-float(cols - 1) * cell * 0.5, 0.0, -float(rows - 1) * cell * 0.5)
	_mat_wall = Materials.get_mat(str(map_def.get("wall", "wall_stone")))
	grid.clear()
	for r in rows:
		var line := str(layout[r])
		var row_chars: Array = []
		for x in cols:
			row_chars.append(line[x])
		grid.append(row_chars)
	_build_static(mode_)
	_build_environment()
	_build_nav()
	_build_pickups(mode_)


func cell_world(cx: int, cz: int) -> Vector3:
	return _origin + Vector3(float(cx) * cell, 0.0, float(cz) * cell)


func world_to_cell(pos: Vector3) -> Vector2i:
	return Vector2i(int(round((pos.x - _origin.x) / cell)), int(round((pos.z - _origin.z) / cell)))


func cell_char(cx: int, cz: int) -> String:
	if cz < 0 or cz >= rows or cx < 0 or cx >= cols:
		return "#"
	return str(grid[cz][cx])


func is_blocked_char(ch: String) -> bool:
	return ch == "#" or ch == "b" or ch == "B" or ch == "c"


func is_walkable(cx: int, cz: int) -> bool:
	if cz < 0 or cz >= rows or cx < 0 or cx >= cols:
		return false
	return not is_blocked_char(str(grid[cz][cx]))


func _build_static(_mode: Dictionary) -> void:
	_world_body = StaticBody3D.new()
	_world_body.name = "WorldBody"
	_world_body.collision_layer = 1
	_world_body.collision_mask = 0
	add_child(_world_body)

	# floor
	var floor_size := Vector3(float(cols) * cell, 1.0, float(rows) * cell)
	var floor_body := StaticBody3D.new()
	floor_body.name = "FloorBody"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = floor_size
	fcs.shape = fsh
	fcs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fcs)
	add_child(floor_body)

	var fmesh := MeshInstance3D.new()
	var fpm := PlaneMesh.new()
	fpm.size = Vector2(float(cols) * cell, float(rows) * cell)
	fmesh.mesh = fpm
	fmesh.material_override = Materials.get_mat("floor")
	fmesh.position = Vector3(0, 0.0, 0)
	add_child(fmesh)

	# decorative outer ground plane
	var outer := MeshInstance3D.new()
	var opm := PlaneMesh.new()
	opm.size = Vector2(float(cols) * cell + 80.0, float(rows) * cell + 80.0)
	outer.mesh = opm
	outer.material_override = Materials.get_mat("floor")
	outer.position = Vector3(0, -0.02, 0)
	add_child(outer)

	var shapes := {}
	var meshes := {}
	for cz in rows:
		for cx in cols:
			var ch := str(grid[cz][cx])
			if ch == "S":
				var p := cell_world(cx, cz)
				spawns[0].append(p)
				spawn_yaws[0].append(0.0)
			elif ch == "s":
				var p2 := cell_world(cx, cz)
				spawns[1].append(p2)
				spawn_yaws[1].append(0.0)
			elif ch == "1":
				flag_bases[0] = cell_world(cx, cz)
				has_base[0] = true
			elif ch == "2":
				flag_bases[1] = cell_world(cx, cz)
				has_base[1] = true
			elif is_blocked_char(ch):
				var h := WALL_H
				var mat_name := "wall"
				if ch == "#":
					h = WALL_H
				elif ch == "b":
					h = CRATE_H
					mat_name = "crate"
				elif ch == "B":
					h = CONTAINER_H
					mat_name = "container"
				elif ch == "c":
					h = COVER_H
					mat_name = "cover"
				var key := str(h)
				if not shapes.has(key):
					var bsh := BoxShape3D.new()
					bsh.size = Vector3(cell, h, cell)
					shapes[key] = bsh
					var bm := BoxMesh.new()
					bm.size = Vector3(cell, h, cell)
					meshes[key] = bm
				var pos := cell_world(cx, cz) + Vector3(0, h * 0.5, 0)
				var cs := CollisionShape3D.new()
				cs.shape = shapes[key]
				cs.position = pos
				_world_body.add_child(cs)
				var mi := MeshInstance3D.new()
				mi.mesh = meshes[key]
				mi.material_override = _mat_wall if mat_name == "wall" else Materials.get_mat(mat_name)
				mi.position = pos
				add_child(mi)
	# face spawns toward map center
	var center := Vector3.ZERO
	for t in 2:
		for i in spawns[t].size():
			spawn_yaws[t][i] = yaw_towards(spawns[t][i], center)
		if not has_base[t]:
			if spawns[t].size() > 0:
				flag_bases[t] = spawns[t][0]
			else:
				flag_bases[t] = cell_world(int(cols / 2), int(rows / 2))


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.2, 0.42, 0.78)
	sm.sky_horizon_color = Color(0.72, 0.82, 0.92)
	sm.ground_bottom_color = Color(0.2, 0.18, 0.15)
	sm.ground_horizon_color = Color(0.56, 0.53, 0.48)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.82, 0.92)
	env.fog_density = 0.0035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	# two warm fill lights over the flag bases
	for i in 2:
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.85, 0.65)
		ol.light_energy = 1.2
		ol.omni_range = 16.0
		ol.position = flag_bases[i] + Vector3(0, 5.0, 0)
		add_child(ol)


func _build_nav() -> void:
	_astar = AStar3D.new()
	_walkable.clear()
	for cz in rows:
		for cx in cols:
			if is_walkable(cx, cz):
				var id := cz * cols + cx
				_astar.add_point(id, Vector3(float(cx), 0.0, float(cz)), 1.0)
				_walkable.append(Vector2i(cx, cz))
	for cz in rows:
		for cx in cols:
			if not is_walkable(cx, cz):
				continue
			var id2 := cz * cols + cx
			if is_walkable(cx + 1, cz):
				_astar.connect_points(id2, cz * cols + cx + 1, true)
			if is_walkable(cx, cz + 1):
				_astar.connect_points(id2, (cz + 1) * cols + cx, true)
			# diagonals without corner cutting
			if is_walkable(cx + 1, cz + 1) and is_walkable(cx + 1, cz) and is_walkable(cx, cz + 1):
				_astar.connect_points(id2, (cz + 1) * cols + cx + 1, true)
			if cx > 0 and is_walkable(cx - 1, cz + 1) and is_walkable(cx - 1, cz) and is_walkable(cx, cz + 1):
				_astar.connect_points(id2, (cz + 1) * cols + cx - 1, true)


func _build_pickups(mode_: Dictionary) -> void:
	pickups.clear()
	if bool(mode_.get("no_items", false)):
		return
	for entry in map_def.get("pickups", []):
		var t := str(entry[0])
		var cx := int(entry[1])
		var cz := int(entry[2])
		if bool(mode_.get("no_primary", false)) and t == "ammo":
			t = "clips"
		var p := Pickup.new()
		p.setup(t, mode_)
		add_child(p)
		p.position = cell_world(cx, cz)
		pickups.append(p)


func _nearest_walkable(cx: int, cz: int) -> Vector2i:
	if is_walkable(cx, cz):
		return Vector2i(cx, cz)
	for r in range(1, 8):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dz) != r:
					continue
				if is_walkable(cx + dx, cz + dz):
					return Vector2i(cx + dx, cz + dz)
	if _walkable.size() > 0:
		return _walkable[0]
	return Vector2i(0, 0)


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if _astar == null or _walkable.is_empty():
		return out
	var a_cell := _nearest_walkable(int(round((from.x - _origin.x) / cell)), int(round((from.z - _origin.z) / cell)))
	var b_cell := _nearest_walkable(int(round((to.x - _origin.x) / cell)), int(round((to.z - _origin.z) / cell)))
	var a_id := a_cell.y * cols + a_cell.x
	var b_id := b_cell.y * cols + b_cell.x
	if not _astar.has_point(a_id) or not _astar.has_point(b_id):
		return out
	var ids: PackedInt64Array = _astar.get_id_path(a_id, b_id)
	for id in ids:
		var cz := int(id / cols)
		var cx := int(id) - cz * cols
		out.append(cell_world(cx, cz))
	if out.size() > 0:
		var last := out[out.size() - 1]
		out[out.size() - 1] = Vector3(last.x, 0.0, last.z)
	return out


func has_los(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.collide_with_bodies = true
	q.collide_with_areas = false
	var res := space.intersect_ray(q)
	return res.is_empty()


func random_cell() -> Vector2i:
	if _walkable.is_empty():
		return Vector2i(1, 1)
	return _walkable[randi() % _walkable.size()]


func random_point(min_dist_from: Vector3 = Vector3.ZERO, min_dist: float = 0.0) -> Vector3:
	var best := cell_world(1, 1)
	for i in 14:
		var c := random_cell()
		best = cell_world(c.x, c.y)
		if Vector2(best.x - min_dist_from.x, best.z - min_dist_from.z).length() >= min_dist:
			return best
	return best


func candidate_points(avoid: Array) -> Vector3:
	# point that maximizes distance to the nearest avoid position
	var best := cell_world(1, 1)
	var best_score := -1.0
	var pool: Array = []
	pool.append_array(spawns[0])
	pool.append_array(spawns[1])
	for i in 18:
		pool.append(random_point())
	for p in pool:
		var score := 999.0
		for a in avoid:
			var d: float = Vector2(p.x - a.x, p.z - a.z).length()
			if d < score:
				score = d
		score += randf() * 2.5
		if score > best_score:
			best_score = score
			best = p
	return Vector3(best.x, 0.0, best.z)


func pick_spawn(team: int, ffa: bool, avoid: Array) -> Dictionary:
	var pts: Array = []
	if ffa or spawns[0].is_empty() or spawns[1].is_empty():
		pts.append_array(spawns[0])
		pts.append_array(spawns[1])
	else:
		pts = spawns[clampi(team, 0, 1)]
	if pts.is_empty():
		return {"pos": Vector3(0, 0.05, 0), "yaw": 0.0}
	var scored: Array = []
	for p in pts:
		var score := 999.0
		for a in avoid:
			var d: float = Vector2(p.x - a.x, p.z - a.z).length()
			if d < score:
				score = d
		score += randf() * 3.0
		scored.append({"pos": p, "score": score})
	scored.sort_custom(func(a, b): return float(a.score) > float(b.score))
	var pick: Vector3 = scored[randi() % mini(2, scored.size())].pos
	return {"pos": Vector3(pick.x, 0.05, pick.z), "yaw": yaw_towards(pick, Vector3.ZERO)}


func open_yaw_from(pos: Vector3, prefer: float) -> float:
	# pick the yaw closest to `prefer` that looks down an open lane (avoids spawning facing a wall)
	var eye := pos + Vector3(0, 1.6, 0)
	for k in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0, 2.6, -2.6]:
		var yaw: float = wrapf(prefer + float(k), -PI, PI)
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var probe: Vector3 = pos + dir * 7.0
		var c := world_to_cell(probe)
		if not is_walkable(c.x, c.y):
			continue
		if has_los(eye, probe + Vector3(0, 1.6, 0)):
			return yaw
	return prefer


static func yaw_towards(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)
