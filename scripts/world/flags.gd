class_name FlagManager
extends Node3D
## Flag state machines for CTF, HTF and KTF, plus bot objectives and HUD status.

signal scored(team: int, points: int, actor, text: String)

enum FState { INBASE, CARRIED, DROPPED, IDLE }

const TOUCH_DIST := 1.55
const CTF_RETURN_TIME := 30.0
const HTF_ASSIGN_INTERVAL := 6.0
const HTF_DROP_TIME := 10.0
const KTF_HOLD_TIME := 15.0

var kind := ""
var flags: Array[Dictionary] = []
var _assign_timer := 0.0
var _flee_timer := 0.0
var _active_index := 0
var _arena = null


func setup(kind_: String, _mode: Dictionary, arena_) -> void:
	kind = kind_
	_arena = arena_
	if kind == "":
		return
	var bases: Array = [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		var home: Vector3 = arena_.flag_bases[i]
		if i == 0 and not arena_.has_base[0] and arena_.spawns[0].size() > 0:
			home = arena_.spawns[0][0]
		if i == 1 and not arena_.has_base[1] and arena_.spawns[1].size() > 0:
			home = arena_.spawns[1][0]
		bases[i] = home
	for i in 2:
		var node := _make_flag_node(i)
		add_child(node)
		flags.append({
			"team": i, "state": FState.INBASE, "pos": bases[i], "home": bases[i],
			"carrier": null, "timer": 0.0, "hold": 0.0, "flee_pos": bases[i], "node": node
		})
	if kind == "ktf":
		_active_index = 0
		flags[0]["state"] = FState.INBASE
		flags[0]["pos"] = bases[0]
		flags[1]["state"] = FState.IDLE
		flags[1]["pos"] = bases[1]
	elif kind == "htf":
		_assign_timer = 1.0
	_update_visuals()


func _make_flag_node(team_id: int) -> Node3D:
	var node := Node3D.new()
	var col: Color = Modes.TEAM_COLORS[team_id]
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.045
	cm.height = 2.6
	cm.radial_segments = 8
	pole.mesh = cm
	pole.material_override = Materials.flat(Color(0.75, 0.76, 0.8), false)
	pole.position = Vector3(0, 1.3, 0)
	node.add_child(pole)
	var cloth := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.78, 0.46, 0.045)
	cloth.mesh = bm
	cloth.material_override = Materials.glow(col)
	cloth.position = Vector3(0.4, 2.3, 0)
	node.add_child(cloth)
	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.8
	pm.bottom_radius = 0.86
	pm.height = 0.06
	pm.radial_segments = 20
	pad.mesh = pm
	pad.material_override = Materials.glow(col.darkened(0.5))
	pad.position = Vector3(0, 0.04, 0)
	node.add_child(pad)
	var lbl := Label3D.new()
	lbl.text = Modes.TEAM_NAMES[team_id]
	lbl.font_size = 48
	lbl.pixel_size = 0.004
	lbl.position = Vector3(0, 3.05, 0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = col.lightened(0.3)
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0, 0, 0, 0.9)
	node.add_child(lbl)
	return node


func reset_for_round() -> void:
	if kind == "":
		return
	for i in flags.size():
		var f: Dictionary = flags[i]
		f.state = FState.INBASE
		f.carrier = null
		f.pos = f.home
		f.timer = 0.0
		f.hold = 0.0
		f.flee_pos = f.home
	if kind == "ktf":
		_active_index = 0
		flags[0].state = FState.INBASE
		flags[1].state = FState.IDLE
	elif kind == "htf":
		_assign_timer = 1.0
	_update_visuals()


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _carrying_any(c) -> bool:
	for f in flags:
		if int(f.state) == FState.CARRIED and f.carrier == c:
			return true
	return false


func _alive_teammates(team_id: int) -> Array:
	var out: Array = []
	for c in Game.combatants:
		if is_instance_valid(c) and c.alive and c.team == team_id:
			out.append(c)
	return out


func _return_flag(i: int) -> void:
	var f: Dictionary = flags[i]
	f.state = FState.INBASE
	f.carrier = null
	f.pos = f.home
	f.timer = 0.0


func _announce(text: String, color: Color = Color.WHITE) -> void:
	Game.announce.emit(text, color)


func on_combatant_died(c, _weapon_id: int = 0, _gib: bool = false) -> void:
	if kind == "" or not is_instance_valid(c):
		return
	var pos: Vector3 = c.global_position
	for i in flags.size():
		var f: Dictionary = flags[i]
		if int(f.state) == FState.CARRIED and f.carrier == c:
			if kind == "ktf":
				_ktf_swap()
				_announce("The %s flag was dropped!" % Modes.TEAM_NAMES[int(f.team)], Color(1.0, 0.8, 0.4))
			else:
				f.state = FState.DROPPED
				f.carrier = null
				f.pos = pos
				f.timer = CTF_RETURN_TIME if kind == "ctf" else HTF_DROP_TIME
				_announce("%s dropped the %s flag!" % [c.display_name, Modes.TEAM_NAMES[int(f.team)]], Color(1.0, 0.8, 0.4))
			break


func _ktf_swap() -> void:
	var cur: Dictionary = flags[_active_index]
	cur.state = FState.IDLE
	cur.carrier = null
	cur.hold = 0.0
	cur.timer = 0.0
	_active_index = 1 - _active_index
	var nxt: Dictionary = flags[_active_index]
	nxt.state = FState.INBASE
	nxt.carrier = null
	nxt.pos = nxt.home
	nxt.timer = 0.0
	nxt.hold = 0.0
	nxt.flee_pos = nxt.home


func _flee_point(c) -> Vector3:
	var avoid: Array = []
	for o in Game.combatants:
		if is_instance_valid(o) and o.alive and o != c and not Game.are_friends(c, o):
			avoid.append(o.global_position)
	if _arena != null:
		return _arena.candidate_points(avoid)
	return Vector3.ZERO


func _physics_process(delta: float) -> void:
	if kind == "" or flags.is_empty():
		return
	if Game.state != Game.State.PLAYING:
		return
	_flee_timer -= delta
	if _flee_timer <= 0.0:
		_flee_timer = 0.8
		if _arena != null:
			for f in flags:
				if int(f.state) == FState.CARRIED and f.carrier != null and is_instance_valid(f.carrier):
					f.flee_pos = _flee_point(f.carrier)
	match kind:
		"ctf":
			_update_ctf(delta)
		"htf":
			_update_htf(delta)
		"ktf":
			_update_ktf(delta)
	_update_visuals()


func _update_ctf(delta: float) -> void:
	for i in flags.size():
		if Game.state != Game.State.PLAYING:
			return
		var f: Dictionary = flags[i]
		var st := int(f.state)
		if st == FState.CARRIED:
			var c = f.carrier
			if c == null or not is_instance_valid(c) or not c.alive:
				f.state = FState.DROPPED
				f.carrier = null
				f.timer = CTF_RETURN_TIME
				if is_instance_valid(c):
					f.pos = c.global_position
				continue
			f.pos = c.global_position
			var own: Dictionary = flags[c.team]
			if int(own.state) == FState.INBASE and _flat_dist(c.global_position, own.home) < 1.7:
				_return_flag(i)
				scored.emit(int(c.team), 1, c, "%s captured the %s flag!" % [c.display_name, Modes.TEAM_NAMES[int(f.team)]])
				if Game.state != Game.State.PLAYING:
					return
				continue
		elif st == FState.DROPPED:
			f.timer -= delta
			if f.timer <= 0.0:
				_return_flag(i)
				_announce("The %s flag returned to base." % Modes.TEAM_NAMES[int(f.team)], Color(0.8, 0.85, 0.95))
				continue
		if int(f.state) == FState.CARRIED:
			continue
		for c2 in Game.combatants:
			if not is_instance_valid(c2) or not c2.alive:
				continue
			if _flat_dist(c2.global_position, f.pos) > TOUCH_DIST:
				continue
			if int(c2.team) != int(f.team):
				if _carrying_any(c2):
					continue
				f.state = FState.CARRIED
				f.carrier = c2
				f.timer = 0.0
				Sfx.play_at("misc/tick9", f.pos + Vector3(0, 1.0, 0), -4.0)
				_announce("%s stole the %s flag!" % [c2.display_name, Modes.TEAM_NAMES[int(f.team)]], Modes.TEAM_COLORS[int(c2.team)])
				break
			elif int(f.state) == FState.DROPPED:
				_return_flag(i)
				Sfx.play_at("misc/tick11", f.pos + Vector3(0, 1.0, 0), -4.0)
				_announce("%s returned the %s flag." % [c2.display_name, Modes.TEAM_NAMES[int(f.team)]], Modes.TEAM_COLORS[int(c2.team)])
				break


func _assign_flag(i: int) -> void:
	var f: Dictionary = flags[i]
	var best = null
	var best_hp := -1
	for c in _alive_teammates(int(f.team)):
		var hp: int = int(c.health) + int(c.armour)
		if hp > best_hp:
			best_hp = hp
			best = c
	if best == null:
		return
	f.state = FState.CARRIED
	f.carrier = best
	f.pos = best.global_position
	f.timer = 0.0


func _update_htf(delta: float) -> void:
	_assign_timer -= delta
	if _assign_timer <= 0.0:
		_assign_timer = HTF_ASSIGN_INTERVAL
		for i in flags.size():
			if int(flags[i].state) == FState.INBASE:
				_assign_flag(i)
	for i in flags.size():
		if Game.state != Game.State.PLAYING:
			return
		var f: Dictionary = flags[i]
		var st := int(f.state)
		if st == FState.CARRIED:
			var c = f.carrier
			if c == null or not is_instance_valid(c) or not c.alive:
				f.state = FState.DROPPED
				f.carrier = null
				f.timer = HTF_DROP_TIME
				if is_instance_valid(c):
					f.pos = c.global_position
				_announce("%s dropped the %s flag!" % [c.display_name if is_instance_valid(c) else "Someone", Modes.TEAM_NAMES[int(f.team)]], Color(1.0, 0.8, 0.4))
				continue
			f.pos = c.global_position
			continue
		if st == FState.DROPPED:
			f.timer -= delta
			if f.timer <= 0.0:
				f.state = FState.INBASE
				f.carrier = null
				f.pos = f.home
				f.timer = 0.0
				continue
			for c2 in Game.combatants:
				if not is_instance_valid(c2) or not c2.alive:
					continue
				if _flat_dist(c2.global_position, f.pos) > TOUCH_DIST:
					continue
				if int(c2.team) != int(f.team):
					var pts := 2 if _carrying_any(c2) else 1
					f.state = FState.INBASE
					f.carrier = null
					f.pos = f.home
					f.timer = 0.0
					scored.emit(int(c2.team), pts, c2, "%s hunted the %s flag!" % [c2.display_name, Modes.TEAM_NAMES[int(f.team)]])
					break
				else:
					f.state = FState.INBASE
					f.carrier = null
					f.pos = f.home
					f.timer = 0.0
					_announce("%s recovered the %s flag." % [c2.display_name, Modes.TEAM_NAMES[int(f.team)]], Modes.TEAM_COLORS[int(c2.team)])
					break


func _update_ktf(delta: float) -> void:
	var f: Dictionary = flags[_active_index]
	var st := int(f.state)
	if st == FState.CARRIED:
		var c = f.carrier
		if c == null or not is_instance_valid(c) or not c.alive:
			if is_instance_valid(c):
				f.pos = c.global_position
			_ktf_swap()
			return
		f.pos = c.global_position
		f.hold += delta
		if f.hold >= KTF_HOLD_TIME:
			var actor = c
			var team_id: int = int(c.team)
			var idx: int = _active_index
			_ktf_swap()
			scored.emit(team_id, 1, actor, "%s held the %s flag!" % [actor.display_name, Modes.TEAM_NAMES[int(flags[idx].team)]])
		return
	if st == FState.INBASE:
		for c2 in Game.combatants:
			if not is_instance_valid(c2) or not c2.alive:
				continue
			if _flat_dist(c2.global_position, f.pos) > TOUCH_DIST:
				continue
			f.state = FState.CARRIED
			f.carrier = c2
			f.hold = 0.0
			Sfx.play_at("misc/tick9", f.pos + Vector3(0, 1.0, 0), -4.0)
			_announce("%s took the %s flag!" % [c2.display_name, Modes.TEAM_NAMES[int(f.team)]], Modes.TEAM_COLORS[int(c2.team)])
			break


func _update_visuals() -> void:
	for f in flags:
		var node: Node3D = f.node
		if node == null:
			continue
		var st := int(f.state)
		if st == FState.IDLE:
			node.visible = false
			continue
		node.visible = true
		if st == FState.CARRIED and f.carrier != null and is_instance_valid(f.carrier):
			node.global_position = f.carrier.global_position + Vector3(0, 0.9, 0)
			node.scale = Vector3(0.55, 0.55, 0.55)
		else:
			node.global_position = f.pos
			node.scale = Vector3.ONE


func get_objective_for_bot(bot) -> Dictionary:
	if kind == "" or flags.is_empty():
		return {}
	if kind == "ctf":
		for i in flags.size():
			var f0: Dictionary = flags[i]
			if int(f0.state) == FState.CARRIED and f0.carrier == bot:
				return {"kind": "capture", "pos": flags[int(bot.team)].home, "flag_index": i}
		var own: Dictionary = flags[int(bot.team)]
		var enemy: Dictionary = flags[1 - int(bot.team)]
		if int(own.state) == FState.DROPPED:
			return {"kind": "return", "pos": own.pos, "flag_index": int(bot.team)}
		if int(enemy.state) == FState.CARRIED:
			var ec = enemy.carrier
			if ec != null and is_instance_valid(ec) and ec.alive:
				return {"kind": "chase", "pos": ec.global_position, "flag_index": 1 - int(bot.team)}
		if int(enemy.state) == FState.DROPPED:
			return {"kind": "steal", "pos": enemy.pos, "flag_index": 1 - int(bot.team)}
		return {"kind": "steal", "pos": enemy.home, "flag_index": 1 - int(bot.team)}
	if kind == "htf":
		var own2: Dictionary = flags[int(bot.team)]
		var enemy2: Dictionary = flags[1 - int(bot.team)]
		if int(enemy2.state) == FState.DROPPED:
			return {"kind": "hunt", "pos": enemy2.pos, "flag_index": 1 - int(bot.team)}
		if int(own2.state) == FState.DROPPED:
			return {"kind": "return", "pos": own2.pos, "flag_index": int(bot.team)}
		if int(own2.state) == FState.CARRIED and own2.carrier == bot:
			return {"kind": "hold", "pos": own2.flee_pos, "flag_index": int(bot.team)}
		if int(own2.state) == FState.CARRIED and own2.carrier != null and is_instance_valid(own2.carrier):
			return {"kind": "escort", "pos": own2.carrier.global_position, "flag_index": int(bot.team)}
		if int(enemy2.state) == FState.CARRIED and enemy2.carrier != null and is_instance_valid(enemy2.carrier):
			return {"kind": "chase", "pos": enemy2.carrier.global_position, "flag_index": 1 - int(bot.team)}
		return {"kind": "steal", "pos": enemy2.home, "flag_index": 1 - int(bot.team)}
	if kind == "ktf":
		var f: Dictionary = flags[_active_index]
		if int(f.state) == FState.CARRIED and f.carrier == bot:
			return {"kind": "hold", "pos": f.flee_pos, "flag_index": _active_index}
		return {"kind": "steal", "pos": f.pos if int(f.state) != FState.IDLE else f.home, "flag_index": _active_index}
	return {}


func status_lines() -> Array:
	var out: Array = []
	if kind == "" or flags.is_empty():
		return out
	for i in flags.size():
		var f: Dictionary = flags[i]
		var tname: String = Modes.TEAM_NAMES[int(f.team)]
		var st := int(f.state)
		if kind == "ktf":
			if i != _active_index:
				out.append(["%s flag: idle" % tname, Color(0.55, 0.6, 0.68)])
				continue
			if st == FState.CARRIED and f.carrier != null and is_instance_valid(f.carrier):
				out.append(["%s flag: %s (%.1fs / %.0fs)" % [tname, f.carrier.display_name, f.hold, KTF_HOLD_TIME], Modes.TEAM_COLORS[int(f.team)]])
			else:
				out.append(["%s flag: in play" % tname, Modes.TEAM_COLORS[int(f.team)]])
			continue
		if st == FState.CARRIED and f.carrier != null and is_instance_valid(f.carrier):
			out.append(["%s flag: carried by %s" % [tname, f.carrier.display_name], Modes.TEAM_COLORS[int(f.team)]])
		elif st == FState.DROPPED:
			out.append(["%s flag: dropped (%.0fs)" % [tname, f.timer], Color(1.0, 0.78, 0.35)])
		elif kind == "htf":
			out.append(["%s flag: waiting for carrier" % tname, Color(0.65, 0.7, 0.78)])
		else:
			out.append(["%s flag: home" % tname, Color(0.7, 0.78, 0.88)])
	return out
