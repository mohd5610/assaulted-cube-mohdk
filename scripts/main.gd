class_name AcMain
extends Node
## Root game controller: builds UI, starts/ends matches, owns the world, runs rounds and respawns.

const BOT_NAMES := ["Viper", "Blaze", "Kilo", "Nova", "Rook", "Ghost", "Talon", "Echo", "Frost", "Dusk"]
const BOT_PRIMARIES := [Weapons.ASSAULT, Weapons.SUBGUN, Weapons.CARBINE, Weapons.SHOTGUN, Weapons.SNIPER]
const ROUND_TIME := 60.0
const INTERMISSION_TIME := 3.0

var world: Node3D = null
var arena: Arena = null
var effects: Effects = null
var flags: FlagManager = null
var player: Player = null
var bots: Array = []
var combatants: Array = []

var match_config: Dictionary = {}
var team_scores: Array = [0, 0]
var time_left := 0.0
var match_time := 0.0
var round_active := false
var round_num := 0
var intermission := 0.0
var round_time := 0.0
var respawn_timers: Dictionary = {}

var ui_layer: CanvasLayer = null
var hud: Hud = null
var menu: MainMenu = null
var pause_menu: PauseMenu = null
var match_over: MatchOver = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	Game.main = self
	_build_ui()
	Game.set_state(Game.State.MENU)
	menu.open()
	_set_mouse_captured(false)
	var uargs := OS.get_cmdline_user_args()
	if uargs.has("--autotest"):
		var tr := TestRunner.new()
		tr.name = "TestRunner"
		add_child(tr)
	elif uargs.has("--capture"):
		var cr := CaptureRunner.new()
		cr.name = "CaptureRunner"
		add_child(cr)


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UI"
	ui_layer.layer = 10
	ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui_layer)
	hud = Hud.new()
	hud.name = "Hud"
	hud.visible = false
	ui_layer.add_child(hud)
	menu = MainMenu.new()
	menu.name = "MainMenu"
	ui_layer.add_child(menu)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	ui_layer.add_child(pause_menu)
	match_over = MatchOver.new()
	match_over.name = "MatchOver"
	ui_layer.add_child(match_over)
	menu.start_game.connect(start_match)
	menu.quit_requested.connect(func(): get_tree().quit())
	pause_menu.resume_requested.connect(resume_game)
	pause_menu.restart_requested.connect(func(): start_match(match_config))
	pause_menu.quit_requested.connect(quit_to_menu)
	match_over.rematch_requested.connect(func(): start_match(match_config))
	match_over.menu_requested.connect(quit_to_menu)
	Game.announce.connect(hud.announce)
	Game.kill_feed.connect(hud.add_kill_feed)


func _set_mouse_captured(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if Game.state == Game.State.PLAYING:
			pause_game()
			get_viewport().set_input_as_handled()
		elif Game.state == Game.State.PAUSED:
			resume_game()
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ match lifecycle

func _normalize_config(cfg: Dictionary) -> Dictionary:
	var out := {}
	out["mode_id"] = str(cfg.get("mode_id", "dm"))
	out["map_id"] = str(cfg.get("map_id", Maps.DEFAULT_MAP))
	var pk := str(cfg.get("primary_key", ""))
	if pk == "":
		if cfg.has("primary_id"):
			pk = Weapons.primary_key(int(cfg.primary_id))
		else:
			pk = str(Game.settings.get("primary", "assault"))
	if not (pk in Weapons.PRIMARY_KEYS):
		pk = "assault"
	out["primary_key"] = pk
	out["primary_id"] = Weapons.primary_id_from_key(pk)
	out["bots"] = clampi(int(cfg.get("bots", 5)), 0, 10)
	out["skill"] = clampi(int(cfg.get("skill", 2)), 0, BotSkills.SKILLS.size() - 1)
	var base_mode: Dictionary = Modes.get_mode(str(out["mode_id"]))
	out["score_limit"] = clampi(int(cfg.get("score_limit", base_mode.score_limit)), 1, 100)
	out["time_limit"] = clampi(int(cfg.get("time_limit", base_mode.time_limit)), 30, 3600)
	return out


func _teardown_world() -> void:
	respawn_timers.clear()
	if hud != null:
		hud.clear_feed()
	if world != null:
		if world.get_parent() == self:
			remove_child(world)
		world.queue_free()
	world = null
	arena = null
	effects = null
	flags = null
	player = null
	bots = []
	combatants = []
	Game.clear_match_refs()


func start_match(cfg: Dictionary = {}) -> bool:
	get_tree().paused = false
	_teardown_world()
	match_config = _normalize_config(cfg)
	var pk: String = str(match_config.primary_key)
	if str(Game.settings.get("primary", "assault")) != pk:
		Game.set_setting("primary", pk)
	Game.mode = Modes.build(str(match_config.mode_id), int(match_config.score_limit), int(match_config.time_limit))
	Game.map_def = Maps.get_map(str(match_config.map_id))
	var mode: Dictionary = Game.mode
	var map_def: Dictionary = Game.map_def
	team_scores = [0, 0]
	Game.team_scores = team_scores
	match_time = 0.0
	time_left = float(mode.time_limit)
	round_active = true
	round_num = 0
	intermission = 0.0
	round_time = 0.0

	world = Node3D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	arena = Arena.new()
	arena.name = "Arena"
	world.add_child(arena)
	arena.build(map_def, mode)
	effects = Effects.new()
	effects.name = "Effects"
	world.add_child(effects)
	Game.arena = arena
	Game.effects = effects
	Game.pickups = arena.pickups
	flags = null
	Game.flags = null
	if str(mode.flags) != "":
		flags = FlagManager.new()
		flags.name = "Flags"
		world.add_child(flags)
		flags.setup(str(mode.flags), mode, arena)
		flags.scored.connect(_on_flag_scored)
		Game.flags = flags

	player = Player.new()
	player.name = "Player"
	player.display_name = str(Game.settings.get("player_name", "Player"))
	player.team = 0
	world.add_child(player)
	player.died.connect(_on_combatant_died)
	player.hit_confirm.connect(hud.on_hit_confirm)
	player.damaged_fx.connect(hud.on_player_damaged)
	combatants.append(player)
	spawn_player_weapons()
	_spawn_bots(int(match_config.bots), int(match_config.skill))
	Game.main = self
	Game.player = player
	Game.bots = bots
	Game.combatants = combatants

	hud.clear_feed()
	hud.visible = true
	menu.visible = false
	match_over.close()
	pause_menu.close()
	Game.set_state(Game.State.PLAYING)
	_set_mouse_captured(true)
	hud.announce("%s — %s" % [str(mode.name).to_upper(), str(map_def.name).to_upper()], AcUi.COL_ACCENT)
	if bool(mode.rounds):
		round_active = false
		round_num = 0
		intermission = 0.0
		_start_round()
	else:
		for c in combatants:
			_respawn(c)
	return true


func spawn_player_weapons() -> void:
	# kept as a named hook so tests can verify player ready state
	pass


func _spawn_bots(count: int, skill_idx: int) -> void:
	var team_mode := bool(Game.mode.get("team", false))
	var pname := str(Game.settings.get("player_name", "Player"))
	for i in count:
		var nm: String = BOT_NAMES[i % BOT_NAMES.size()]
		if nm == pname:
			nm += " Bot"
		if i >= BOT_NAMES.size():
			nm += " %d" % (i / BOT_NAMES.size() + 1)
		var tm := (1 if i % 2 == 0 else 0) if team_mode else (i % 2)
		var pid: int = BOT_PRIMARIES[i % BOT_PRIMARIES.size()]
		var b := Bot.new()
		b.name = "Bot_%d_%s" % [i, nm]
		b.setup(nm, tm, skill_idx, pid, i)
		world.add_child(b)
		b.died.connect(_on_combatant_died)
		bots.append(b)
		combatants.append(b)


func _respawn(c: Combatant) -> void:
	if c == null or not is_instance_valid(c) or arena == null:
		return
	var avoid: Array = []
	for o in combatants:
		if is_instance_valid(o) and o != c and o.alive and not Game.are_friends(c, o):
			avoid.append(o.global_position)
	var sp: Dictionary = arena.pick_spawn(int(c.team), Modes.uses_ffa_spawns(Game.mode), avoid)
	var yaw: float = arena.open_yaw_from(sp.pos, float(sp.yaw))
	c.respawn_at(sp.pos, yaw)


func get_respawn_time(c) -> float:
	if c != null and respawn_timers.has(c):
		return maxf(float(respawn_timers[c]), 0.0)
	return 0.0


func report_noise(shooter, _mult: float = 1.0) -> void:
	if Game.state != Game.State.PLAYING:
		return
	if shooter == null or not is_instance_valid(shooter):
		return
	for b in bots:
		if is_instance_valid(b) and b != shooter and b.alive:
			b.hear_noise(shooter.global_position, shooter)


func pause_game() -> void:
	if Game.state != Game.State.PLAYING:
		return
	get_tree().paused = true
	Game.set_state(Game.State.PAUSED)
	_set_mouse_captured(false)
	pause_menu.open()


func resume_game() -> void:
	if Game.state != Game.State.PAUSED:
		return
	get_tree().paused = false
	pause_menu.close()
	Game.set_state(Game.State.PLAYING)
	_set_mouse_captured(true)


func restart_match() -> void:
	if match_config.is_empty():
		return
	start_match(match_config.duplicate(true))


func quit_to_menu() -> void:
	get_tree().paused = false
	pause_menu.close()
	match_over.close()
	_teardown_world()
	Game.main = self
	Game.mode = {}
	Game.map_def = {}
	hud.visible = false
	Game.set_state(Game.State.MENU)
	menu.visible = true
	menu.open()
	_set_mouse_captured(false)


# ------------------------------------------------------------------ per-frame

func _physics_process(delta: float) -> void:
	if Game.state != Game.State.PLAYING:
		return
	match_time += delta
	Game.match_time = match_time
	time_left -= delta
	if time_left <= 0.0:
		time_left = 0.0
		_end_by_time()
		return
	# deathmatch respawns
	if not respawn_timers.is_empty():
		for c in respawn_timers.keys():
			var t: float = float(respawn_timers[c]) - delta
			if t <= 0.0:
				respawn_timers.erase(c)
				if is_instance_valid(c) and not c.alive and Game.state == Game.State.PLAYING:
					_respawn(c)
			else:
				respawn_timers[c] = t
	# round modes
	if bool(Game.mode.get("rounds", false)):
		if round_active:
			round_time -= delta
			var alive_count := 0
			for c in combatants:
				if is_instance_valid(c) and c.alive:
					alive_count += 1
			if alive_count <= 1:
				_end_round()
			elif round_time <= 0.0:
				_end_round()
		else:
			intermission -= delta
			if intermission <= 0.0 and Game.state == Game.State.PLAYING:
				_start_round()


func _on_combatant_died(victim, killer, weapon_id: int, headshot: bool, gibbed: bool) -> void:
	if Game.state != Game.State.PLAYING:
		return
	if victim == null or not is_instance_valid(victim):
		return
	var mode: Dictionary = Game.mode
	var def := Weapons.get_def(weapon_id)
	var vk: Combatant = null
	if killer != null and is_instance_valid(killer) and killer != victim:
		vk = killer
	if vk != null:
		vk.frags += 1
		if not bool(mode.get("rounds", false)):
			vk.score += 1
			if bool(mode.get("team", false)):
				team_scores[int(vk.team) % 2] += 1
	else:
		if not bool(mode.get("rounds", false)):
			victim.score = maxi(0, int(victim.score) - 1)
	var msg := ""
	if vk != null:
		var verb := str(def.get("verb_head", "")) if (headshot and str(def.get("verb_head", "")) != "") else str(def.get("verb", "killed"))
		msg = "%s [%s] %s %s" % [vk.display_name, str(def.name), verb, victim.display_name]
		if headshot and str(def.get("verb_head", "")) == "":
			msg += " (HEADSHOT)"
	else:
		msg = "%s %s" % [victim.display_name, "blew up" if weapon_id == Weapons.GRENADE else "died"]
	if gibbed:
		msg += " (GIB)"
	var col := AcUi.COL_TEXT
	if bool(mode.get("team", false)) and vk != null:
		col = Modes.TEAM_COLORS[int(vk.team) % 2].lightened(0.25)
	if vk != null and vk.is_player:
		col = AcUi.COL_ACCENT
	elif victim.is_player:
		col = Color(1.0, 0.55, 0.45)
	if hud != null:
		hud.add_kill_feed(msg, col)
	if not bool(mode.get("rounds", false)):
		respawn_timers[victim] = Combatant.RESPAWN_TIME
	_check_match_end()


func _on_flag_scored(team: int, points: int, actor, text: String) -> void:
	if Game.state != Game.State.PLAYING:
		return
	var t := clampi(team, 0, 1)
	if bool(Game.mode.get("team", false)):
		team_scores[t] += points
	if actor != null and is_instance_valid(actor):
		actor.score += points
	var col: Color = Modes.TEAM_COLORS[t] if bool(Game.mode.get("team", false)) else AcUi.COL_ACCENT
	hud.announce(text, col)
	hud.add_kill_feed(text, col)
	_check_match_end()


func _start_round() -> void:
	round_num += 1
	round_active = true
	round_time = ROUND_TIME
	respawn_timers.clear()
	if flags != null:
		flags.reset_for_round()
	if arena != null:
		for p in arena.pickups:
			if is_instance_valid(p):
				p.reset_pickup()
	for c in combatants:
		if is_instance_valid(c):
			_respawn(c)
	hud.announce("ROUND %d — FIGHT!" % round_num, AcUi.COL_ACCENT)


func _end_round() -> void:
	if not round_active:
		return
	round_active = false
	intermission = INTERMISSION_TIME
	var mode: Dictionary = Game.mode
	var alive_ffa: Array = []
	var alive_team := [0, 0]
	for c in combatants:
		if is_instance_valid(c) and c.alive:
			alive_ffa.append(c)
			alive_team[int(c.team) % 2] += 1
	if bool(mode.get("team", false)):
		var wt := -1
		if alive_team[0] > alive_team[1]:
			wt = 0
		elif alive_team[1] > alive_team[0]:
			wt = 1
		if wt >= 0:
			team_scores[wt] += 1
			for c in combatants:
				if is_instance_valid(c) and int(c.team) % 2 == wt:
					c.score += 1
			hud.announce("%s WINS THE ROUND" % Modes.TEAM_NAMES[wt], Modes.TEAM_COLORS[wt])
		else:
			hud.announce("ROUND DRAW", Color(0.8, 0.82, 0.86))
	else:
		if alive_ffa.size() == 1:
			var w: Combatant = alive_ffa[0]
			w.score += 1
			if w.is_player:
				hud.announce("YOU WIN THE ROUND", AcUi.COL_GOOD)
			else:
				hud.announce("%s WINS THE ROUND" % w.display_name, AcUi.COL_ACCENT)
		else:
			hud.announce("ROUND DRAW", Color(0.8, 0.82, 0.86))
	_check_match_end()


func _check_match_end() -> void:
	if Game.state != Game.State.PLAYING:
		return
	var mode: Dictionary = Game.mode
	if mode.is_empty():
		return
	var limit := int(mode.score_limit)
	if bool(mode.get("team", false)):
		if int(team_scores[0]) >= limit:
			_end_match(0, null)
		elif int(team_scores[1]) >= limit:
			_end_match(1, null)
	else:
		var best: Combatant = null
		for c in combatants:
			if is_instance_valid(c) and (best == null or int(c.score) > int(best.score)):
				best = c
		if best != null and int(best.score) >= limit:
			_end_match(-1, best)


func _end_by_time() -> void:
	var wt := -1
	var w: Combatant = null
	if bool(Game.mode.get("team", false)):
		if int(team_scores[0]) > int(team_scores[1]):
			wt = 0
		elif int(team_scores[1]) > int(team_scores[0]):
			wt = 1
	else:
		var best: Combatant = null
		var best_s := -1
		var best_count := 0
		for c in combatants:
			if not is_instance_valid(c):
				continue
			var s := int(c.score)
			if s > best_s:
				best_s = s
				best = c
				best_count = 1
			elif s == best_s:
				best_count += 1
		if best_count == 1:
			w = best
	_end_match(wt, w)


func _standings() -> Array:
	var entries: Array = []
	var team_mode := bool(Game.mode.get("team", false))
	for c in combatants:
		if not is_instance_valid(c):
			continue
		var col := AcUi.COL_TEXT
		if team_mode:
			col = Modes.TEAM_COLORS[int(c.team) % 2].lightened(0.2)
		entries.append({
			"name": str(c.display_name), "is_player": bool(c.is_player), "team": int(c.team),
			"score": int(c.score), "frags": int(c.frags), "deaths": int(c.deaths),
			"acc": int(round(c.get_accuracy())), "color": col
		})
	entries.sort_custom(func(a, b):
		if team_mode and int(a.team) != int(b.team):
			return int(a.team) < int(b.team)
		if int(a.score) != int(b.score):
			return int(a.score) > int(b.score)
		if int(a.frags) != int(b.frags):
			return int(a.frags) > int(b.frags)
		return int(a.deaths) < int(b.deaths)
	)
	return entries


func _end_match(winner_team: int, winner: Combatant) -> void:
	if Game.state == Game.State.MATCH_OVER or Game.state != Game.State.PLAYING:
		return
	var mode: Dictionary = Game.mode
	var team_mode := bool(mode.get("team", false))
	var title := "DRAW"
	var tcol := AcUi.COL_DIM
	if team_mode:
		if winner_team == 0:
			title = "VICTORY"
			tcol = AcUi.COL_GOOD
		elif winner_team == 1:
			title = "DEFEAT"
			tcol = AcUi.COL_BAD
	else:
		if winner != null and bool(winner.is_player):
			title = "VICTORY"
			tcol = AcUi.COL_GOOD
		elif winner != null:
			title = "DEFEAT"
			tcol = AcUi.COL_BAD
	var subtitle := "%s  ·  %s" % [str(mode.name), str(Game.map_def.name)]
	if team_mode:
		subtitle += "   —   CLA %d : %d RVSF" % [int(team_scores[0]), int(team_scores[1])]
	elif winner != null:
		subtitle += "   —   %s wins with %d points" % [str(winner.display_name), int(winner.score)]
	else:
		subtitle += "   —   time limit reached"
	get_tree().paused = true
	_set_mouse_captured(false)
	pause_menu.close()
	Game.set_state(Game.State.MATCH_OVER)
	match_over.open(title, subtitle, _standings(), tcol)
