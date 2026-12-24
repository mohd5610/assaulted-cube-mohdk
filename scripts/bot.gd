class_name Bot
extends Node3D
## AssaultCube deathmatch bot (simplified AI, authentic movement/physics layer).
## Facts from AC bot/bot.cpp and server.h:
##   - bot maxspeed 22.0 (player is 16.0)
##   - weapon: assault rifle (GUN_ASSAULT): damage 22, attackdelay 120 ms, spread 18
## Simulation: Game calls sim_tick() at 200 Hz; movement runs through ACMotion on the
## cube grid (same collide/gravity/jump rules as the player). AI decisions are reduced
## to sight/path/strafe/shoot; full AC bot tactical code is still deferred.
## Human-like layer (docs/BOT_HUMAN_REPORT.md): visual tracking lag, aim error that
## converges with slow hand sway and flinches when hit, burst fire with pauses (shorter
## bursts at range), variable strafe runs with short pauses, counter-strafing while
## firing at range, occasional strafing jumps, retreat to health when badly hurt and
## backpedal while reloading.
## Visual: AC player model (MD2), unlit; model yaw = AC yaw.

const MAXSPEED := 22.0
const EYE_HEIGHT := 4.5
const VIEW_RANGE := 65.0
const RESPAWN_TIME_MS := 5000.0  # AC bot.cpp: respawn after dead >= 5000 ms
const FIRE_DELAY_MS := 120.0
const THINK_INTERVAL_MS := 100.0
const RELOAD_TIME_MS := 2000.0
const MAG_SIZE := 20
const RESERVE_START := 40
const MIN_DESIRED_AMMO := 6  # bot_skill.cfg assault sMinDesiredAmmo = 6
const STRAFE_RAY_DIST := 3.0
const RETREAT_HEALTH := 32          # badly hurt bots fall back to a health item
const TRACK_HIST_MS := 600.0        # target position history kept for tracking lag

# ---- AC bot skill table -----------------------------------------------------
# Source: bot_skill.cfg (AC-master/bot/bot_skill.cfg) read by botmanager.cpp
# CreateSkillData() into m_BotSkills[0..4]; 0 = best .. 4 = bad (bot.h m_sSkillNr).
# Values are the bot_skill.cfg values (the file overrides the InitSkillData defaults
# for every key it lists; min_general_delay/max_general_delay are not parsed by
# botmanager.cpp and are not used here). Delays are stored in milliseconds
# (cfg seconds * 1000). Keys track_lag_ms, aim_*, burst_* and strafe_* are human-like
# additions (not in bot_skill.cfg); sources and reasons are in docs/BOT_HUMAN_REPORT.md.
const SKILL_NAMES := ["best", "good", "medium", "worse", "bad"]
const SKILL_DATA := [
	{"name": "best", "min_x_aim_speed": 330.0, "max_x_aim_speed": 355.0, "min_y_aim_speed": 350.0, "max_y_aim_speed": 375.0, "min_x_aim_offset": 15.0, "max_x_aim_offset": 20.0, "min_y_aim_offset": 10.0, "max_y_aim_offset": 15.0, "min_attack_ms": 100.0, "max_attack_ms": 400.0, "min_search_ms": 90.0, "max_search_ms": 120.0, "always_detect": 12.0, "predict": true, "circle_strafe": true, "search_items_in_combat": true, "hear_volume": 75, "fov": 200.0, "noise_x": 0.0, "noise_y": 0.0, "noise_z": 0.0, "track_lag_ms": 110.0, "aim_init_deg": 2.2, "aim_floor_deg": 0.45, "aim_half_ms": 300.0, "burst_min": 4, "burst_max": 8, "strafe_min_ms": 190.0, "strafe_max_ms": 520.0},
	{"name": "good", "min_x_aim_speed": 250.0, "max_x_aim_speed": 265.0, "min_y_aim_speed": 260.0, "max_y_aim_speed": 280.0, "min_x_aim_offset": 20.0, "max_x_aim_offset": 25.0, "min_y_aim_offset": 15.0, "max_y_aim_offset": 20.0, "min_attack_ms": 300.0, "max_attack_ms": 600.0, "min_search_ms": 120.0, "max_search_ms": 170.0, "always_detect": 10.0, "predict": true, "circle_strafe": true, "search_items_in_combat": true, "hear_volume": 60, "fov": 160.0, "noise_x": 3.0, "noise_y": 3.0, "noise_z": 6.0, "track_lag_ms": 140.0, "aim_init_deg": 4.0, "aim_floor_deg": 0.9, "aim_half_ms": 420.0, "burst_min": 3, "burst_max": 7, "strafe_min_ms": 180.0, "strafe_max_ms": 560.0},
	{"name": "medium", "min_x_aim_speed": 190.0, "max_x_aim_speed": 225.0, "min_y_aim_speed": 210.0, "max_y_aim_speed": 240.0, "min_x_aim_offset": 25.0, "max_x_aim_offset": 30.0, "min_y_aim_offset": 20.0, "max_y_aim_offset": 25.0, "min_attack_ms": 500.0, "max_attack_ms": 1100.0, "min_search_ms": 180.0, "max_search_ms": 220.0, "always_detect": 8.0, "predict": false, "circle_strafe": true, "search_items_in_combat": false, "hear_volume": 40, "fov": 140.0, "noise_x": 8.0, "noise_y": 8.0, "noise_z": 12.0, "track_lag_ms": 175.0, "aim_init_deg": 6.0, "aim_floor_deg": 1.6, "aim_half_ms": 560.0, "burst_min": 3, "burst_max": 6, "strafe_min_ms": 200.0, "strafe_max_ms": 620.0},
	{"name": "worse", "min_x_aim_speed": 155.0, "max_x_aim_speed": 170.0, "min_y_aim_speed": 175.0, "max_y_aim_speed": 195.0, "min_x_aim_offset": 30.0, "max_x_aim_offset": 35.0, "min_y_aim_offset": 25.0, "max_y_aim_offset": 30.0, "min_attack_ms": 1200.0, "max_attack_ms": 1600.0, "min_search_ms": 250.0, "max_search_ms": 300.0, "always_detect": 6.0, "predict": false, "circle_strafe": false, "search_items_in_combat": false, "hear_volume": 30, "fov": 120.0, "noise_x": 15.0, "noise_y": 15.0, "noise_z": 25.0, "track_lag_ms": 215.0, "aim_init_deg": 9.0, "aim_floor_deg": 2.6, "aim_half_ms": 720.0, "burst_min": 2, "burst_max": 5, "strafe_min_ms": 230.0, "strafe_max_ms": 680.0},
	{"name": "bad", "min_x_aim_speed": 60.0, "max_x_aim_speed": 90.0, "min_y_aim_speed": 80.0, "max_y_aim_speed": 110.0, "min_x_aim_offset": 35.0, "max_x_aim_offset": 40.0, "min_y_aim_offset": 30.0, "max_y_aim_offset": 35.0, "min_attack_ms": 1500.0, "max_attack_ms": 2000.0, "min_search_ms": 300.0, "max_search_ms": 360.0, "always_detect": 4.0, "predict": false, "circle_strafe": false, "search_items_in_combat": false, "hear_volume": 15, "fov": 110.0, "noise_x": 20.0, "noise_y": 20.0, "noise_z": 35.0, "track_lag_ms": 260.0, "aim_init_deg": 12.5, "aim_floor_deg": 4.0, "aim_half_ms": 950.0, "burst_min": 2, "burst_max": 4, "strafe_min_ms": 260.0, "strafe_max_ms": 740.0},
]
const HUNT_STOP_DIST := 3.0        # bot_ai.cpp HuntEnemy: stop within 3 cubes
const HUNT_MAX_MS := 8000.0        # safety bound on investigating a last-known position
const HUNT_LOOK_MS := 2600.0       # look around after reaching the last-known position
const HUNT_RETRY_MS := 3500.0      # bot_ai.cpp: m_iHuntDelay = lastmillis + 3500
const WANDER_GOAL := Vector2i(-9999, -9999)

# ---- Upgrades: ledge jumps, gunshot hearing, pain reaction, item pickups ----
const JUMP_TRIGGER_DIST := 1.8
const JUMP_REF_MAXSPEED := 16.0   # player maxspeed: bot jump impulse is scaled to this     # 2D cubes from a +2 ledge cell centre where the bot jumps
const JUMP_RESULT_MS := 700.0      # judge a ledge jump this long after it starts
const JUMP_FAILS_MAX := 3          # failed jumps at one ledge cell before it is avoided
const JUMP_BLOCK_MS := 6000.0
const HEAR_RANGE := 26.0           # gunshot hearing range at Good skill (hear_volume 60)
const HEAR_LOOK_MS := 3500.0       # walk toward a heard shot this long
const PICKUP_SEEK_DIST := 2.5      # same radius as the player pickup check (entities.cpp checkitems)
const PICKUP_HEALTH_BELOW := 50    # below this health the bot goes for a health item
const PICKUP_AMMO_BELOW := 20      # magazine + reserve rounds below which ammo items are wanted

# ---- AC model animation (model.h anim enum, md2.h getdefaultanim, rendermodel.cpp renderclient)
const ANIM_IDLE := 0
const ANIM_RUN := 1
const ANIM_ATTACK := 2
const ANIM_PAIN := 3
const ANIM_JUMP := 4
const ANIM_CROUCH_IDLE := 11
const ANIM_CROUCH_WALK := 12
const ANIM_CROUCH_ATTACK := 13
const ANIM_CROUCH_PAIN := 14
const ANIM_DEATH := 16
const ANIM_LYING_DEAD := 17
const ANIM_ALL := 26
const ANIM_LOOP := 1 << 8
const ANIM_START := 1 << 9
const ANIM_END := 1 << 10
const ANIM_REVERSE := 1 << 11
const ANIM_NOINTERP := 1 << 12
const ANIM_FRAME := [0, 40, 46, 54, 58, 62, 66, 69, 72, 84, 95, 112, 123, 135, 154, 160, 169, 173, 178, 184, 190, 183, 189, 197, 0]
const ANIM_RANGE := [40, 6, 8, 4, 4, 4, 3, 3, 12, 11, 17, 11, 12, 19, 6, 9, 4, 5, 6, 6, 8, 1, 1, 1, 7]
const ANIM_ANIMFR := [0, 1, 2, 3, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 21, 24]
const ANIM_INTERP_MS := 150.0
const PLAYER_MD2 := "res://assets/models/playermodels/tris.md2"
const PLAYER_CFG := "res://assets/models/playermodels/md2.cfg"
# Bulb glow (visual only): near a map light bulb the model warms up and a soft additive
# halo shows around it, so the character lights up when it walks under a light.
const BULB_GLOW_TAU := 0.12
const BULB_GLOW_COLOR := Color(0.95, 0.78, 0.45)
const BULB_HALO_COLOR := Color(1.0, 0.86, 0.58, 0.42)
const BULB_HALO_SIZE := 5.2
# ---- Phase 14 visual polish (visual only: never changes the sim, aim or hit math) --------
const VIS_YAW_TAU := 0.045          # render-rate body turn smoothing
const VIS_LIGHT_TAU := 0.10         # map light smoothing across cells
const VIS_LEAN_TAU := 0.11          # strafe/run lean easing
const VIS_BOB_HEIGHT := 0.075       # run bob amplitude in cubes
const VIS_BOB_TAU := 0.05
const VIS_RUN_HOLD_MS := 130.0      # keep the run cycle over short strafe pauses
const VIS_MAX_LEAN_DEG := 4.5       # side lean at full strafe speed
const VIS_FWD_LEAN_DEG := 3.0       # forward lean at full run speed
const VIS_LAND_SPRING_HZ := 2.9
const VIS_LAND_DIP_MAX := 0.34
const VIS_RECOIL_SHIFT := 0.11
const VIS_RECOIL_TAU := 0.065
const VIS_RECOIL_TILT_DEG := 1.6
const VIS_FLINCH_DEG := 6.0
const VIS_FLINCH_TAU := 0.09
const VIS_BREATH_MS := 3900.0
const VIS_BREATH_SHIFT := 0.012
const VIS_SHADOW_SIZE := 2.7

var game
var map: ACMap
var bot_name := "Bot"
var team := 0
var health := 100
var alive := true
var score := 0
var motion: ACMotion

var speed := MAXSPEED
var view_range := VIEW_RANGE
var fire_interval := FIRE_DELAY_MS / 1000.0
var passive := false   # test/dev hook: suppresses firing without stopping movement ticks
var _skill_nr := 1
var _skill: Dictionary = SKILL_DATA[1]

var path: Array[Vector2i] = []
var path_index := 0
var repath_ms := 0.0
var goal_cell := Vector2i(-1, -1)
var strafe_ms := 0.0
var strafe_sign := 1.0
var _strafe_check_ms := 0.0
var respawn_at_ms := 0.0
var mag_count := MAG_SIZE
var reserve_count := RESERVE_START
var reloading := false
var _reload_end_ms := 0.0
var _target_actor = null
var _see_target := false
var _circle_strafe := 1.0
var _strafe_active := true
# Human-like aim/tracking state (docs/BOT_HUMAN_REPORT.md).
var _track_hist: Array = []       # [{ms, pos}] recent target positions for tracking lag
var _err_yaw_amp := 0.0           # current aim error magnitude (degrees)
var _err_pitch_amp := 0.0
var _err_sign_y := 1.0
var _err_sign_p := 1.0
var _drift_y := 0.0               # slow hand sway added to the error offsets
var _drift_p := 0.0
var _drift_off_y := 0.0
var _drift_off_p := 0.0
var _drift_period_y := 3400.0
var _drift_period_p := 2600.0
var _last_target_lat := 0.0       # last target lateral velocity (strafe-reversal bump)
var _prev_target_air := false
var _next_combat_jump_ms := 0.0

var _model: Node3D
var _see_player := false
var _move_dir := Vector3.ZERO
var _last_pos := Vector3.ZERO
var _bob_t := 0.0
var _yaw := 0.0
var _pitch := 0.0
# AC bot visibility / memory / hunt state (bot_ai.cpp).
var _last_seen_ac := Vector3.ZERO
var _has_last_seen := false
var _last_seen_ms := -100000.0
var _seen_history: Array = []
var _history_record_ms := -100000.0
var _prev_enemy = null
var _next_search_ms := 0.0
var _shoot_ready_ms := 0.0
var _shots_fired := 0
var _hunting := false
var _hunt_actor = null
var _hunt_ac := Vector3.ZERO
var _prev_hunt_ac := Vector3.ZERO
var _hunt_started_ms := 0.0
var _hunt_reached_ms := 0.0
var _hunt_look_until_ms := 0.0
var _hunt_no_path_ms := 0.0
var _next_hunt_ms := 0.0
var _scan_yaw_target := 0.0
var _next_look_yaw_ms := 0.0
var _ai_move := 0.0
var _ai_strafe := 0.0
# Visual/animation state (AC renderclient uses lastmillis/lastpain/lastaction).
var _mat: ShaderMaterial
var _has_model := false
var _bulb_glow: MeshInstance3D
var _bulb_glow_mat: StandardMaterial3D
var _bulb_warm := 0.0
# Phase 14 visual polish state (render only).
var _vis_yaw := 0.0
var _vis_pitch := 0.0
var _vis_light := Color(1, 1, 1)
var _vis_light_init := false
var _vis_speed := 0.0
var _vis_lateral := 0.0
var _move_hold_ms := 0.0
var _vis_bob := 0.0
var _vis_lean := 0.0
var _vis_lean_fwd := 0.0
var _land_off := 0.0
var _land_vel := 0.0
var _recoil := 0.0
var _flinch := 0.0
var _was_onfloor := true
var _shadow: MeshInstance3D
var _shadow_mat: StandardMaterial3D
var _md2: Dictionary = {}
var _skin_idx := 0
var deaths := 0
var teamkills := 0
var clientnum := 0
var _varseed := 0
var _lastpain_ms := -100000.0
var _lastaction_ms := -100000.0
var _move := 0.0
var _strafe := 0.0
var _cur_anim: Dictionary = {}
var _prev_anim: Dictionary = {}
var _anim_switch_ms := -1.0e9
var _last_render_ms := -1.0e9
var _fire_ms := 0.0
var _burst_left := 0
var _burst_pause_ms := 0.0
var _think_ms := 0.0
var prev_feet := Vector3.ZERO
# Stuck recovery: trying to move but the feet do not advance.
var _stuck_ref_ac := Vector3.ZERO
var _stuck_ms := 0.0
var _detour_ms := 0.0
var _detour_sign := 1.0
# Upgrade state: totals (kept across respawns), hearing, ledge jumps.
var shots_total := 0
var jumps_made := 0
var pickups_taken := 0
var _investigate_ac := Vector3.ZERO
var _investigate_until_ms := -1.0
var _jump_cell := Vector2i(-1, -1)
var _jump_from_floor := 0.0
var _jump_attempt_ms := -1.0e9
var _jump_pending := false
var _jump_fails := 0
var _jump_block_cell := Vector2i(-1, -1)
var _jump_block_until_ms := 0.0


func setup(p_game, p_map: ACMap, p_name: String, p_team: int) -> void:
	game = p_game
	map = p_map
	bot_name = p_name
	team = p_team
	set_skill(Settings.bot_skill_index())
	motion = ACMotion.new()
	motion.setup(map, game, self, false, MAXSPEED, 1.1, EYE_HEIGHT)
	motion.is_bot = true
	# botmanager.cpp:897: setskin(m, team == TEAM_CLA ? rnd(4) : rnd(6), team);
	# renderclientp(): skinid = 1 + d->skin() -> playermodels/<team>/%02d.jpg (deathmatch).
	_skin_idx = randi() % (4 if team == 0 else 6)
	_varseed = randi() & 0xFFF
	_setup_model()
	_apply_yaw()
	_burst_pause_ms = 0.0
	strafe_ms = randf_range(500.0, 1400.0)
	_strafe_check_ms = 0.0
	_drift_off_y = randf_range(0.0, 6000.0)
	_drift_off_p = randf_range(0.0, 6000.0)
	_drift_period_y = randf_range(2400.0, 4600.0)
	_drift_period_p = randf_range(1900.0, 3600.0)
	_reset_aim_error()


func set_skill(nr: int) -> void:
	# botmanager.cpp ChangeBotSkill(Skill): switch the bot to skill nr 0..4.
	_skill_nr = clampi(nr, 0, SKILL_DATA.size() - 1)
	_skill = SKILL_DATA[_skill_nr]
	_circle_strafe = 1.0 if bool(_skill["circle_strafe"]) else 0.0


func skill_name() -> String:
	return str(_skill["name"])


func _setup_model() -> void:
	_model = Node3D.new()
	_model.name = "PlayerModel"
	add_child(_model)
	_md2 = MD2Loader.get_model(PLAYER_MD2, PLAYER_CFG)
	if not bool(_md2.get("ok", false)):
		return
	var mi: MeshInstance3D = MD2Loader.make_instance(_md2)
	_model.add_child(mi)
	# rendermodel.cpp:1079: in team mode the skin is <team>/<NN>_<red|blue>vest.jpg
	# (CLA 01..04_redvest, RVSF 01..06_bluevest). Fall back to the plain skin if absent.
	var teamname: String = "CLA" if team == 0 else "RVSF"
	var vest: String = "red" if team == 0 else "blue"
	var skin_path: String = "res://assets/models/playermodels/%s/%02d_%svest.jpg" % [teamname, _skin_idx + 1, vest]
	if not ResourceLoader.exists(skin_path):
		skin_path = "res://assets/models/playermodels/%s/%02d.jpg" % [teamname, _skin_idx + 1]
	if not ResourceLoader.exists(skin_path):
		skin_path = "res://assets/models/playermodels/CLA/01.jpg"
	_mat = MD2Loader.make_material(_md2, skin_path, Color(1, 1, 1))
	mi.material_override = _mat
	_has_model = true
	_build_bulb_glow()
	_build_contact_shadow()


## Additive warm halo that shows around the model when a map light bulb lights it.
func _build_bulb_glow() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	g.add_point(0.4, Color(1.0, 1.0, 1.0, 0.5))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_bulb_glow_mat = StandardMaterial3D.new()
	_bulb_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bulb_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bulb_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bulb_glow_mat.albedo_texture = tex
	_bulb_glow_mat.albedo_color = Color(BULB_HALO_COLOR.r, BULB_HALO_COLOR.g, BULB_HALO_COLOR.b, 0.0)
	_bulb_glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_bulb_glow_mat.billboard_keep_scale = true
	_bulb_glow_mat.disable_receive_shadows = true
	_bulb_glow_mat.disable_ambient_light = true
	_bulb_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_bulb_glow = MeshInstance3D.new()
	_bulb_glow.name = "BulbGlow"
	var qm := QuadMesh.new()
	qm.size = Vector2(BULB_HALO_SIZE, BULB_HALO_SIZE)
	_bulb_glow.mesh = qm
	_bulb_glow.material_override = _bulb_glow_mat
	_bulb_glow.position = Vector3(0.0, 2.8, 0.0)
	_bulb_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bulb_glow.visible = false
	add_child(_bulb_glow)


## Visual only: warm the model and its halo when a map light bulb is near.
func _update_bulb_light(delta: float) -> void:
	if _bulb_glow == null or _bulb_glow_mat == null:
		return
	var target := 0.0
	if alive and game != null and game.has_method("bulb_warmth"):
		target = float(game.bulb_warmth(global_position + Vector3(0.0, 2.8, 0.0)))
	_bulb_warm = lerpf(_bulb_warm, target, 1.0 - exp(-maxf(delta, 0.0001) / BULB_GLOW_TAU))
	if _bulb_warm < 0.01 and target <= 0.0:
		_bulb_warm = 0.0
	_bulb_glow.visible = _bulb_warm > 0.01
	_bulb_glow_mat.albedo_color = Color(BULB_HALO_COLOR.r, BULB_HALO_COLOR.g, BULB_HALO_COLOR.b, BULB_HALO_COLOR.a * _bulb_warm)


## Soft round contact shadow that sits on the floor under the character (visual only).
func _build_contact_shadow() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.55, Color(1, 1, 1, 0.45))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_texture = tex
	_shadow_mat.albedo_color = Color(0.02, 0.02, 0.03, 0.0)
	_shadow_mat.disable_receive_shadows = true
	_shadow_mat.disable_ambient_light = true
	_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shadow = MeshInstance3D.new()
	_shadow.name = "ContactShadow"
	var qm := QuadMesh.new()
	qm.size = Vector2(VIS_SHADOW_SIZE, VIS_SHADOW_SIZE)
	_shadow.mesh = qm
	_shadow.material_override = _shadow_mat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.visible = false
	add_child(_shadow)
	_shadow.top_level = true
	_shadow.rotation = Vector3(-PI * 0.5, 0.0, 0.0)


## Phase 14 visual only: start the small landing dip spring (same curve as the camera dip).
func _trigger_landing(fall_ms: float) -> void:
	var f: float = clampf((fall_ms - 120.0) / 600.0, 0.25, 1.0)
	_land_vel += VIS_LAND_DIP_MAX * TAU * VIS_LAND_SPRING_HZ * 2.718281828 * f


## Soft contact shadow on the floor under the model: grounds the character and shifts/shrinks
## with jump height. Uses the baked map floor; visual only.
func _update_contact_shadow(vis_feet: Vector3) -> void:
	if _shadow == null or _shadow_mat == null:
		return
	if not alive or map == null:
		_shadow.visible = false
		return
	var c: Vector2i = map.cell_of_pos(vis_feet)
	if not map.in_bounds(c.x, c.y):
		_shadow.visible = false
		return
	var floor_y: float = map.floor_at(c.x, c.y)
	var height: float = vis_feet.y - floor_y
	if height < -0.5 or height > 8.0:
		_shadow.visible = false
		return
	var k: float = clampf(1.0 - height / 8.0, 0.0, 1.0)
	var s: float = lerpf(0.55, 1.0, k)
	_shadow.visible = true
	_shadow.global_position = Vector3(vis_feet.x, floor_y + 0.035, vis_feet.z)
	_shadow.scale = Vector3(s, s, s)
	_shadow_mat.albedo_color = Color(0.02, 0.02, 0.03, 0.55 * k)


func eye_position() -> Vector3:
	if motion != null:
		return motion.godot_eye()
	return global_position + Vector3(0.0, EYE_HEIGHT, 0.0)


func _apply_yaw() -> void:
	# AC renderclient: player model yaw arg = d->yaw + 90, pitch = pitch/4
	# -> Godot basis Ry(90 - yaw) * Rz(-pitch) (mesh local coords are T(x,y,z)=(-x,z,-y)).
	var ppitch: float = deg_to_rad(float(motion.pitch) * 0.25) if motion != null else 0.0
	basis = Basis(Vector3.UP, deg_to_rad(90.0 - _yaw)) * Basis(Vector3.BACK, -ppitch)


# ---- AC bot_ai.cpp visibility, aim, combat navigation and last-known hunt --------

func _actor_motion(a) -> ACMotion:
	if a == null:
		return null
	if a == game.player:
		if game.player != null and game.player.alive:
			return game.player.motion
		return null
	if a is Bot:
		var b: Bot = a as Bot
		if b.alive:
			return b.motion
	return null


func _is_enemy_actor(a) -> bool:
	if a == null or a == self:
		return false
	# team_base(t) = t & 1 (entity.h)
	return (int(team) & 1) != (int(a.team) & 1)


func _visible_to(a) -> bool:
	var tm: ACMotion = _actor_motion(a)
	if tm == null or map == null:
		return false
	# AC ::IsVisible(o, target->o): TraceLine against map geometry with no extra margin.
	return map.ray_clear(motion.o, tm.o, 0.0)


func _in_fov(tm: ACMotion) -> bool:
	var dx: float = tm.o.x - motion.o.x
	var dy: float = tm.o.y - motion.o.y
	var d2: float = dx * dx + dy * dy
	if d2 < 0.0001:
		return true
	var yr: float = deg_to_rad(_yaw)
	var fx: float = sin(yr)
	var fy: float = -cos(yr)
	var dot: float = (fx * dx + fy * dy) / sqrt(d2)
	return dot >= cos(deg_to_rad(float(_skill["fov"]) * 0.5))


func _detect_enemy(a, tm: ACMotion) -> bool:
	# bot_ai.cpp DetectEnemy(): (IsInFOV(p) || alwaysDetectDistance > dist) && IsVisible(p)
	var d: float = motion.o.distance_to(tm.o)
	if not (_in_fov(tm) or d < float(_skill["always_detect"])):
		return false
	return map.ray_clear(motion.o, tm.o, 0.0)


func _record_seen(sim_ms: float, pos_ac: Vector3) -> void:
	# AC player history used by CheckHunt(): recent visible positions only.
	while not _seen_history.is_empty() and sim_ms - float(_seen_history[0]["ms"]) > 3000.0:
		_seen_history.pop_front()
	if _seen_history.is_empty() or sim_ms - _history_record_ms >= 100.0 or pos_ac.distance_to(_seen_history[_seen_history.size() - 1]["pos"]) > 0.5:
		_seen_history.append({"pos": pos_ac, "ms": sim_ms})
		_history_record_ms = sim_ms
		if _seen_history.size() > 64:
			_seen_history.pop_front()


func _choose_hunt_pos() -> Vector3:
	# Pick the most recent reachable seen position that is not the previous hunt position.
	for i in range(_seen_history.size() - 1, -1, -1):
		var p: Vector3 = _seen_history[i]["pos"]
		if _prev_hunt_ac != Vector3.ZERO and p.distance_to(_prev_hunt_ac) < 0.5:
			continue
		if map.is_walkable(floori(p.x), floori(p.y)):
			return p
	return _last_seen_ac


func _begin_hunt(from_actor, sim_ms: float) -> void:
	_hunt_actor = from_actor
	_hunting = true
	_hunt_started_ms = sim_ms
	_hunt_reached_ms = 0.0
	_hunt_look_until_ms = 0.0
	_hunt_no_path_ms = 0.0
	_hunt_ac = _choose_hunt_pos()
	_scan_yaw_target = _yaw
	_next_look_yaw_ms = 0.0
	path.clear()
	path_index = 0
	goal_cell = Vector2i(-1, -1)
	repath_ms = 0.0


func _end_hunt(sim_ms: float) -> void:
	if _hunt_ac != Vector3.ZERO:
		_prev_hunt_ac = _hunt_ac
	_hunting = false
	_hunt_actor = null
	_hunt_ac = Vector3.ZERO
	_hunt_reached_ms = 0.0
	_hunt_look_until_ms = 0.0
	_hunt_no_path_ms = 0.0
	_next_hunt_ms = sim_ms + HUNT_RETRY_MS
	path.clear()
	path_index = 0
	goal_cell = Vector2i(-1, -1)


func _lose_target(sim_ms: float, allow_hunt: bool) -> void:
	var lost = _target_actor
	if lost != null and _is_enemy_actor(lost):
		_prev_enemy = lost
	_target_actor = null
	_see_target = false
	_see_player = false
	_burst_left = 0
	_shots_fired = 0
	_track_hist.clear()
	if allow_hunt and lost != null and _has_last_seen and sim_ms >= _next_hunt_ms:
		_begin_hunt(lost, sim_ms)


func _update_enemy(sim_ms: float) -> void:
	if _target_actor != null:
		var tm: ACMotion = _actor_motion(_target_actor)
		if not _is_enemy_actor(_target_actor) or tm == null:
			_lose_target(sim_ms, false)
		elif map.ray_clear(motion.o, tm.o, 0.0):
			# Still visible: AC keeps an existing enemy regardless of FOV cone.
			_see_target = true
			_see_player = (_target_actor == game.player)
			_last_seen_ac = tm.o
			_has_last_seen = true
			_last_seen_ms = sim_ms
			_record_seen(sim_ms, tm.o)
			_record_track(tm.o, sim_ms)
		else:
			# Lost line of sight behind solid geometry: drop the live target now.
			_lose_target(sim_ms, true)

	if _target_actor != null:
		return
	_see_target = false
	_see_player = false
	if sim_ms < _next_search_ms:
		return
	# bot_ai.cpp FindEnemy(): search delay then nearest visible enemy in FOV/always-detect.
	_next_search_ms = sim_ms + randf_range(float(_skill["min_search_ms"]), float(_skill["max_search_ms"]))
	var best = null
	var best_dist := 1.0e12
	for a in game.actors():
		if a == null or a == self:
			continue
		if not _is_enemy_actor(a):
			continue
		var atm: ACMotion = _actor_motion(a)
		if atm == null:
			continue
		if not _detect_enemy(a, atm):
			continue
		var d: float = motion.o.distance_to(atm.o)
		if d < best_dist:
			best_dist = d
			best = a
	if best != null:
		_target_actor = best
		_see_target = true
		_see_player = (best == game.player)
		var btm: ACMotion = _actor_motion(best)
		if btm != null:
			_last_seen_ac = btm.o
			_has_last_seen = true
			_last_seen_ms = sim_ms
			_record_seen(sim_ms, btm.o)
			_begin_tracking(btm, sim_ms)
		# Reaction delay before the first shot at a newly found enemy (AC m_iShootDelay).
		_shoot_ready_ms = sim_ms + randf_range(float(_skill["min_attack_ms"]), float(_skill["max_attack_ms"]))
		_hunting = false
		_hunt_actor = null
		_hunt_ac = Vector3.ZERO
		_burst_left = 0
		_burst_pause_ms = 0.0
		_fire_ms = 0.0
		_shots_fired = 0


func _update_reload_check(sim_ms: float) -> void:
	# bot_ai.cpp CheckReload(): mag < sMinDesiredAmmo and no visible enemy (or empty).
	if reloading or reserve_count <= 0:
		return
	if mag_count <= 0 or (mag_count < MIN_DESIRED_AMMO and _target_actor == null):
		_start_reload(sim_ms)


func _record_track(pos_ac: Vector3, sim_ms: float) -> void:
	_track_hist.append({"ms": sim_ms, "pos": pos_ac})
	while _track_hist.size() > 2 and sim_ms - float(_track_hist[0]["ms"]) > TRACK_HIST_MS:
		_track_hist.pop_front()


func _begin_tracking(tm: ACMotion, sim_ms: float) -> void:
	# New engagement: start the position history and a fresh (large) aim error.
	_track_hist.clear()
	_track_hist.append({"ms": sim_ms, "pos": tm.o})
	_last_target_lat = 0.0
	_prev_target_air = false
	_reset_aim_error()


func _reset_aim_error() -> void:
	# New target: the crosshair lands a few degrees off (flick error) and then settles.
	var init_y: float = float(_skill["aim_init_deg"])
	_err_yaw_amp = init_y * randf_range(0.75, 1.15)
	_err_pitch_amp = init_y * 0.6 * randf_range(0.75, 1.15)
	_err_sign_y = 1.0 if randf() < 0.5 else -1.0
	_err_sign_p = 1.0 if randf() < 0.5 else -1.0
	_last_target_lat = 0.0
	_prev_target_air = false


func _update_aim_error(sim_ms: float, tick_ms: float, tm: ACMotion) -> void:
	# Converging aim error (degrees): starts large on acquire, shrinks exponentially to
	# the skill floor while the target stays visible, jumps up on disturbances (target
	# strafe reversal, target jump, a hit taken), and adds a slow hand sway.
	var init_y: float = float(_skill["aim_init_deg"])
	var floor_y: float = float(_skill["aim_floor_deg"])
	var floor_p: float = floor_y * 0.7
	var half_ms: float = maxf(float(_skill["aim_half_ms"]), 60.0)
	var decay: float = pow(0.5, tick_ms / half_ms)
	_err_yaw_amp = floor_y + maxf(_err_yaw_amp - floor_y, 0.0) * decay
	_err_pitch_amp = floor_p + maxf(_err_pitch_amp - floor_p, 0.0) * decay
	var hx: float = tm.o.x - motion.o.x
	var hy: float = tm.o.y - motion.o.y
	var hl: float = sqrt(hx * hx + hy * hy)
	if hl > 0.01:
		var lat: float = (tm.vel.x * -hy + tm.vel.y * hx) / hl
		if absf(lat) > 2.0 and absf(_last_target_lat) > 2.0 and signf(lat) != signf(_last_target_lat):
			_err_yaw_amp = minf(_err_yaw_amp + floor_y * randf_range(0.7, 1.4) + 0.35, init_y * 1.9)
			if randf() < 0.35:
				_err_sign_y = -_err_sign_y
		_last_target_lat = lat
	var air: bool = not tm.onfloor and tm.timeinair > 60.0
	if air and not _prev_target_air:
		_err_pitch_amp = minf(_err_pitch_amp + floor_p * randf_range(0.8, 1.5) + 0.3, init_y * 1.9)
	_prev_target_air = air
	_drift_y = sin((sim_ms + _drift_off_y) * TAU / _drift_period_y) * floor_y * 0.55
	_drift_p = sin((sim_ms + _drift_off_p) * TAU / _drift_period_p) * floor_p * 0.6


func _lagged_target_pos(tm: ACMotion) -> Vector3:
	# Track where the enemy was track_lag_ms ago (human visual-motor latency): a
	# strafing enemy is then genuinely harder to hit.
	if _track_hist.size() < 2:
		return tm.o
	var now_ms: float = float(game.sim_ms)
	var cutoff: float = now_ms - float(_skill["track_lag_ms"])
	if cutoff <= float(_track_hist[0]["ms"]):
		var p_first: Vector3 = _track_hist[0]["pos"]
		return p_first
	for i in range(_track_hist.size() - 1, 0, -1):
		var a: Dictionary = _track_hist[i - 1]
		var b: Dictionary = _track_hist[i]
		var ta: float = float(a["ms"])
		var tb: float = float(b["ms"])
		if ta <= cutoff and cutoff <= tb:
			var pa: Vector3 = a["pos"]
			var pb: Vector3 = b["pos"]
			return pa.lerp(pb, clampf((cutoff - ta) / maxf(tb - ta, 0.001), 0.0, 1.0))
	var p_last: Vector3 = _track_hist[_track_hist.size() - 1]["pos"]
	return p_last


func _get_enemy_pos(tm: ACMotion) -> Vector3:
	# Human-like tracking point: lagged target position + AC partial leading
	# (bot_ai.cpp GetEnemyPos predict).
	var o: Vector3 = _lagged_target_pos(tm)
	if bool(_skill["predict"]):
		var v: Vector3 = tm.vel
		if v.length() > 1.0:
			var predict_time: float = randf_range(0.8, 1.2) / float(_skill_nr + 1)
			o += v * predict_time
	return o


func _aim_to_vec(o: Vector3, tick_ms: float, yaw_off: float = 0.0, pitch_off: float = 0.0) -> void:
	# bot.cpp AimToVec(): target pitch/yaw toward a point, plus optional error offsets.
	var d: Vector3 = o - motion.o
	var full: float = d.length()
	if full < 0.001:
		return
	var target_pitch: float = rad_to_deg(atan2(d.z, full)) + pitch_off
	var target_yaw: float = fposmod(rad_to_deg(atan2(d.x, -d.y)) + yaw_off, 360.0)
	_aim_to_ideal(target_yaw, target_pitch, tick_ms)


func _aim_to_ideal(target_yaw: float, target_pitch: float, tick_ms: float) -> void:
	# bot.cpp AimToIdeal() + ChangeAngle(): skill-limited turn speed, fast when far
	# from the target and slow near it. Aim error/sway is added by _combat_tick as
	# offsets (converging error model), so this turn has no per-tick random jitter.
	var xdiff: float = absf(target_pitch - _pitch)
	var ydiff: float = absf(wrapf(target_yaw - _yaw, -180.0, 180.0))
	var max_x: float = randf_range(float(_skill["min_x_aim_speed"]), float(_skill["max_x_aim_speed"]))
	var max_y: float = randf_range(float(_skill["min_y_aim_speed"]), float(_skill["max_y_aim_speed"]))
	var aim_x: float = max_x
	var aim_y: float = max_y
	if xdiff >= 1.0:
		aim_x = max_x * (xdiff / 80.0) + max_x * 0.25
	else:
		aim_x = max_x * 0.01
	if ydiff >= 1.0:
		aim_y = max_y * (ydiff / 70.0) + max_y * 0.25
	else:
		aim_y = max_y * 0.015
	var step_x: float = aim_x * tick_ms / 1000.0
	var step_y: float = aim_y * tick_ms / 1000.0
	_pitch = clampf(_pitch + clampf(target_pitch - _pitch, -step_x, step_x), -90.0, 90.0)
	var dy: float = wrapf(target_yaw - _yaw, -180.0, 180.0)
	_yaw = fposmod(_yaw + clampf(dy, -step_y, step_y), 360.0)


func _turn_view_toward(target_yaw: float, target_pitch: float, rate_deg_s: float, tick_ms: float) -> void:
	var step: float = rate_deg_s * tick_ms / 1000.0
	var dy: float = wrapf(target_yaw - _yaw, -180.0, 180.0)
	_yaw = fposmod(_yaw + clampf(dy, -step, step), 360.0)
	_pitch = clampf(move_toward(_pitch, target_pitch, step), -90.0, 90.0)


func _set_move_along(dir_ac: Vector3) -> void:
	# AC move/strafe are relative to the view yaw (physics.cpp moveplayer).
	if dir_ac.length_squared() < 0.0001:
		_ai_move = 0.0
		_ai_strafe = 0.0
		return
	var d: Vector3 = dir_ac.normalized()
	var yr: float = deg_to_rad(_yaw)
	var fwd: Vector3 = Vector3(sin(yr), -cos(yr), 0.0)
	var right: Vector3 = Vector3(cos(yr), sin(yr), 0.0)
	_ai_move = clampf(d.dot(fwd), -1.0, 1.0)
	_ai_strafe = clampf(-d.dot(right), -1.0, 1.0)


func _combat_tick(sim_ms: float, tick_ms: float) -> void:
	var tm: ACMotion = _actor_motion(_target_actor)
	if tm == null:
		return
	# Human-like aim: lagged target point + AC leading, then converging error + sway.
	_update_aim_error(sim_ms, tick_ms, tm)
	_aim_to_vec(_get_enemy_pos(tm), tick_ms, _err_sign_y * _err_yaw_amp + _drift_y, _err_sign_p * _err_pitch_amp + _drift_p)
	var dx: float = tm.o.x - motion.o.x
	var dy: float = tm.o.y - motion.o.y
	var dist2d: float = sqrt(dx * dx + dy * dy)
	var strafe_dir: float = _combat_strafe_target()
	# Counter-strafe: humans slow their strafe while firing a burst at range.
	var firing_now: bool = _fire_ms > 0.0 or _burst_left > 0
	if firing_now and dist2d > 12.0 and _skill_nr <= 2:
		strafe_dir *= 0.3
	# bot_ai.cpp DoCombatNav(): worse/bad skills (m_sSkillNr > 2) stop moving when
	# the enemy is more than 90 degrees off their view; they finish turning first.
	var target_yaw_deg: float = fposmod(rad_to_deg(atan2(dx, -dy)), 360.0)
	var hold_for_turn: bool = _skill_nr > 2 and absf(wrapf(target_yaw_deg - _yaw, -180.0, 180.0)) > 90.0
	# An enemy on a higher floor (platform, box top): close in and jump up to them
	# instead of standing below at range.
	var enemy_above: bool = (tm.o.z - tm.eyeheight) - (motion.o.z - motion.eyeheight) > 1.5
	if hold_for_turn:
		_ai_move = 0.0
		_ai_strafe = 0.0
	elif health <= RETREAT_HEALTH and dist2d > 7.0 and _retreat_to_pickup():
		# Badly hurt: fall back to a health item while still aiming and firing.
		pass
	elif dist2d < 6.0 or (reloading and _back_is_clear()):
		# Backpedal away while aiming: enemy at point-blank range, or a reload is running.
		_ai_move = -1.0 if _back_is_clear() else 0.0
		_ai_strafe = strafe_dir
	elif dist2d > 26.0 or (enemy_above and dist2d > 7.0):
		var dir: Vector3 = _path_dir_to_goal_ac(tm.o)
		if dir.length_squared() > 0.0001:
			_set_move_along(dir)
		else:
			# No route to the enemy: strafe at range instead of walking into the obstacle.
			_ai_move = 0.0
			_ai_strafe = strafe_dir
	else:
		_ai_move = 0.3 if (_circle_strafe != 0.0 and dist2d > 10.0) else 0.0
		_ai_strafe = strafe_dir
	_update_fire(sim_ms, dist2d)


func _back_is_clear() -> bool:
	# Waist-height ray behind the bot (view-relative), used for backpedaling.
	var yr: float = deg_to_rad(_yaw)
	var back: Vector3 = Vector3(-sin(yr), cos(yr), 0.0)
	var waist: Vector3 = Vector3(motion.o.x, motion.o.y, motion.o.z - 3.0)
	return map.ray_clear(waist, waist + back * 2.8, 0.25)


func _retreat_to_pickup() -> bool:
	# Move toward the nearest needed pickup cell while keeping the enemy in view.
	var cell: Vector2i = _needed_pickup_cell()
	if cell.x < 0:
		return false
	var dir: Vector3 = _path_dir_to_goal_ac(Vector3(cell.x + 0.5, cell.y + 0.5, 0.0))
	if dir.length_squared() < 0.0001:
		return false
	_set_move_along(dir)
	return true


func _hunt_tick(sim_ms: float, tick_ms: float) -> void:
	if _hunt_reached_ms > 0.0 and sim_ms >= _hunt_look_until_ms:
		_end_hunt(sim_ms)
		_wander_tick(tick_ms)
		return
	# AC HuntEnemy(): after 1500 ms without seeing the enemy, look around in steps.
	if sim_ms - _last_seen_ms > 1500.0:
		if sim_ms >= _next_look_yaw_ms:
			var add_angle: float = randf_range(80.0, 110.0)
			if randf() < 0.5:
				add_angle = -add_angle
			_scan_yaw_target = fposmod(_yaw + add_angle, 360.0)
			_next_look_yaw_ms = sim_ms + randf_range(400.0, 800.0)
		_turn_view_toward(_scan_yaw_target, 0.0, 180.0, tick_ms)
	else:
		_aim_to_vec(_hunt_ac, tick_ms)
	var dx: float = _hunt_ac.x - motion.o.x
	var dy: float = _hunt_ac.y - motion.o.y
	var hdist: float = sqrt(dx * dx + dy * dy)
	if hdist <= HUNT_STOP_DIST:
		if _hunt_reached_ms <= 0.0:
			_hunt_reached_ms = sim_ms
			_hunt_look_until_ms = sim_ms + HUNT_LOOK_MS
			path.clear()
			path_index = 0
			goal_cell = Vector2i(-1, -1)
		return
	var dir: Vector3 = _path_dir_to_goal_ac(_hunt_ac)
	if dir.length_squared() > 0.0001:
		_hunt_no_path_ms = 0.0
		_set_move_along(dir)
	else:
		if _hunt_no_path_ms <= 0.0:
			_hunt_no_path_ms = sim_ms
		elif sim_ms - _hunt_no_path_ms >= HUNT_RETRY_MS:
			_end_hunt(sim_ms)
			_wander_tick(tick_ms)


func _wander_tick(tick_ms: float) -> void:
	var d: Vector3 = _wander_dir(tick_ms)
	if d.length_squared() > 0.0001:
		_turn_view_toward(_yaw_for_ac_dir(d), 0.0, 200.0, tick_ms)
		_set_move_along(d)
	else:
		_turn_view_toward(_yaw, 0.0, 120.0, tick_ms)


func _path_dir_to_goal_ac(goal_ac: Vector3) -> Vector3:
	var from_floor: float = map.floor_at_pos(position)
	var goal: Vector2i = _goal_cell_for(goal_ac)
	if goal.x < 0:
		return Vector3.ZERO
	if goal_cell == WANDER_GOAL:
		path.clear()
		path_index = 0
	if repath_ms <= 0.0 or goal_cell != goal or path.is_empty() or path_index >= path.size():
		repath_ms = randf_range(450.0, 850.0)
		goal_cell = goal
		var start_cell: Vector2i = map.cell_of_pos(position)
		start_cell = Pathfinder.nearest_walkable(map, start_cell, 2, from_floor)
		if start_cell.x < 0:
			return Vector3.ZERO
		path = Pathfinder.find_path(map, start_cell, goal, 7000)
		path_index = 0
		if _path_has_blocked_jump(float(game.sim_ms)):
			# The only route needs a ledge jump that kept failing: report no route.
			repath_ms = 500.0
			return Vector3.ZERO
	while path_index < path.size():
		var cell: Vector2i = path[path_index]
		var target_ac := Vector3(cell.x + 0.5, cell.y + 0.5, 0.0)
		var cur := Vector3(motion.o.x, motion.o.y, 0.0)
		var to := target_ac - cur
		if to.length() < 0.4:
			path_index += 1
			continue
		return to.normalized()
	return Vector3.ZERO


func _goal_cell_for(goal_ac: Vector3) -> Vector2i:
	# A standable goal cell is used as is, including +2 ledges (box tops, the raised
	# platform): bots jump up to them. Otherwise map to the nearest standable cell the bot
	# can walk to at its own floor (for example the base of a wall or of the platform).
	var gx: int = floori(goal_ac.x)
	var gy: int = floori(goal_ac.y)
	if Pathfinder.standable(map, gx, gy):
		return Vector2i(gx, gy)
	return Pathfinder.nearest_walkable(map, Vector2i(gx, gy), 12, map.floor_at_pos(position))


func _should_jump_for_path(sim_ms: float) -> bool:
	# Press jump when the next +2 ledge cell in the path (the cell right ahead, or the one
	# after a same-floor stepping cell next to the ledge) is close enough to clear its
	# edge in the air. The jump apex (2.94 cubes) beats the 1.26-cube step limit, so the
	# bot can land on floor-2 boxes and the raised platform. One press per attempt: while
	# the jump is pending the bot does not press jump again.
	if _jump_pending:
		return false
	while path_index < path.size():
		var cell: Vector2i = path[path_index]
		var d: float = Vector2(motion.o.x - (cell.x + 0.5), motion.o.y - (cell.y + 0.5)).length()
		if d < 0.4:
			path_index += 1
			continue
		break
	if path_index >= path.size():
		return false
	var feet: float = motion.o.z - motion.eyeheight
	for k in range(path_index, mini(path_index + 3, path.size())):
		var lc: Vector2i = path[k]
		if map.floor_at(lc.x, lc.y) - feet < 1.5:
			continue
		if lc == _jump_block_cell and sim_ms < _jump_block_until_ms:
			return false
		var ld: float = Vector2(motion.o.x - (lc.x + 0.5), motion.o.y - (lc.y + 0.5)).length()
		if ld <= JUMP_TRIGGER_DIST:
			if not _jump_pending:
				_jump_cell = lc
				_jump_from_floor = feet
				_jump_attempt_ms = sim_ms
				_jump_pending = true
			return true
		return false
	return false


func _path_has_blocked_jump(sim_ms: float) -> bool:
	if _jump_block_cell.x < 0 or sim_ms >= _jump_block_until_ms:
		return false
	var prev_floor: float = map.floor_at_pos(position)
	for k in range(path_index, path.size()):
		var c: Vector2i = path[k]
		var cf: float = map.floor_at(c.x, c.y)
		if cf - prev_floor > 1.0 and c == _jump_block_cell:
			return true
		prev_floor = cf
	return false


func on_damaged(attacker, sim_ms: float) -> void:
	# Bots notice who hurt them: a visible attacker is acquired at once (no FOV test,
	# shorter reaction delay); a hidden attacker is hunted at the shot's origin.
	if passive or game == null or not alive:
		return
	if attacker == null or attacker == self or not _is_enemy_actor(attacker):
		return
	var am: ACMotion = _actor_motion(attacker)
	if am == null:
		return
	if _target_actor == attacker and _see_target:
		# Flinch: getting hit kicks the aim off target again.
		_err_yaw_amp = minf(_err_yaw_amp + randf_range(1.2, 2.6), float(_skill["aim_init_deg"]) * 1.9)
		_err_pitch_amp = minf(_err_pitch_amp + randf_range(0.6, 1.4), float(_skill["aim_init_deg"]) * 1.9)
		return
	_last_seen_ms = sim_ms
	if map.ray_clear(motion.o, am.o, 0.0):
		_target_actor = attacker
		_see_target = true
		_see_player = (attacker == game.player)
		_last_seen_ac = am.o
		_has_last_seen = true
		_record_seen(sim_ms, am.o)
		_begin_tracking(am, sim_ms)
		_err_yaw_amp = minf(_err_yaw_amp + randf_range(1.2, 2.6), float(_skill["aim_init_deg"]) * 1.9)
		_err_pitch_amp = minf(_err_pitch_amp + randf_range(0.6, 1.4), float(_skill["aim_init_deg"]) * 1.9)
		_shoot_ready_ms = sim_ms + randf_range(float(_skill["min_attack_ms"]), float(_skill["max_attack_ms"])) * 0.6
		_hunting = false
		_hunt_actor = null
		_hunt_ac = Vector3.ZERO
		_burst_left = 0
		_burst_pause_ms = 0.0
		_fire_ms = 0.0
		_shots_fired = 0
	else:
		if _hunting and _hunt_actor == attacker and sim_ms - _hunt_started_ms < 1500.0:
			return
		_seen_history.clear()
		_seen_history.append({"pos": am.o, "ms": sim_ms})
		_history_record_ms = sim_ms
		_last_seen_ac = am.o
		_has_last_seen = true
		_prev_hunt_ac = Vector3.ZERO
		_track_hist.clear()
		_begin_hunt(attacker, sim_ms)


func hear_gunshot(shooter, from_ac: Vector3, _gun_id: int) -> void:
	# A nearby enemy shot tells the bot where to look: walk toward the sound.
	if passive or game == null or not alive or game.round_over:
		return
	if shooter == null or shooter == self or not _is_enemy_actor(shooter):
		return
	if _target_actor != null and _see_target:
		return
	if _hunting and _hunt_actor == shooter:
		return
	# max_hear_volume (15..75, bot_skill.cfg) scales the Good-skill 26-cube range.
	var hear_range: float = HEAR_RANGE * float(_skill["hear_volume"]) / 60.0
	if motion.o.distance_to(from_ac) > hear_range:
		return
	var now_ms: float = float(game.sim_ms)
	if _investigate_until_ms > now_ms and _investigate_ac.distance_to(from_ac) < 4.0:
		return
	_investigate_ac = from_ac
	_investigate_until_ms = now_ms + HEAR_LOOK_MS
	if not _hunting and goal_cell == WANDER_GOAL:
		# Drop the current wander goal so the next pick heads for the sound.
		path.clear()
		path_index = 0
		strafe_ms = 0.0


func _needed_pickup_cell() -> Vector2i:
	# Nearest active health item when hurt, or ammo/clips item when low on rounds.
	if game == null:
		return Vector2i(-1, -1)
	var want_health: bool = health < PICKUP_HEALTH_BELOW
	var want_ammo: bool = mag_count + reserve_count <= PICKUP_AMMO_BELOW
	if not want_health and not want_ammo:
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_d := 1.0e12
	for pk in game.pickups:
		if pk == null or not pk.active:
			continue
		var ty: int = int(pk.type)
		var ok: bool = (want_health and ty == ACMap.ENT_HEALTH) or (want_ammo and (ty == ACMap.ENT_CLIPS or ty == ACMap.ENT_AMMO))
		if not ok:
			continue
		var d: float = Vector2(float(pk.x) + 0.5 - motion.o.x, float(pk.y) + 0.5 - motion.o.y).length_squared()
		if d >= best_d:
			continue
		var cell: Vector2i = Pathfinder.nearest_walkable(map, Vector2i(int(pk.x), int(pk.y)), 6)
		if cell.x < 0:
			continue
		best_d = d
		best = cell
	return best


func _try_pickups(sim_ms: float) -> void:
	# Bots use the same items as the player: health when hurt, ammo/clips when low.
	if passive or game == null:
		return
	for pk in game.pickups:
		if pk == null or not pk.active:
			continue
		if sim_ms <= pk.last_pick_ms + 250.0:
			continue
		var ty: int = int(pk.type)
		var maxr: int = int(WeaponDB.AMMO[WeaponDB.ASSAULT]["max"])
		var want: bool = (ty == ACMap.ENT_HEALTH and health < 100) or ((ty == ACMap.ENT_CLIPS or ty == ACMap.ENT_AMMO) and reserve_count < maxr)
		if not want:
			continue
		var v := Vector3(float(pk.x), float(pk.y), pk.floor_z + motion.eyeheight + float(pk.a1) / 10.0)
		if motion.o.distance_to(v) >= PICKUP_SEEK_DIST:
			continue
		if ty == ACMap.ENT_HEALTH:
			health = mini(100, health + int(WeaponDB.PICKUP_ADD["health"]))
			Sfx.play(self, "res://assets/audio/misc/pickup_health.ogg", -6.0, randf_range(0.97, 1.03))
		else:
			reserve_count = mini(maxr, reserve_count + int(WeaponDB.AMMO[WeaponDB.ASSAULT]["add"]))
			Sfx.play(self, "res://assets/audio/misc/pickup_ammo_clip.ogg", -6.0, randf_range(0.97, 1.03))
		pk.collect(game._respawn_time(pk.type), sim_ms)
		pickups_taken += 1
		break


func spawn(sp: Dictionary) -> void:
	var yaw_deg: float = float(sp.get("yaw", 0.0))
	if sp.has("x") and sp.has("y") and sp.has("z"):
		motion.enter_map_at(float(sp["x"]), float(sp["y"]), float(sp["z"]), yaw_deg)
	else:
		var p: Vector3 = sp["pos"]
		motion.enter_map_at(-p.x, -p.z, p.y + EYE_HEIGHT, yaw_deg)
	motion.alive = true
	motion.pitchvel = 0.0
	_yaw = motion.yaw
	_pitch = 0.0
	position = motion.godot_feet()
	prev_feet = position
	health = 100
	alive = true
	visible = true
	path.clear()
	path_index = 0
	repath_ms = 0.0
	goal_cell = Vector2i(-1, -1)
	respawn_at_ms = 0.0
	mag_count = MAG_SIZE
	reserve_count = RESERVE_START
	reloading = false
	_reload_end_ms = 0.0
	_target_actor = null
	_see_target = false
	_see_player = false
	_strafe_check_ms = 0.0
	_strafe_active = true
	_track_hist.clear()
	_err_yaw_amp = 0.0
	_err_pitch_amp = 0.0
	_drift_y = 0.0
	_drift_p = 0.0
	_last_target_lat = 0.0
	_prev_target_air = false
	_next_combat_jump_ms = 0.0
	_last_pos = position
	_bob_t = 0.0
	_burst_left = 0
	_burst_pause_ms = 0.0
	_fire_ms = 0.0
	_think_ms = 0.0
	_move_dir = Vector3.ZERO
	_has_last_seen = false
	_last_seen_ac = Vector3.ZERO
	_last_seen_ms = -100000.0
	_seen_history.clear()
	_history_record_ms = -100000.0
	_prev_enemy = null
	_next_search_ms = 0.0
	_shoot_ready_ms = 0.0
	_shots_fired = 0
	_hunting = false
	_hunt_actor = null
	_hunt_ac = Vector3.ZERO
	_prev_hunt_ac = Vector3.ZERO
	_hunt_started_ms = 0.0
	_hunt_reached_ms = 0.0
	_hunt_look_until_ms = 0.0
	_hunt_no_path_ms = 0.0
	_next_hunt_ms = 0.0
	_scan_yaw_target = _yaw
	_next_look_yaw_ms = 0.0
	_ai_move = 0.0
	_ai_strafe = 0.0
	_stuck_ms = 0.0
	_detour_ms = 0.0
	_detour_sign = 1.0
	_stuck_ref_ac = Vector3(motion.o.x, motion.o.y, 0.0)
	_investigate_ac = Vector3.ZERO
	_investigate_until_ms = -1.0
	_jump_cell = Vector2i(-1, -1)
	_jump_from_floor = 0.0
	_jump_attempt_ms = -1.0e9
	_jump_pending = false
	_jump_fails = 0
	_jump_block_cell = Vector2i(-1, -1)
	_jump_block_until_ms = 0.0
	_apply_yaw()
	_lastpain_ms = -100000.0
	_lastaction_ms = -100000.0
	_move = 0.0
	_strafe = 0.0
	_cur_anim = {}
	_prev_anim = {}
	_anim_switch_ms = -1.0e9
	_last_render_ms = -1.0e9
	_vis_yaw = _yaw
	_vis_pitch = motion.pitch
	_vis_light = map.light_at_pos_smooth(position) if map != null else Color.WHITE
	_vis_light_init = true
	_vis_speed = 0.0
	_vis_lateral = 0.0
	_move_hold_ms = 0.0
	_vis_bob = 0.0
	_vis_lean = 0.0
	_vis_lean_fwd = 0.0
	_land_off = 0.0
	_land_vel = 0.0
	_recoil = 0.0
	_flinch = 0.0
	_was_onfloor = motion.onfloor
	if _shadow != null:
		_shadow.visible = false
		_shadow.scale = Vector3.ONE
		if _shadow_mat != null:
			_shadow_mat.albedo_color = Color(0.02, 0.02, 0.03, 0.0)
	_bulb_warm = 0.0
	if _bulb_glow != null:
		_bulb_glow.visible = false
		_bulb_glow_mat.albedo_color = Color(BULB_HALO_COLOR.r, BULB_HALO_COLOR.g, BULB_HALO_COLOR.b, 0.0)
	if _model != null:
		_model.position = Vector3.ZERO
		_model.visible = true


# ---- 200 Hz simulation tick (called by Game) --------------------------------

func sim_tick(sim_ms: float, tick_ms: float) -> void:
	if game == null:
		return
	if not alive:
		if game.round_over or game.paused:
			return
		if sim_ms >= respawn_at_ms:
			game.respawn_bot(self)
		return
	if game.round_over or game.paused:
		return
	if reloading and sim_ms >= _reload_end_ms:
		var take: int = mini(MAG_SIZE - mag_count, reserve_count)
		mag_count += take
		reserve_count -= take
		reloading = false
	prev_feet = motion.godot_feet()
	var before_o := Vector3(motion.o.x, motion.o.y, 0.0)
	var dt: float = tick_ms / 1000.0
	repath_ms -= tick_ms
	strafe_ms -= tick_ms
	_strafe_check_ms -= tick_ms
	_think_ms -= tick_ms

	# AC FindEnemy() + IsVisible(): map-trace line of sight is checked every tick.
	# A target behind a solid wall is dropped at once; only its last visible position
	# (and recent visible positions) is kept for hunting.
	_update_enemy(sim_ms)
	_update_reload_check(sim_ms)

	_ai_move = 0.0
	_ai_strafe = 0.0
	if _see_target and _target_actor != null:
		_combat_tick(sim_ms, tick_ms)
	else:
		if _hunting and sim_ms - _hunt_started_ms > HUNT_MAX_MS:
			_end_hunt(sim_ms)
		if _hunting:
			_hunt_tick(sim_ms, tick_ms)
		else:
			_wander_tick(tick_ms)
	if _detour_ms > 0.0:
		# Stuck recovery: sidestep with the view still on the goal/target.
		_detour_ms = maxf(0.0, _detour_ms - tick_ms)
		_ai_move = -0.25
		_ai_strafe = _detour_sign
	_update_burst(sim_ms, tick_ms)

	motion.yaw = _yaw
	motion.pitch = _pitch
	# AC moveplayer(): bots climb ladders automatically (vel.z = 1 while on ladder).
	_move = _ai_move
	_strafe = _ai_strafe
	# Jump when the path climbs onto a +2 ledge (box top, raised platform).
	var want_jump: bool = motion.onfloor and _should_jump_for_path(sim_ms)
	if not want_jump and motion.onfloor and _see_target and _skill_nr <= 2 and sim_ms >= _next_combat_jump_ms and absf(_ai_strafe) > 0.3:
		# Humans also jump while strafing in a fight: never in place, not too often,
		# and only for best/good/medium skill.
		var jump_rate: float = 0.55 if _skill_nr == 0 else (0.32 if _skill_nr == 1 else 0.18)
		if randf() < jump_rate * tick_ms / 1000.0:
			want_jump = true
			_next_combat_jump_ms = sim_ms + randf_range(1400.0, 3600.0)
	motion.jumpnext = want_jump
	var did_jump: bool = motion.jumpnext
	if did_jump:
		jumps_made += 1
	var air_before: float = motion.timeinair
	motion.move_step(tick_ms, sim_ms, _ai_move, _ai_strafe, false, false, false)
	# AC jump height grows with maxspeed. Bots run at 22 (player 16), so scale the jump
	# impulse down to the player's jump height (~2.9 cubes) for ledge jumps.
	if did_jump:
		motion.vel.z = 2.0 * JUMP_REF_MAXSPEED / maxf(motion.maxspeed, 1.0)
	position = motion.godot_feet()
	_last_pos = position
	# Phase 14 visual-only metrics (never written back to the sim): real ground speed and
	# side speed for animation sync, strafe lean and run bob.
	var dt_s: float = tick_ms / 1000.0
	var disp_ac := Vector2(motion.o.x - before_o.x, motion.o.y - before_o.y)
	_vis_speed = disp_ac.length() / dt_s
	var yr_rad: float = deg_to_rad(_yaw)
	_vis_lateral = disp_ac.dot(Vector2(cos(yr_rad), sin(yr_rad))) / dt_s
	var trying_now: bool = absf(_ai_move) > 0.05 or absf(_ai_strafe) > 0.05
	if trying_now or _vis_speed > 1.5:
		_move_hold_ms = VIS_RUN_HOLD_MS
	else:
		_move_hold_ms = maxf(0.0, _move_hold_ms - tick_ms)
	# Landing: start the small visual dip spring (visual only).
	if motion.onfloor and not _was_onfloor:
		_trigger_landing(maxf(air_before, 100.0))
	_was_onfloor = motion.onfloor
	# Stuck detection: the bot wants to move but its feet do not advance (wall corner, box
	# edge, another actor). After 400 ms: drop the path and sidestep for a moment.
	var trying: bool = absf(_ai_move) > 0.05 or absf(_ai_strafe) > 0.05
	if not trying or _detour_ms > 0.0:
		_stuck_ms = 0.0
		_stuck_ref_ac = Vector3(motion.o.x, motion.o.y, 0.0)
	elif Vector2(motion.o.x - _stuck_ref_ac.x, motion.o.y - _stuck_ref_ac.y).length() > 0.5:
		_stuck_ms = 0.0
		_stuck_ref_ac = Vector3(motion.o.x, motion.o.y, 0.0)
	else:
		_stuck_ms += tick_ms
		if _stuck_ms >= 400.0:
			_stuck_ms = 0.0
			_stuck_ref_ac = Vector3(motion.o.x, motion.o.y, 0.0)
			_detour_ms = 280.0
			if randf() < 0.7:
				_detour_sign = -_detour_sign
			path.clear()
			path_index = 0
			repath_ms = 0.0
			strafe_ms = 0.0
	# Jump succeeded once the bot stands on the higher floor.
	if _jump_pending and motion.onfloor and (motion.o.z - motion.eyeheight) >= _jump_from_floor + 1.5:
		_jump_pending = false
		_jump_fails = 0
	# Did the last ledge jump reach the higher floor? Count failures, then avoid the cell.
	if _jump_pending and motion.onfloor and sim_ms - _jump_attempt_ms >= JUMP_RESULT_MS:
		_jump_pending = false
		if (motion.o.z - motion.eyeheight) < _jump_from_floor + 0.5:
			_jump_fails += 1
			if _jump_fails >= JUMP_FAILS_MAX:
				_jump_fails = 0
				_jump_block_cell = _jump_cell
				_jump_block_until_ms = sim_ms + JUMP_BLOCK_MS
				path.clear()
				path_index = 0
				repath_ms = 0.0
		else:
			_jump_fails = 0
	_try_pickups(sim_ms)
	# Bot fell out of the world safety net.
	if motion.o.z < -100.0:
		take_damage(9999, WeaponDB.ASSAULT, false)


func _process(delta: float) -> void:
	# Visual only: AC renderclient() animation state machine on the sim clock.
	if _model == null or game == null:
		return
	_update_bulb_light(delta)
	if not _has_model:
		return
	_update_visual(float(game.sim_ms), delta)


## AC md2.h getdefaultanim(): frame/range table indexed by ANIM_*.
func _default_anim(anim_index: int, varseed: int) -> Dictionary:
	if anim_index < 0 or anim_index >= ANIM_ANIMFR.size():
		return {"frame": 0, "range": 1}
	var n: int = ANIM_ANIMFR[anim_index]
	if anim_index == ANIM_PAIN or anim_index == ANIM_DEATH or anim_index == ANIM_LYING_DEAD:
		n += varseed % 3
	return {"frame": ANIM_FRAME[n], "range": ANIM_RANGE[n]}


## AC vertmodel.h animstate equality (used to detect animation switches).
static func _same_anim(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	return int(a["anim"]) == int(b["anim"]) and int(a["frame"]) == int(b["frame"]) and int(a["range"]) == int(b["range"]) and float(a["speed"]) == float(b["speed"]) and float(a["basetime"]) == float(b["basetime"])


## AC vertmodel.h anpos::setframes().
func _anim_frames(st: Dictionary, now_ms: float) -> Array:
	var anim: int = int(st["anim"])
	var frame: int = int(st["frame"])
	var rng: int = int(st["range"])
	var spd: float = float(st["speed"])
	if spd <= 0.0:
		spd = 100.0
	var time: float = now_ms - float(st["basetime"])
	if time < 0.0:
		time = 0.0
	var fr1: int = int(time / spd)
	var t: float = (time - float(fr1) * spd) / spd
	var fr2: int
	if anim & ANIM_LOOP:
		fr1 = posmod(fr1, rng) + frame
		fr2 = fr1 + 1
		if fr2 >= frame + rng:
			fr2 = frame
	else:
		fr1 = mini(fr1, rng - 1) + frame
		fr2 = mini(fr1 + 1, frame + rng - 1)
	if anim & ANIM_REVERSE:
		fr1 = (frame + rng - 1) - (fr1 - frame)
		fr2 = (frame + rng - 1) - (fr2 - frame)
	return [float(fr1), float(fr2), t]


## AC rendermodel.cpp renderclient() + vertmodel.h calcanimstate()/render().
func _update_visual(now_ms: float, delta: float = 0.016) -> void:
	var d: float = maxf(delta, 0.0001)
	var num_frames: int = int(_md2["num_frames"])
	var anim: int = ANIM_IDLE | ANIM_LOOP
	var speed := 0.0
	var basetime: float = -float(_varseed & 0xFFF)
	var pitch: float = float(motion.pitch) if motion != null else 0.0
	var sink := 0.0
	# ---- Phase 14 visual-only polish ------------------------------------------------
	# Render-rate feet: interpolate between the last two sim ticks (no visible stepping).
	var alpha: float = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var vis_feet: Vector3 = position
	if prev_feet.distance_squared_to(position) < 16.0:
		vis_feet = prev_feet.lerp(position, alpha)
	var off_feet: Vector3 = vis_feet - position
	# Smooth map light across cell borders (bilinear) and over time: no light popping.
	var target_light: Color = map.light_at_pos_smooth(vis_feet) if map != null else Color.WHITE
	if not _vis_light_init:
		_vis_light = target_light
		_vis_light_init = true
	else:
		_vis_light = _vis_light.lerp(target_light, 1.0 - exp(-d / VIS_LIGHT_TAU))
	# Decay the small visual-only impulse states.
	_recoil *= exp(-d / VIS_RECOIL_TAU)
	if _recoil < 0.002:
		_recoil = 0.0
	_flinch *= exp(-d / VIS_FLINCH_TAU)
	if _flinch < 0.002:
		_flinch = 0.0
	if _land_off != 0.0 or _land_vel != 0.0:
		var w: float = TAU * VIS_LAND_SPRING_HZ
		var x0: float = _land_off
		var v0: float = _land_vel
		var b: float = v0 + w * x0
		var e: float = exp(-w * d)
		_land_off = (x0 + b * d) * e
		_land_vel = (v0 - w * b * d) * e
		if absf(_land_off) < 0.0005 and absf(_land_vel) < 0.01:
			_land_off = 0.0
			_land_vel = 0.0
	var frame_ms_use := 0.0
	var run_anim := false
	if not alive:
		# renderclient(): CS_DEAD -> ANIM_DEATH (basetime = lastpain), after 2000 ms
		# ANIM_LYING_DEAD|NOINTERP|LOOP and the body sinks: o.z -= t^3/1e10.
		pitch = 0.1
		anim = ANIM_DEATH
		basetime = _lastpain_ms
		var t: float = maxf(now_ms - _lastpain_ms, 0.0)
		if t > 2000.0:
			anim = ANIM_LYING_DEAD | ANIM_NOINTERP | ANIM_LOOP
			basetime += 2000.0
			var ts: float = t - 2000.0
			sink = ts * ts / 10000000000.0 * ts
		_model.visible = t <= 20000.0
		_vis_bob = 0.0
	else:
		_model.visible = true
		var crouch: bool = motion.crouching
		var max_spd: float = maxf(motion.maxspeed, 1.0)
		# Short stop hysteresis keeps the run cycle playing over small strafe pauses, so the
		# model does not flicker between run and idle while it fights or turns corners.
		var moving: bool = _move_hold_ms > 0.0 or _vis_speed > 1.5
		if now_ms - _lastpain_ms < 300.0:
			anim = ANIM_CROUCH_PAIN if crouch else ANIM_PAIN
			speed = 75.0
			basetime = _lastpain_ms
		elif now_ms - _lastaction_ms < 300.0 and _lastpain_ms < _lastaction_ms:
			anim = ANIM_CROUCH_ATTACK if crouch else ANIM_ATTACK
			speed = 37.5
			basetime = _lastaction_ms
		elif not motion.onfloor and motion.timeinair > 50.0:
			anim = (ANIM_CROUCH_WALK if crouch else ANIM_JUMP) | ANIM_END
		elif not moving:
			anim = (ANIM_CROUCH_IDLE if crouch else ANIM_IDLE) | ANIM_LOOP
		else:
			anim = (ANIM_CROUCH_WALK if crouch else ANIM_RUN) | ANIM_LOOP
			# AC: anim.speed = 1860.0 / d->maxspeed. Phase 14: slow the cycle when the bot
			# really moves slower than full speed (counter-strafe, sliding along a wall,
			# stop hold), so the legs match the ground instead of skating.
			var ratio: float = clampf(_vis_speed / max_spd, 0.35, 1.15)
			speed = (1860.0 / max_spd) / ratio
			frame_ms_use = speed
			run_anim = true
		if _move < 0.0:
			anim |= ANIM_REVERSE
		# Run bob: two small steps per run cycle, scaled with real speed (visual only).
		var bob_target := 0.0
		if run_anim and motion.onfloor and frame_ms_use > 0.0:
			var cycle_ms: float = frame_ms_use * float(maxi(ANIM_RANGE[ANIM_RUN], 1))
			bob_target = absf(sin(now_ms * TAU / cycle_ms)) * VIS_BOB_HEIGHT * clampf(_vis_speed / max_spd * 1.3, 0.3, 1.0)
		_vis_bob = lerpf(_vis_bob, bob_target, 1.0 - exp(-d / VIS_BOB_TAU))

	# calcanimstate(): resolve animstate from default table / ANIM_ALL, START|END.
	var varseed: int = (_varseed + int(basetime)) & 0x7fffffff
	var anim_index: int = anim & 0xFF
	var as_frame := 0
	var as_range := 1
	if anim_index == ANIM_ALL:
		as_frame = 0
		as_range = num_frames
	else:
		var da: Dictionary = _default_anim(anim_index, varseed)
		as_frame = int(da["frame"])
		as_range = int(da["range"])
	var as_speed: float = 100.0 if speed <= 0.0 else speed
	if anim & (ANIM_START | ANIM_END):
		if anim & ANIM_END:
			as_frame += as_range - 1
		as_range = 1
	if as_frame + as_range > num_frames:
		if as_frame >= num_frames:
			return
		as_range = num_frames - as_frame
	var ast := {"anim": anim, "frame": as_frame, "range": as_range, "speed": as_speed, "basetime": basetime}

	if _cur_anim.is_empty() or now_ms - _last_render_ms > ANIM_INTERP_MS:
		_cur_anim = ast
		_anim_switch_ms = now_ms - ANIM_INTERP_MS * 2.0
	elif not _same_anim(_cur_anim, ast):
		if now_ms - _anim_switch_ms > ANIM_INTERP_MS * 0.5:
			_prev_anim = _cur_anim.duplicate()
		_cur_anim = ast
		_anim_switch_ms = now_ms
	_last_render_ms = now_ms

	var cur: Array = _anim_frames(_cur_anim, now_ms)
	var pfr1: float = cur[0]
	var pfr2: float = cur[1]
	var pft: float = cur[2]
	var blend := 0.0
	var doai: bool = not (anim & ANIM_NOINTERP) and now_ms - _anim_switch_ms < ANIM_INTERP_MS and not _prev_anim.is_empty() and int(_prev_anim.get("range", 0)) > 0
	if doai:
		var pr: Array = _anim_frames(_prev_anim, now_ms)
		pfr1 = pr[0]
		pfr2 = pr[1]
		pft = pr[2]
		blend = clampf((now_ms - _anim_switch_ms) / ANIM_INTERP_MS, 0.0, 1.0)
	if _mat != null:
		_mat.set_shader_parameter("fr1", cur[0])
		_mat.set_shader_parameter("fr2", cur[1])
		_mat.set_shader_parameter("ft", cur[2])
		_mat.set_shader_parameter("pfr1", pfr1)
		_mat.set_shader_parameter("pfr2", pfr2)
		_mat.set_shader_parameter("pft", pft)
		_mat.set_shader_parameter("blend", blend)
		# renderclient(): model light = baked cube light at the model origin, drawn with
		# tmu0 "T * P x 2". Phase 14: smooth (bilinear + time) light plus bulb warmth.
		var raw: Color = _vis_light
		var lc := Color(raw.r * 2.0, raw.g * 2.0, raw.b * 2.0)
		if _bulb_warm > 0.0:
			lc.r += BULB_GLOW_COLOR.r * _bulb_warm
			lc.g += BULB_GLOW_COLOR.g * _bulb_warm
			lc.b += BULB_GLOW_COLOR.b * _bulb_warm
		_mat.set_shader_parameter("light_color", lc)
	# Smooth the body aim at render rate (the sim yaw/pitch and the aim ray are untouched).
	var sim_yaw: float = motion.yaw if motion != null else _yaw
	var k_yaw: float = 1.0 - exp(-d / VIS_YAW_TAU)
	_vis_yaw = fposmod(_vis_yaw + wrapf(sim_yaw - _vis_yaw, -180.0, 180.0) * k_yaw, 360.0)
	_vis_pitch = lerpf(_vis_pitch, 0.1 if not alive else pitch, k_yaw)
	# Lean, flinch and recoil are visual only: they move the model mesh, not the actor.
	var target_lean := 0.0
	var target_fwd := 0.0
	if alive and motion != null and motion.onfloor:
		var max_spd2: float = maxf(motion.maxspeed, 1.0)
		target_lean = clampf(_vis_lateral / max_spd2, -1.0, 1.0) * VIS_MAX_LEAN_DEG
		target_fwd = clampf(_vis_speed / max_spd2, 0.0, 1.0) * VIS_FWD_LEAN_DEG
	var k_lean: float = 1.0 - exp(-d / VIS_LEAN_TAU)
	_vis_lean = lerpf(_vis_lean, target_lean, k_lean)
	_vis_lean_fwd = lerpf(_vis_lean_fwd, target_fwd, k_lean)
	# rendermodel(..., yaw+90, pitch/4): Godot basis Ry(90 - yaw) * Rz(-pitch/4).
	basis = Basis(Vector3.UP, deg_to_rad(90.0 - _vis_yaw)) * Basis(Vector3.BACK, -deg_to_rad(_vis_pitch * 0.25))
	# Model-local secondary motion: strafe roll (local X), forward lean + flinch + recoil
	# (local Z), run bob and landing dip (Y), recoil shift (+X is back), idle breathing.
	var lean_side_rad: float = deg_to_rad(-_vis_lean)
	var lean_fwd_rad: float = deg_to_rad(_vis_lean_fwd - _flinch * VIS_FLINCH_DEG - _recoil * VIS_RECOIL_TILT_DEG)
	_model.rotation = Vector3(lean_side_rad, 0.0, lean_fwd_rad)
	var breath := 0.0
	if alive:
		breath = sin(now_ms * TAU / VIS_BREATH_MS) * VIS_BREATH_SHIFT
	_model.position = Vector3(off_feet.x + _recoil * VIS_RECOIL_SHIFT, off_feet.y - sink + _vis_bob - _land_off + breath, off_feet.z)
	_update_contact_shadow(vis_feet)


static func _yaw_for_ac_dir(dir_ac: Vector3) -> float:
	# AC forward at yaw is (sin yaw, -cos yaw) => yaw = atan2(dx, -dy).
	return rad_to_deg(atan2(dir_ac.x, -dir_ac.y))


func _target_godot_pos() -> Vector3:
	if _target_actor == null:
		return Vector3.ZERO
	if _target_actor == game.player:
		return game.player.global_position
	if _target_actor is Bot:
		return (_target_actor as Bot).position
	return Vector3.ZERO


func _path_dir_to_player() -> Vector3:
	return _path_dir_to_target()


func _path_dir_to_target() -> Vector3:
	if _target_actor == null:
		return Vector3.ZERO
	var tm: ACMotion = _actor_motion(_target_actor)
	if tm == null:
		return Vector3.ZERO
	return _path_dir_to_goal_ac(tm.o)


func _pick_patrol_foe():
	# A living enemy to walk towards: bots in a team match should meet the other team
	# instead of only roaming near their own spawn.
	if randf() > 0.6:
		return null
	var foes: Array = []
	for a in game.actors():
		if a == null or a == self or not _is_enemy_actor(a):
			continue
		if _actor_motion(a) != null:
			foes.append(a)
	if foes.is_empty():
		return null
	return foes[randi() % foes.size()]


func _wander_dir(tick_ms: float) -> Vector3:
	if goal_cell != WANDER_GOAL:
		path.clear()
		path_index = 0
		goal_cell = WANDER_GOAL
		strafe_ms = 0.0
	if path.is_empty() or path_index >= path.size():
		if strafe_ms <= 0.0:
			strafe_ms = randf_range(150.0, 450.0)
			var from_floor: float = map.floor_at_pos(position)
			var start_cell: Vector2i = map.cell_of_pos(position)
			start_cell = Pathfinder.nearest_walkable(map, start_cell, 2, from_floor)
			if start_cell.x < 0:
				return Vector3.ZERO
			var now_ms: float = float(game.sim_ms)
			for _tries in 16:
				var goal := Vector2i(-1, -1)
				if _tries == 0:
					# Hurt or low on ammo: fetch the nearest useful item first.
					goal = _needed_pickup_cell()
				elif now_ms < _investigate_until_ms:
					# Walk toward the sound of a nearby enemy gunshot.
					var sd: int = 2 if _tries < 9 else 0
					goal = Pathfinder.nearest_walkable(map, Vector2i(floori(_investigate_ac.x) + randi_range(-sd, sd), floori(_investigate_ac.y) + randi_range(-sd, sd)), 8)
				else:
					var foe = _pick_patrol_foe()
					if foe != null:
						var fm: ACMotion = _actor_motion(foe)
						if fm != null:
							var gx: int = floori(fm.o.x) + randi_range(-6, 6)
							var gy: int = floori(fm.o.y) + randi_range(-6, 6)
							goal = Pathfinder.nearest_walkable(map, Vector2i(gx, gy), 10, from_floor)
					else:
						var tx: int = start_cell.x + randi_range(-28, 28)
						var ty: int = start_cell.y + randi_range(-28, 28)
						if Pathfinder.standable(map, tx, ty, from_floor):
							goal = Vector2i(tx, ty)
				if goal.x < 0 or goal == start_cell:
					continue
				var p: Array[Vector2i] = Pathfinder.find_path(map, start_cell, goal, 2500)
				if p.is_empty():
					continue
				path = p
				path_index = 0
				if _path_has_blocked_jump(now_ms):
					path.clear()
					path_index = 0
					continue
				break
		return Vector3.ZERO
	var cell2: Vector2i = path[path_index]
	var target_ac := Vector3(cell2.x + 0.5, cell2.y + 0.5, 0.0)
	var cur2 := Vector3(motion.o.x, motion.o.y, 0.0)
	var to2 := target_ac - cur2
	if to2.length() < 0.4:
		path_index += 1
		return Vector3.ZERO
	return to2.normalized()


func _start_reload(sim_ms: float) -> void:
	if reloading or reserve_count <= 0 or mag_count >= MAG_SIZE:
		return
	reloading = true
	_reload_end_ms = sim_ms + RELOAD_TIME_MS
	_burst_left = 0
	Sfx.play(self, "res://assets/audio/weapon/auto_reload.ogg", -10.0, randf_range(0.98, 1.02))


func _target_is_alive() -> bool:
	if _target_actor == null:
		return false
	if _target_actor == game.player:
		return game.player != null and game.player.alive
	if _target_actor is Bot:
		return (_target_actor as Bot).alive
	return false


func _update_burst(sim_ms: float, tick_ms: float) -> void:
	_fire_ms = maxf(0.0, _fire_ms - tick_ms)
	if _burst_pause_ms > 0.0:
		_burst_pause_ms = maxf(0.0, _burst_pause_ms - tick_ms)
	if passive or reloading or mag_count <= 0:
		return
	if not (_see_target and _target_is_alive()):
		_burst_left = 0
		return
	# Re-check the map trace immediately before shooting: never fire at a hidden target.
	if not _visible_to(_target_actor):
		_burst_left = 0
		return
	if _burst_pause_ms > 0.0 or _fire_ms > 0.0:
		return
	if _burst_left <= 0:
		# AC ShootEnemy(): wait for the skill attack delay, then start a burst. A
		# pre-armed _burst_left (test/dev hook) represents an already-started burst.
		if sim_ms < _shoot_ready_ms:
			return
		_burst_left = _choose_burst_len()
	_shoot(sim_ms)
	_burst_left = maxi(0, _burst_left - 1)
	_fire_ms = FIRE_DELAY_MS
	if _burst_left <= 0 and mag_count > 0:
		_burst_pause_ms = _choose_burst_pause()


func _choose_burst_len() -> int:
	# Humans fire in bursts and keep bursts shorter at farther targets (spray control).
	var tm: ACMotion = _actor_motion(_target_actor)
	var dist: float = motion.o.distance_to(tm.o) if tm != null else 20.0
	var bmin: int = int(_skill["burst_min"])
	var bmax: int = int(_skill["burst_max"])
	if dist <= 14.0:
		return randi_range(bmin, bmax)
	if dist <= 30.0:
		return randi_range(maxi(1, bmin - 1), maxi(1, int((bmin + bmax) * 0.5)))
	return randi_range(1, maxi(1, bmin))


func _choose_burst_pause() -> float:
	# Pause between bursts: longer at range and for lower skill, and sometimes a longer
	# re-aim pause like a human re-settling the crosshair.
	var tm: ACMotion = _actor_motion(_target_actor)
	var dist: float = motion.o.distance_to(tm.o) if tm != null else 20.0
	var pause: float = randf_range(150.0, 340.0) if dist <= 14.0 else randf_range(240.0, 520.0)
	if randf() < 0.18:
		pause += randf_range(300.0, 600.0)
	return pause * (1.0 + float(_skill_nr) * 0.12)


func _update_fire(_sim_ms: float, _dist: float) -> void:
	# Fire timing is handled in _update_burst at 200 Hz.
	pass


func _combat_strafe_target() -> float:
	# Human-like strafe: hold one direction for a random 0.2-0.7 s run, sometimes stop
	# briefly between runs, flip with a random chance when both sides are open, and
	# probe 3 cubes left/right at waist height (rays) so a run never goes into a wall.
	if _strafe_check_ms > 0.0:
		return strafe_sign if _strafe_active else 0.0
	if _strafe_active and randf() < 0.32:
		# Short pause between runs (human re-aim / counter-strafe moment).
		_strafe_active = false
		_strafe_check_ms = randf_range(100.0, 230.0)
		return 0.0
	_strafe_active = true
	_strafe_check_ms = randf_range(float(_skill["strafe_min_ms"]), float(_skill["strafe_max_ms"]))
	var yr: float = deg_to_rad(_yaw)
	var right: Vector3 = Vector3(cos(yr), sin(yr), 0.0)
	# Probe at waist height (feet + 1.5): low boxes and the raised platform show up too.
	var eye: Vector3 = Vector3(motion.o.x, motion.o.y, motion.o.z - 3.0)
	var left_hit: bool = not map.ray_clear(eye, eye - right * STRAFE_RAY_DIST, 0.25)
	var right_hit: bool = not map.ray_clear(eye, eye + right * STRAFE_RAY_DIST, 0.25)
	if left_hit and not right_hit:
		strafe_sign = -1.0
	elif right_hit and not left_hit:
		strafe_sign = 1.0
	elif left_hit and right_hit:
		if randf() < 0.5:
			strafe_sign = -strafe_sign
	elif randf() < 0.42:
		strafe_sign = -strafe_sign
	return strafe_sign


func _shoot(sim_ms: float = -1.0) -> void:
	if motion == null or _target_actor == null or not _target_is_alive():
		return
	if not _visible_to(_target_actor):
		return
	if sim_ms < 0.0:
		sim_ms = float(game.sim_ms)
	var tm: ACMotion = _actor_motion(_target_actor)
	if tm == null:
		return
	_lastaction_ms = sim_ms
	_recoil = minf(1.5, _recoil + 0.9)
	var from_ac: Vector3 = Vector3(motion.o.x, motion.o.y, motion.o.z - 0.2)
	# AC ShootEnemy(): trace 1000 units along the bot's ACTUAL view angles (yaw/pitch),
	# then let weapon::attack apply the same assault spread (18, scaled dist/1000).
	var yr: float = deg_to_rad(_yaw)
	var pr: float = deg_to_rad(_pitch)
	var cp: float = cos(pr)
	var view_dir: Vector3 = Vector3(sin(yr) * cp, -cos(yr) * cp, sin(pr))
	var world_targ: Vector3 = game.world_aim_ac(motion.o, view_dir)
	var to_ac: Vector3 = world_targ
	var spread: int = int(WeaponDB.def(WeaponDB.ASSAULT)["spread"])
	if spread > 1:
		var dist: float = from_ac.distance_to(world_targ)
		var f: float = dist / 1000.0
		var rx: int = (randi() % spread) - int(spread / 2)
		var ry: int = (randi() % spread) - int(spread / 2)
		var rz: int = (randi() % spread) - int(spread / 2)
		to_ac += Vector3(rx, ry, rz) * f
	var shot_dir: Vector3 = to_ac - from_ac
	if shot_dir.length_squared() < 0.000001:
		return
	shot_dir = shot_dir.normalized()
	var dist_to_target: float = from_ac.distance_to(tm.o)
	var sfx_vol: float = linear_to_db(clampf(1.0 - dist_to_target / 75.0, 0.08, 1.0)) - 3.0
	Sfx.play(game.world_root, "res://assets/audio/weapon/auto.ogg", sfx_vol, randf_range(0.95, 1.03))
	mag_count = maxi(0, mag_count - 1)
	_shots_fired += 1
	shots_total += 1
	game.resolve_bot_shot(self, from_ac, shot_dir, WeaponDB.ASSAULT)
	if mag_count <= 0:
		_burst_left = 0
		if reserve_count > 0:
			_start_reload(sim_ms)


func take_damage(amount: int, _gun_id: int, _gib: bool, attacker = null) -> bool:
	if not alive:
		return false
	# AC d->lastpain = lastmillis on every hit; death triggers ANIM_PAIN then ANIM_DEATH.
	_lastpain_ms = float(game.sim_ms) if game != null else 0.0
	health -= amount
	if health <= 0:
		health = 0
		alive = false
		deaths += 1
		# Body stays visible: renderclient() plays ANIM_DEATH, then LYING_DEAD + sink.
		if motion != null:
			motion.alive = false
			motion.vel = Vector3.ZERO
		respawn_at_ms = float(game.sim_ms) + RESPAWN_TIME_MS if game != null else RESPAWN_TIME_MS
		path.clear()
		_burst_left = 0
		reloading = false
		_target_actor = null
		_see_target = false
		_see_player = false
		_jump_pending = false
		return true
	_flinch = minf(1.4, _flinch + 0.85)
	if attacker != null and game != null:
		on_damaged(attacker, float(game.sim_ms))
	return false
