class_name Bot
extends Combatant
## Bot: perception, skill-based aiming, AStar3D pathing, combat movement, pickups, mode objectives.

var skill: Dictionary = {}
var skill_idx := 2
var bot_primary := Weapons.ASSAULT

# visuals
var _body: Node3D
var _hp_bar: MeshInstance3D
var _hp_mat: StandardMaterial3D
var _weapon_mesh: MeshInstance3D
var _name_label: Label3D

# perception
var target: Combatant = null
var target_visible := false
var last_seen_pos := Vector3.ZERO
var last_seen_time := -100.0
var heard_pos := Vector3.ZERO
var heard_time := -100.0
var react_timer := 0.0

# thinking
var _scan_timer := 0.0
var _objective_timer := 0.0
var _repath_timer := 0.0
var _path: PackedVector3Array = PackedVector3Array()
var _path_idx := 0
var goal_pos := Vector3.ZERO
var goal_kind := ""
var _goal_pickup: Pickup = null
var _patrol_timer := 0.0
var _investigate_timer := 0.0

# movement
var _strafe_dir := 1.0
var _strafe_timer := 0.0
var _stuck_time := 0.0
var _last_pos := Vector3.ZERO
var _unstick_timer := 0.0
var _unstick_dir := Vector3.ZERO

# aim / fire
var _wobble := Vector2.ZERO
var _wobble_timer := 0.0
var _nade_cd := 0.0


func setup(name_: String, team_: int, skill_i: int, primary_id: int, idx: int) -> void:
	display_name = name_
	team = team_
	skill_idx = clampi(skill_i, 0, BotSkills.SKILLS.size() - 1)
	skill = BotSkills.get_skill(skill_idx)
	bot_primary = primary_id
	bot_index = idx
	is_player = false


func _chosen_primary() -> int:
	return bot_primary


func spread_multiplier() -> float:
	if skill.is_empty():
		return 1.0
	return float(skill.get("spread_mult", 1.0))


# ------------------------------------------------------------------ visuals

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _build_visual() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	var team_col: Color = Modes.TEAM_COLORS[team % 2]
	var dark := team_col.darkened(0.45)
	var skin := Color(0.86, 0.68, 0.55)
	var m_dark := Materials.flat(dark, false)
	var m_team := Materials.flat(team_col, false)
	var m_skin := Materials.flat(skin, false)
	_add_box(_body, Vector3(0.17, 0.78, 0.2), Vector3(-0.12, 0.39, 0), m_dark)
	_add_box(_body, Vector3(0.17, 0.78, 0.2), Vector3(0.12, 0.39, 0), m_dark)
	_add_box(_body, Vector3(0.52, 0.64, 0.3), Vector3(0, 1.12, 0), m_team)
	_add_box(_body, Vector3(0.4, 0.34, 0.33), Vector3(0, 1.18, 0), m_dark)
	_add_box(_body, Vector3(0.28, 0.28, 0.28), Vector3(0, 1.62, 0), m_skin)
	_add_box(_body, Vector3(0.32, 0.12, 0.32), Vector3(0, 1.77, 0), m_dark)
	_add_box(_body, Vector3(0.13, 0.5, 0.15), Vector3(-0.33, 1.15, -0.05), m_team)
	_add_box(_body, Vector3(0.13, 0.5, 0.15), Vector3(0.33, 1.15, -0.05), m_team)
	_weapon_mesh = MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(0.08, 0.1, 0.62)
	_weapon_mesh.mesh = wm
	_weapon_mesh.material_override = Materials.flat(Color(0.12, 0.12, 0.14), false)
	_weapon_mesh.position = Vector3(0.22, 1.18, -0.38)
	_body.add_child(_weapon_mesh)
	_name_label = Label3D.new()
	_name_label.text = display_name
	_name_label.font_size = 44
	_name_label.pixel_size = 0.004
	_name_label.position = Vector3(0, 2.14, 0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.modulate = team_col.lightened(0.35)
	_name_label.outline_size = 8
	_name_label.outline_modulate = Color(0, 0, 0, 0.9)
	_name_label.no_depth_test = true
	_body.add_child(_name_label)
	_hp_bar = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.8, 0.09)
	_hp_bar.mesh = qm
	_hp_mat = StandardMaterial3D.new()
	_hp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_mat.albedo_color = Color(0.25, 0.95, 0.3)
	_hp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_mat.billboard_keep_scale = true
	_hp_mat.no_depth_test = true
	_hp_bar.material_override = _hp_mat
	_hp_bar.position = Vector3(0, 1.98, 0)
	_hp_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(_hp_bar)
	_refresh_hp_bar()


func _refresh_hp_bar() -> void:
	if _hp_bar == null or _hp_mat == null:
		return
	var frac := clampf(float(health) / 100.0, 0.0, 1.0)
	_hp_bar.visible = alive and frac < 0.999
	_hp_bar.scale = Vector3(maxf(frac, 0.08), 1.0, 1.0)
	_hp_mat.albedo_color = Color(1.0 - frac * 0.75, 0.25 + frac * 0.68, 0.25)


func _refresh_weapon_mesh() -> void:
	if _weapon_mesh == null:
		return
	var bm := _weapon_mesh.mesh as BoxMesh
	var size := Vector3(0.08, 0.1, 0.62)
	match current_weapon:
		Weapons.KNIFE:
			size = Vector3(0.04, 0.06, 0.34)
		Weapons.PISTOL, Weapons.AKIMBO:
			size = Vector3(0.06, 0.1, 0.28)
		Weapons.SNIPER:
			size = Vector3(0.07, 0.09, 1.0)
		Weapons.SHOTGUN:
			size = Vector3(0.08, 0.1, 0.82)
		Weapons.SUBGUN:
			size = Vector3(0.07, 0.1, 0.52)
		Weapons.GRENADE:
			size = Vector3(0.12, 0.12, 0.12)
		_:
			size = Vector3(0.08, 0.1, 0.7)
	if bm != null:
		bm.size = size
		_weapon_mesh.position = Vector3(0.22, 1.18, -0.3 - size.z * 0.35)


func _on_spawn_visual() -> void:
	target = null
	target_visible = false
	last_seen_time = -100.0
	heard_time = -100.0
	react_timer = 0.0
	_path = PackedVector3Array()
	_path_idx = 0
	_repath_timer = 0.0
	goal_kind = ""
	_goal_pickup = null
	_objective_timer = randf() * 0.4
	_scan_timer = randf() * 0.2
	_patrol_timer = 0.0
	_stuck_time = 0.0
	_last_pos = global_position
	_strafe_timer = 0.0
	_nade_cd = randf_range(1.0, 4.0)
	firing_held = false
	_investigate_timer = 0.0
	aim_pitch = 0.0
	if _body != null:
		_body.visible = true
	_refresh_hp_bar()
	_refresh_weapon_mesh()


func _on_death_visual() -> void:
	firing_held = false
	if _body != null:
		_body.visible = false


func _on_weapon_changed() -> void:
	_refresh_weapon_mesh()


func _on_damaged() -> void:
	_refresh_hp_bar()


# ------------------------------------------------------------------ main loop

func _physics_process(delta: float) -> void:
	if not alive:
		move_input = Vector3.ZERO
		return
	_nade_cd = maxf(0.0, _nade_cd - delta)
	_ai_think(delta)
	_ai_aim(delta)
	_ai_move(delta)
	super._physics_process(delta)
	rotation.y = aim_yaw


func hear_noise(pos: Vector3, shooter) -> void:
	if not alive or shooter == null or shooter == self:
		return
	if shooter is Combatant and not shooter.alive:
		return
	var d := global_position.distance_to(pos)
	if d > float(skill.get("hearing", 10.0)) * 1.4:
		return
	heard_pos = pos
	heard_time = Game.match_time
	_investigate_timer = 2.5


func _eye() -> Vector3:
	return global_position + Vector3(0, EYE_STAND, 0)


func _ai_think(delta: float) -> void:
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = 0.18 + randf() * 0.06
		_scan_enemies()
	_objective_timer -= delta
	if _objective_timer <= 0.0:
		_objective_timer = 0.7
		_update_objective()
	_patrol_timer = maxf(0.0, _patrol_timer - delta)
	_investigate_timer = maxf(0.0, _investigate_timer - delta)
	_wobble_timer -= delta
	if _wobble_timer <= 0.0:
		_wobble_timer = 0.45 + randf() * 0.5
		var e := deg_to_rad(float(skill.get("aim_error", 3.0)))
		_wobble = Vector2(randf_range(-e, e), randf_range(-e, e))


func _scan_enemies() -> void:
	var eye := _eye()
	var my_fwd := forward_flat()
	var best: Combatant = null
	var best_score := 1e9
	var now := Game.match_time
	var half_fov := deg_to_rad(float(skill.get("fov", 100.0)) * 0.5)
	var detect := float(skill.get("detect_range", 40.0))
	for c in Game.combatants:
		if c == self or not is_instance_valid(c) or not c.alive:
			continue
		if Game.are_friends(self, c):
			continue
		var enemy: Combatant = c
		var to: Vector3 = enemy.global_position - global_position
		var dist := Vector2(to.x, to.z).length()
		var is_known := enemy == target
		if dist > detect and not is_known:
			continue
		if dist > detect * 1.4:
			continue
		var in_fov := false
		if dist > 0.01:
			var flat := Vector3(to.x, 0.0, to.z) / dist
			in_fov = my_fwd.angle_to(flat) <= half_fov
		if not in_fov and dist > 5.0 and not is_known:
			continue
		if not in_fov and dist > 5.0 and is_known and now - last_seen_time > 1.5:
			continue
		var chest := enemy.global_position + Vector3(0, enemy.eye_height() * 0.8, 0)
		if not (Game.arena.has_los(eye, chest) or Game.arena.has_los(eye, enemy.get_eye_pos())):
			continue
		var sc := dist
		if is_known and target_visible:
			sc -= 4.0
		elif is_known and now - last_seen_time < 1.0:
			sc -= 2.0
		if sc < best_score:
			best_score = sc
			best = enemy
	if best != null:
		var was_visible := target_visible and target == best
		if not was_visible:
			react_timer = float(skill.get("reaction", 0.3)) * randf_range(0.85, 1.25)
		target = best
		target_visible = true
		last_seen_pos = best.global_position
		last_seen_time = now
		_investigate_timer = 0.0
	else:
		target_visible = false
		if target != null:
			if not is_instance_valid(target) or not target.alive or Game.are_friends(self, target):
				target = null
			elif now - last_seen_time > 5.0:
				target = null


func _find_needed_pickup() -> Pickup:
	var best: Pickup = null
	var best_d := 1e9
	var need_clips := ammo[Weapons.PISTOL] < 30
	var need_ammo := primary != Weapons.PISTOL and primary != Weapons.KNIFE and ammo[primary] < int(Weapons.get_def(primary).ammo_max) * 0.6
	var need_health := health <= 75
	var need_armour := armour <= 50
	for p in Game.pickups:
		if not is_instance_valid(p) or not p.active:
			continue
		var want := false
		match p.type:
			"health":
				want = need_health
			"armour", "helmet":
				want = need_armour
			"ammo":
				want = need_ammo
			"clips":
				want = need_clips
			"grenade":
				want = ammo[Weapons.GRENADE] < 2
			"akimbo":
				want = not akimbo
		if not want:
			continue
		var d := global_position.distance_to(p.global_position)
		if d > 34.0 or d < best_d:
			if d > 34.0:
				continue
			best_d = d
			best = p
	return best


func _update_objective() -> void:
	var m := Game.mode
	var has_flags := str(m.get("flags", "")) != ""
	if has_flags and Game.flags != null:
		var obj: Dictionary = Game.flags.get_objective_for_bot(self)
		if not obj.is_empty() and str(obj.get("kind", "")) != "":
			goal_kind = str(obj.kind)
			goal_pos = obj.pos
			_goal_pickup = null
			return
	if not bool(m.get("no_items", false)):
		var p := _find_needed_pickup()
		if p != null and randf() < float(skill.get("pickup_seek", 0.5)):
			_goal_pickup = p
			goal_kind = "pickup"
			goal_pos = p.global_position
			return
	_goal_pickup = null
	if target != null and target_visible and is_instance_valid(target) and target.alive:
		goal_kind = "combat"
		return
	if target != null and Game.match_time - last_seen_time < 4.0:
		goal_kind = "investigate"
		goal_pos = last_seen_pos
		return
	if _investigate_timer > 0.0 and Game.match_time - heard_time < 3.0:
		goal_kind = "investigate"
		goal_pos = heard_pos
		return
	if goal_kind == "patrol" and _patrol_timer > 0.0 and global_position.distance_to(goal_pos) > 2.0:
		return
	goal_kind = "patrol"
	goal_pos = Game.arena.random_point(global_position, 9.0)
	_patrol_timer = 8.0


func _preferred_range() -> float:
	var r := 12.0
	match current_weapon:
		Weapons.KNIFE:
			r = 1.6
		Weapons.GRENADE:
			r = 9.0
		Weapons.SHOTGUN:
			r = 5.5
		Weapons.SUBGUN:
			r = 9.0
		Weapons.ASSAULT:
			r = 12.0
		Weapons.CARBINE:
			r = 17.0
		Weapons.SNIPER:
			r = 28.0
		Weapons.PISTOL:
			r = 10.0
		Weapons.AKIMBO:
			r = 7.0
	var aggr := float(skill.get("aggression", 0.7))
	return r * (0.8 + 0.3 * aggr)


func _combat_move(delta: float) -> void:
	var to_t: Vector3 = target.global_position - global_position
	to_t.y = 0.0
	var d := to_t.length()
	if d < 0.05:
		return
	var dir_t := to_t / d
	var pref := _preferred_range()
	_strafe_timer -= delta
	if _strafe_timer <= 0.0 or is_on_wall():
		_strafe_timer = randf_range(0.8, 2.2)
		if randf() < 0.6:
			_strafe_dir = -_strafe_dir
	var side := Vector3(-dir_t.z, 0.0, dir_t.x) * _strafe_dir
	var mv := Vector3.ZERO
	if d > pref + 2.0:
		mv = dir_t + side * 0.25
	elif d < pref - 3.0 and pref > 3.0:
		mv = -dir_t * 0.8 + side * 0.5
	else:
		mv = side * 0.9 + dir_t * 0.15
		if d > pref + 0.5:
			mv += dir_t * 0.5
	move_input = mv.normalized() if mv.length() > 1.0 else mv


func _goal_move(delta: float) -> void:
	if goal_kind == "" or goal_kind == "combat":
		return
	if goal_kind == "pickup" and (not is_instance_valid(_goal_pickup) or not _goal_pickup.active):
		goal_kind = ""
		_goal_pickup = null
		return
	var g := goal_pos
	if goal_kind == "hold" and global_position.distance_to(g) < 1.6:
		move_input = Vector3.ZERO
		return
	_repath_timer -= delta
	if _path.is_empty() or _path_idx >= _path.size() or _repath_timer <= 0.0:
		_repath_timer = 0.8
		_path = Game.arena.find_path(global_position, g)
		_path_idx = 0
		if _path.size() > 0:
			var first := _path[0]
			if Vector2(first.x - global_position.x, first.z - global_position.z).length() < 1.2:
				_path_idx = 1
	while _path_idx < _path.size():
		var wp := _path[_path_idx]
		var flat := Vector3(wp.x - global_position.x, 0.0, wp.z - global_position.z)
		if flat.length() < 0.55:
			_path_idx += 1
		else:
			move_input = flat.normalized()
			return
	var gflat := Vector3(g.x - global_position.x, 0.0, g.z - global_position.z)
	if gflat.length() > 0.7:
		move_input = gflat.normalized()
	else:
		move_input = Vector3.ZERO
		if goal_kind == "patrol":
			_patrol_timer = 0.0


func _ai_move(delta: float) -> void:
	move_input = Vector3.ZERO
	_unstick_timer = maxf(0.0, _unstick_timer - delta)
	if _unstick_timer > 0.0:
		move_input = _unstick_dir
	else:
		if target != null and target_visible and is_instance_valid(target) and target.alive:
			_combat_move(delta)
		else:
			_goal_move(delta)
	_stuck_time += delta
	if _stuck_time >= 0.8:
		var moved := global_position.distance_to(_last_pos)
		_last_pos = global_position
		_stuck_time = 0.0
		if move_input.length() > 0.2 and moved < 0.45:
			_path = PackedVector3Array()
			_path_idx = 0
			_repath_timer = 0.0
			_strafe_dir = -_strafe_dir
			want_jump = is_on_floor()
			var side := Vector3(move_input.z, 0.0, -move_input.x) * _strafe_dir
			if side.length() < 0.05:
				side = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
			_unstick_dir = side.normalized()
			_unstick_timer = 0.45
			if goal_kind == "patrol":
				_patrol_timer = 0.0


func _ai_aim(delta: float) -> void:
	react_timer = maxf(0.0, react_timer - delta)
	var eye := _eye()
	var combat := target != null and target_visible and is_instance_valid(target) and target.alive
	var have_aim := false
	var want_point := Vector3.ZERO
	if combat:
		var t: Combatant = target
		var aim_y: float = t.global_position.y + t.eye_height() * 0.8
		want_point = Vector3(t.global_position.x, aim_y, t.global_position.z)
		var predict := float(skill.get("predict", 0.0))
		if predict > 0.0:
			var dist_t := eye.distance_to(want_point)
			want_point += Vector3(t.velocity.x, 0.0, t.velocity.z) * (dist_t / 90.0) * predict * 2.0
		have_aim = true
	elif goal_kind == "investigate":
		want_point = goal_pos + Vector3(0, 1.3, 0)
		have_aim = true
	elif goal_kind == "pickup" and is_instance_valid(_goal_pickup):
		want_point = _goal_pickup.global_position + Vector3(0, 0.8, 0)
		have_aim = true
	var ts := float(skill.get("turn_speed", 5.0))
	if have_aim:
		var to := want_point - eye
		var flat_d := Vector2(to.x, to.z).length()
		var d_yaw := atan2(-to.x, -to.z) + _wobble.x
		var d_pitch := atan2(to.y, maxf(flat_d, 0.05)) + _wobble.y
		var diff := wrapf(d_yaw - aim_yaw, -PI, PI)
		aim_yaw = wrapf(aim_yaw + clampf(diff, -ts * delta, ts * delta), -PI, PI)
		aim_pitch = clampf(aim_pitch + clampf(d_pitch - aim_pitch, -ts * delta, ts * delta), -1.2, 1.2)
	elif move_input.length() > 0.2:
		var d_yaw2 := atan2(-move_input.x, -move_input.z)
		var diff2 := wrapf(d_yaw2 - aim_yaw, -PI, PI)
		aim_yaw = wrapf(aim_yaw + clampf(diff2, -ts * 0.6 * delta, ts * 0.6 * delta), -PI, PI)
		aim_pitch = lerpf(aim_pitch, 0.0, clampf(4.0 * delta, 0.0, 1.0))
	else:
		aim_yaw = wrapf(aim_yaw + sin(Game.match_time * 0.7 + float(bot_index)) * 0.5 * delta, -PI, PI)
		aim_pitch = lerpf(aim_pitch, 0.0, clampf(4.0 * delta, 0.0, 1.0))

	_ai_weapon_management(combat)
	if not alive:
		return
	if combat and react_timer <= 0.0:
		var t2: Combatant = target
		var aim_pt: Vector3 = t2.global_position + Vector3(0, t2.eye_height() * 0.8, 0)
		var dir_to := (aim_pt - eye).normalized()
		var dist2 := eye.distance_to(aim_pt)
		var def := Weapons.get_def(current_weapon)
		var ang := get_aim_dir().angle_to(dir_to)
		var tol := deg_to_rad(clampf(2.0 + dist2 * 0.12, 2.0, 9.0))
		var wrange := 120.0
		if current_weapon == Weapons.KNIFE:
			wrange = 2.0
		elif current_weapon == Weapons.SHOTGUN:
			wrange = 22.0
		elif current_weapon == Weapons.PISTOL or current_weapon == Weapons.AKIMBO:
			wrange = 45.0
		elif current_weapon == Weapons.GRENADE:
			wrange = 0.0
		var can_now := dist2 <= wrange and ang <= tol and switch_timer <= 0.0 and reload_time_left <= 0.0
		if can_now:
			if bool(def.auto):
				if not firing_held:
					press_fire()
			else:
				if fire_cooldown <= 0.0:
					press_fire()
					release_fire()
		elif firing_held:
			release_fire()
		if _nade_cd <= 0.0 and ammo[Weapons.GRENADE] > 0 and dist2 > 8.0 and dist2 < 24.0:
			if randf() < float(skill.get("nade_chance", 0.15)) * delta * 0.6:
				_throw_nade_at(t2.global_position + Vector3(0, 0.3, 0))
	elif firing_held:
		release_fire()


func _ai_weapon_management(combat: bool) -> void:
	if reload_time_left > 0.0 or switch_timer > 0.0:
		return
	var w := current_weapon
	if w == Weapons.GRENADE:
		if ammo[Weapons.GRENADE] <= 0:
			_switch_best_weapon()
		return
	if w == Weapons.KNIFE:
		if combat and target != null and target_visible and is_instance_valid(target):
			if global_position.distance_to(target.global_position) > 6.0:
				_switch_best_weapon()
		return
	if not Weapons.is_reloadable(w):
		return
	var def := Weapons.get_def(w)
	if mag[w] <= 0:
		if ammo[w] > 0:
			start_reload()
		else:
			_switch_best_weapon()
		return
	if not combat and mag[w] < int(def.mag_size) * 0.5 and ammo[w] > 0:
		start_reload()


func _switch_best_weapon() -> void:
	if switch_timer > 0.0 or reload_time_left > 0.0:
		return
	for w in [primary, Weapons.AKIMBO, Weapons.PISTOL, Weapons.KNIFE]:
		var wid := int(w)
		if wid == current_weapon:
			continue
		if not can_select(wid):
			continue
		if wid != Weapons.KNIFE and mag[wid] + ammo[wid] <= 0:
			continue
		if select_weapon(wid):
			return


func _throw_nade_at(point: Vector3) -> void:
	if ammo[Weapons.GRENADE] <= 0 or _nade_cd > 0.0:
		return
	var eye := _eye()
	var flat := Vector3(point.x - eye.x, 0.0, point.z - eye.z)
	var dist := flat.length()
	if dist < 3.0:
		return
	var t_flight := clampf(dist / 13.0, 0.7, 1.8)
	var g := GRAVITY
	var vel := Vector3(flat.x / t_flight, (point.y - eye.y + 0.5 * g * t_flight * t_flight) / t_flight, flat.z / t_flight)
	ammo[Weapons.GRENADE] -= 1
	_nade_cd = 6.0
	fire_cooldown = maxf(fire_cooldown, 0.5)
	Sfx.play_at("weapon/grenade_pull", global_position + Vector3(0, 1.4, 0), -4.0)
	spawn_grenade(eye + flat.normalized() * 0.4 + Vector3(0, -0.1, 0), vel, self, 2.0)
	if current_weapon == Weapons.GRENADE and ammo[Weapons.GRENADE] <= 0:
		_switch_best_weapon()
