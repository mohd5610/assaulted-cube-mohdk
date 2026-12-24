extends Node3D
## AssaultCube deathmatch: 200 Hz simulation clock, map, player, bots, items, hit resolution.
## Timing: Game._physics_process accumulates real time and runs 5 ms ticks (AC curtime).
## All gameplay timers use sim_ms; _process() is not used for gameplay.
## Rules ported:
##   - items/spawning: entities.cpp checkitems(), server.cpp spawntime(), clientgame.cpp findplayerstart()
##   - shooting: weapon.cpp gun::attack/attackphysics/raydamage/createrays/intersectclosest,
##     intersectsphere/intersectcylinder/intersect (playerent hitbox)
##   - scoring: clientgame.cpp dokill()

const BOT_NAMES := ["Viper", "Rook", "Mako", "Jinx", "Diesel", "Nyx", "Talon", "Brick", "Echo", "Frost"]
const TICK_MS := 5.0
const MAX_STEPS_PER_FRAME := 8
const HEAD_RADIUS := 0.4          # entity.h HEADSIZE
const HEAD_OFFSET := 0.2          # playerent::head = o + (0,0,0.2)
const SG_RAYS := 21
const SG_DMGTOTAL := 0.9          # 90 / 100
const SG_CO_DMG := 12.5           # 125 / 10
const SG_CM_DMG := 37.5           # 375 / 10
const SG_CC_DMG := 50.0           # 500 / 10
const SG_CO_BASE := 0.45
const SG_CM_BASE := 0.25
const SG_CC_BASE := 0.0
const SG_CO_RANGE := 75
const SG_CM_RANGE := 60
const SG_CC_RANGE := 40
const SG_BONUS_DMG := 65.0
const SG_BONUS_DIST := 5.0
const ITEM_COOLDOWN_MS := 250.0   # entities.cpp trypickup: lastmillis > e.lastmillis + 250
const SPAWN_IMMUNITY_MS := 500.0 # entities.cpp checkitems: lastmillis > lastspawn + 500
const PICKUP_RADIUS := 2.5
const RESPAWN_DELAY := 3.0        # Phase 7 recording: automatic player respawn about 3 s after death
const TIME_LIMIT := 900.0        # BTDM match length 15:00 (recording: 13:55 remaining 65 s after start)
const SECURE_SPAWN_DIST := 15.0   # clientgame.cpp SECURESPAWNDIST

var map: ACMap
var world_root: Node3D
var player: Player
var bots: Array[Bot] = []
var pickups: Array[Pickup] = []
var projectiles: Array = []
var hud: Hud
var bulbs: Array = []            # world positions of the map light bulbs (visual only)

var round_over := false
var paused := false
var player_score := 0            # local player's personal frags (AC player1->frags)
var bot_score := 0               # all bot frags (stat only; the round end uses team_frags())
var player_deaths := 0
var player_teamkills := 0
var frag_limit := 20
var match_time := 0.0
var player_respawn_timer := 0.0
var last_killer := ""
var _corpse: Node3D = null

var sim_ms := 0.0
var _acc_ms := 0.0
var _spawn_ms := 0.0
var _player_respawn_at_ms := 0.0
var _spawncycle := -1
var _bot_spawncycle := -1  # bots use server-side spawn logic, separate from clientgame.cpp spawncycle
var _fixspawn := 2  # clientgame.cpp: fixspawn-->0 ? 4 : rnd(10)+1 (first two local-player spawns scan 4)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	InputSetup.ensure_actions()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_rng.randomize()
	frag_limit = Settings.frag_limit
	world_root = Node3D.new()
	world_root.name = "World"
	add_child(world_root)

	map = ACMap.new()
	var map_path := "res://assets/maps/" + str(Settings.map_name) + ".acmap"
	if not map.load_file(map_path):
		push_warning("Map '%s' not found, falling back to ac_douze" % Settings.map_name)
		if not map.load_file("res://assets/maps/ac_douze.acmap"):
			push_error("Could not load any map")
			return

	_setup_environment()
	var builder := WorldBuilder.new()
	var wres: Dictionary = builder.build(map)
	world_root.add_child(wres["root"] as Node3D)
	world_root.add_child(builder.build_mapmodels(map))
	var lights_root: Node3D = builder.build_lights(map)
	world_root.add_child(lights_root)
	bulbs = lights_root.get_meta("bulbs", [])

	# Player.
	player = Player.new()
	player.setup(self, map)
	add_child(player)
	# AC startmap() calls findplayerstart() once for the client-side start position and
	# SV_SPAWNSTATE calls it again; the second result is the visible spawn. Both consume fixspawn
	# (clientgame.cpp findplayerstart / clients2c.cpp SV_SPAWNSTATE).
	var _predict_sp := _pick_spawn(player, -1)
	var sp := _pick_spawn(player, -1)
	if not sp.is_empty():
		player.spawn_at(sp)
		_spawn_ms = sim_ms
	player.died.connect(_on_player_died)

	# HUD.
	hud = Hud.new()
	add_child(hud)
	hud.setup(self, player)
	hud.pause_requested.connect(func(): set_paused(true))
	hud.resume_requested.connect(func(): set_paused(false))

	# Pickups: entity state lives in Pickup; items are active at match start (server.cpp).
	for it in map.items:
		var t: int = int(it["type"])
		if t == ACMap.ENT_CARROT or t == ACMap.ENT_NONE:
			continue
		if not Pickup.MODEL_DIRS.has(t):
			continue
		var pk := Pickup.new()
		pk.game = self
		var pcl: Color = map.cell_light(int(it.get("x", 0)), int(it.get("y", 0)))
		pk.setup_item(it, pcl)
		world_root.add_child(pk)
		pickups.append(pk)

	_spawn_bots()
	InputSetup.ensure_actions()


## Warm light from the map bulbs at a world position, 0..1. Visual only; no gameplay change.
func bulb_warmth(pos: Vector3) -> float:
	return WorldBuilder.bulb_warmth(pos, bulbs)


func actors() -> Array:
	var out: Array = []
	if player != null:
		out.append(player)
	for b in bots:
		out.append(b)
	return out


func _setup_environment() -> void:
	# AC world lighting is fully baked (worldlight.cpp): no sun, no ambient, no tonemap.
	var env := Environment.new()
	env.background_energy_multiplier = 1.0
	var sky_path := map.sky_texture_path()
	if sky_path != "" and ResourceLoader.exists(sky_path):
		var sky := Sky.new()
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = load(sky_path) as Texture2D
		pano.filter = true
		sky.sky_material = pano
		sky.radiance_size = Sky.RADIANCE_SIZE_32
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = map.fog_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if map.fog_dist > 0.0:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = map.fog_color
		env.fog_depth_begin = clampf((map.fog_dist + 64.0) / 8.0, 1.0, map.fog_dist * 0.5)
		env.fog_depth_end = map.fog_dist
		env.fog_sky_affect = 0.0
		env.fog_aerial_perspective = 0.0
		env.fog_sun_scatter = 0.0
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	world_root.add_child(we)


func _spawn_bots() -> void:
	var count: int = clampi(Settings.bot_count, 0, BOT_NAMES.size())  # 0 allowed for test/reference captures
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	for i in count:
		var bot := Bot.new()
		bot.setup(self, map, str(names[i % names.size()]), i % 2)
		bot.clientnum = i + 1
		world_root.add_child(bot)
		bots.append(bot)
		respawn_bot(bot)


# ---- Spawning (clientgame.cpp findplayerstart / nearestenemy) ---------------

func _actor_team(a) -> int:
	if a == null:
		return -1
	return int(a.team) & 1  # entity.h: team_base(t) = t & 1


func _nearest_enemy_dist(pos_ac: Vector3, for_actor) -> float:
	# nearestenemy(): distance from spawn point to nearest living enemy eye; -1 if none
	# or nearest distance >= SECURESPAWNDIST (15). Same-team players are skipped.
	var my_team: int = _actor_team(for_actor)
	var best := 1.0e9
	for a in actors():
		if a == for_actor:
			continue
		if _actor_team(a) == my_team:
			continue
		if a == player:
			if not player.alive:
				continue
			best = minf(best, pos_ac.distance_to(player.motion.o))
		elif a is Bot:
			var b: Bot = a as Bot
			if not b.alive:
				continue
			best = minf(best, pos_ac.distance_to(b.motion.o))
	if best >= SECURE_SPAWN_DIST:
		return -1.0
	return best


func _pick_spawn(for_actor, _min_from_player: float) -> Dictionary:
	# clientgame.cpp findplayerstart() in team mode (AC default game mode is TDM):
	#   int r = fixspawn-->0 ? 4 : rnd(10)+1;
	#   type = team_base(d->team); loopi(r) spawncycle = findentity(PLAYERSTART, spawncycle+1, type);
	# AC uses the FFA nearestenemy distance rule only outside team mode. The port is team-based,
	# so spawns are filtered by team attr (0 = CLA, 1 = RVSF; 100 = FFA-only spawn) exactly as AC.
	if map.spawns.is_empty():
		return {}
	var r: int = _rng.randi_range(1, 10)
	if for_actor == player and _fixspawn > 0:
		# Only local-player spawns call clientgame.cpp findplayerstart(); bots use server spawn logic.
		_fixspawn -= 1
		r = 4
	var n: int = map.spawns.size()
	var want_team: int = _actor_team(for_actor)
	var is_local: bool = for_actor == player
	var cycle: int = _spawncycle if is_local else _bot_spawncycle
	var e: Dictionary = {}
	if want_team >= 0:
		for _i in r:
			for _k in n:
				cycle = (cycle + 1) % n
				if int(map.spawns[cycle].get("team", 100)) == want_team:
					e = map.spawns[cycle]
					break
	if e.is_empty():
		for _i in r:
			cycle = (cycle + 1) % n
			e = map.spawns[cycle]
	if is_local:
		_spawncycle = cycle
	else:
		_bot_spawncycle = cycle
	return e


func respawn_bot(bot: Bot) -> void:
	if map.spawns.is_empty():
		return
	var sp := _pick_spawn(bot, 0.0)
	bot.spawn(sp)


func _respawn_player() -> void:
	var sp := _pick_spawn(player, 0.0)
	if sp.is_empty():
		return
	_remove_corpse()
	player.spawn_at(sp)
	_spawn_ms = sim_ms
	last_killer = ""


func _remove_corpse() -> void:
	if _corpse != null:
		_corpse.queue_free()
		_corpse = null


## AC renders the local player's own body after death (renderclient CS_DEAD: ANIM_DEATH then
## ANIM_LYING_DEAD). The death camera ends low over it, so boots/body show at the screen edge.
func _spawn_player_corpse() -> void:
	_remove_corpse()
	if player == null or map == null:
		return
	var md: Dictionary = MD2Loader.get_model("res://assets/models/playermodels/tris.md2", "res://assets/models/playermodels/md2.cfg")
	if not bool(md.get("ok", false)):
		return
	var body := Node3D.new()
	body.name = "PlayerCorpse"
	var mi: MeshInstance3D = MD2Loader.make_instance(md)
	body.add_child(mi)
	var tm: int = _actor_team(player)
	var teamname: String = "CLA" if tm == 0 else "RVSF"
	var vest: String = "red" if tm == 0 else "blue"
	var skin_path: String = "res://assets/models/playermodels/%s/01_%svest.jpg" % [teamname, vest]
	if not ResourceLoader.exists(skin_path):
		skin_path = "res://assets/models/playermodels/CLA/01.jpg"
	var mat: ShaderMaterial = MD2Loader.make_material(md, skin_path, Color(1, 1, 1))
	# md2.h getdefaultanim(ANIM_LYING_DEAD) = frame 183, range 1.
	for key in ["fr1", "fr2", "pfr1", "pfr2"]:
		mat.set_shader_parameter(key, 183.0)
	mat.set_shader_parameter("ft", 0.0)
	mat.set_shader_parameter("pft", 0.0)
	mat.set_shader_parameter("blend", 0.0)
	var feet: Vector3 = player.motion.godot_feet() if player.motion != null else player.global_position
	var raw: Color = map.light_at_pos(feet)
	mat.set_shader_parameter("light_color", Color(raw.r * 2.0, raw.g * 2.0, raw.b * 2.0))
	mi.material_override = mat
	body.position = feet
	body.basis = Basis(Vector3.UP, deg_to_rad(90.0 - player._death_yaw)) * Basis(Vector3.BACK, -deg_to_rad(0.1 * 0.25))
	world_root.add_child(body)
	_corpse = body


# ---- 200 Hz simulation loop -------------------------------------------------

func _physics_process(delta: float) -> void:
	if paused or round_over:
		return
	_acc_ms += delta * 1000.0
	var steps := 0
	while _acc_ms >= TICK_MS and steps < MAX_STEPS_PER_FRAME:
		_acc_ms -= TICK_MS
		_sim_tick(TICK_MS)
		steps += 1
	if steps >= MAX_STEPS_PER_FRAME:
		_acc_ms = minf(_acc_ms, TICK_MS)


func _sim_tick(dt_ms: float) -> void:
	sim_ms += dt_ms
	match_time = sim_ms / 1000.0
	if player == null:
		return
	if not player.alive:
		player_respawn_timer = maxf((_player_respawn_at_ms - sim_ms) / 1000.0, 0.0)
		# Phase 7 recording: the player respawns automatically about 3 s after death
		# (no click prompt). AC clientgame.cpp tryrespawn() still exists for multiplayer.
		if sim_ms >= _player_respawn_at_ms and not round_over:
			_respawn_player()
	else:
		player.sim_tick(sim_ms, dt_ms)
	for b in bots:
		b.sim_tick(sim_ms, dt_ms)
	_tick_grenades(dt_ms)
	_tick_items()
	if player.alive:
		_check_pickups()
	if not round_over and time_left() <= 0.0:
		var tf: Array = team_frags()
		_end_round(int(tf[0]) >= int(tf[1]))


func add_grenade(proj) -> void:
	if proj != null:
		projectiles.append(proj)


func _tick_grenades(dt_ms: float) -> void:
	if projectiles.is_empty():
		return
	var i := 0
	while i < projectiles.size():
		var g = projectiles[i]
		if g == null:
			projectiles.remove_at(i)
			continue
		if sim_ms - float(g.activated_ms) >= GrenadeProjectile.TIMETOLIVE_MS:
			projectiles.remove_at(i)
			_explode_grenade(g)
			continue
		g.tick(sim_ms, dt_ms)
		if sim_ms - float(g.activated_ms) >= GrenadeProjectile.TIMETOLIVE_MS:
			projectiles.remove_at(i)
			_explode_grenade(g)
			continue
		i += 1


func _explode_grenade(g) -> void:
	if g == null or bool(g.exploded):
		return
	g.exploded = true
	g.destroy_visual()
	var pos_ac: Vector3 = g.pos
	var exp_pos: Vector3 = _godot_from_ac(pos_ac)
	var exp_rad: float = GrenadeProjectile.EXPLOSION_RADIUS
	var floor_y: float = map.floor_at_pos(exp_pos) if map != null else NAN
	ImpactFX.explosion(world_root, exp_pos, exp_rad, floor_y)
	Sfx.play(world_root, "res://assets/audio/weapon/grenade_exp.ogg", 0.0, randf_range(0.97, 1.03))
	var damage: int = int(WeaponDB.def(WeaponDB.GRENADE)["damage"])
	var owner = g.owner_actor
	for a in actors():
		if a == null:
			continue
		var is_alive := false
		var tm: ACMotion = null
		if a == player:
			is_alive = player.alive
			tm = player.motion
		elif a is Bot:
			var b: Bot = a as Bot
			is_alive = b.alive
			tm = b.motion
		if not is_alive or tm == null:
			continue
		# weapon.cpp expdist(): distance from explosion to middle = o; middle.z += (aboveeye-eyeheight)/2.
		var aboveeye: float = 0.7
		var mid: Vector3 = Vector3(tm.o.x, tm.o.y, tm.o.z + (aboveeye - tm.eyeheight) * 0.5)
		var diff: Vector3 = mid - pos_ac
		var dist: float = diff.length()
		if dist >= exp_rad:
			continue
		var dmg: int = int(float(damage) * (1.0 - dist / exp_rad))
		if dmg <= 0:
			continue
		var dir_ac: Vector3 = diff / dist if dist > 0.0001 else Vector3.ZERO
		var push_g: Vector3 = _godot_from_ac(dir_ac)
		if a == player:
			var attacker_name := ""
			if owner is Bot:
				attacker_name = (owner as Bot).bot_name
			player.take_damage(dmg, WeaponDB.GRENADE, attacker_name, push_g, true)
		elif a is Bot:
			var b2: Bot = a as Bot
			var killed: bool = b2.take_damage(dmg, WeaponDB.GRENADE, true, owner)
			if killed:
				if owner == player:
					_on_bot_killed(b2, WeaponDB.GRENADE, true)
				elif owner is Bot:
					if owner == b2:
						_on_bot_suicided(b2)
					else:
						_on_bot_killed_by_bot(owner as Bot, b2, WeaponDB.GRENADE, true)


func _players_count() -> int:
	return 1 + bots.size()


func _respawn_time(type: int) -> float:
	# server.cpp spawntime() (seconds).
	var np: int = _players_count()
	np = 4 if np < 3 else (2 if np > 4 else 3)
	match type:
		ACMap.ENT_CLIPS, ACMap.ENT_AMMO:
			return float(np * 2)
		ACMap.ENT_GRENADE:
			return float(np + 5)
		ACMap.ENT_HEALTH:
			return float(np * 5)
		ACMap.ENT_HELMET, ACMap.ENT_ARMOUR:
			return 25.0
		ACMap.ENT_AKIMBO:
			return 60.0
	return 20.0


func _tick_items() -> void:
	for pk in pickups:
		if not pk.active and pk.respawn_at_ms > 0.0 and sim_ms >= pk.respawn_at_ms:
			pk.active = true
			pk.visible = true
			pk.respawn_at_ms = 0.0
			pk.respawn_pop()


func _check_pickups() -> void:
	# entities.cpp checkitems(): v = (e.x, e.y, floor+eyeheight+attr1/ENTSCALE10);
	# if(d->o.dist(v) < 2.5 && trypickup(...)). trypickup: lastmillis > e.lastmillis+250
	# and lastmillis > lastspawn+500.
	var now_ms: float = sim_ms
	if now_ms <= _spawn_ms + SPAWN_IMMUNITY_MS:
		return
	var eye: Vector3 = player.motion.o
	var eye_h: float = player.eye_height()
	for pk in pickups:
		if not pk.active:
			continue
		if now_ms <= pk.last_pick_ms + ITEM_COOLDOWN_MS:
			continue
		var v := Vector3(float(pk.x), float(pk.y), pk.floor_z + eye_h + float(pk.a1) / 10.0)
		if eye.distance_to(v) >= PICKUP_RADIUS:
			continue
		if not player.can_apply_pickup(pk.type):
			continue
		if player.apply_pickup(pk.type):
			pk.collect(_respawn_time(pk.type), now_ms)


func set_paused(p: bool) -> void:
	if round_over:
		return
	paused = p
	get_tree().paused = p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED
	if hud != null:
		hud.show_pause(p)


func on_player_fell_out(p: Player) -> void:
	if p == player and p.alive:
		p._die("", -1, false)


func _kill_verb(gun_id: int, gib: bool) -> String:
	var gi: int = clampi(gun_id, 0, WeaponDB.NUM - 1)
	if gib:
		var g: String = str(WeaponDB.KILLMSG[1][gi])
		if g != "":
			return g
	var n: String = str(WeaponDB.KILLMSG[0][gi])
	if n != "":
		return n
	return "gibbed"


## clientgame.cpp calcteamscores(): team score = sum of frags of all members (player + bots).
## Index 0 = CLA (red), index 1 = RVSF (blue).
func team_frags() -> Array:
	var t := [0, 0]
	if player != null:
		var pt: int = _actor_team(player)
		if pt >= 0:
			t[pt] += player_score
	for b in bots:
		var bt: int = _actor_team(b)
		if bt >= 0:
			t[bt] += b.score
	return t


## Team deathmatch round end (AC server.cpp checkteamscore): the first team whose TEAM
## frags reach the frag limit wins the round. Team frags are the sum of all members
## (player + bots) - the same numbers the HUD team scores and the scoreboard show.
## Returns true when the round ended.
func _check_team_frag_limit() -> bool:
	if round_over or player == null:
		return false
	var pt: int = _actor_team(player)
	if pt < 0:
		return false
	var tf: Array = team_frags()
	if int(tf[pt]) >= frag_limit or int(tf[1 - pt]) >= frag_limit:
		_end_round(int(tf[pt]) >= int(tf[1 - pt]))
		return true
	return false


func time_left() -> float:
	return clampf(TIME_LIMIT - match_time, 0.0, TIME_LIMIT)


## AC dokill(): gib (not grenade, not shotgun) is worth 2 frags, otherwise 1.
func _frag_points(gun_id: int, gib: bool) -> int:
	if gib and gun_id != WeaponDB.GRENADE and gun_id != WeaponDB.SHOTGUN:
		return 2
	return 1


## clientgame.cpp dokill(): outf = (victim==player1 || attacker==player1) ? hudoutf : conoutf.
## hudoutf writes the line to the console AND the big centre messages; conoutf only to the
## console. Colours: \f2 yellow, \f3 red.
func _emit_kill_text(text: String, player_involved: bool) -> void:
	if hud != null:
		hud.on_kill_event(text, player_involved)


func _on_player_died(by_name: String, gun_id: int, gib: bool) -> void:
	last_killer = by_name
	_player_respawn_at_ms = sim_ms + RESPAWN_DELAY * 1000.0
	player_respawn_timer = RESPAWN_DELAY
	player_deaths += 1
	_spawn_player_corpse()
	if by_name == "":
		# dokill(): pl == act -> "you suicided!" (yellow), actor frags--.
		player_score -= 1
		_emit_kill_text("\\f2you suicided!", true)
		return
	var killer: Bot = null
	for b in bots:
		if b.bot_name == by_name:
			killer = b
			break
	if killer != null and _actor_team(killer) == _actor_team(player):
		# Team kill: killer tks++, killer frags--, victim gets no extra loss.
		killer.teamkills += 1
		killer.score -= 1
		_emit_kill_text("\\f2you were %s by teammate %s" % [_kill_verb(gun_id, gib), by_name], true)
		return
	var pts: int = _frag_points(gun_id, gib)
	if killer != null:
		killer.score += pts
	bot_score += pts
	_emit_kill_text("\\f2you were %s by %s" % [_kill_verb(gun_id, gib), by_name], true)
	_check_team_frag_limit()


func _on_bot_killed(bot: Bot, gun_id: int, gib: bool) -> void:
	# Player is the attacker; bot.deaths is incremented in Bot.take_damage().
	if _actor_team(bot) == _actor_team(player):
		player_score -= 1
		player_teamkills += 1
		_emit_kill_text("\\f3you %s teammate %s" % [_kill_verb(gun_id, gib), bot.bot_name], true)
		return
	player_score += _frag_points(gun_id, gib)
	_emit_kill_text("\\f2you %s %s" % [_kill_verb(gun_id, gib), bot.bot_name], true)
	_check_team_frag_limit()


func _on_bot_killed_by_bot(killer: Bot, victim: Bot, gun_id: int, gib: bool) -> void:
	if _actor_team(killer) == _actor_team(victim):
		killer.teamkills += 1
		killer.score -= 1
		_emit_kill_text("\\f2%s %s teammate %s" % [killer.bot_name, _kill_verb(gun_id, gib), victim.bot_name], false)
		return
	var pts: int = _frag_points(gun_id, gib)
	killer.score += pts
	bot_score += pts
	_emit_kill_text("\\f2%s %s %s" % [killer.bot_name, _kill_verb(gun_id, gib), victim.bot_name], false)
	_check_team_frag_limit()


func _on_bot_suicided(bot: Bot) -> void:
	# dokill(): pl == act, not the local player -> "<name> suicided" (no "!"), frags--.
	bot.score -= 1
	_emit_kill_text("\\f2%s suicided" % bot.bot_name, false)


func _end_round(victory: bool) -> void:
	if round_over:
		return
	round_over = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if hud != null:
		hud.show_end(victory)
	get_tree().paused = true


# ---- Shooting / hit resolution (AC coordinates) -----------------------------

func _godot_from_ac(v: Vector3) -> Vector3:
	# AC -> Godot T(x,y,z) = (-x, z, -y) (handedness-preserving; see player camera basis).
	return Vector3(-v.x, v.z, -v.y)


func _shooter_motion(shooter) -> ACMotion:
	if shooter == player:
		return player.motion
	if shooter is Bot:
		return (shooter as Bot).motion
	return null


func _intersect_sphere(from: Vector3, to: Vector3, center: Vector3, radius: float) -> float:
	# weapon.cpp intersectsphere(): returns segment fraction 0..1, or -1.
	var ray: Vector3 = to - from
	var c: Vector3 = center - from
	var v: float = c.dot(ray)
	var inside: float = radius * radius - c.length_squared()
	if inside < 0.0 and v < 0.0:
		return -1.0
	var raysq: float = ray.length_squared()
	if raysq < 1e-12:
		return -1.0
	var disc: float = inside * raysq + v * v
	if disc < 0.0:
		return -1.0
	var dist: float = (v - sqrt(disc)) / raysq
	if dist < 0.0 or dist > 1.0:
		return -1.0
	return dist


func _intersect_cylinder(from: Vector3, to: Vector3, start: Vector3, end: Vector3, radius: float) -> float:
	# weapon.cpp intersectcylinder(): returns segment fraction 0..1, or -1.
	var d: Vector3 = end - start
	var m: Vector3 = from - start
	var n: Vector3 = to - from
	var md: float = m.dot(d)
	var nd: float = n.dot(d)
	var dd: float = d.length_squared()
	if md < 0.0 and md + nd < 0.0:
		return -1.0
	if md > dd and md + nd > dd:
		return -1.0
	var nn: float = n.length_squared()
	var mn: float = m.dot(n)
	var a: float = dd * nn - nd * nd
	var k: float = m.length_squared() - radius * radius
	var c: float = dd * k - md * md
	var dist := 0.0
	if absf(a) < 0.005:
		if c > 0.0:
			return -1.0
		if md < 0.0:
			dist = -mn / nn
		elif md > dd:
			dist = (nd - mn) / nn
		else:
			dist = 0.0
	else:
		if c > 0.0:
			var b: float = dd * mn - nd * md
			var discrim: float = b * b - a * c
			if discrim < 0.0:
				return -1.0
			dist = (-b - sqrt(discrim)) / a
		else:
			dist = 0.0
	var offset: float = md + dist * nd
	if offset < 0.0:
		if nd <= 0.0:
			return -1.0
		dist = -md / nd
		if k + dist * (2.0 * mn + dist * nn) > 0.0:
			return -1.0
	elif offset > dd:
		if nd >= 0.0:
			return -1.0
		dist = (dd - md) / nd
		if k + dd - 2.0 * md + dist * (2.0 * (mn - nd) + dist * nn) > 0.0:
			return -1.0
	if dist < 0.0 or dist > 1.0:
		return -1.0
	return dist


func _hit_test_ac(from_ac: Vector3, to_ac: Vector3, tm: ACMotion) -> Dictionary:
	# weapon.cpp intersect(playerent *d, from, to): head sphere first (zone 2), then
	# body cylinder along the aim axis, bottom eye - eyeheight, length eyeheight (zone 1).
	var head_center: Vector3 = tm.o + Vector3(0.0, 0.0, HEAD_OFFSET)
	var hd: float = _intersect_sphere(from_ac, to_ac, head_center, HEAD_RADIUS)
	if hd >= 0.0:
		return {"hit": true, "t": hd, "zone": 2}
	var y: float = deg_to_rad(tm.yaw)
	var p: float = deg_to_rad(tm.pitch / 4.0 + 90.0)
	var c: float = cos(p)
	var bottom: Vector3 = tm.o - Vector3(0.0, 0.0, tm.eyeheight)
	var axis: Vector3 = Vector3(sin(y) * c, -cos(y) * c, sin(p))
	var top: Vector3 = bottom + axis * tm.eyeheight
	var cd: float = _intersect_cylinder(from_ac, to_ac, bottom, top, tm.radius)
	if cd >= 0.0:
		return {"hit": true, "t": cd, "zone": 1}
	return {"hit": false, "t": 0.0, "zone": 0}


func _trace_targets(shooter, from_ac: Vector3, dir_ac: Vector3, max_t: float) -> Dictionary:
	# intersectclosest(): player1 first when shooter != player1, then every other player;
	# targets are ranked by squared eye distance; intersect is only evaluated when closer.
	var to_ac: Vector3 = from_ac + dir_ac * max_t
	var best: Object = null
	var best_d2 := 1.0e16
	var best_zone := 0
	var best_t := 0.0
	var s_m = _shooter_motion(shooter)
	if s_m == null:
		return {}
	if shooter != player and player != null and player.alive:
		var r: Dictionary = _hit_test_ac(from_ac, to_ac, player.motion)
		if bool(r["hit"]):
			best = player
			best_d2 = s_m.o.distance_squared_to(player.motion.o)
			best_zone = int(r["zone"])
			best_t = float(r["t"]) * max_t
	for b in bots:
		if b == shooter or not b.alive:
			continue
		var d2: float = s_m.o.distance_squared_to(b.motion.o)
		if d2 < best_d2:
			var r2: Dictionary = _hit_test_ac(from_ac, to_ac, b.motion)
			if bool(r2["hit"]):
				best = b
				best_d2 = d2
				best_zone = int(r2["zone"])
				best_t = float(r2["t"]) * max_t
	if best == null:
		return {}
	return {"target": best, "zone": best_zone, "t": best_t, "point": from_ac + dir_ac * best_t}


func _world_impact_ac(pos_ac: Vector3) -> void:
	ImpactFX.spark(world_root, _godot_from_ac(pos_ac), Color(1.0, 0.82, 0.45, 1.0), 0.16)


func _apply_hit_impact(gun_id: int, shooter, target, zone: int, point_ac: Vector3, dir_ac := Vector3.ZERO) -> void:
	var col := Color(1.0, 0.82, 0.3, 1.0) if zone == 2 else Color(1.0, 0.25, 0.2, 1.0)
	if target == player:
		col = Color(1.0, 0.3, 0.2, 1.0)
	ImpactFX.spark(world_root, _godot_from_ac(point_ac), col, 0.3 if gun_id == WeaponDB.SNIPER else 0.24)
	# Light gore (visual only): a dark red blood splat at the hit point, thrown along the
	# shot. Heavier hits (sniper, shotgun, head) splat a bit more; a knife less.
	var gore_amt := 1.0
	if gun_id == WeaponDB.SNIPER or gun_id == WeaponDB.SHOTGUN:
		gore_amt = 1.45
	elif gun_id == WeaponDB.KNIFE:
		gore_amt = 0.85
	elif zone == 2:
		gore_amt = 1.2
	BloodFX.spawn(world_root, _godot_from_ac(point_ac), _godot_from_ac(dir_ac), gore_amt)


func world_aim_ac(eye_ac: Vector3, dir_ac: Vector3, max_dist: float = 1000.0) -> Vector3:
	# AC rendergl.cpp readdepth() + weapon.cpp intersectgeometry(): worldpos is the world
	# surface hit under the crosshair (map depth; clients are drawn after readdepth).
	# Godot has no depth read here, so approximate it with the cube-grid world ray.
	var hit: Dictionary = map.ray_cube(eye_ac, dir_ac)
	var dist: float = max_dist
	if bool(hit["hit"]):
		dist = clampf(float(hit["dist"]), 0.001, max_dist)
	return eye_ac + dir_ac * dist


func resolve_gun_shot(shooter, gun_id: int, from_ac: Vector3, to_ac: Vector3) -> Dictionary:
	var res: Dictionary = _resolve_gun_shot_hit(shooter, gun_id, from_ac, to_ac)
	if gun_id != WeaponDB.KNIFE and gun_id != WeaponDB.GRENADE:
		_notify_gunshot(shooter, from_ac)
	return res


func _notify_gunshot(shooter, from_ac: Vector3) -> void:
	# Bots in hearing range react to enemy gunfire (Bot.hear_gunshot).
	if round_over:
		return
	for b in bots:
		if b == null or not b.alive or b == shooter:
			continue
		b.hear_gunshot(shooter, from_ac, 0)


func _resolve_gun_shot_hit(shooter, gun_id: int, from_ac: Vector3, to_ac: Vector3) -> Dictionary:
	# weapon.cpp gun::attack(): attackphysics(from, to) shortens `to` to the world hit;
	# raydamage() then tests players between from and to.
	var res := {"hit_enemy": false, "killed": false, "gib": false}
	if gun_id == WeaponDB.SHOTGUN:
		return _resolve_shotgun(shooter, from_ac, to_ac)
	var delta: Vector3 = to_ac - from_ac
	var length: float = delta.length()
	if length <= 0.00001:
		return res
	var dir_ac: Vector3 = delta / length
	var world_hit := false
	var wdist: float = length
	var r: Dictionary = map.ray_cube(from_ac, dir_ac)
	if bool(r["hit"]) and float(r["dist"]) <= length:
		world_hit = true
		wdist = float(r["dist"])
	var hit: Dictionary = _trace_targets(shooter, from_ac, dir_ac, wdist)
	if not hit.is_empty():
		var target: Object = hit["target"]
		var zone: int = int(hit["zone"])
		var point_ac: Vector3 = hit["point"] as Vector3
		var d: Dictionary = WeaponDB.def(gun_id)
		var dmg: int = int(d["damage"])
		var gib := false
		if gun_id == WeaponDB.KNIFE:
			gib = true
		elif gun_id == WeaponDB.SNIPER and shooter == player and zone == 2:
			dmg *= 3
			gib = true
		_apply_hit_impact(gun_id, shooter, target, zone, point_ac, dir_ac)
		var bot: Bot = target as Bot
		if bot != null:
			var killed: bool = bot.take_damage(dmg, gun_id, gib, shooter)
			if killed:
				if shooter == player:
					_on_bot_killed(bot, gun_id, gib)
				elif shooter is Bot:
					_on_bot_killed_by_bot(shooter as Bot, bot, gun_id, gib)
				res["killed"] = true
			res["hit_enemy"] = true
			res["gib"] = gib
		elif target == player and target != shooter:
			player.take_damage(dmg, gun_id, shooter.bot_name, _godot_from_ac(dir_ac), gib)
			res["hit_enemy"] = true
			res["killed"] = not player.alive
			res["gib"] = gib
		return res
	if world_hit:
		_world_impact_ac(from_ac + dir_ac * wdist)
	return res


func resolve_knife(shooter, from_ac: Vector3, to_ac: Vector3) -> Dictionary:
	return resolve_gun_shot(shooter, WeaponDB.KNIFE, from_ac, to_ac)


func _resolve_shotgun(shooter, from_ac: Vector3, to_ac: Vector3) -> Dictionary:
	# weapon.cpp createrays() + raydamage(): 3 rings x SGRAYS rays, ring hit counts
	# (outer/mid/close), SGDMGBONUS when from->target eye <= 5, gib when all 63 hit.
	var res := {"hit_enemy": false, "killed": false, "gib": false}
	var aim_vec: Vector3 = from_ac - to_ac
	var f: float = aim_vec.length() / 10.0
	if f <= 0.00001:
		return res
	var dir_ac: Vector3 = aim_vec.normalized()
	var spoke: Vector3 = dir_ac.cross(Vector3(0.0, 0.0, 1.0))
	if spoke.length_squared() < 0.01:
		spoke = dir_ac.cross(Vector3(1.0, 0.0, 0.0))
	spoke = spoke.normalized() * f
	var bases: Array[float] = [SG_CO_BASE, SG_CM_BASE, SG_CC_BASE]
	var wranges: Array[int] = [SG_CO_RANGE, SG_CM_RANGE, SG_CC_RANGE]
	var targets: Array = []
	if shooter != player and player != null and player.alive:
		targets.append(player)
	for b in bots:
		if b != shooter and b.alive:
			targets.append(b)
	var s_m = _shooter_motion(shooter)
	var hit_map := {}
	var push_dir_g: Vector3 = _godot_from_ac((to_ac - from_ac).normalized())
	for k in 3:
		var base: float = bases[k]
		var wr: int = wranges[k]
		var rnddir: float = randf() * TAU
		for i in SG_RAYS:
			var p: Vector3 = spoke * (base + float(randi() % wr) / 100.0)
			p = p.rotated(dir_ac, TAU / float(SG_RAYS) * float(i) + rnddir)
			var r_ac: Vector3 = to_ac + p
			var ray_vec: Vector3 = r_ac - from_ac
			var rlen: float = ray_vec.length()
			if rlen < 0.001:
				continue
			var ray_dir: Vector3 = ray_vec / rlen
			var wr_hit: Dictionary = map.ray_cube(from_ac, ray_dir)
			var lim: float = rlen
			if bool(wr_hit["hit"]) and float(wr_hit["dist"]) < lim:
				lim = float(wr_hit["dist"])
				if i % 5 == 0:
					_world_impact_ac(from_ac + ray_dir * lim)
			# intersectclosest() per ray: player1 first, then bots by eye distance.
			var best: Object = null
			var best_d2 := 1.0e16
			var ray_to: Vector3 = from_ac + ray_dir * lim
			if shooter != player and player != null and player.alive:
				var rp: Dictionary = _hit_test_ac(from_ac, ray_to, player.motion)
				if bool(rp["hit"]):
					best = player
					best_d2 = s_m.o.distance_squared_to(player.motion.o)
			for b in bots:
				if b == shooter or not b.alive:
					continue
				var d2: float = s_m.o.distance_squared_to(b.motion.o)
				if d2 < best_d2:
					var rb: Dictionary = _hit_test_ac(from_ac, ray_to, b.motion)
					if bool(rb["hit"]):
						best = b
						best_d2 = d2
			if best != null:
				if not hit_map.has(best):
					hit_map[best] = [0, 0, 0]
				var cnt: Array = hit_map[best]
				cnt[k] = int(cnt[k]) + 1
	for target in hit_map.keys():
		var cnt2: Array = hit_map[target]
		var no: int = int(cnt2[0])
		var nm: int = int(cnt2[1])
		var nc: int = int(cnt2[2])
		var numhits: int = no + nm + nc
		var dmg4r: float = (SG_DMGTOTAL / (float(SG_RAYS) * 100.0)) * (float(no) * SG_CO_DMG * 10.0 + float(nm) * SG_CM_DMG * 10.0 + float(nc) * SG_CC_DMG * 10.0)
		var tm: ACMotion = _shooter_motion(target)
		if from_ac.distance_to(tm.o) <= SG_BONUS_DIST:
			dmg4r += SG_BONUS_DMG
		var dmgreal: int = int(ceil(dmg4r))
		var gib: bool = numhits == SG_RAYS * 3
		var bot: Bot = target as Bot
		if bot != null:
			var killed: bool = bot.take_damage(dmgreal, WeaponDB.SHOTGUN, gib, shooter)
			_apply_hit_impact(WeaponDB.SHOTGUN, shooter, target, 1, bot.motion.o, (to_ac - from_ac).normalized())
			if killed:
				if shooter == player:
					_on_bot_killed(bot, WeaponDB.SHOTGUN, gib)
				elif shooter is Bot:
					_on_bot_killed_by_bot(shooter as Bot, bot, WeaponDB.SHOTGUN, gib)
				res["killed"] = true
			res["hit_enemy"] = true
			res["gib"] = gib
		elif target == player and target != shooter:
			player.take_damage(dmgreal, WeaponDB.SHOTGUN, shooter.bot_name, push_dir_g, gib)
			res["hit_enemy"] = true
			res["killed"] = not player.alive
			res["gib"] = gib
	return res


func resolve_bot_shot(bot: Bot, from_ac: Vector3, dir_ac: Vector3, gun_id: int = WeaponDB.ASSAULT) -> void:
	var to_ac: Vector3 = from_ac + dir_ac * 400.0
	var res: Dictionary = resolve_gun_shot(bot, gun_id, from_ac, to_ac)
	var endp: Vector3 = _godot_from_ac(from_ac + dir_ac * 60.0)
	if bool(res["hit_enemy"]):
		endp = _godot_from_ac(from_ac + dir_ac * 20.0)
	ImpactFX.tracer(world_root, _godot_from_ac(from_ac), endp, Color(1.0, 0.55, 0.3, 0.45))
