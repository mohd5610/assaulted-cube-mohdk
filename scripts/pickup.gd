class_name Pickup
extends Node3D
## AssaultCube map item (visual only; active state, cooldown and respawn belong to Game).
## entities.cpp renderent(): unlit MD3, yaw = lastmillis/10 degrees,
## z = 1 + sin(lastmillis/100 + e.x + e.y)/20 + floor + attr1/10.
## Entity interaction coords stay in AC axes: (x, y, floor + eyeheight + attr1/10).

const MODEL_DIRS := {
	ACMap.ENT_CLIPS: "pistolclips",
	ACMap.ENT_AMMO: "ammobox",
	ACMap.ENT_GRENADE: "nade",
	ACMap.ENT_HEALTH: "health",
	ACMap.ENT_HELMET: "helmet",
	ACMap.ENT_ARMOUR: "kevlar",
	ACMap.ENT_AKIMBO: "akimbo",
}

var game
var type := 0
var x := 0
var y := 0
var floor_z := 0.0
var a1 := 0
var active := true
var last_pick_ms := -100000.0
var respawn_at_ms := 0.0

var _base_pos := Vector3.ZERO
var _phase := 0.0
var _base_x := 0.0
var _base_y := 0.0
var _base_z := 0.0
var _has_entity := false
var _visual: Node3D
var _light := Color(1, 1, 1)
## Phase 12 (not AC): a respawned item pops in with a small overshoot instead of snapping.
const RESPAWN_POP_TIME := 0.26
var _pop_left := 0.0


func setup_item(it: Dictionary, light := Color(1, 1, 1)) -> void:
	_light = light
	type = int(it["type"])
	x = int(it.get("x", 0))
	y = int(it.get("y", 0))
	floor_z = float(it.get("floor", 0.0))
	a1 = int(it.get("a1", 0))
	_has_entity = true
	# Display origin: AC renderent adds 1.0 on top of floor + attr1/10; bob is added in _process.
	var logic_pos: Vector3 = it["pos"] as Vector3
	_base_pos = Vector3(logic_pos.x, logic_pos.y + 1.0, logic_pos.z)
	_base_x = float(x)
	_base_y = float(y)
	_base_z = floor_z + float(a1) / 10.0 + 1.0
	_phase = float(x) + float(y)
	name = "Pickup_%d_%d_%d" % [type, x, y]
	_build_visual()


func setup(item_type: int, item_pos: Vector3) -> void:
	# Compatibility path when only a Godot position is known (e.g. dev tools).
	type = item_type
	name = "Pickup_%d" % type
	_base_pos = item_pos
	_base_x = item_pos.x
	_base_y = -item_pos.z
	_base_z = item_pos.y
	_phase = item_pos.x - item_pos.z
	_has_entity = false
	_build_visual()


func _build_visual() -> void:
	position = _base_pos
	_visual = Node3D.new()
	add_child(_visual)
	var mdir: String = str(MODEL_DIRS.get(type, ""))
	if mdir != "":
		var dir := "res://assets/models/pickups/" + mdir
		var md3_path := dir + "/" + mdir + ".md3"
		if FileAccess.file_exists(md3_path):
			var def_skin: String = "nade.jpg" if mdir == "nade" else "skin.jpg"
			var md: Dictionary = MD3Loader.load_model(md3_path, dir, def_skin, _light)
			if bool(md["ok"]):
				var node: Node3D = md["node"]
				var cfg := _read_cfg(dir + "/md3.cfg")
				var ms: float = float(cfg.get("mdlscale", 100.0)) / 1600.0
				var tr: Vector3 = cfg.get("mdltrans", Vector3.ZERO)
				node.scale = Vector3(ms, ms, ms)
				node.position = Vector3(-tr.x, tr.z, -tr.y) * ms
				_visual.add_child(node)
	if _visual.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 0.8, 0.8)
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.9, 0.75, 0.4)
		mi.material_override = mat
		_visual.add_child(mi)


func _read_cfg(path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	var txt := FileAccess.get_file_as_string(path)
	for raw_line in txt.split("\n"):
		var line := raw_line.strip_edges()
		if line == "" or line.begins_with("//"):
			continue
		var parts := line.split(" ", false)
		if parts.is_empty():
			continue
		if parts[0] == "mdlscale" and parts.size() >= 2:
			out["mdlscale"] = float(parts[1])
		elif parts[0] == "mdltrans" and parts.size() >= 4:
			out["mdltrans"] = Vector3(float(parts[1]), float(parts[2]), float(parts[3]))
	return out


func _process(delta: float) -> void:
	if not active:
		return
	var t: float = float(game.sim_ms) if game != null else float(Time.get_ticks_msec())
	if _has_entity:
		# entities.cpp renderent(): (e.x, e.y, 1 + sin(lastmillis/100 + e.x + e.y)/20 + floor + attr1/10).
		position = Vector3(-_base_x, _base_z + sin(t / 100.0 + _phase) / 20.0, -_base_y)
	else:
		position = Vector3(_base_pos.x, _base_pos.y + sin(t / 100.0 + _phase) / 20.0, _base_pos.z)
	if _visual != null:
		# rendermodel(..., yaw = lastmillis/10) -> AC Rz(yaw+180) -> Godot Ry(-(yaw+180)).
		_visual.rotation.y = deg_to_rad(-(t / 10.0 + 180.0))
		if _pop_left > 0.0:
			_pop_left = maxf(0.0, _pop_left - delta)
			if _pop_left > 0.0:
				# ease-out-back: 0 -> 1 with a small overshoot (about 109 %), then settled.
				var k: float = 1.0 - _pop_left / RESPAWN_POP_TIME
				var km1: float = k - 1.0
				var s: float = 1.0 + 2.70158 * km1 * km1 * km1 + 1.70158 * km1 * km1
				_visual.scale = Vector3.ONE * maxf(s, 0.02)
			else:
				_visual.scale = Vector3.ONE


## Start the respawn pop (called by Game when the item comes back).
func respawn_pop() -> void:
	_pop_left = RESPAWN_POP_TIME
	if _visual != null:
		_visual.scale = Vector3.ONE * 0.02


func collect(respawn_seconds: float, now_ms: float = -1.0) -> void:
	active = false
	visible = false
	if now_ms < 0.0 and game != null:
		now_ms = float(game.sim_ms)
	last_pick_ms = now_ms
	respawn_at_ms = now_ms + maxf(respawn_seconds, 0.1) * 1000.0
