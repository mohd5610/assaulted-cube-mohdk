class_name Combatant
extends CharacterBody3D
## Shared player/bot logic: movement, weapons, firing, reload, spread/recoil, AC damage & armour, pickups.

signal died(victim, killer, weapon_id, headshot, gibbed)
signal hit_confirm(headshot, killed)  # on shooter when shooter.is_player
signal damaged_fx(amount)             # on victim when victim.is_player

const GRAVITY := 18.0
const JUMP_VELOCITY := 6.4
const MOVE_SPEED := 6.5
const CROUCH_SPEED := 2.8
const EYE_STAND := 1.62
const EYE_CROUCH := 1.05
const HEAD_STAND := 1.56
const HEAD_CROUCH := 1.08
const BODY_RADIUS := 0.36
const BODY_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.25
const SWITCH_TIME := 0.22
const AKIMBO_TIME := 25.0
const SPAWN_PROTECT := 1.5
const RESPAWN_TIME := 2.5
const NUM_GUNS := 9

var display_name := "Player"
var team := 0
var is_player := false
var bot_index := -1

var alive := false
var health := 100
var armour := 0
var primary := Weapons.ASSAULT
var ammo: Array[int] = []
var mag: Array[int] = []
var current_weapon := Weapons.PISTOL
var last_weapon := Weapons.KNIFE
var akimbo := false
var akimbo_time := 0.0
var crouching := false
var scoped := false
var scope_time := 0.0

var fire_cooldown := 0.0
var switch_timer := 0.0
var reload_time_left := 0.0
var reload_total := 0.0
var reloading_weapon := -1
var spawn_protection := 0.0

var move_input := Vector3.ZERO
var want_jump := false
var firing_held := false

var aim_yaw := 0.0
var aim_pitch := 0.0

var frags := 0
var deaths := 0
var score := 0
var shots_fired := 0
var shots_hit := 0
var damage_dealt := 0

var burst_shots := 0
var last_shot_time := -10.0
var _empty_click_cd := 0.0
var _pain_cd := 0.0
var _just_jumped := false
var _shape_node: CollisionShape3D
var shape_height := BODY_HEIGHT


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(46.0)
	ammo.resize(NUM_GUNS)
	mag.resize(NUM_GUNS)
	ammo.fill(0)
	mag.fill(0)
	_shape_node = CollisionShape3D.new()
	_shape_node.name = "Shape"
	var cap := CapsuleShape3D.new()
	cap.radius = BODY_RADIUS
	cap.height = BODY_HEIGHT
	_shape_node.shape = cap
	_shape_node.position = Vector3(0, BODY_HEIGHT * 0.5, 0)
	add_child(_shape_node)
	_build_visual()


# ------------------------------------------------------------------ virtual hooks

func _build_visual() -> void:
	pass


func _on_spawn_visual() -> void:
	pass


func _on_death_visual() -> void:
	pass


func _on_weapon_changed() -> void:
	pass


func _on_fired(_weapon_id: int) -> void:
	pass


func _on_reload_started() -> void:
	pass


func _on_reload_finished() -> void:
	pass


func _on_damaged() -> void:
	pass


func _chosen_primary() -> int:
	return Weapons.ASSAULT


func spread_multiplier() -> float:
	return 1.0


# ------------------------------------------------------------------ helpers

func get_eye_pos() -> Vector3:
	return global_position + Vector3(0, eye_height(), 0)


func eye_height() -> float:
	return EYE_CROUCH if crouching else EYE_STAND


func get_head_threshold() -> float:
	return global_position.y + (HEAD_CROUCH if crouching else HEAD_STAND)


func get_aim_dir() -> Vector3:
	var cp := cos(aim_pitch)
	return Vector3(-sin(aim_yaw) * cp, sin(aim_pitch), -cos(aim_yaw) * cp).normalized()


func forward_flat() -> Vector3:
	return Vector3(-sin(aim_yaw), 0.0, -cos(aim_yaw))


func _muzzle_pos(base_dir: Vector3) -> Vector3:
	var right := Vector3(cos(aim_yaw), 0.0, -sin(aim_yaw))
	return get_eye_pos() + base_dir * 0.55 + right * 0.13 + Vector3(0, -0.1, 0)


func get_accuracy() -> float:
	if shots_fired <= 0:
		return 0.0
	return clampf(float(shots_hit) / float(shots_fired) * 100.0, 0.0, 100.0)


func _set_crouch_collider(on: bool) -> void:
	var target_h := CROUCH_HEIGHT if on else BODY_HEIGHT
	if is_equal_approx(shape_height, target_h) or _shape_node == null:
		return
	shape_height = target_h
	var cap := _shape_node.shape as CapsuleShape3D
	if cap != null:
		cap.height = target_h
	_shape_node.position.y = target_h * 0.5


# ------------------------------------------------------------------ weapon rules

func slot_weapon(slot: int) -> int:
	var m := Game.mode
	match slot:
		Weapons.SLOT_PRIMARY:
			if bool(m.get("knife_only", false)):
				return Weapons.KNIFE
			if bool(m.get("osok", false)):
				return Weapons.SNIPER
			if bool(m.get("no_primary", false)):
				return Weapons.PISTOL
			return primary
		Weapons.SLOT_PISTOL:
			if bool(m.get("knife_only", false)) or bool(m.get("osok", false)):
				return -1
			if akimbo:
				return Weapons.AKIMBO
			return Weapons.PISTOL
		Weapons.SLOT_GRENADE:
			if ammo[Weapons.GRENADE] > 0:
				return Weapons.GRENADE
			return -1
		Weapons.SLOT_KNIFE:
			return Weapons.KNIFE
	return -1


func can_select(id: int) -> bool:
	if id < 0 or id >= NUM_GUNS:
		return false
	var m := Game.mode
	if bool(m.get("knife_only", false)):
		return id == Weapons.KNIFE
	if bool(m.get("osok", false)):
		return id == Weapons.SNIPER or id == Weapons.KNIFE
	if bool(m.get("no_primary", false)) and Weapons.is_primary(id):
		return false
	match id:
		Weapons.AKIMBO:
			return akimbo
		Weapons.PISTOL, Weapons.KNIFE:
			return true
		Weapons.GRENADE:
			return ammo[Weapons.GRENADE] > 0
		_:
			return id == primary and not bool(m.get("no_primary", false))


func weapon_cycle_list() -> Array[int]:
	var out: Array[int] = []
	for slot in [Weapons.SLOT_PRIMARY, Weapons.SLOT_PISTOL, Weapons.SLOT_GRENADE, Weapons.SLOT_KNIFE]:
		var w := slot_weapon(slot)
		if w >= 0 and not (w in out) and can_select(w):
			out.append(w)
	return out


func select_weapon(id: int) -> bool:
	if not alive:
		return false
	if reload_time_left > 0.0 or switch_timer > 0.0:
		return false
	if not can_select(id):
		return false
	if id == current_weapon:
		return false
	last_weapon = current_weapon
	current_weapon = id
	switch_timer = SWITCH_TIME
	scoped = false
	scope_time = 0.0
	burst_shots = 0
	firing_held = false
	reloading_weapon = -1
	reload_time_left = 0.0
	_on_weapon_changed()
	return true


func select_slot(slot: int) -> bool:
	var w := slot_weapon(slot)
	if w < 0:
		return false
	return select_weapon(w)


func cycle_weapon(dir: int) -> bool:
	var list := weapon_cycle_list()
	if list.size() <= 1:
		return false
	var idx := list.find(current_weapon)
	if idx < 0:
		idx = 0
		if dir < 0:
			idx = list.size()
	for step in list.size():
		idx = (idx + (1 if dir >= 0 else -1) + list.size()) % list.size()
		var w := list[idx]
		if w != current_weapon and select_weapon(w):
			return true
	return false


func last_weapon_switch() -> bool:
	var w := last_weapon
	if w == Weapons.AKIMBO and not akimbo:
		w = Weapons.PISTOL
	if w == Weapons.GRENADE and ammo[Weapons.GRENADE] <= 0:
		w = Weapons.PISTOL
	if can_select(w):
		return select_weapon(w)
	return false


func start_reload() -> bool:
	if not alive:
		return false
	if reload_time_left > 0.0 or switch_timer > 0.0:
		return false
	var w := current_weapon
	if not Weapons.is_reloadable(w):
		return false
	var def := Weapons.get_def(w)
	if mag[w] >= int(def.mag_size):
		return false
	if ammo[w] <= 0:
		return false
	reloading_weapon = w
	reload_total = float(def.reload_time)
	reload_time_left = reload_total
	burst_shots = 0
	var snd := str(def.reload_sound)
	if snd != "":
		Sfx.play_at(snd, global_position + Vector3(0, 1.4, 0), -4.0)
	_on_reload_started()
	return true


func _finish_reload() -> void:
	var w := reloading_weapon
	reloading_weapon = -1
	reload_time_left = 0.0
	reload_total = 0.0
	if w < 0 or not alive:
		return
	if w == current_weapon:
		var def := Weapons.get_def(w)
		var need := int(def.mag_size) - mag[w]
		var take := mini(need, ammo[w])
		mag[w] += take
		ammo[w] -= take
	_on_reload_finished()


func _expire_akimbo() -> void:
	akimbo = false
	akimbo_time = 0.0
	ammo[Weapons.AKIMBO] = 0
	mag[Weapons.AKIMBO] = 0
	if reloading_weapon == Weapons.AKIMBO:
		reloading_weapon = -1
		reload_time_left = 0.0
		reload_total = 0.0
	if current_weapon == Weapons.AKIMBO and alive:
		last_weapon = Weapons.KNIFE
		current_weapon = Weapons.PISTOL
		switch_timer = SWITCH_TIME
		scoped = false
		_on_weapon_changed()


# ------------------------------------------------------------------ spawn / death

func respawn_state() -> void:
	var m := Game.mode
	health = 100
	armour = 0
	akimbo = false
	akimbo_time = 0.0
	for i in NUM_GUNS:
		ammo[i] = 0
		mag[i] = 0
	reloading_weapon = -1
	reload_time_left = 0.0
	reload_total = 0.0
	fire_cooldown = 0.0
	_switch_reset()
	burst_shots = 0
	firing_held = false
	scoped = false
	scope_time = 0.0
	crouching = false
	_empty_click_cd = 0.0
	var knife_only := bool(m.get("knife_only", false))
	var osok := bool(m.get("osok", false))
	var no_primary := bool(m.get("no_primary", false))
	if knife_only:
		primary = Weapons.KNIFE
	elif osok:
		primary = Weapons.SNIPER
	elif no_primary:
		primary = Weapons.PISTOL
	else:
		primary = _chosen_primary()
		if not Weapons.is_primary(primary):
			primary = Weapons.ASSAULT
	if not knife_only and not osok:
		var pdef := Weapons.get_def(Weapons.PISTOL)
		mag[Weapons.PISTOL] = int(pdef.mag_size)
		ammo[Weapons.PISTOL] = int(pdef.ammo_start)
	if primary == Weapons.KNIFE:
		mag[Weapons.KNIFE] = 1
		ammo[Weapons.KNIFE] = 1
	elif primary != Weapons.PISTOL:
		var pd := Weapons.get_def(primary)
		mag[primary] = int(pd.mag_size)
		ammo[primary] = int(pd.ammo_start)
	if osok:
		health = 1
	if bool(m.get("survivor", false)):
		health = 100
		armour = 100
		ammo[Weapons.GRENADE] = 2
	current_weapon = primary
	last_weapon = Weapons.KNIFE
	spawn_protection = SPAWN_PROTECT


func _switch_reset() -> void:
	switch_timer = 0.0


func respawn_at(pos: Vector3, yaw: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	aim_yaw = yaw
	aim_pitch = 0.0
	rotation.y = yaw
	respawn_state()
	alive = true
	collision_layer = 2
	collision_mask = 1
	shape_height = -1.0
	_set_crouch_collider(false)
	_on_spawn_visual()


func take_damage(amount: int, weapon_id: int, attacker, hit_pos: Vector3, headshot: bool = false, gib: bool = false) -> int:
	if not alive:
		return 0
	if attacker != null and attacker != self and Game.are_friends(self, attacker):
		return 0
	if spawn_protection > 0.0 and attacker != self:
		return 0
	var def := Weapons.get_def(weapon_id)
	var dealt := 0
	if amount >= 99999:
		dealt = health
		armour = 0
		health = 0
	else:
		var dmg := amount
		# AC entity.h dodamage(): 4-level tiered armour absorb, integer math
		var ad := 0
		if armour > 75:
			ad = int(4.0 / 25.0 * float(armour)) + 25
		elif armour > 50:
			ad = int(4.0 / 25.0 * float(armour)) + 25
		elif armour > 25:
			ad = int(17.0 / 25.0 * float(armour)) - 1
		else:
			ad = int(16.0 / 25.0 * float(armour))
		var ra := int(float(ad) * float(dmg) / 100.0)
		var rd := ra - int(float(ra) * float(def.piercing) / 100.0)
		armour = maxi(0, armour - ra)
		dmg -= rd
		dealt = clampi(dmg, 0, health)
		health -= dmg
	if attacker != null and attacker != self and is_instance_valid(attacker):
		attacker.damage_dealt += dealt
	if attacker != null and attacker != self and attacker.is_player and attacker != self:
		attacker.hit_confirm.emit(headshot, health <= 0)
	if health <= 0:
		health = 0
		_die(attacker, weapon_id, headshot, gib)
	else:
		if _pain_cd <= 0.0 and dealt > 0:
			_pain_cd = 0.35
			Sfx.play_at("player/pain%d" % (randi() % 6 + 1), global_position + Vector3(0, 1.4, 0), -8.0, randf_range(0.95, 1.05))
		_on_damaged()
	if self.is_player and dealt > 0 and alive:
		damaged_fx.emit(dealt)
	elif self.is_player and dealt > 0 and not alive:
		damaged_fx.emit(dealt)
	return dealt


func _die(killer, weapon_id: int, headshot: bool, gib: bool) -> void:
	alive = false
	deaths += 1
	health = 0
	firing_held = false
	reloading_weapon = -1
	reload_time_left = 0.0
	reload_total = 0.0
	scoped = false
	scope_time = 0.0
	crouching = false
	shape_height = -1.0
	_set_crouch_collider(false)
	velocity = Vector3.ZERO
	shape_height = BODY_HEIGHT
	collision_layer = 0
	collision_mask = 0
	if Game.flags != null and Game.flags.has_method("on_combatant_died"):
		Game.flags.on_combatant_died(self, weapon_id, gib)
	if Game.effects != null:
		Game.effects.death_burst(global_position + Vector3(0, 1.1, 0), Color(0.8, 0.1, 0.1))
	Sfx.play_at("player/die%d" % (randi() % 2 + 1), global_position + Vector3(0, 1.2, 0), -2.0, randf_range(0.95, 1.05))
	_on_death_visual()
	died.emit(self, killer, weapon_id, headshot, gib)


# ------------------------------------------------------------------ pickups

func _switch_to_akimbo_now() -> void:
	if not alive:
		return
	reloading_weapon = -1
	reload_time_left = 0.0
	reload_total = 0.0
	last_weapon = current_weapon
	current_weapon = Weapons.AKIMBO
	switch_timer = SWITCH_TIME
	burst_shots = 0
	firing_held = false
	scoped = false
	_on_weapon_changed()


func give_pickup(type: String) -> bool:
	var changed := false
	match type:
		"health":
			if health < 100:
				health = mini(100, health + 33)
				changed = true
			_on_damaged()
		"helmet":
			if armour < 100:
				armour = mini(100, armour + 25)
				changed = true
			_on_damaged()
		"armour":
			if armour < 100:
				armour = mini(100, armour + 50)
				changed = true
			_on_damaged()
		"clips":
			var pdef := Weapons.get_def(Weapons.PISTOL)
			if ammo[Weapons.PISTOL] < int(pdef.ammo_max):
				ammo[Weapons.PISTOL] = mini(int(pdef.ammo_max), ammo[Weapons.PISTOL] + int(pdef.ammo_add))
				changed = true
			if akimbo:
				var adef := Weapons.get_def(Weapons.AKIMBO)
				if ammo[Weapons.AKIMBO] < int(adef.ammo_max):
					ammo[Weapons.AKIMBO] = mini(int(adef.ammo_max), ammo[Weapons.AKIMBO] + int(adef.ammo_add))
					changed = true
		"ammo":
			if bool(Game.mode.get("no_primary", false)):
				return give_pickup("clips")
			if primary != Weapons.PISTOL and primary != Weapons.KNIFE:
				var def := Weapons.get_def(primary)
				if ammo[primary] < int(def.ammo_max):
					ammo[primary] = mini(int(def.ammo_max), ammo[primary] + int(def.ammo_add))
					changed = true
		"grenade":
			var gmax := int(Weapons.get_def(Weapons.GRENADE).ammo_max)
			if ammo[Weapons.GRENADE] < gmax:
				ammo[Weapons.GRENADE] = mini(gmax, ammo[Weapons.GRENADE] + 1)
				changed = true
		"akimbo":
			if not akimbo:
				akimbo = true
				akimbo_time = AKIMBO_TIME
				mag[Weapons.AKIMBO] = int(Weapons.get_def(Weapons.AKIMBO).mag_size)
				ammo[Weapons.AKIMBO] = int(Weapons.get_def(Weapons.AKIMBO).ammo_start)
				changed = true
				if current_weapon == Weapons.PISTOL:
					_switch_to_akimbo_now()
	return changed


# ------------------------------------------------------------------ input actions

func press_fire() -> void:
	if not alive:
		return
	firing_held = true
	if fire_cooldown <= 0.0 and switch_timer <= 0.0 and reload_time_left <= 0.0:
		_do_fire()


func release_fire() -> void:
	firing_held = false


func quick_nade() -> bool:
	if not alive or ammo[Weapons.GRENADE] <= 0:
		return false
	if reload_time_left > 0.0 or switch_timer > 0.0 or fire_cooldown > 0.0:
		return false
	_throw_grenade()
	return true


func _empty_click() -> void:
	if _empty_click_cd > 0.0:
		return
	_empty_click_cd = 0.35
	fire_cooldown = 0.3
	Sfx.play_at("weapon/clip_empty", global_position + Vector3(0, 1.4, 0), -8.0)


func _do_fire() -> void:
	var w := current_weapon
	var def := Weapons.get_def(w)
	if fire_cooldown > 0.0 or switch_timer > 0.0 or reload_time_left > 0.0:
		return
	if w == Weapons.GRENADE:
		if ammo[Weapons.GRENADE] <= 0:
			_empty_click()
			return
		_throw_grenade()
		return
	if w == Weapons.KNIFE:
		_melee_attack(def)
		return
	if mag[w] <= 0:
		_empty_click()
		if bool(Game.settings.get("auto_reload", true)) and ammo[w] > 0:
			start_reload()
		return
	mag[w] -= 1
	fire_cooldown = float(def.attack_delay)
	shots_fired += 1
	if Game.match_time - last_shot_time > 0.4:
		burst_shots = 0
	last_shot_time = Game.match_time
	burst_shots += 1
	_fire_weapon(w, def)
	var snd := str(def.fire_sound)
	if snd != "":
		Sfx.play_at(snd, global_position + Vector3(0, 1.4, 0), 0.0, randf_range(0.96, 1.04))
	if Game.main != null and Game.main.has_method("report_noise"):
		Game.main.report_noise(self)
	_on_fired(w)
	if mag[w] <= 0 and ammo[w] > 0 and bool(Game.settings.get("auto_reload", true)):
		start_reload()


func _current_spread(def: Dictionary) -> float:
	var base := float(def.spread)
	if bool(def.scope):
		var scoped_spread := float(def.get("spread_scoped", 0.03))
		if scoped:
			var settle := clampf(scope_time / 0.18, 0.0, 1.0)
			return lerpf(base, scoped_spread, settle)
		return base
	var grow := float(def.get("spread_grow", 0.0))
	if grow > 0.0 and burst_shots > 1:
		var extra := minf(float(burst_shots - 1) * grow, maxf(0.0, float(def.get("spread_max", base)) - base))
		return base + extra
	return base


func _spread_dir(base_dir: Vector3, spread_deg: float) -> Vector3:
	if spread_deg <= 0.0001:
		return base_dir
	var up := Vector3.UP
	if absf(base_dir.dot(up)) > 0.98:
		up = Vector3.RIGHT
	var right := base_dir.cross(up).normalized()
	var up2 := right.cross(base_dir).normalized()
	var ang := randf() * TAU
	var rad := sqrt(randf()) * tan(deg_to_rad(spread_deg))
	return (base_dir + right * cos(ang) * rad + up2 * sin(ang) * rad).normalized()


func _cast_hitscan(origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var exclude: Array[RID] = [get_rid()]
	var to := origin + dir * max_range
	for i in 5:
		var q := PhysicsRayQueryParameters3D.create(origin, to, 3, exclude)
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var res := space.intersect_ray(q)
		if res.is_empty():
			return {}
		var col = res.get("collider")
		if col is Combatant:
			var v: Combatant = col
			if not v.alive or Game.are_friends(self, v):
				exclude.append(v.get_rid())
				continue
		return res
	return {}


func _falloff(dist: float) -> float:
	if dist <= 8.0:
		return 1.0
	return clampf(1.0 - (dist - 8.0) / 40.0, 0.4, 1.0)


func _fire_weapon(w: int, def: Dictionary) -> void:
	var eye := get_eye_pos()
	var base_dir := get_aim_dir()
	var spread := _current_spread(def) * spread_multiplier()
	var pellets := int(def.get("pellets", 1))
	var max_range := float(def.get("range", 120.0))
	var muzzle := _muzzle_pos(base_dir)
	var tracer_end := eye + base_dir * max_range
	var close_bonus_pending := float(def.get("close_bonus", 0.0))
	var close_range := float(def.get("close_range", 5.5))
	var hit_any := false
	var any_head := false
	var any_kill := false
	for i in pellets:
		var dir := _spread_dir(base_dir, spread)
		var res := _cast_hitscan(eye, dir, max_range)
		if res.is_empty():
			continue
		var end_pos: Vector3 = res.position
		if i == 0:
			tracer_end = end_pos
		var col = res.collider
		if col is Combatant:
			var victim: Combatant = col
			var dist := eye.distance_to(end_pos)
			var dmg := float(def.damage)
			var headshot := end_pos.y >= victim.get_head_threshold()
			if w == Weapons.SNIPER and headshot:
				dmg *= 3.0
			if bool(def.get("falloff", false)):
				dmg *= _falloff(dist)
			if close_bonus_pending > 0.0 and dist <= close_range:
				dmg += close_bonus_pending
				close_bonus_pending = 0.0
			var dealt := victim.take_damage(int(ceil(dmg)), w, self, end_pos, headshot, w == Weapons.SNIPER and headshot)
			if dealt > 0:
				hit_any = true
				if headshot:
					any_head = true
				if not victim.alive:
					any_kill = true
				if Game.effects != null:
					Game.effects.impact(end_pos, -dir, "blood")
		else:
			if Game.effects != null:
				var n: Vector3 = res.get("normal", Vector3.UP)
				Game.effects.impact(end_pos, n, "world")
	if hit_any:
		shots_hit += 1
	if Game.effects != null:
		Game.effects.tracer(muzzle, tracer_end, Color(1.0, 0.9, 0.55))
		Game.effects.muzzle_flash(muzzle, base_dir)
	if any_head or any_kill:
		pass


func _melee_attack(def: Dictionary) -> void:
	var eye := get_eye_pos()
	var base_dir := get_aim_dir()
	var max_range := float(def.range)
	fire_cooldown = float(def.attack_delay)
	shots_fired += 1
	var end_pos := eye + base_dir * max_range
	var best: Dictionary = {}
	var best_dist := 999.0
	for dir in [base_dir, base_dir.rotated(Vector3.UP, 0.07), base_dir.rotated(Vector3.UP, -0.07)]:
		var res := _cast_hitscan(eye, dir, max_range)
		if res.is_empty():
			continue
		var col = res.get("collider")
		if col is Combatant:
			var d := eye.distance_to(res.position)
			if d < best_dist:
				best_dist = d
				best = res
	var hit_any := false
	if not best.is_empty():
		var victim: Combatant = best.collider
		end_pos = best.position
		var headshot := end_pos.y >= victim.get_head_threshold()
		var dealt := victim.take_damage(int(def.damage), Weapons.KNIFE, self, end_pos, headshot, true)
		hit_any = dealt > 0
		if hit_any and Game.effects != null:
			Game.effects.impact(end_pos, -base_dir, "blood")
		if hit_any and not victim.alive and Game.effects != null:
			Game.effects.death_burst(end_pos, Color(0.8, 0.1, 0.1))
	else:
		var res2 := _cast_hitscan(eye, base_dir, max_range)
		if not res2.is_empty():
			end_pos = res2.position
			if Game.effects != null:
				var n: Vector3 = res2.get("normal", Vector3.UP)
				Game.effects.impact(end_pos, n, "world")
	if hit_any:
		shots_hit += 1
	Sfx.play_at(str(def.fire_sound), global_position + Vector3(0, 1.4, 0), -2.0, randf_range(0.95, 1.05))
	if Game.effects != null:
		Game.effects.tracer(eye + base_dir * 0.35, end_pos, Color(0.9, 0.95, 1.0))
	if Game.main != null and Game.main.has_method("report_noise"):
		Game.main.report_noise(self, 0.4)
	_on_fired(Weapons.KNIFE)


func _throw_grenade() -> void:
	var def := Weapons.get_def(Weapons.GRENADE)
	ammo[Weapons.GRENADE] = maxi(0, ammo[Weapons.GRENADE] - 1)
	fire_cooldown = float(def.attack_delay)
	shots_fired += 1
	Sfx.play_at("weapon/grenade_pull", global_position + Vector3(0, 1.4, 0), -4.0)
	var eye := get_eye_pos()
	var dir := get_aim_dir()
	var right := Vector3(cos(aim_yaw), 0.0, -sin(aim_yaw))
	var start := eye + dir * 0.45 + right * 0.18 + Vector3(0, -0.12, 0)
	var vel := dir * float(def.get("throw_speed", 15.0)) + Vector3.UP * 3.2 + Vector3(velocity.x, 0.0, velocity.z) * 0.5
	vel = vel.limit_length(19.0)
	spawn_grenade(start, vel, self, float(def.get("fuse", 2.0)))
	if Game.main != null and Game.main.has_method("report_noise"):
		Game.main.report_noise(self, 0.5)
	_on_fired(Weapons.GRENADE)
	if ammo[Weapons.GRENADE] <= 0 and current_weapon == Weapons.GRENADE:
		var list := weapon_cycle_list()
		var target := Weapons.KNIFE
		for w in list:
			if w != Weapons.GRENADE:
				target = w
				break
		last_weapon = Weapons.GRENADE
		current_weapon = target
		switch_timer = SWITCH_TIME
		_on_weapon_changed()


func spawn_grenade(pos: Vector3, vel: Vector3, thrower, fuse: float = 2.0) -> void:
	var g := GrenadeProjectile.new()
	var parent: Node = get_parent()
	if Game.main != null and Game.main.world != null:
		parent = Game.main.world
	if parent == null:
		return
	parent.add_child(g)
	g.global_position = pos
	g.setup(thrower, vel, fuse)


# ------------------------------------------------------------------ per-frame shared logic

func _tick_timers(delta: float) -> void:
	spawn_protection = maxf(0.0, spawn_protection - delta)
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	switch_timer = maxf(0.0, switch_timer - delta)
	_empty_click_cd = maxf(0.0, _empty_click_cd - delta)
	_pain_cd = maxf(0.0, _pain_cd - delta)
	if reload_time_left > 0.0:
		reload_time_left -= delta
		if reload_time_left <= 0.0:
			_finish_reload()
	if alive and akimbo:
		akimbo_time -= delta
		if akimbo_time <= 0.0:
			_expire_akimbo()
	if alive and scoped:
		scope_time += delta
	else:
		scope_time = 0.0
	if alive and firing_held:
		var def := Weapons.get_def(current_weapon)
		if bool(def.auto) and fire_cooldown <= 0.0 and switch_timer <= 0.0 and reload_time_left <= 0.0:
			_do_fire()


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	if not alive:
		move_input = Vector3.ZERO
		want_jump = false
		return
	if crouching != is_equal_approx(shape_height, CROUCH_HEIGHT):
		_set_crouch_collider(crouching)
	var speed := CROUCH_SPEED if crouching else MOVE_SPEED
	var target := move_input * speed
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var accel := 70.0 if is_on_floor() else 16.0
	hv = hv.move_toward(target, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	_just_jumped = false
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = 0.0
		if want_jump and not crouching:
			velocity.y = JUMP_VELOCITY
			_just_jumped = true
	else:
		velocity.y -= GRAVITY * delta
	want_jump = false
	move_and_slide()
	if global_position.y < -8.0:
		global_position.y = 0.1
		velocity = Vector3.ZERO
