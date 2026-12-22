class_name TestRunner
extends Node
## Automated test suite, run with:  godot --headless --path . --fixed-fps 60 -- --autotest

var main: AcMain
var passed := 0
var failed := 0
var failures: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


func check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passed += 1
		print("[PASS] ", name)
	else:
		failed += 1
		failures.append(name)
		print("[FAIL] ", name, ("  :: " + detail) if detail != "" else "")


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


# ------------------------------------------------------------------ helpers

func _add_dummy(team_: int, pos: Vector3) -> Bot:
	var b := Bot.new()
	b.setup("Dummy%d" % main.combatants.size(), team_, 4, Weapons.ASSAULT, 50 + main.combatants.size())
	main.world.add_child(b)
	main.combatants.append(b)
	main.bots.append(b)
	b.died.connect(main._on_combatant_died)
	b.set_physics_process(false)
	b.set_process(false)
	b.respawn_at(Vector3(pos.x, 0.05, pos.z), 0.0)
	b.spawn_protection = 0.0
	return b


func _remove_dummy(d: Bot) -> void:
	main.respawn_timers.erase(d)
	main.combatants.erase(d)
	main.bots.erase(d)
	if is_instance_valid(d):
		d.queue_free()


func _place_for_shot(cells: int) -> Dictionary:
	var arena: Arena = main.arena
	for cz in arena.rows:
		for cx in arena.cols:
			if not arena.is_walkable(cx, cz):
				continue
			var clear := true
			for k in range(1, cells + 1):
				if not arena.is_walkable(cx + k, cz):
					clear = false
					break
			if not clear:
				continue
			var pos: Vector3 = arena.cell_world(cx, cz)
			var target: Vector3 = arena.cell_world(cx + cells, cz)
			var bad := false
			for pk in arena.pickups:
				if pk.global_position.distance_to(pos) < 1.4 or pk.global_position.distance_to(target) < 1.4:
					bad = true
					break
			if bad:
				continue
			var eye: Vector3 = Vector3(pos.x, 0.05 + Combatant.EYE_STAND, pos.z)
			var chest: Vector3 = Vector3(target.x, 0.05 + 1.0, target.z)
			var flat: float = Vector2(target.x - pos.x, target.z - pos.z).length()
			return {
				"ok": true, "pos": Vector3(pos.x, 0.05, pos.z), "target": Vector3(target.x, 0.05, target.z),
				"yaw": Arena.yaw_towards(pos, target), "pitch": atan2(chest.y - eye.y, flat)
			}
	return {"ok": false}


func _start(cfg: Dictionary) -> void:
	var base := {"bots": 0, "skill": 0, "primary_key": "assault", "score_limit": 50, "time_limit": 600}
	for k in cfg.keys():
		base[k] = cfg[k]
	main.start_match(base)
	await frames(1)


# ------------------------------------------------------------------ suite

func _run() -> void:
	await frames(3)
	main = get_parent() as AcMain
	check(main != null, "main node present")
	if main == null:
		_finish()
		return
	await _test_data()
	await _test_maps_and_arena()
	await _test_spawn_state()
	await _test_weapons()
	await _test_reload_and_switch()
	await _test_mode_rules()
	await _test_damage_and_armour()
	await _test_pickups_and_akimbo()
	await _test_grenade()
	await _test_all_modes_start()
	await _test_dm_limit_and_rematch()
	await _test_tdm_friendly_fire()
	await _test_ctf()
	await _test_htf()
	await _test_ktf()
	await _test_round_mode()
	await _test_time_limit()
	await _test_bot_ai()
	await _test_ui_and_pause()
	await _test_settings()
	await _test_assets()
	_finish()


func _finish() -> void:
	print("")
	print("==================================================")
	print("AUTOTEST RESULT: %d passed, %d failed" % [passed, failed])
	if failed > 0:
		print("FAILED CHECKS:")
		for f in failures:
			print("  - ", f)
	else:
		print("AUTOTEST PASSED: %d/%d" % [passed, passed])
	print("==================================================")
	get_tree().paused = false
	get_tree().quit(0 if failed == 0 else 1)


# ------------------------------------------------------------------ tests

func _test_data() -> void:
	check(Weapons.DATA.size() == 9, "9 weapons defined")
	check(Modes.DATA.size() == 14, "14 game modes defined")
	check(BotSkills.SKILLS.size() == 5, "5 bot skills defined")
	check(Maps.DATA.size() >= 3, "3+ maps defined")
	check(Weapons.PRIMARY_KEYS.size() == 5, "5 primary weapons")
	var ids_ok := true
	for w in Weapons.DATA:
		if Weapons.id_from_key(str(w.key)) != int(w.id):
			ids_ok = false
	check(ids_ok, "weapon key/id roundtrip")
	check(Weapons.primary_id_from_key("sniper") == Weapons.SNIPER, "primary id from key")
	var mode_ids := {}
	for m in Modes.DATA:
		mode_ids[str(m.id)] = true
	check(mode_ids.has("dm") and mode_ids.has("ctf") and mode_ids.has("ktf") and mode_ids.has("osok") and mode_ids.has("lss"), "mode ids present")
	check(str(Modes.get_mode("nope").id) == "dm", "unknown mode falls back to dm")
	check(str(Maps.get_map("nope").id) == Maps.DEFAULT_MAP, "unknown map falls back to default")


func _test_maps_and_arena() -> void:
	check(str(Maps.get_map("ac_godot_arena").id) == "ac_godot_arena", "map lookup by id")
	for mid in ["ac_godot_arena", "ac_godot_depot", "ac_godot_dunes"]:
		await _start({"mode_id": "dm", "map_id": mid})
		var a: Arena = main.arena
		var ok_spawns: bool = a.spawns[0].size() >= 4 and a.spawns[1].size() >= 4
		check(ok_spawns, "map %s spawns" % mid)
		check(a.pickups.size() >= 10, "map %s pickups (%d)" % [mid, a.pickups.size()])
		var path: PackedVector3Array = a.find_path(a.spawns[0][0], a.spawns[1][0])
		check(path.size() >= 2, "map %s AStar path between spawns (%d pts)" % [mid, path.size()])
		var walkable := 0
		for cz in a.rows:
			for cx in a.cols:
				if a.is_walkable(cx, cz):
					walkable += 1
		check(walkable > 80, "map %s walkable cells (%d)" % [mid, walkable])
		check(a.has_los(a.spawns[0][0] + Vector3(0, 1.6, 0), a.spawns[0][0] + Vector3(0, 2.5, 0)), "map %s LOS open above spawn" % mid)


func _test_spawn_state() -> void:
	await _start({"mode_id": "dm"})
	var p: Player = main.player
	check(p != null and p.alive, "player spawned alive")
	check(p.health == 100 and p.armour == 0, "player starts with 100 health, 0 armour")
	check(p.primary == Weapons.ASSAULT and p.current_weapon == Weapons.ASSAULT, "player default primary assault")
	check(p.mag[Weapons.ASSAULT] == 20 and p.ammo[Weapons.ASSAULT] == 40, "assault ammo 20/40 (AC ammostats)")
	check(p.mag[Weapons.PISTOL] == 10 and p.ammo[Weapons.PISTOL] == 50, "pistol ammo 10/50")
	check(p.ammo[Weapons.GRENADE] == 0, "no grenades at spawn")
	check(p.cam != null and p.viewmodel != null, "player camera and viewmodel built")
	await frames(20)
	check(p.is_on_floor(), "player rests on floor after spawn")
	check(main.bots.size() == 0, "bots=0 honored")
	for i in 6:
		await _start({"mode_id": "dm", "bots": 5, "primary_key": "sniper"})
		if i == 0:
			check(main.bots.size() == 5 and p != main.player, "5 bots spawned")
	check(main.player.primary == Weapons.SNIPER, "config primary sniper applied")
	check(main.bots[0].team == 0 and main.bots[1].team == 1, "FFA bot teams assigned")
	var seen := {}
	for b in main.bots:
		seen[b.display_name] = true
	check(seen.size() == 5, "bot names unique")


func _test_weapons() -> void:
	var plan := [
		[Weapons.KNIFE, 1], [Weapons.PISTOL, 2], [Weapons.SHOTGUN, 2], [Weapons.SUBGUN, 2],
		[Weapons.ASSAULT, 2], [Weapons.AKIMBO, 2], [Weapons.CARBINE, 3], [Weapons.SNIPER, 5],
	]
	for entry in plan:
		var w: int = int(entry[0])
		var cells: int = int(entry[1])
		await _start({"mode_id": "dm", "score_limit": 80})
		var spot := _place_for_shot(cells)
		if not bool(spot.get("ok", false)):
			check(false, "weapon %d find open lane" % w)
			continue
		var p: Player = main.player
		p.global_position = spot.pos
		p.velocity = Vector3.ZERO
		p.aim_yaw = float(spot.yaw)
		p.aim_pitch = float(spot.pitch)
		p.rotation.y = p.aim_yaw
		var d: Bot = _add_dummy(1, spot.target)
		var def := Weapons.get_def(w)
		p.ammo.fill(0)
		p.mag.fill(0)
		if w == Weapons.KNIFE:
			p.mag[w] = 1
			p.ammo[w] = 1
		else:
			p.mag[w] = int(def.mag_size)
			p.ammo[w] = int(def.mag_size) * 2
		p.current_weapon = w
		p.last_weapon = Weapons.KNIFE
		p.akimbo = (w == Weapons.AKIMBO)
		p.akimbo_time = 25.0 if p.akimbo else 0.0
		p.switch_timer = 0.0
		p.fire_cooldown = 0.0
		p.reload_time_left = 0.0
		p.reload_total = 0.0
		p.reloading_weapon = -1
		p.burst_shots = 0
		p.firing_held = false
		p.spawn_protection = 0.0
		p.scoped = (w == Weapons.SNIPER)
		p.scope_time = 1.0 if p.scoped else 0.0
		p.viewmodel.set_weapon(w)
		await frames(1)
		var before_hp: int = d.health
		var before_shots: int = p.shots_fired
		var before_mag: int = p.mag[w]
		var is_auto: bool = bool(def.auto)
		p.press_fire()
		if is_auto:
			await frames(20)
			p.release_fire()
		else:
			p.release_fire()
			await frames(2)
		var dmg_done: int = before_hp - d.health
		var hit_ok := false
		match w:
			Weapons.KNIFE:
				hit_ok = (d.health == 50)
			Weapons.SNIPER:
				hit_ok = (dmg_done >= 80) or not d.alive
			_:
				hit_ok = dmg_done > 0 or not d.alive
		check(hit_ok, "weapon %s hits target (dmg %d, hp %d)" % [str(def.key), dmg_done, d.health])
		check(p.shots_fired > before_shots, "weapon %s counts shot" % str(def.key))
		if is_auto:
			check(p.mag[w] < before_mag, "weapon %s consumes ammo (%d->%d)" % [str(def.key), before_mag, p.mag[w]])
		elif w == Weapons.KNIFE:
			check(p.mag[w] == before_mag, "knife does not consume ammo")
		else:
			check(p.mag[w] == before_mag - 1, "weapon %s consumes 1 ammo (%d->%d)" % [str(def.key), before_mag, p.mag[w]])
		_remove_dummy(d)
	# shotgun close-range bonus vs far falloff sanity
	check(float(Weapons.get_def(Weapons.SHOTGUN).close_bonus) > 0.0, "shotgun close bonus defined")
	check(int(Weapons.get_def(Weapons.SHOTGUN).pellets) == 12, "shotgun 12 pellets")


func _test_reload_and_switch() -> void:
	await _start({"mode_id": "dm"})
	var p: Player = main.player
	p.spawn_protection = 0.0
	p.aim_pitch = 1.2
	p.press_fire()
	p.release_fire()
	await frames(2)
	check(p.mag[Weapons.ASSAULT] == 19, "assault shot uses 1 round")
	check(p.start_reload(), "reload starts")
	check(p.reload_time_left > 0.0, "reload timer running")
	p.aim_pitch = 0.0
	await frames(135)
	check(p.mag[Weapons.ASSAULT] == 20, "reload fills magazine")
	check(p.ammo[Weapons.ASSAULT] == 39, "reload draws from reserve (%d)" % p.ammo[Weapons.ASSAULT])
	check(p.select_slot(Weapons.SLOT_PISTOL), "switch to pistol")
	check(p.current_weapon == Weapons.PISTOL, "current weapon pistol")
	check(not p.select_slot(Weapons.SLOT_KNIFE), "switch blocked during switch delay")
	await frames(20)
	check(p.select_slot(Weapons.SLOT_KNIFE), "switch to knife")
	check(p.current_weapon == Weapons.KNIFE, "current weapon knife")
	check(not p.start_reload(), "knife cannot reload")
	await frames(20)
	check(p.select_slot(Weapons.SLOT_PRIMARY), "switch back to primary")
	check(p.current_weapon == Weapons.ASSAULT, "current weapon assault")
	check(not p.select_slot(Weapons.SLOT_GRENADE), "grenade slot empty without grenades")
	await frames(20)
	check(p.cycle_weapon(1), "weapon cycle works")
	check(p.current_weapon == Weapons.PISTOL, "cycle moved to pistol")
	await frames(20)
	check(p.last_weapon_switch(), "last weapon switch works")
	check(p.current_weapon == Weapons.ASSAULT, "last weapon switch returns to assault")
	await frames(20)
	p.mag[Weapons.ASSAULT] = 0
	p.ammo[Weapons.ASSAULT] = 10
	p.fire_cooldown = 0.0
	p.current_weapon = Weapons.ASSAULT
	p.press_fire()
	p.release_fire()
	check(p.reload_time_left > 0.0, "auto-reload starts when empty")
	# cancel reload on switch
	check(not p.select_slot(Weapons.SLOT_PISTOL), "cannot switch while reloading")


func _test_mode_rules() -> void:
	await _start({"mode_id": "pf"})
	var p: Player = main.player
	check(p.primary == Weapons.PISTOL and p.current_weapon == Weapons.PISTOL, "PF starts with pistol")
	check(p.mag[Weapons.PISTOL] == 10 and p.ammo[Weapons.PISTOL] == 50, "PF pistol ammo")
	check(not p.can_select(Weapons.ASSAULT) and not p.can_select(Weapons.SUBGUN), "PF blocks primaries")
	check(p.can_select(Weapons.PISTOL) and p.can_select(Weapons.KNIFE), "PF allows pistol and knife")
	var ammo_pickups := 0
	for pk in main.arena.pickups:
		if pk.type == "ammo":
			ammo_pickups += 1
	check(ammo_pickups == 0, "PF converts ammo pickups to clips")
	await _start({"mode_id": "osok"})
	p = main.player
	check(p.health == 1, "OSOK 1 health")
	check(p.current_weapon == Weapons.SNIPER and p.primary == Weapons.SNIPER, "OSOK starts with sniper")
	check(not p.can_select(Weapons.PISTOL), "OSOK blocks pistol")
	check(p.ammo[Weapons.GRENADE] == 0, "OSOK no grenades")
	check(main.arena.pickups.size() == 0, "OSOK no pickups")
	await _start({"mode_id": "lss"})
	p = main.player
	check(p.current_weapon == Weapons.KNIFE and p.primary == Weapons.KNIFE, "LSS starts with knife")
	check(not p.can_select(Weapons.PISTOL) and not p.can_select(Weapons.SNIPER), "LSS knife only")
	check(main.arena.pickups.size() == 0, "LSS no pickups")
	await _start({"mode_id": "surv"})
	p = main.player
	check(p.health == 100 and p.armour == 100, "SURV 100 health + 100 armour")
	check(p.ammo[Weapons.GRENADE] == 2, "SURV 2 grenades")
	check(main.arena.pickups.size() == 0, "SURV no pickups")
	await _start({"mode_id": "tosok"})
	p = main.player
	check(p.health == 1 and p.current_weapon == Weapons.SNIPER, "tOSOK rules")
	await _start({"mode_id": "tlss"})
	p = main.player
	check(p.current_weapon == Weapons.KNIFE, "tLSS knife only")


func _test_damage_and_armour() -> void:
	await _start({"mode_id": "dm"})
	var p: Player = main.player
	p.spawn_protection = 1.0
	var d0: int = p.take_damage(50, Weapons.PISTOL, null, p.global_position)
	check(d0 == 0 and p.health == 100, "spawn protection blocks damage")
	p.spawn_protection = 0.0
	p.health = 100
	p.armour = 100
	var d1: int = p.take_damage(50, Weapons.PISTOL, null, p.global_position)
	check(p.health == 70 and p.armour == 80 and d1 == 30, "AC armour math: 100 armour + 50 pistol dmg -> hp 70, ar 80")
	p.health = 100
	p.armour = 100
	p.take_damage(50, Weapons.CARBINE, null, p.global_position)
	check(p.health == 62 and p.armour == 80, "AC piercing: carbine 40%% piercing -> hp 62, ar 80")
	p.health = 100
	p.armour = 100
	p.take_damage(50, Weapons.KNIFE, null, p.global_position)
	check(p.health == 50 and p.armour == 80, "AC piercing: knife 100% piercing -> hp 50, ar 80 (armour still drains)")
	p.health = 100
	p.armour = 25
	p.take_damage(40, Weapons.PISTOL, null, p.global_position)
	check(p.armour == 19, "armour <=25 depletes correctly (25 -> 19, ar %d)" % p.armour)
	p.health = 30
	p.armour = 0
	p.take_damage(100, Weapons.PISTOL, null, p.global_position)
	check(not p.alive and p.deaths == 1, "lethal damage kills and counts death")
	await frames(2)
	check(main.respawn_timers.has(p), "dead player gets respawn timer")
	main.respawn_timers[p] = 0.05
	await frames(6)
	check(p.alive and p.health == 100 and p.armour == 0, "player respawns after timer")


func _test_pickups_and_akimbo() -> void:
	await _start({"mode_id": "dm", "primary_key": "assault"})
	var p: Player = main.player
	check(main.arena.pickups.size() >= 10, "DM has pickups")
	var hp_pickup: Pickup = null
	for pk in main.arena.pickups:
		if pk.type == "health":
			hp_pickup = pk
			break
	check(hp_pickup != null, "health pickup exists")
	if hp_pickup != null:
		p.global_position = hp_pickup.global_position + Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
		p.health = 40
		await frames(4)
		check(p.health == 73, "health pickup heals +33 (hp %d)" % p.health)
		check(not hp_pickup.active, "pickup becomes inactive")
		check(hp_pickup.timer > 14.0, "pickup respawn timer set")
		p.global_position = main.arena.spawns[1][0] + Vector3(0, 0.05, 0)
		await frames(3)
		hp_pickup.timer = 0.05
		await frames(8)
		check(hp_pickup.active, "pickup respawns")
	# direct pickup effects
	p.health = 90
	p.give_pickup("health")
	check(p.health == 100, "health caps at 100")
	p.armour = 0
	p.give_pickup("armour")
	check(p.armour == 50, "armour pickup +50")
	p.give_pickup("helmet")
	check(p.armour == 75, "helmet pickup +25")
	p.give_pickup("armour")
	check(p.armour == 100, "armour caps at 100")
	p.ammo[Weapons.PISTOL] = 10
	p.give_pickup("clips")
	check(p.ammo[Weapons.PISTOL] == 30, "clips +20 pistol ammo")
	p.ammo[p.primary] = 0
	p.give_pickup("ammo")
	check(p.ammo[p.primary] == 40, "ammo pickup adds primary ammo (%d)" % p.ammo[p.primary])
	p.ammo[Weapons.GRENADE] = 0
	p.give_pickup("grenade")
	check(p.ammo[Weapons.GRENADE] == 1, "grenade pickup +1")
	# akimbo pickup
	p.current_weapon = Weapons.PISTOL
	p.switch_timer = 0.0
	p.fire_cooldown = 0.0
	p.reload_time_left = 0.0
	var ok: bool = p.give_pickup("akimbo")
	check(ok and p.akimbo, "akimbo pickup activates akimbo")
	check(p.current_weapon == Weapons.AKIMBO, "akimbo auto-switches from pistol")
	check(p.mag[Weapons.AKIMBO] == 20 and p.ammo[Weapons.AKIMBO] == 80, "akimbo ammo 20/80")
	check(p.can_select(Weapons.AKIMBO), "akimbo selectable")
	await frames(20)
	p.akimbo_time = 0.05
	await frames(8)
	check(not p.akimbo, "akimbo expires after timer")
	check(p.current_weapon == Weapons.PISTOL, "akimbo expiry returns to pistol")
	check(not p.can_select(Weapons.AKIMBO), "akimbo no longer selectable")


func _test_grenade() -> void:
	await _start({"mode_id": "dm", "score_limit": 80})
	var p: Player = main.player
	p.spawn_protection = 0.0
	var spot := _place_for_shot(4)
	var d: Bot = _add_dummy(1, spot.target)
	# deterministic falloff: blast 8 m from dummy center -> 200*(1-0.8)=40 damage
	var blast_pos: Vector3 = d.global_position + Vector3(0, 1.0, 0) + Vector3(8.0, 0.0, 0)
	var g: GrenadeProjectile = GrenadeProjectile.new()
	main.world.add_child(g)
	g.global_position = blast_pos
	g.setup(null, Vector3(0, 0.01, 0), 0.15)
	await frames(25)
	check(d.health == 60, "grenade falloff: 8 m -> 40 damage (hp %d, alive %s)" % [d.health, str(d.alive)])
	# player-thrown grenade damages enemy
	_remove_dummy(d)
	await _start({"mode_id": "dm", "score_limit": 80})
	p = main.player
	p.spawn_protection = 0.0
	spot = _place_for_shot(2)
	p.global_position = spot.pos
	p.velocity = Vector3.ZERO
	p.aim_yaw = float(spot.yaw)
	p.aim_pitch = float(spot.pitch) + 0.12
	p.rotation.y = p.aim_yaw
	d = _add_dummy(1, spot.target)
	p.ammo[Weapons.GRENADE] = 2
	p.current_weapon = Weapons.GRENADE
	p.fire_cooldown = 0.0
	p.switch_timer = 0.0
	var threw: bool = p.quick_nade()
	check(threw and p.ammo[Weapons.GRENADE] == 1, "quick grenade throws and consumes ammo")
	var hurt := false
	for i in 220:
		await get_tree().physics_frame
		if d.health < 100 or not d.alive:
			hurt = true
			break
	check(hurt, "thrown grenade damages enemy (hp %d, alive %s)" % [d.health, str(d.alive)])
	_remove_dummy(d)
	# self-kill at close range
	await _start({"mode_id": "dm", "score_limit": 80})
	p = main.player
	p.spawn_protection = 0.0
	var sg: GrenadeProjectile = GrenadeProjectile.new()
	main.world.add_child(sg)
	sg.global_position = p.global_position + Vector3(0, 0.6, 0)
	sg.setup(p, Vector3.ZERO, 0.15)
	await frames(30)
	check(not p.alive and p.deaths == 1, "grenade within 2 m kills the thrower")
	check(p.score == 0, "self-kill does not award score")


func _test_all_modes_start() -> void:
	for m in Modes.DATA:
		var mid := str(m.id)
		await _start({"mode_id": mid, "bots": 2, "skill": 0, "score_limit": int(m.score_limit)})
		var p: Player = main.player
		var ok_state: bool = Game.state == Game.State.PLAYING and p != null and p.alive and main.bots.size() == 2 and Game.mode.id == mid
		check(ok_state, "mode %s starts" % mid)
		var team_mode: bool = bool(m.team)
		check(Game.are_friends(p, main.bots[0]) == false, "mode %s bot0 is enemy" % mid)
		check(Game.are_friends(p, main.bots[1]) == team_mode, "mode %s bot1 friendship == team flag" % mid)
		if team_mode:
			check(p.team == 0 and int(main.bots[0].team) == 1, "mode %s team ids" % mid)
		else:
			check(p.team == 0 and int(main.bots[0].team) == 0 and int(main.bots[1].team) == 1, "mode %s ffa ids" % mid)
		if bool(m.no_items):
			check(main.arena.pickups.size() == 0, "mode %s has no pickups" % mid)
		else:
			check(main.arena.pickups.size() > 0, "mode %s has pickups" % mid)
		if str(m.flags) != "":
			check(main.flags != null and main.flags.kind == str(m.flags), "mode %s flag manager active" % mid)
		else:
			check(main.flags == null, "mode %s no flag manager" % mid)
		if bool(m.rounds):
			check(main.round_active and main.round_num == 1, "mode %s round 1 active" % mid)
		if bool(m.knife_only):
			check(p.current_weapon == Weapons.KNIFE and p.primary == Weapons.KNIFE, "mode %s knife only" % mid)
		elif bool(m.osok):
			check(p.current_weapon == Weapons.SNIPER and p.health == 1, "mode %s osok loadout" % mid)
		elif bool(m.no_primary):
			check(p.current_weapon == Weapons.PISTOL and p.primary == Weapons.PISTOL and not p.can_select(Weapons.ASSAULT), "mode %s pistol only" % mid)
		if bool(m.survivor):
			check(p.armour == 100 and p.ammo[Weapons.GRENADE] == 2, "mode %s survivor loadout" % mid)
		if bool(m.no_primary):
			var has_ammo := false
			for pk in main.arena.pickups:
				if pk.type == "ammo":
					has_ammo = true
			check(not has_ammo, "mode %s ammo pickups converted to clips" % mid)
	# make sure a fresh DM can start afterwards
	await _start({"mode_id": "dm"})
	check(Game.state == Game.State.PLAYING, "match restarts after mode sweep")


func _test_dm_limit_and_rematch() -> void:
	await _start({"mode_id": "dm", "bots": 1, "skill": 0, "score_limit": 2})
	var p: Player = main.player
	var b: Bot = main.bots[0]
	b.set_physics_process(false)
	await frames(2)
	b.spawn_protection = 0.0
	b.take_damage(99999, Weapons.ASSAULT, p, b.global_position + Vector3(0, 1.2, 0))
	check(p.frags == 1 and p.score == 1, "kill gives frag + score")
	check(main.respawn_timers.has(b), "DM death starts respawn timer")
	check(Game.state == Game.State.PLAYING, "match continues below limit")
	await frames(2)
	check(not b.alive, "bot is dead")
	main.respawn_timers[b] = 0.05
	await frames(6)
	check(b.alive, "bot respawns in DM")
	b.set_physics_process(false)
	b.spawn_protection = 0.0
	b.take_damage(99999, Weapons.ASSAULT, p, b.global_position + Vector3(0, 1.2, 0))
	check(p.score == 2, "second kill reaches score limit")
	check(Game.state == Game.State.MATCH_OVER, "score limit ends match")
	check(get_tree().paused, "match over pauses world")
	check(main.match_over.visible and main.match_over._title.text == "VICTORY", "match over shows VICTORY (title '%s')" % main.match_over._title.text)
	await frames(3)
	check(main.match_over.visible, "match over stays visible while paused")
	main.match_over.rematch_requested.emit()
	await frames(3)
	check(Game.state == Game.State.PLAYING and not get_tree().paused, "rematch restarts match")
	check(main.player.score == 0 and main.bots.size() == 1 and main.match_time < 1.0, "rematch resets score and bots")
	check(not main.match_over.visible, "match over hidden after rematch")
	# defeat path: opponent reaches limit
	await _start({"mode_id": "dm", "bots": 1, "skill": 0, "score_limit": 1})
	p = main.player
	b = main.bots[0]
	b.set_physics_process(false)
	await frames(2)
	p.spawn_protection = 0.0
	p.take_damage(99999, Weapons.ASSAULT, b, p.global_position + Vector3(0, 1.2, 0))
	await frames(2)
	check(Game.state == Game.State.MATCH_OVER and main.match_over._title.text == "DEFEAT", "player death at limit shows DEFEAT (title '%s')" % main.match_over._title.text)
	main.match_over.menu_requested.emit()
	await frames(3)
	check(Game.state == Game.State.MENU and main.menu.visible and not main.hud.visible, "match over -> main menu")


func _test_tdm_friendly_fire() -> void:
	await _start({"mode_id": "tdm", "bots": 2, "skill": 0, "score_limit": 20})
	var p: Player = main.player
	var enemy: Bot = main.bots[0]
	var mate: Bot = main.bots[1]
	enemy.set_physics_process(false)
	mate.set_physics_process(false)
	await frames(2)
	check(enemy.team == 1 and mate.team == 0, "TDM teams: bot0 RVSF, bot1 CLA")
	mate.spawn_protection = 0.0
	var d_mate: int = mate.take_damage(50, Weapons.ASSAULT, p, mate.global_position + Vector3(0, 1.2, 0))
	check(d_mate == 0 and mate.health == 100, "TDM friendly fire ignored (mate)")
	p.spawn_protection = 0.0
	var d_me: int = p.take_damage(50, Weapons.ASSAULT, mate, p.global_position + Vector3(0, 1.2, 0))
	check(d_me == 0 and p.health == 100, "TDM friendly fire ignored (player)")
	enemy.spawn_protection = 0.0
	var d_enemy: int = enemy.take_damage(30, Weapons.ASSAULT, p, enemy.global_position + Vector3(0, 1.2, 0))
	check(d_enemy == 30 and enemy.health == 70, "TDM enemy takes damage")
	enemy.take_damage(99999, Weapons.ASSAULT, p, enemy.global_position + Vector3(0, 1.2, 0))
	check(Game.team_scores[0] == 1 and p.score == 1, "TDM kill scores for CLA (%s)" % str(Game.team_scores))


func _test_ctf() -> void:
	await _start({"mode_id": "ctf", "bots": 0, "score_limit": 5})
	var p: Player = main.player
	var fl: FlagManager = main.flags
	check(fl != null and fl.kind == "ctf" and fl.flags.size() == 2, "CTF flag manager ready")
	p.spawn_protection = 0.0
	# steal enemy flag
	var ef: Dictionary = fl.flags[1]
	p.global_position = ef.pos + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	await frames(4)
	check(int(fl.flags[1].state) == FlagManager.FState.CARRIED, "CTF touch steals enemy flag")
	check(fl.flags[1].carrier == p, "CTF carrier is player")
	# capture at own base
	p.global_position = fl.flags[0].home + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	await frames(4)
	check(int(fl.flags[1].state) == FlagManager.FState.INBASE, "CTF capture returns enemy flag")
	check(int(Game.team_scores[0]) == 1 and p.score == 1, "CTF capture scores team + player (%s, %d)" % [str(Game.team_scores), p.score])
	# drop on death then teammate returns
	p.global_position = fl.flags[1].home + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	await frames(4)
	check(int(fl.flags[1].state) == FlagManager.FState.CARRIED, "CTF steal again")
	p.take_damage(99999, Weapons.ASSAULT, null, p.global_position)
	await frames(2)
	check(int(fl.flags[1].state) == FlagManager.FState.DROPPED, "CTF death drops flag")
	check(float(fl.flags[1].timer) > 25.0, "CTF dropped flag timer 30 s")
	var rvsf: Bot = _add_dummy(1, fl.flags[1].pos)
	await frames(4)
	check(int(fl.flags[1].state) == FlagManager.FState.INBASE, "CTF owner touch returns own dropped flag")
	_remove_dummy(rvsf)
	# own flag must be home to capture
	main._respawn(p)
	await frames(3)
	p.spawn_protection = 0.0
	p.global_position = fl.flags[1].home + Vector3(0, 0.05, 0)
	await frames(4)
	check(int(fl.flags[1].state) == FlagManager.FState.CARRIED, "CTF carry own test")
	# drop own flag manually via state to test blocked capture
	fl.flags[0].state = FlagManager.FState.DROPPED
	fl.flags[0].carrier = null
	fl.flags[0].pos = fl.flags[0].home + Vector3(3, 0, 0)
	fl.flags[0].timer = 30.0
	var score_before: int = int(Game.team_scores[0])
	p.global_position = fl.flags[0].home + Vector3(0, 0.05, 0)
	await frames(3)
	check(int(Game.team_scores[0]) == score_before and int(fl.flags[1].state) == FlagManager.FState.CARRIED, "CTF capture blocked while own flag is away")


func _test_htf() -> void:
	await _start({"mode_id": "htf", "bots": 0, "score_limit": 10})
	var p: Player = main.player
	var fl: FlagManager = main.flags
	check(fl != null and fl.kind == "htf", "HTF flag manager ready")
	p.spawn_protection = 0.0
	await frames(80)
	check(int(fl.flags[0].state) == FlagManager.FState.CARRIED, "HTF assigns CLA flag to carrier")
	check(fl.flags[0].carrier == p, "HTF carrier is player (only CLA member)")
	check(int(fl.flags[1].state) == FlagManager.FState.INBASE, "HTF RVSF flag waits without carriers")
	p.take_damage(99999, Weapons.ASSAULT, null, p.global_position)
	await frames(2)
	check(int(fl.flags[0].state) == FlagManager.FState.DROPPED, "HTF carrier death drops flag")
	check(float(fl.flags[0].timer) > 8.0, "HTF drop timer 10 s")
	var enemy: Bot = _add_dummy(1, fl.flags[0].pos)
	await frames(4)
	check(int(Game.team_scores[1]) == 1, "HTF enemy touch scores 1 (%s)" % str(Game.team_scores))
	check(int(enemy.score) == 1, "HTF scoring actor gets point")
	check(int(fl.flags[0].state) == FlagManager.FState.INBASE, "HTF flag resets to base")
	_remove_dummy(enemy)


func _test_ktf() -> void:
	await _start({"mode_id": "ktf", "bots": 0, "score_limit": 10})
	var p: Player = main.player
	var fl: FlagManager = main.flags
	check(fl != null and fl.kind == "ktf" and fl.flags.size() == 2, "KTF flag manager ready")
	p.spawn_protection = 0.0
	check(int(fl.flags[0].state) == FlagManager.FState.INBASE and int(fl.flags[1].state) == FlagManager.FState.IDLE, "KTF flag 0 active, flag 1 idle")
	p.global_position = fl.flags[0].pos + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	await frames(4)
	check(int(fl.flags[0].state) == FlagManager.FState.CARRIED and fl.flags[0].carrier == p, "KTF player picks up active flag")
	fl.flags[0]["hold"] = 14.9
	await frames(12)
	check(int(p.score) == 1, "KTF hold 15 s scores (%d)" % p.score)
	check(fl._active_index == 1, "KTF flag swaps after score")
	check(int(fl.flags[0].state) == FlagManager.FState.IDLE and int(fl.flags[1].state) == FlagManager.FState.INBASE, "KTF new active flag in play")
	# team KTF: score goes to team
	await _start({"mode_id": "tktf", "bots": 0, "score_limit": 10})
	p = main.player
	fl = main.flags
	p.spawn_protection = 0.0
	p.global_position = fl.flags[0].pos + Vector3(0, 0.05, 0)
	await frames(4)
	fl.flags[0]["hold"] = 14.9
	await frames(12)
	check(int(Game.team_scores[0]) == 1 and int(p.score) == 1, "tKTF scores for team and actor (%s)" % str(Game.team_scores))


func _test_round_mode() -> void:
	await _start({"mode_id": "surv", "bots": 1, "skill": 0, "score_limit": 2})
	var p: Player = main.player
	var b: Bot = main.bots[0]
	b.set_physics_process(false)
	await frames(2)
	check(main.round_num == 1 and main.round_active, "round 1 active")
	check(p.alive and b.alive, "both alive in round 1")
	b.spawn_protection = 0.0
	b.take_damage(99999, Weapons.ASSAULT, p, b.global_position + Vector3(0, 1.2, 0))
	check(p.frags == 1 and p.score == 0, "round kill gives frag but no score yet")
	await frames(3)
	check(not main.round_active, "round ends when one player remains")
	check(p.score == 1, "last alive wins round (%d)" % p.score)
	check(main.intermission > 0.0 and main.intermission <= 3.0, "intermission started")
	check(not b.alive, "dead bot stays dead in intermission")
	check(Game.state == Game.State.PLAYING, "match still playing after round 1")
	main.intermission = 0.05
	await frames(6)
	check(main.round_num == 2 and main.round_active, "round 2 starts after intermission")
	check(b.alive and p.alive, "players respawn for round 2")
	b.set_physics_process(false)
	b.spawn_protection = 0.0
	b.take_damage(99999, Weapons.ASSAULT, p, b.global_position + Vector3(0, 1.2, 0))
	await frames(3)
	check(p.score == 2, "second round win reaches limit")
	check(Game.state == Game.State.MATCH_OVER and main.match_over._title.text == "VICTORY", "round mode match over VICTORY")
	check(get_tree().paused, "round mode end pauses world")
	main.match_over.menu_requested.emit()
	await frames(3)
	check(Game.state == Game.State.MENU and not get_tree().paused, "round mode -> menu unpauses")
	# team round mode: team with survivors wins round
	await _start({"mode_id": "tsurv", "bots": 2, "skill": 0, "score_limit": 2})
	p = main.player
	var enemy: Bot = main.bots[0]
	var mate: Bot = main.bots[1]
	enemy.set_physics_process(false)
	mate.set_physics_process(false)
	await frames(2)
	check(enemy.team == 1 and mate.team == 0, "tSURV teams assigned")
	p.spawn_protection = 0.0
	p.take_damage(99999, Weapons.ASSAULT, enemy, p.global_position + Vector3(0, 1.2, 0))
	await frames(2)
	check(not p.alive and mate.alive and enemy.alive, "player dead, both teams still have a survivor")
	check(main.round_active, "tSURV round continues while both teams have survivors")
	enemy.spawn_protection = 0.0
	enemy.take_damage(99999, Weapons.ASSAULT, mate, enemy.global_position + Vector3(0, 1.2, 0))
	await frames(3)
	check(int(Game.team_scores[0]) == 1, "tSURV CLA wins round with surviving mate (%s)" % str(Game.team_scores))
	check(not main.round_active, "tSURV round over")
	main.match_over.menu_requested.emit()
	await frames(2)
	# draw: both teams eliminated? skip; time-out draw is covered elsewhere


func _test_time_limit() -> void:
	await _start({"mode_id": "dm", "bots": 1, "skill": 0, "time_limit": 30})
	main.bots[0].set_physics_process(false)
	await frames(1)
	main.time_left = 0.02
	await frames(4)
	check(Game.state == Game.State.MATCH_OVER, "time limit ends match")
	check(main.match_over._title.text == "DRAW", "0-0 time out is a DRAW (title '%s')" % main.match_over._title.text)
	check(get_tree().paused, "time limit pauses world")
	main.match_over.menu_requested.emit()
	await frames(3)
	check(Game.state == Game.State.MENU and not get_tree().paused, "back to menu after time out")
	# FFA time out with leader -> that player wins
	await _start({"mode_id": "dm", "bots": 1, "skill": 0, "time_limit": 30})
	var p: Player = main.player
	var b: Bot = main.bots[0]
	b.set_physics_process(false)
	await frames(1)
	await frames(2)
	p.score = 3
	b.score = 1
	main.time_left = 0.02
	await frames(4)
	check(Game.state == Game.State.MATCH_OVER and main.match_over._title.text == "VICTORY", "FFA time out: leader (player) wins")
	main.match_over.menu_requested.emit()
	await frames(3)


func _test_bot_ai() -> void:
	# bots move on patrol
	await _start({"mode_id": "dm", "bots": 1, "skill": 0})
	var b: Bot = main.bots[0]
	await frames(5)
	var start_pos: Vector3 = b.global_position
	var moved := false
	for i in 180:
		await get_tree().physics_frame
		if not is_instance_valid(b):
			break
		if b.global_position.distance_to(start_pos) > 0.35:
			moved = true
			break
	check(moved, "bot moves in patrol")
	# bot acquires target in LOS and shoots it
	await _start({"mode_id": "dm", "bots": 1, "skill": 0, "score_limit": 80})
	var p: Player = main.player
	b = main.bots[0]
	var spot := _place_for_shot(2)
	check(bool(spot.get("ok", false)), "bot AI open lane")
	if bool(spot.get("ok", false)):
		b.global_position = Vector3(spot.pos.x, 0.05, spot.pos.z)
		b.velocity = Vector3.ZERO
		b.aim_yaw = float(spot.yaw)
		b.aim_pitch = 0.0
		b.rotation.y = b.aim_yaw
		b.spawn_protection = 0.0
		var d: Bot = _add_dummy(1, spot.target)
		d.set_physics_process(true)
		d.set_physics_process(false)
		var hit := false
		for i in 360:
			await get_tree().physics_frame
			if not is_instance_valid(b) or not is_instance_valid(d):
				break
			if d.health < 100 or not d.alive or b.shots_fired > 0 and (d.damage_dealt >= 0 and (d.health < 100 or p.health < 100)):
				pass
			if d.health < 100 or not d.alive:
				hit = true
				break
		check(hit, "bot sees, aims and damages enemy (bot shots %d, dummy hp %d)" % [b.shots_fired if is_instance_valid(b) else -1, d.health if is_instance_valid(d) else -1])
		check(is_instance_valid(b) and b.shots_fired > 0, "bot fired its weapon (%d shots)" % (b.shots_fired if is_instance_valid(b) else -1))
		if is_instance_valid(b):
			_remove_dummy(d)
	# bot hearing hook
	if is_instance_valid(b):
		b.hear_noise(b.global_position + Vector3(3.0, 0.0, 0.0), p)
		check(b.heard_time > -100.0, "bot hears noise")


func _test_ui_and_pause() -> void:
	main.quit_to_menu()
	await frames(3)
	check(Game.state == Game.State.MENU and main.menu.visible and not main.hud.visible, "quit_to_menu shows main menu")
	check(main.menu.current_page() == "main", "menu opens on main page")
	for pg in ["play", "settings", "controls", "credits"]:
		main.menu.show_page(pg)
		check(main.menu.current_page() == pg, "menu page %s opens" % pg)
	main.menu.show_page("play")
	main.menu.set_config_for_test({
		"mode_id": "tdm", "map_id": "ac_godot_depot", "primary_key": "carbine",
		"bots": 3, "skill": 1, "score_limit": 7, "time_limit": 900
	})
	var cfg: Dictionary = main.menu.collect_config()
	check(str(cfg.mode_id) == "tdm" and str(cfg.map_id) == "ac_godot_depot" and str(cfg.primary_key) == "carbine", "menu config: mode/map/primary")
	check(int(cfg.bots) == 3 and int(cfg.skill) == 1 and int(cfg.score_limit) == 7 and int(cfg.time_limit) == 900, "menu config: bots/skill/limits")
	main.menu._on_start_pressed()
	await frames(3)
	check(Game.state == Game.State.PLAYING and main.hud.visible and not main.menu.visible, "menu START begins match")
	check(str(Game.mode.id) == "tdm" and str(Game.map_def.id) == "ac_godot_depot", "menu config applied to match")
	check(main.player.primary == Weapons.CARBINE and main.player.current_weapon == Weapons.CARBINE, "menu primary carbine applied")
	check(main.player.display_name == str(Game.settings.player_name), "player name applied")
	check(main.bots.size() == 3, "menu bot count applied")
	await frames(2)
	check(str(main.hud._mode_label.text).to_upper().contains("TEAM DEATHMATCH"), "HUD shows mode name (%s)" % main.hud._mode_label.text)
	check(main.hud._ammo_label.text == "10 / 20", "HUD shows carbine ammo (%s)" % main.hud._ammo_label.text)
	check(main.hud._crosshair.visible and not main.hud._scope.visible, "HUD crosshair visible, scope hidden")
	main.player.scoped = true
	await frames(2)
	check(main.hud._scope.visible and not main.hud._crosshair.visible, "HUD scope overlay when scoped")
	main.player.scoped = false
	await frames(2)
	check(main.hud._crosshair.visible and not main.hud._scope.visible, "HUD crosshair back after unscoped")
	Input.action_press("scoreboard")
	await frames(3)
	check(main.hud._sb_panel.visible, "scoreboard shows while Tab held")
	check(main.hud._sb_grid.get_child_count() >= 5 * 4, "scoreboard rows built (%d cells)" % main.hud._sb_grid.get_child_count())
	Input.action_release("scoreboard")
	await frames(3)
	check(not main.hud._sb_panel.visible, "scoreboard hides when Tab released")
	main.hud.announce("TEST ANNOUNCE", Color(1, 1, 1))
	main.hud.add_kill_feed("Player [Assault] shredded Bot", Color(1, 0.8, 0.4))
	main.hud.on_hit_confirm(true, true)
	check(main.hud._ann_label.text == "TEST ANNOUNCE" and main.hud._ann_timer > 0.0, "HUD announce works")
	check(main.hud._hit_marker.visible, "HUD hit marker works")
	# pause freezes the world
	var p: Player = main.player
	p.spawn_protection = 0.0
	var bots_frozen: Array = []
	for bb in main.bots:
		bb.set_physics_process(false)
		bots_frozen.append(bb.global_position)
	var t0: float = main.match_time
	var ppos: Vector3 = p.global_position
	main.pause_game()
	check(Game.state == Game.State.PAUSED and get_tree().paused and main.pause_menu.visible, "pause freezes match")
	await frames(15)
	check(absf(main.match_time - t0) < 0.0001, "match time frozen while paused (%.3f -> %.3f)" % [t0, main.match_time])
	check(p.global_position.distance_to(ppos) < 0.001, "player position frozen while paused")
	main.resume_game()
	await frames(12)
	check(Game.state == Game.State.PLAYING and not get_tree().paused and not main.pause_menu.visible, "resume unfreezes match")
	check(main.match_time > t0 + 0.1, "match time advances after resume")
	# restart from pause menu
	main.pause_game()
	main.pause_menu.restart_requested.emit()
	await frames(3)
	check(Game.state == Game.State.PLAYING and not get_tree().paused and not main.pause_menu.visible, "pause menu restart resumes play")
	check(main.match_time < 1.0 and main.player.score == 0, "pause menu restart resets match")
	# quit to menu from pause menu
	main.pause_game()
	main.pause_menu.quit_requested.emit()
	await frames(3)
	check(Game.state == Game.State.MENU and main.menu.visible and not main.hud.visible and not get_tree().paused, "pause menu quit returns to main menu")


func _test_settings() -> void:
	Game.set_setting("mouse_sens", 1.5)
	check(is_equal_approx(float(Game.settings.mouse_sens), 1.5), "setting mouse_sens updates")
	var cf := ConfigFile.new()
	var err := cf.load(Game.SETTINGS_PATH)
	check(err == OK and is_equal_approx(float(cf.get_value("settings", "mouse_sens", 0.0)), 1.5), "settings saved to disk")
	Game.load_settings()
	check(is_equal_approx(float(Game.settings.mouse_sens), 1.5), "settings reload from disk")
	Game.set_setting("mouse_sens", 1.0)
	Game.set_setting("fov", 500.0)
	check(is_equal_approx(float(Game.settings.fov), 130.0), "fov clamped to 130")
	Game.set_setting("fov", 100.0)
	Game.set_setting("crosshair", "bogus_crosshair")
	check(str(Game.settings.crosshair) == "default", "invalid crosshair falls back to default")
	Game.set_setting("show_fps", true)
	await frames(1)
	check(main.menu._fps_check.button_pressed == true, "menu settings bound to Game settings")
	Game.set_setting("show_fps", false)
	Game.set_setting("auto_reload", true)
	await frames(1)
	check(main.menu._fps_check.button_pressed == false, "menu checkbox updates back")
	check(is_equal_approx(float(Game.settings.mouse_sens), 1.0), "settings restored")


func _test_assets() -> void:
	var all_sounds := true
	var missing: Array = []
	for w in Weapons.DATA:
		for key in ["fire_sound", "reload_sound"]:
			var snd := str(w.get(key, ""))
			if snd != "" and not Sfx.has_sound(snd):
				all_sounds = false
				missing.append(snd)
	check(all_sounds, "all weapon sounds present %s" % str(missing))
	for snd in ["misc/menu_click1", "misc/headshot", "misc/tick9", "misc/tick11", "misc/pickup_health",
			"misc/pickup_armour", "misc/pickup_helmet", "misc/pickup_ammo_clip", "misc/impact_h", "misc/impact_t",
			"player/jump", "player/land", "player/step", "player/footsteps", "player/crouch_in", "player/crouch_out",
			"player/pain1", "player/pain6", "player/die1", "player/die2", "weapon/grenade_pull", "weapon/grenade_exp",
			"weapon/grenade_bounce1", "weapon/clip_empty"]:
		check(Sfx.has_sound(snd), "sound exists: %s" % snd)
	for tex in ["res://assets/misc/scope.png", "res://assets/misc/startscreen.png", "res://assets/misc/muzzleflash.jpg",
			"res://assets/textures/stonewall_4.jpg", "res://assets/textures/new_bricks_3.jpg"]:
		check(ResourceLoader.exists(tex), "texture exists: %s" % tex)
	var ch_ok := true
	for ch in Game.CROSSHAIRS:
		if MainMenu.get_crosshair_texture(str(ch)) == null:
			ch_ok = false
	check(ch_ok, "all %d crosshair textures load" % Game.CROSSHAIRS.size())
	check(FileAccess.file_exists("res://licenses/AssaultCube_README.txt") and FileAccess.file_exists("res://licenses/CUBEENGINE_README.txt"), "license files present")
	check(FileAccess.file_exists("res://assets/crosshairs/license.txt") and FileAccess.file_exists("res://assets/misc/license.txt"), "asset license files present")
	check(Net.host_game(7777) != OK, "networking stub returns unavailable (phase 2)")
	main.quit_to_menu()
	await frames(2)
