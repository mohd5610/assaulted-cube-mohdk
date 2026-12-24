class_name Player
extends Node3D
## AssaultCube first-person player.
## Simulation is driven by Game._physics_process at 200 Hz (AC curtime = 5 ms).
## Movement uses ACMotion (physics.cpp moveplayer/collide). This node renders the camera
## and viewmodel; gameplay state never depends on _process().
## Weapons: weapon.cpp gun::attack/reload/selectweapon, server.h guns[].

signal died(by_name: String, gun_id: int, gib: bool)

const MAXSPEED := 16.0
const RADIUS := 1.1
const MAXEYE := 4.5
const ABOVEEYE := 0.7
const CROUCH_EYE := 3.375
const TICK := 0.005
const BASE_FOV := 90.0
const SCOPE_FOV := 50.0
const SCOPESETTLETIME := 180.0
const WEAPONCHANGE_TIME := 400.0
const WEAPONBELOWEYE := 0.2
const VIEWMODEL_SCALE := 1.28
const SCOPE_SENS_SCALE := 0.5   # physics.cpp scopesensscale default (autoscopesens default 0)
const GRENADE_THROW_WAIT := 325.0  # weapon.cpp throwwait = (13*1000)/40
const GRENADE_TIMETOLIVE_MS := 2000.0
const GST_NONE := 0
const GST_INHAND := 1
const GST_THROWING := 2

var game
var map: ACMap
var motion: ACMotion
var head: Node3D
var cam: Camera3D
var _slots: Array[Node3D] = []
# Separate transparent HUD viewport for the weapon (AC drawhudgun projection: y-FOV 75,
# own depth range). Slots and muzzle flash live under _view_root in viewport-camera space.
var _hud_layer: CanvasLayer
var _hud_viewport: SubViewport
var _hud_container: SubViewportContainer
var _hud_cam: Camera3D
var _view_root: Node3D

var player_name := "Player"
var team := 0
var health := 100
var armour := 0
var alive := true
var akimbo := false
var primary := WeaponDB.ASSAULT
var crouching := false

var mag := {}
var reserve := {}
var current_gun := WeaponDB.ASSAULT

var _yaw := 0.0
var _pitch := 0.0
var _pitchvel := 0.0

# Mirrors of ACMotion state for HUD / tests (updated once per 5 ms tick).
var _eyeheight := MAXEYE
var _onfloor := true
var _vel := Vector2.ZERO
var _velz := 0.0
var _crouched := false
var _trycrouch := false
var _jump_was_down := false

# Render interpolation state (visual only).
# AC deathstate() + recomputecamera() SM_DEATHCAM (rendergl.cpp 505-522, physics.cpp).
# pitch/roll reset to 0, yaw kept; the camera slides backward at the death eye height
# (ENT_CAMERA ignores gravity) and stops on walls. The 1.3.0.2 recording matches this:
# a level view from behind, with the lying body's boots at the bottom edge.
const DEATHCAM_DISTANCE := 6.25
var _deathcam_active := false
var _death_ms := 0.0
var _death_yaw := 0.0
var _death_pos_ac := Vector3.ZERO
var _prev_feet := Vector3.ZERO
var _cur_feet := Vector3.ZERO
var _prev_yaw := 0.0
var _prev_pitch := 0.0
var _prev_eyeheight := MAXEYE
var _land_ms := 0.0
var _step_timer := 0.0
var _mouse_dx := 0.0
var _mouse_dy := 0.0

# AC weapon state (milliseconds clock from Game.sim_ms).
var _now := 0.0
var _shots := 0
var _gunwait := 0.0
var _lastaction := -100000.0
var _lastattack_gun := -1
var _reloading := false
var _reload_start := 0.0
var _switching_to := -1
var _switch_start := 0.0
var _switch_swapped := false
var _attacking := false
var _fire_was_down := false
var _right_was_down := false
var _prev_gun := WeaponDB.ASSAULT
var _nade_state := 0
var _nade_delay := 0.0
var _nade_activated_ms := 0.0
var _nade_throw_start_ms := -1.0
var _nade_inhand: GrenadeProjectile = null
var _quicknade := false
var _qn_hold := false
var _qk_hold := false
var _qk_pending := false
var _qn_was_down := false
var _qk_was_down := false
var _scoped := false
var _scoped_since := 0.0
var _akimbo_lastaction: Array[float] = [-100000.0, -100000.0]
var _akimbo_side := 0
var _akimbo_end_ms := 0.0

# weaponmove state (viewmodel only)
var _swaydir := Vector3.ZERO
var _swaymillis := 0.0
var _lastsway := 0.0
var _slot_info: Array = []  # per view slot: node, anims, emit, flash, tag
# Aim feel (visual only, not AC): the gun trails a turn and settles, the camera rolls a
# little into a strafe. `_vm_prev_yaw/_pitch` hold last frame's view angles.
var _vm_look_yaw := 0.0
var _vm_look_pitch := 0.0
var _vm_prev_yaw := 0.0
var _vm_prev_pitch := 0.0
var _cam_roll := 0.0
# Combat feel (visual only, not AC): camera kick on shots and hits, landing camera dip.
var _cam_kick_pitch := 0.0
var _cam_kick_yaw := 0.0
var _cam_kick_roll := 0.0
var _land_dip := 0.0
var _land_dip_vel := 0.0
# Bulb light on the weapon and hands (visual only, not AC): warms up near a map bulb.
var _vm_lit := 0.0
var _vm_meshes: Array[MeshInstance3D] = []
var _vm_bob_phase := 0.0
var _vm_bob_amt := 0.0


func setup(p_game, p_map: ACMap) -> void:
	game = p_game
	map = p_map
	player_name = Settings.player_name
	motion = ACMotion.new()
	motion.setup(map, game, self, true, MAXSPEED, RADIUS, MAXEYE)
	_build_nodes()


func _build_nodes() -> void:
	# No Godot collision shape: player collision is ACMotion's cube-grid collide().
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, MAXEYE, 0)
	add_child(head)
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = BASE_FOV
	cam.near = 0.15
	cam.far = maxf(map.fog_dist, 180.0) * 2.5 if map != null else 500.0
	cam.current = true
	head.add_child(cam)
	# Weapon viewmodel viewport: transparent overlay with its own depth buffer, so the
	# weapon is depth-tested against itself and never clips against world depth. AC
	# sethudgunperspective(): y-FOV 75, near 0.3 with z scaled 0.5 (effective near 0.15).
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "WeaponLayer"
	_hud_layer.layer = 1
	add_child(_hud_layer)
	_hud_container = SubViewportContainer.new()
	_hud_container.name = "WeaponContainer"
	_hud_container.stretch = true
	_hud_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_container)
	_hud_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_viewport = SubViewport.new()
	_hud_viewport.name = "WeaponViewport"
	_hud_viewport.transparent_bg = true
	_hud_viewport.own_world_3d = true
	_hud_viewport.handle_input_locally = false
	_hud_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_hud_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_hud_container.add_child(_hud_viewport)
	_hud_cam = Camera3D.new()
	_hud_cam.name = "WeaponCamera"
	_hud_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_hud_cam.fov = 75.0
	_hud_cam.near = 0.15
	_hud_cam.far = 64.0
	_hud_cam.current = true
	_hud_viewport.add_child(_hud_cam)
	_view_root = Node3D.new()
	_view_root.name = "WeaponRoot"
	_hud_viewport.add_child(_view_root)


func _ready() -> void:
	if cam != null:
		cam.make_current()


func can_control() -> bool:
	return alive and game != null and not game.round_over and not get_tree().paused


# ---- Accessors used by the HUD / game -------------------------------------

func weapon_def() -> Dictionary:
	return WeaponDB.def(current_gun)


func mag_count() -> int:
	return int(mag.get(current_gun, 0))


func reserve_count() -> int:
	return int(reserve.get(current_gun, 0))


func is_reloading() -> bool:
	return _reloading


func is_scoped() -> bool:
	return _scoped and bool(WeaponDB.def(current_gun)["scope"])


func reload_progress() -> float:
	if not _reloading:
		return 0.0
	var rt: float = float(WeaponDB.def(current_gun)["reloadtime"])
	if rt <= 0.0:
		return 0.0
	return clampf((_now - _reload_start) / rt, 0.0, 1.0)


func eye_height() -> float:
	return _eyeheight


func eye_position() -> Vector3:
	# Simulated current eye in Godot coordinates (AC eye = (x, y, z_eye)).
	if motion != null:
		return motion.godot_eye()
	return global_position + Vector3(0, _eyeheight, 0)


func feet_position() -> Vector3:
	if motion != null:
		return motion.godot_feet()
	return global_position


func get_yaw() -> float:
	return _yaw


func get_pitch() -> float:
	return _pitch


func get_ac_velocity() -> Vector3:
	if motion != null:
		return motion.vel
	return Vector3(_vel.x, _vel.y, _velz)


func current_spread() -> int:
	var d: Dictionary = WeaponDB.def(current_gun)
	var base: int = int(d["spread"])
	if current_gun == WeaponDB.SNIPER and _scoped:
		var sc: float = _now - _scoped_since
		if sc > SCOPESETTLETIME:
			return 1
		return maxi(int(base * (SCOPESETTLETIME - sc) / SCOPESETTLETIME), 1)
	if current_gun == WeaponDB.SUBGUN:
		if _shots > 2:
			return 70
		return base + (5 if _shots == 1 else (10 if _shots >= 2 else 0))
	if current_gun == WeaponDB.ASSAULT:
		if _shots > 2:
			return 55
		return base + (5 if _shots == 1 else (15 if _shots >= 2 else 0))
	return base


# ---- Spawning --------------------------------------------------------------


# entities.cpp checkitems() LADDER branch (dist1 < 1.5 && dist2 < attr1, not crouching).
# Called after every moveplayer tick, so onladder applies to the next tick.
func _update_ladders() -> void:
	motion.onladder = false
	if map == null or motion.crouching:
		return
	var eye_h: float = motion.eyeheight
	for l in map.ladders:
		var ix: int = int((l["cell"] as Vector2i).x)
		var iy: int = int((l["cell"] as Vector2i).y)
		if not map.in_bounds(ix, iy):
			continue
		var dx: float = motion.o.x - float(l["x"])
		var dy: float = motion.o.y - float(l["y"])
		if dx * dx + dy * dy >= 2.25:  # dist1 < 1.5
			continue
		var dist2: float = motion.o.z - (map.floor_at(ix, iy) + eye_h)
		if dist2 < float(l["attr1"]):
			motion.onladder = true
			return


func spawn_at(sp: Dictionary) -> void:
	# AC clientgame.cpp gotoplayerstart(): o = (e.x, e.y, e.z), yaw = attr1/10,
	# pitch/roll/vel cleared, then physics.cpp entinmap() moves to a free spot.
	var yaw_deg: float = float(sp.get("yaw", 0.0))
	if sp.has("x") and sp.has("y") and sp.has("z"):
		motion.enter_map_at(float(sp["x"]), float(sp["y"]), float(sp["z"]), yaw_deg)
	else:
		var p: Vector3 = sp["pos"]
		# Godot pos -> AC: T(x,y,z) = (-x, z, -y) => AC x = -p.x, AC y = -p.z.
		motion.enter_map_at(-p.x, -p.z, p.y + MAXEYE, yaw_deg)
	motion.alive = true
	motion.onladder = false
	_yaw = motion.yaw
	_pitch = 0.0
	_pitchvel = 0.0
	motion.pitchvel = 0.0
	_deathcam_active = false
	_sync_from_motion()
	_prev_feet = motion.godot_feet()
	_cur_feet = _prev_feet
	_prev_yaw = _yaw
	_prev_pitch = _pitch
	_prev_eyeheight = _eyeheight
	global_position = _cur_feet
	health = 100
	armour = 0
	alive = true
	akimbo = false
	_akimbo_end_ms = 0.0
	var st: Dictionary = WeaponDB.make_spawn_state(primary)
	mag = st["mag"]
	reserve = st["reserve"]
	current_gun = int(st["primary"])
	_shots = 0
	_gunwait = 200.0
	_reloading = false
	_switching_to = -1
	_switch_swapped = false
	_attacking = false
	_fire_was_down = false
	_right_was_down = false
	_jump_was_down = false
	_prev_gun = current_gun
	_nade_state = GST_NONE
	_nade_delay = 0.0
	_nade_activated_ms = 0.0
	_nade_throw_start_ms = -1.0
	_nade_inhand = null
	_quicknade = false
	_qn_hold = false
	_qk_hold = false
	_qk_pending = false
	_qn_was_down = false
	_qk_was_down = false
	_scoped = false
	_lastaction = _now - 100000.0
	_lastattack_gun = -1
	_akimbo_lastaction = [-100000.0, -100000.0]
	_akimbo_side = 0
	_swaydir = Vector3.ZERO
	_swaymillis = 0.0
	_lastsway = _now
	_vm_look_yaw = 0.0
	_vm_look_pitch = 0.0
	_vm_prev_yaw = _yaw
	_vm_prev_pitch = _pitch
	_cam_roll = 0.0
	_cam_kick_pitch = 0.0
	_cam_kick_yaw = 0.0
	_cam_kick_roll = 0.0
	_land_dip = 0.0
	_land_dip_vel = 0.0
	_vm_bob_phase = 0.0
	_vm_bob_amt = 0.0
	_mouse_dx = 0.0
	_mouse_dy = 0.0
	_step_timer = 0.0
	_land_ms = 0.0
	_apply_view(1.0)
	_rebuild_viewmodel()
	if cam != null:
		cam.fov = BASE_FOV
		if is_inside_tree():
			cam.make_current()


func _sync_from_motion() -> void:
	if motion == null:
		return
	_eyeheight = motion.eyeheight
	_crouched = motion.crouching
	_onfloor = motion.onfloor
	_vel = Vector2(motion.vel.x, motion.vel.y)
	_velz = motion.vel.z
	# AC playerent::crouching is the crouch key state (updatecrouch), while only local
	# movement speed uses the eyeheight transition. Recoil, pitch smoothing and viewmodel
	# sway check player1->crouching directly (physics.cpp, weapon.cpp, hudgun.h).
	crouching = motion.crouching


# ---- Input -----------------------------------------------------------------


func _unhandled_input(event: InputEvent) -> void:
	if not alive or game == null or game.round_over or get_tree().paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_mouse_motion((event as InputEventMouseMotion).relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		var kc: int = (event as InputEventKey).physical_keycode
		if kc == KEY_1:
			select_weapon(primary)
			get_viewport().set_input_as_handled()
		elif WeaponDB.SELECT_KEYS.has(kc):
			select_weapon(int(WeaponDB.SELECT_KEYS[kc]))
			get_viewport().set_input_as_handled()
		elif kc == KEY_R:
			try_reload()
		elif kc == KEY_Q:
			cycle_weapon(-1)
		elif kc == KEY_E:
			cycle_weapon(1)
	elif event is InputEventMouseButton and event.pressed:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cycle_weapon(-1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_weapon(1)


## Convert one mouse-motion event (relative pixels in Godot's logical/stretched space) to
## AC raw counts and apply the look immediately. Kept separate from _unhandled_input so
## headless tests can drive the same path without a captured OS cursor.
func _apply_mouse_motion(rel: Vector2) -> void:
	# physics.cpp mousemove() takes raw mouse counts; sensitivity/33 deg per count.
	# With stretch mode canvas_items, Godot scales mouse relative by content scale
	# (logical/physical) when the window is not the base 1280x720. Multiply back to physical
	# pixels so the AC value (3/33 deg/count) holds at any window size, e.g. 1920x1080.
	var px := Vector2(1.0, 1.0)
	var vp := get_viewport()
	if vp is Window:
		var vs: Vector2 = vp.get_visible_rect().size
		var ws := Vector2((vp as Window).size)
		if vs.x > 0.0 and vs.y > 0.0:
			px = Vector2(ws.x / vs.x, ws.y / vs.y)
	# AC mousemove() updates camera1->yaw/pitch immediately on the input event
	# (main.cpp checkinput), before the next physics frame.
	_apply_mouse_look(rel.x * px.x, rel.y * px.y)


## AC physics.cpp mousemove(): yaw/pitch update with sensitivity/33 deg per mouse count.
func _apply_mouse_look(dx: float, dy: float) -> void:
	if dx == 0.0 and dy == 0.0:
		return
	var cursens: float = Settings.mouse_sensitivity
	if is_scoped():
		cursens *= SCOPE_SENS_SCALE
	cursens /= 33.0
	_yaw += dx * cursens
	_pitch -= dy * cursens
	# fixcamerarange()
	_pitch = clampf(_pitch, -90.0, 90.0)
	_yaw = fposmod(_yaw, 360.0)


# ---- Main simulation tick (called by Game at 200 Hz) -----------------------


func sim_tick(sim_ms: float, tick_ms: float) -> void:
	_now = sim_ms
	_update_timers(tick_ms)
	if not alive:
		return
	# Snapshot for render interpolation.
	_prev_feet = _cur_feet
	_prev_yaw = _yaw
	_prev_pitch = _pitch
	_prev_eyeheight = _eyeheight

	var control: bool = can_control()
	var mv := 0.0
	var st := 0.0
	var want_crouch := false
	var k_up := false
	var k_down := false
	if control:
		mv = (1.0 if Input.is_action_pressed("forward") else 0.0) - (1.0 if Input.is_action_pressed("backward") else 0.0)
		# physics.cpp dir(left, strafe, +1) / dir(right, strafe, -1); moveplayer adds
		# strafe*cos(yaw-180): right => strafe -1 => AC +x at yaw 0 (screen right, transplayer).
		st = (1.0 if Input.is_action_pressed("left") else 0.0) - (1.0 if Input.is_action_pressed("right") else 0.0)
		want_crouch = Input.is_action_pressed("crouch")
		# physics.cpp dir(forward, move, 1, k_up, k_down): k_up/k_down follow forward/backward keys.
		k_up = Input.is_action_pressed("forward")
		k_down = Input.is_action_pressed("backward")
		var jump_down: bool = Input.is_action_pressed("jump")
		if jump_down and not _jump_was_down:
			# physics.cpp jumpn(): jumpnext = on && !wason && !player1->crouching ...
			if not motion.crouching:
				motion.jumpnext = true
		_jump_was_down = jump_down
		var fire_down: bool = Input.is_action_pressed("attack")
		if fire_down and not _fire_was_down:
			_attacking = true
		_fire_was_down = fire_down
		var qk_down: bool = Input.is_action_pressed("quick_knife")
		if qk_down and not _qk_was_down:
			quick_knife_attack(true)
		elif not qk_down and _qk_was_down:
			quick_knife_attack(false)
		_qk_was_down = qk_down
		var qn_down: bool = Input.is_action_pressed("quick_nade")
		if qn_down and not _qn_was_down:
			quick_nadethrow(true)
		elif not qn_down and _qn_was_down:
			quick_nadethrow(false)
		_qn_was_down = qn_down
		if not fire_down and not _qn_hold and not _qk_hold and not _qk_pending:
			_attacking = false
		var right_down: bool = Input.is_action_pressed("scope")
		if right_down and not _right_was_down:
			if bool(WeaponDB.def(current_gun)["scope"]) and _switching_to < 0:
				_scoped = not _scoped
				if _scoped:
					_scoped_since = _now
		_right_was_down = right_down
	else:
		want_crouch = false
		_attacking = false
		_fire_was_down = false
		_right_was_down = false
		_jump_was_down = false
		_qn_hold = false
		_qk_hold = false
		_qk_pending = false
		_qn_was_down = false
		_qk_was_down = false
		motion.jumpnext = false

	# Fallback path for scripted code that sets _mouse_dx/_mouse_dy directly.
	if _mouse_dx != 0.0 or _mouse_dy != 0.0:
		_apply_mouse_look(_mouse_dx, _mouse_dy)
		_mouse_dx = 0.0
		_mouse_dy = 0.0

	# Run AC moveplayer() on the cube grid.
	motion.alive = true
	motion.yaw = _yaw
	motion.pitch = _pitch
	motion.pitchvel = _pitchvel
	motion.recoilbackfade = float(WeaponDB.def(current_gun)["reF"])
	var pre_air: float = motion.timeinair
	var was_onfloor: bool = motion.onfloor
	# AC clientgame.cpp:525,530 -> moveplayer(player1, 10, ...): 10 micro-steps per tick.
	motion.move_step(tick_ms, sim_ms, mv, st, want_crouch, k_up, k_down, 10)
	# AC clientgame.cpp:531 calls checkitems(player1) right after moveplayer().
	_update_ladders()
	_yaw = motion.yaw
	_pitch = motion.pitch
	_pitchvel = motion.pitchvel
	_trycrouch = motion.trycrouch
	_sync_from_motion()
	_cur_feet = motion.godot_feet()
	global_position = _cur_feet

	# Audio feedback (physics.cpp moveplayer event sounds).
	if motion.just_jumped:
		Sfx.play(self, "res://assets/audio/player/jump.ogg", -9.0, randf_range(0.96, 1.04))
	if motion.just_landed_ms > 0.0:
		_apply_landing(motion.just_landed_ms)
		if motion.just_landed_ms > 800.0:
			Sfx.play(self, "res://assets/audio/player/land.ogg", -5.0, randf_range(0.96, 1.04))
		elif motion.just_landed_ms > 200.0:
			Sfx.play(self, "res://assets/audio/player/step.ogg", -8.0, randf_range(0.96, 1.04))
	if motion.just_crouched:
		Sfx.play(self, "res://assets/audio/player/step.ogg", -14.0, 1.25)
	if motion.just_uncrouched:
		Sfx.play(self, "res://assets/audio/player/step.ogg", -14.0, 0.85)
	if was_onfloor and not motion.onfloor and not motion.just_jumped and pre_air == 0.0:
		pass
	# Footsteps while moving on the floor.
	if motion.onfloor and Vector2(motion.vel.x, motion.vel.y).length() > 1.0 and control:
		_step_timer -= tick_ms / 1000.0
		if _step_timer <= 0.0:
			_step_timer = 0.31 if not crouching else 0.45
			Sfx.play(self, "res://assets/audio/player/footsteps.ogg", -22.0, randf_range(0.94, 1.06))
	else:
		_step_timer = minf(_step_timer, 0.05)

	if control:
		_try_attack()
	if global_position.y < -80.0 and alive:
		_die("", -1, false)


func _process(delta: float) -> void:
	if game == null or motion == null:
		return
	var alpha: float = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	_update_cam_roll(delta)
	_update_view_feel(delta)
	_apply_view(alpha)
	_update_viewmodel(delta)


## Visual-only strafe roll: the view tilts a little into the sidestep direction and eases
## back to level (AC maxroll default is 0, so this is a small added feel, not AC motion).
func _update_cam_roll(delta: float) -> void:
	var target := 0.0
	if alive and not _deathcam_active and _onfloor:
		var yr: float = deg_to_rad(_yaw)
		# Screen-right in AC x/y is (cos yaw, sin yaw); `_vel` is the AC velocity vector.
		var side: float = _vel.x * cos(yr) + _vel.y * sin(yr)
		target = -clampf(side, -1.0, 1.0) * CAM_STRAFE_ROLL_DEG
	_cam_roll = lerpf(_cam_roll, target, 1.0 - exp(-maxf(delta, 0.0001) / CAM_ROLL_TAU))
	if absf(_cam_roll) < 0.002 and absf(target) < 0.0001:
		_cam_roll = 0.0


## Visual-only camera kick: adds a short pitch/yaw/roll jolt (degrees) that fades with
## CAM_KICK_TAU. Used by shots and hits; the aim angles are untouched.
func _add_cam_kick(pitch_deg: float, yaw_deg: float, roll_deg: float) -> void:
	_cam_kick_pitch = clampf(_cam_kick_pitch + pitch_deg, -CAM_KICK_PITCH_MAX, CAM_KICK_PITCH_MAX)
	_cam_kick_yaw = clampf(_cam_kick_yaw + yaw_deg, -CAM_KICK_YAW_MAX, CAM_KICK_YAW_MAX)
	_cam_kick_roll = clampf(_cam_kick_roll + roll_deg, -CAM_KICK_ROLL_MAX, CAM_KICK_ROLL_MAX)


## Visual-only landing dip: kick the critically damped spring with a speed that gives a peak
## drop of LAND_DIP_MAX * scale. The spring is solved exactly in _update_view_feel().
func _apply_landing(fall_ms: float) -> void:
	if not alive or _deathcam_active:
		return
	var span: float = maxf(LAND_DIP_FULL_FALL - LAND_DIP_MIN_FALL, 1.0)
	var f: float = clampf((fall_ms - LAND_DIP_MIN_FALL) / span, LAND_DIP_MIN_SCALE, 1.0)
	_land_dip_vel += LAND_DIP_MAX * TAU * LAND_SPRING_HZ * LAND_DIP_E * f


## Advance the visual-only camera effects: the shot/hit kick fades out and the landing dip
## springs back to zero. Runs per rendered frame; no simulation state changes.
func _update_view_feel(delta: float) -> void:
	var d: float = maxf(delta, 0.0001)
	var k: float = exp(-d / CAM_KICK_TAU)
	_cam_kick_pitch *= k
	_cam_kick_yaw *= k
	_cam_kick_roll *= k
	if absf(_cam_kick_pitch) + absf(_cam_kick_yaw) + absf(_cam_kick_roll) < 0.002:
		_cam_kick_pitch = 0.0
		_cam_kick_yaw = 0.0
		_cam_kick_roll = 0.0
	# Exact critically damped spring: x(t) = (x0 + (v0 + w*x0)*t) * exp(-w*t).
	if _land_dip != 0.0 or _land_dip_vel != 0.0:
		var w: float = TAU * LAND_SPRING_HZ
		var x0: float = _land_dip
		var v0: float = _land_dip_vel
		var b: float = v0 + w * x0
		var e: float = exp(-w * d)
		_land_dip = (x0 + b * d) * e
		_land_dip_vel = (v0 - w * b * d) * e
		if absf(_land_dip) < 0.0005 and absf(_land_dip_vel) < 0.01:
			_land_dip = 0.0
			_land_dip_vel = 0.0


## Visual-only shot kick: a short upward camera jolt per shot (stronger for heavy guns,
## smaller when scoped), with a little random yaw and roll.
func _apply_shot_kick() -> void:
	var gp: float = 0.0
	if current_gun >= 0 and current_gun < CAM_KICK_PITCH.size():
		gp = float(CAM_KICK_PITCH[current_gun])
	if current_gun == WeaponDB.SNIPER and _scoped:
		gp *= CAM_KICK_SCOPED_SCALE
	if gp <= 0.0:
		return
	var gy: float = randf_range(-CAM_KICK_YAW_FRAC, CAM_KICK_YAW_FRAC) * gp
	var gr: float = randf_range(-CAM_KICK_ROLL_FRAC, CAM_KICK_ROLL_FRAC) * gp
	if current_gun == WeaponDB.AKIMBO:
		gr = (1.0 if _akimbo_side == 0 else -1.0) * CAM_KICK_ROLL_FRAC * gp
	_add_cam_kick(gp, gy, gr)


## AC recomputecamera() SM_DEATHCAM: deathcam = physent(player1) at the death eye position,
## pitch = roll = 0, move = -1 (backward), then 10 calls of moveplayer(deathcam, 10, true, 50)
## at maxspeed 16: the camera slides backward about 6.25 cubes at the death eye height
## (ENT_CAMERA ignores gravity) and stops on walls. It is computed once and stays fixed.
## Eye position in AC coordinates.
func death_cam_ac() -> Vector3:
	var drift: float = _deathcam_drift()
	var yaw_r: float = deg_to_rad(_death_yaw)
	# AC dir(move=-1, 0): backward = (-sin yaw, cos yaw) in AC x/y.
	return Vector3(_death_pos_ac.x - sin(yaw_r) * drift, _death_pos_ac.y + cos(yaw_r) * drift, _death_pos_ac.z)


func _deathcam_drift() -> float:
	if map == null:
		return 0.0
	var yaw_r: float = deg_to_rad(_death_yaw)
	var bx: float = -sin(yaw_r)
	var by: float = cos(yaw_r)
	var fz: float = map.floor_at(int(floor(_death_pos_ac.x)), int(floor(_death_pos_ac.y)))
	var travelled := 0.0
	while travelled < DEATHCAM_DISTANCE:
		var probe: float = minf(travelled + 0.25, DEATHCAM_DISTANCE)
		var blocked := false
		# Camera body radius 1.1 / aboveeye 0.7: stop before a wall or floor step.
		for m in [0.0, 0.9]:
			var cx: int = int(floor(_death_pos_ac.x + bx * (probe + m)))
			var cy: int = int(floor(_death_pos_ac.y + by * (probe + m)))
			if not map.is_open(cx, cy) or absf(map.floor_at(cx, cy) - fz) > 1.0:
				blocked = true
				break
		if blocked:
			break
		travelled = probe
	return travelled


func _apply_view(alpha: float) -> void:
	if head == null or motion == null:
		return
	if _deathcam_active and not alive:
		# renderhud.cpp/rendergl.cpp: pitch and roll are 0 on death; yaw is the death yaw.
		var eye: Vector3 = death_cam_ac()
		global_position = Vector3(-eye.x, 0.0, -eye.y)
		rotation = Vector3.ZERO
		head.position = Vector3(0.0, eye.z, 0.0)
		head.rotation = Vector3(0.0, PI - deg_to_rad(_death_yaw), 0.0)
		if cam != null:
			cam.fov = BASE_FOV
		return
	var sim_feet: Vector3 = motion.godot_feet()
	global_position = sim_feet
	rotation = Vector3.ZERO
	var interp_feet: Vector3 = _prev_feet.lerp(sim_feet, alpha)
	var off: Vector3 = interp_feet - sim_feet
	# Visual-only feel: the landing dip lowers the eye for a moment.
	head.position = Vector3(off.x, lerpf(_prev_eyeheight, _eyeheight, alpha) - _land_dip, off.z)
	# AC interpolates only position (physics.cpp interppos); camera1 yaw/pitch are rendered
	# directly after mousemove(), without tick interpolation. AC rendergl.cpp
	# transplayer()/setperspective(): yaw+ turns right, pitch+ looks up and the AC image is
	# left-handed (glScalef(1,-1,1)). World map T(x,y,z)=(-x,z,-y) + this basis reproduces
	# the AC image: B = Ry(PI - yaw) * Rx(pitch) (Godot YXZ euler order), plus the added
	# visual-only strafe roll and the shot/hit camera kick (they never touch _yaw/_pitch).
	head.rotation = Vector3(deg_to_rad(_pitch + _cam_kick_pitch), PI - deg_to_rad(_yaw + _cam_kick_yaw), deg_to_rad(_cam_roll + _cam_kick_roll))
	if cam != null:
		cam.fov = SCOPE_FOV if is_scoped() else BASE_FOV


# ---- Weapon timers / state -------------------------------------------------


func _update_timers(ms: float) -> void:
	if _gunwait > 0.0:
		_gunwait = maxf(_gunwait - ms, 0.0)
	if _reloading:
		var rt: float = float(WeaponDB.def(current_gun)["reloadtime"])
		if _now - _reload_start >= rt:
			_reloading = false
	if _switching_to >= 0:
		var el: float = _now - _switch_start
		if el > WEAPONCHANGE_TIME * 0.5 and not _switch_swapped:
			_switch_swapped = true
			_prev_gun = current_gun
			current_gun = _switching_to
			_shots = 0
			_lastattack_gun = -1
			_reloading = false
			_scoped = false
			_akimbo_lastaction = [_now, _now]
			_akimbo_side = 0
			_lastaction = _now
			if current_gun == WeaponDB.GRENADE:
				# grenades::onselecting(): reset throw/cook state and lastaction.
				_nade_state = GST_NONE
				_nade_delay = 0.0
				_nade_throw_start_ms = -1.0
				_quicknade = false
			_rebuild_viewmodel()
			Sfx.play(self, "res://assets/audio/misc/change_gun.ogg", -8.0, randf_range(0.98, 1.02))
		elif el > WEAPONCHANGE_TIME:
			_switching_to = -1
	if akimbo and _akimbo_end_ms > 0.0 and _now >= _akimbo_end_ms:
		akimbo = false
		_akimbo_end_ms = 0.0
		_akimbo_lastaction = [0.0, 0.0]
		Sfx.play(self, "res://assets/audio/misc/tick11.ogg", -6.0)
		if current_gun == WeaponDB.AKIMBO or _switching_to == WeaponDB.AKIMBO:
			_switching_to = -1
			_switch_swapped = false
			_reloading = false
			var next_gun := WeaponDB.KNIFE
			if int(mag.get(primary, 0)) + int(reserve.get(primary, 0)) > 0:
				next_gun = primary
			elif int(mag.get(WeaponDB.GRENADE, 0)) > 0:
				next_gun = WeaponDB.GRENADE
			elif int(mag.get(WeaponDB.PISTOL, 0)) + int(reserve.get(WeaponDB.PISTOL, 0)) > 0:
				next_gun = WeaponDB.PISTOL
			if current_gun == WeaponDB.AKIMBO:
				_switch_to_gun(next_gun)
			else:
				current_gun = next_gun
				_rebuild_viewmodel()


func _switch_to_gun(id: int) -> void:
	_switching_to = id
	_switch_start = _now
	_switch_swapped = false
	_attacking = false
	_scoped = false
	_shots = 0


func _is_selectable(id: int) -> bool:
	if id == current_gun:
		return false
	if id == WeaponDB.PISTOL and akimbo:
		return false
	if id == WeaponDB.AKIMBO:
		return akimbo
	if id == WeaponDB.GRENADE:
		# grenades::selectable(): weapon::selectable() && state != GST_INHAND && mag
		return _nade_state != GST_INHAND and int(mag.get(WeaponDB.GRENADE, 0)) > 0
	if id == primary or id == WeaponDB.PISTOL or id == WeaponDB.KNIFE:
		return true
	return false


func select_weapon(id: int) -> void:
	if not alive or _reloading or _switching_to >= 0:
		return
	if id == WeaponDB.PISTOL and akimbo:
		id = WeaponDB.AKIMBO
	if not _is_selectable(id):
		return
	_switch_to_gun(id)


func cycle_weapon(dir: int) -> void:
	if not alive or _reloading or _switching_to >= 0:
		return
	var avail: Array[int] = []
	for id in range(WeaponDB.NUM):
		var w: int = id
		if w == WeaponDB.PISTOL and akimbo:
			w = WeaponDB.AKIMBO
		if w == current_gun:
			avail.append(w)
		elif _is_selectable(w):
			avail.append(w)
	if avail.is_empty():
		return
	var cur: int = _switching_to if _switching_to >= 0 else current_gun
	if cur == WeaponDB.PISTOL and akimbo:
		cur = WeaponDB.AKIMBO
	var idx: int = avail.find(cur)
	if idx < 0:
		idx = 0
	var nidx: int = posmod(idx + dir, avail.size())
	select_weapon(avail[nidx])


func _check_autoreload() -> void:
	if current_gun == WeaponDB.KNIFE or current_gun == WeaponDB.GRENADE:
		return
	if not _reloading and int(mag.get(current_gun, 0)) == 0 and int(reserve.get(current_gun, 0)) > 0:
		_start_reload(true)


func try_reload() -> void:
	if not can_control() or _reloading or _switching_to >= 0:
		return
	_start_reload(false)


func _start_reload(_autoreload: bool) -> bool:
	var d: Dictionary = WeaponDB.def(current_gun)
	if bool(d["melee"]):
		return false
	if current_gun == WeaponDB.GRENADE:
		return false
	var magsize: int = int(d["mag"])
	var cur_mag: int = int(mag.get(current_gun, 0))
	var cur_res: int = int(reserve.get(current_gun, 0))
	if cur_mag >= magsize or cur_res <= 0:
		return false
	_lastaction = _now
	_reloading = true
	_reload_start = _now
	_gunwait += float(d["reloadtime"])
	var take: int = mini(magsize - cur_mag, cur_res)
	mag[current_gun] = cur_mag + take
	reserve[current_gun] = cur_res - take
	var rs: String = str(d["reload_sound"])
	if rs != "":
		Sfx.play(self, "res://assets/audio/weapon/" + rs + ".ogg", -4.0, randf_range(0.98, 1.02))
	if current_gun == WeaponDB.SNIPER:
		_scoped = false
	return true


## AC quicknadethrow(bool on) (weapon.cpp:125-148). G key.
func quick_nadethrow(on: bool) -> void:
	if not alive:
		return
	if on:
		_qn_hold = true
		if int(mag.get(WeaponDB.GRENADE, 0)) > 0:
			if current_gun != WeaponDB.GRENADE:
				select_weapon(WeaponDB.GRENADE)
			if current_gun == WeaponDB.GRENADE or _switching_to == WeaponDB.GRENADE:
				if not (current_gun == WeaponDB.GRENADE and _switching_to >= 0 and _switching_to != WeaponDB.GRENADE):
					_attacking = true
	else:
		_qn_hold = false
		if current_gun == WeaponDB.GRENADE or _switching_to == WeaponDB.GRENADE:
			_attacking = false
			_quicknade = true


## AC resetbinds.cfg: key_knifeattack [ weapon knife ; attack ] bound to MOUSE3.
## The alias has no release half: releasing MOUSE3 must not cancel the pending swing.
func quick_knife_attack(on: bool) -> void:
	if not alive:
		return
	if on:
		_qk_hold = true
		_qk_pending = true
		select_weapon(WeaponDB.KNIFE)
		_attacking = true
	else:
		_qk_hold = false


func _nade_attack_step() -> void:
	if _nade_state == GST_INHAND:
		if _now - _lastaction >= _nade_delay:
			_nade_delay = 0.0
			if not _attacking or current_gun != WeaponDB.GRENADE:
				_throw_nade(true)
			elif _now - _nade_activated_ms >= GRENADE_TIMETOLIVE_MS:
				_throw_nade(false)
	elif _nade_state == GST_THROWING:
		if _now - _nade_throw_start_ms >= GRENADE_THROW_WAIT:
			_nade_state = GST_NONE
			_nade_throw_start_ms = -1.0
			if int(mag.get(WeaponDB.GRENADE, 0)) == 0 and current_gun == WeaponDB.GRENADE and alive:
				var back: int = primary if primary != WeaponDB.GRENADE else WeaponDB.KNIFE
				_forced_switch_to(back)


func _forced_switch_to(id: int) -> void:
	if id == current_gun or not alive:
		return
	# AC: owner->weaponchanging = lastmillis-1-(weaponchangetime/2) -> swap next tick.
	_switching_to = id
	_switch_start = _now - 201.0
	_switch_swapped = false
	_attacking = false
	_scoped = false
	_shots = 0


func _activate_nade() -> void:
	if _nade_state != GST_NONE:
		return
	var have: int = int(mag.get(WeaponDB.GRENADE, 0))
	if have <= 0:
		return
	_nade_state = GST_INHAND
	_nade_activated_ms = _now
	_lastaction = _now
	_nade_delay = float(WeaponDB.def(WeaponDB.GRENADE)["attackdelay"])
	mag[WeaponDB.GRENADE] = have - 1
	_lastattack_gun = WeaponDB.GRENADE
	_nade_inhand = GrenadeProjectile.new()
	_nade_inhand.setup(game, map, self, player_name, false, motion.o, _now)
	Sfx.play(self, "res://assets/audio/weapon/grenade_pull.ogg", -4.0, randf_range(0.98, 1.02))


func _throw_nade(use_aim: bool) -> void:
	if _nade_inhand == null:
		_nade_state = GST_NONE
		return
	var throw_vel := Vector3.ZERO
	if use_aim:
		# grenades::thrownade(): speed=cos(pitch); lvel=(sin(yaw)*speed,-cos(yaw)*speed,sin(pitch))*1.5; DNF 100 round.
		var yr: float = deg_to_rad(_yaw)
		var pr: float = deg_to_rad(_pitch)
		var cp: float = cos(pr)
		var lvel := Vector3(sin(yr) * cp, -cos(yr) * cp, sin(pr)) * 1.5
		throw_vel = Vector3(float(int(lvel.x * 100.0)) / 100.0, float(int(lvel.y * 100.0)) / 100.0, float(int(lvel.z * 100.0)) / 100.0)
	var proj: GrenadeProjectile = _nade_inhand
	_nade_inhand = null
	proj.prepare_throw(throw_vel, motion.o)
	if game != null:
		game.add_grenade(proj)
	_nade_state = GST_THROWING
	_nade_throw_start_ms = _now
	_lastaction = _now
	_nade_delay = 0.0
	_lastattack_gun = WeaponDB.GRENADE
	Sfx.play(self, "res://assets/audio/weapon/grenade_throw.ogg", -4.0, randf_range(0.98, 1.02))
	if current_gun == WeaponDB.GRENADE:
		_attacking = false
		if _quicknade:
			_quicknade = false
			var back: int = _prev_gun
			if back == WeaponDB.GRENADE or back == current_gun:
				back = primary if primary != WeaponDB.GRENADE else WeaponDB.KNIFE
			if _switching_to < 0 and not _reloading:
				select_weapon(back)


func _try_attack() -> void:
	if _nade_state != GST_NONE:
		_nade_attack_step()
	if _switching_to >= 0 or _reloading:
		return
	if current_gun == WeaponDB.GRENADE:
		# grenades::attack(): GST_NONE + waitdone + attacking -> activatenade.
		if _nade_state == GST_NONE and _attacking and _now - _lastaction >= _nade_delay:
			_activate_nade()
		elif _nade_state == GST_INHAND and _now - _lastaction >= _nade_delay:
			_nade_attack_step()
		return
	if _gunwait > 0.0:
		return
	if not _attacking:
		_shots = 0
		_check_autoreload()
		return
	var d: Dictionary = WeaponDB.def(current_gun)
	var cur_mag: int = int(mag.get(current_gun, 0))
	if cur_mag <= 0:
		Sfx.play(self, "res://assets/audio/weapon/clip_empty.ogg", -4.0)
		_gunwait += 250.0
		_lastattack_gun = -1
		_shots = 0
		_check_autoreload()
		return
	_lastattack_gun = current_gun
	_shots += 1
	if not bool(d["auto"]):
		_attacking = false
		_qk_pending = false
	_lastaction = _now
	mag[current_gun] = cur_mag - 1
	if current_gun == WeaponDB.KNIFE:
		_fire_knife(d)
		_gunwait = float(d["attackdelay"])
		return
	_fire_gun(d)
	if current_gun == WeaponDB.AKIMBO:
		_akimbo_lastaction[_akimbo_side] = _now
		_akimbo_side = (_akimbo_side + 1) % 2
	_gunwait = float(d["attackdelay"])


func aim_dir_ac() -> Vector3:
	var yr: float = deg_to_rad(_yaw)
	var pr: float = deg_to_rad(_pitch)
	var cp: float = cos(pr)
	return Vector3(sin(yr) * cp, -cos(yr) * cp, sin(pr))


func _fire_gun(d: Dictionary) -> void:
	var from_ac := Vector3(motion.o.x, motion.o.y, motion.o.z - WEAPONBELOWEYE)
	var dir_ac: Vector3 = aim_dir_ac()
	# AC weapon.cpp gun::attack(): to = targ (worldpos under the crosshair), not a fixed
	# 1000-unit point. Spread (dist/1000) and recoil (unitv/dist) scale by that distance.
	var world_targ: Vector3 = game.world_aim_ac(motion.o, dir_ac)
	var targdir: Vector3 = (world_targ - from_ac).normalized()
	var dist: float = from_ac.distance_to(world_targ)
	var targ_ac: Vector3 = world_targ
	var spread: int = current_spread()
	# weapon.cpp weapon::attackphysics(): vec r((rnd(spread)-spread/2)*dist/1000) x3.
	# shotgun::attackphysics() calls createrays(from, to) BEFORE adding this offset, so the
	# pellet cone is centered on the unspread world target.
	if spread > 1 and current_gun != WeaponDB.SHOTGUN:
		var f: float = dist / 1000.0
		var rx: int = (randi() % spread) - int(spread / 2)
		var ry: int = (randi() % spread) - int(spread / 2)
		var rz: int = (randi() % spread) - int(spread / 2)
		targ_ac += Vector3(rx, ry, rz) * f
	# Recoil (weapon.cpp assaultrifle::attackphysics override and weapon::attackphysics).
	var dynrecoil: float = float(d["recoil"])
	if current_gun == WeaponDB.SNIPER and _scoped and _now - _scoped_since > SCOPESETTLETIME:
		dynrecoil /= 3.0
	elif current_gun == WeaponDB.ASSAULT:
		dynrecoil += float(randi() % 8) * -0.01
	var crouch_mul: float = 0.75 if crouching else 1.0
	var kick: Vector3 = targdir * (dynrecoil * -0.01 / maxf(dist, 0.001)) * crouch_mul
	motion.vel += kick
	var rei: float = float(d["reI"])
	var reb: float = float(d["reB"])
	var rem: float = float(d["reM"])
	if rei > 0.0:
		_pitchvel = minf(pow(float(_shots) / rei, 2.0) + reb / 10.0, rem / 10.0)
		motion.pitchvel = _pitchvel
	var res: Dictionary = game.resolve_gun_shot(self, current_gun, from_ac, targ_ac)
	_apply_shot_kick()
	if game.hud != null:
		game.hud.on_player_shot(bool(res.get("hit_enemy", false)), bool(res.get("killed", false)), bool(res.get("gib", false)))


func _fire_knife(d: Dictionary) -> void:
	var from_ac := Vector3(motion.o.x, motion.o.y, motion.o.z - WEAPONBELOWEYE)
	var dir_ac: Vector3 = aim_dir_ac()
	var to_ac: Vector3 = from_ac + dir_ac * 3.0
	var res: Dictionary = game.resolve_knife(self, from_ac, to_ac)
	if game.hud != null:
		game.hud.on_player_shot(bool(res.get("hit_enemy", false)), bool(res.get("killed", false)), bool(res.get("gib", false)))


# ---- Viewmodel (render only; weaponmove::calcmove + rendermodel) -----------

func _rebuild_viewmodel() -> void:
	for s in _slots:
		if is_instance_valid(s):
			s.queue_free()
	for info in _slot_info:
		var old_flash: Variant = info.get("flash")
		if old_flash != null and is_instance_valid(old_flash):
			(old_flash as Node).queue_free()
	_slots.clear()
	_slot_info.clear()
	_vm_meshes.clear()
	if cam == null or _view_root == null:
		return
	var d: Dictionary = WeaponDB.def(current_gun)
	var dir: String = "res://assets/models/weapons/" + str(d["model"])
	var md_path: String = dir + "/tris_high.md3"
	if not FileAccess.file_exists(md_path):
		return
	var anims: Dictionary = MD3Loader.get_anims(dir)
	var emit: Dictionary = MD3Loader.get_emit(dir)
	var copies: int = 2 if current_gun == WeaponDB.AKIMBO else 1
	for i in copies:
		var slot := Node3D.new()
		slot.name = "ViewSlot%d" % i
		_view_root.add_child(slot)
		var md: Dictionary = MD3Loader.load_model(md_path, dir, "", Color(1, 1, 1), true, true)
		if not bool(md["ok"]):
			slot.queue_free()
			continue
		var node: Node3D = md["node"]
		slot.add_child(node)
		for child in node.find_children("*", "MeshInstance3D", true, false):
			_vm_meshes.append(child as MeshInstance3D)
		slot.visible = not is_scoped()
		var tags: Dictionary = md["tags"]
		var flash: MeshInstance3D = null
		if not emit.is_empty() and tags.has(str(emit["tag"])) and ResourceLoader.exists("res://assets/misc/muzzleflash.jpg"):
			flash = MeshInstance3D.new()
			flash.name = "MuzzleFlash"
			var qm := QuadMesh.new()
			qm.size = Vector2(1, 1)
			# AC renderparticles.cpp PT_HUDFLASH: glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_COLOR)
			# (screen blend: out = src + dst * (1 - src)). Godot has no screen blend mode; the
			# shader reads the back buffer and writes the exact result (see muzzle_flash.gdshader).
			var fm := ShaderMaterial.new()
			fm.shader = load("res://scripts/muzzle_flash.gdshader") as Shader
			fm.set_shader_parameter("flash_tex", load("res://assets/misc/muzzleflash.jpg") as Texture2D)
			fm.render_priority = 1
			qm.material = fm
			flash.mesh = qm
			flash.visible = false
			flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_view_root.add_child(flash)
		_slots.append(slot)
		_slot_info.append({"node": node, "anims": anims, "emit": emit, "flash": flash})


## AC drawhudgun() renders the weapon with its own projection: y-FOV fixed at 75 deg
## (rendergl.cpp sethudgunperspective). weapons/<x>/md3.cfg has no mdlscale, so the AC model
## default scale 1.0 applies: vertmodel::scaleverts(scale/16) with scale=1.0 (md3.h), then
## rendermodel(..., 1.28f) in weapon::renderhudmodel().
const HUDGUN_FOV_Y := 75.0
const HUDGUN_BASE_SCALE := 1.28 / 16.0
## Aim feel (visual only, not AC): the viewmodel lags behind a fast turn and settles back.
## View angular speed (deg/s) is smoothed with VM_LOOK_TAU_FOLLOW while it rises and
## VM_LOOK_TAU_RELEASE while it falls; VM_LOOK_YAW_RANGE/PITCH_RANGE map it to 0..1.
const VM_LOOK_SHIFT := 0.045
const VM_LOOK_YAW_DEG := 2.0
const VM_LOOK_ROLL_DEG := 2.4
const VM_LOOK_PITCH_DEG := 1.5
const VM_LOOK_TAU_FOLLOW := 0.035
const VM_LOOK_TAU_RELEASE := 0.11
const VM_LOOK_YAW_RANGE := 360.0
const VM_LOOK_PITCH_RANGE := 240.0
## Strafe camera roll (visual only): max tilt in degrees and its ease time constant.
const CAM_STRAFE_ROLL_DEG := 1.1
const CAM_ROLL_TAU := 0.10
## Combat feel (visual only, not AC): camera kick on shots and hits, and a camera dip on
## landing. They move the camera for a moment but never change _yaw/_pitch or the aim ray.
## Shot kick pitch in degrees, indexed by WeaponDB gun id (KNIFE, PISTOL, CARBINE, SHOTGUN,
## SUBGUN, SNIPER, ASSAULT, GRENADE, AKIMBO).
const CAM_KICK_PITCH := [0.0, 0.70, 1.15, 1.35, 0.40, 1.60, 0.55, 0.0, 0.40]
const CAM_KICK_SCOPED_SCALE := 0.35   # scoped sniper kick
const CAM_KICK_YAW_FRAC := 0.18       # random yaw jitter as a fraction of the pitch kick
const CAM_KICK_ROLL_FRAC := 0.40      # random roll jitter as a fraction of the pitch kick
const CAM_KICK_PITCH_MAX := 2.0
const CAM_KICK_YAW_MAX := 1.0
const CAM_KICK_ROLL_MAX := 1.6
const CAM_KICK_TAU := 0.055           # seconds, kick fade
const CAM_HIT_KICK_PITCH := 1.0       # hit flinch in degrees at full strength
const CAM_HIT_KICK_YAW := 0.7
const CAM_HIT_KICK_ROLL := 0.9
const LAND_SPRING_HZ := 2.6           # landing dip spring
const LAND_DIP_MAX := 0.42            # camera drop in AC units at full fall
const LAND_DIP_MIN_FALL := 200.0      # AC timeinair threshold for a landing (ms)
const LAND_DIP_FULL_FALL := 750.0     # fall time that gives the full dip (ms)
const LAND_DIP_MIN_SCALE := 0.3
const LAND_DIP_E := 2.718281828459045   # Euler's number (for the spring peak)
const VM_LAND_SHIFT := 0.12           # gun dip as a fraction of the camera dip
## Idle breathing (visual only, not AC): while alive the gun floats up and down a little and
## rolls a hair, about one breath every 3 seconds. It never changes the aim.
const VM_BREATH_SHIFT := 0.012
const VM_BREATH_ROLL_DEG := 0.45
const VM_BREATH_HZ := 0.32
## Bulb light on the weapon and hands (visual only, not AC): a warm tint when a map light
## bulb is near. It fades in and out and never changes the aim.
const VM_BULB_TAU := 0.12
const VM_BULB_COLOR := Color(1.0, 0.78, 0.45)
## Movement bob (visual only, not AC): the weapon dips, sways and rolls a little while
## moving on the floor. Speed-scaled, so standing still has no bob.
const VM_STEP_BOB_SHIFT := 0.022
const VM_STEP_BOB_SIDE := 0.014
const VM_STEP_BOB_ROLL_DEG := 0.85
const VM_STEP_BOB_RATE := 1.55


## Visual only: warm bulb light on the weapon and hands when the player is under a bulb.
func _update_viewmodel_bulb_light(delta: float) -> void:
	var target := 0.0
	if alive and game != null and game.has_method("bulb_warmth"):
		target = float(game.bulb_warmth(feet_position() + Vector3(0.0, 2.8, 0.0)))
	_vm_lit = lerpf(_vm_lit, target, 1.0 - exp(-maxf(delta, 0.0001) / VM_BULB_TAU))
	if _vm_lit < 0.005 and target <= 0.0:
		_vm_lit = 0.0
	var col := Color(VM_BULB_COLOR.r * _vm_lit, VM_BULB_COLOR.g * _vm_lit, VM_BULB_COLOR.b * _vm_lit, 1.0)
	for mi in _vm_meshes:
		if mi != null and is_instance_valid(mi):
			mi.set_instance_shader_parameter("bulb_color", col)


func _update_viewmodel(delta: float) -> void:
	# renderhud.cpp: the HUD gun, health and ammo draw only while CS_ALIVE.
	if _hud_layer != null:
		_hud_layer.visible = alive
	_update_viewmodel_bulb_light(delta)
	if _slots.is_empty() or cam == null:
		return
	var ms: float = delta * 1000.0
	var d: Dictionary = WeaponDB.def(current_gun)
	var scoped_now: bool = is_scoped()
	# weaponmove::calcmove sway state
	var k: float = pow(0.7, ms / 10.0)
	_swaydir *= k
	var vel_ac := Vector3(_vel.x, _vel.y, _velz)
	var dv: Vector3 = vel_ac * ((1.0 - k) / maxf(vel_ac.length(), MAXSPEED))
	dv.x *= 1.5
	dv.y *= 1.5
	dv.z *= 0.4
	_swaydir += dv
	if _onfloor:
		_swaymillis += ms
	_lastsway = _now
	# aimdir = unit eye -> aim point (AC axes) from sim yaw/pitch.
	var aim_ac: Vector3 = aim_dir_ac()
	var mkr: float = float(d["mKR"])
	var mkb: float = float(d["mKB"])
	# Camera (sim) basis in Godot: B_cam = Ry(PI - yaw) * Rx(pitch).
	var yaw_r: float = deg_to_rad(_yaw)
	var cam_b: Basis = Basis(Vector3.UP, PI - yaw_r) * Basis(Vector3.RIGHT, deg_to_rad(_pitch))
	var cam_inv: Basis = cam_b.transposed()
	# Aim feel: smoothed view angular speed (deg/s) from this frame's yaw/pitch change.
	var look_yaw_vel := 0.0
	var look_pitch_vel := 0.0
	if delta > 0.0001:
		var look_dyaw: float = wrapf(_yaw - _vm_prev_yaw, -180.0, 180.0)
		var look_dpitch: float = _pitch - _vm_prev_pitch
		look_yaw_vel = clampf(look_dyaw / delta, -540.0, 540.0)
		look_pitch_vel = clampf(look_dpitch / delta, -360.0, 360.0)
	_vm_prev_yaw = _yaw
	_vm_prev_pitch = _pitch
	var tau_y: float = VM_LOOK_TAU_FOLLOW if absf(look_yaw_vel) > absf(_vm_look_yaw) else VM_LOOK_TAU_RELEASE
	_vm_look_yaw = lerpf(_vm_look_yaw, look_yaw_vel, 1.0 - exp(-maxf(delta, 0.0001) / tau_y))
	var tau_p: float = VM_LOOK_TAU_FOLLOW if absf(look_pitch_vel) > absf(_vm_look_pitch) else VM_LOOK_TAU_RELEASE
	_vm_look_pitch = lerpf(_vm_look_pitch, look_pitch_vel, 1.0 - exp(-maxf(delta, 0.0001) / tau_p))
	var lag_yaw: float = clampf(_vm_look_yaw / VM_LOOK_YAW_RANGE, -1.0, 1.0)
	var lag_pitch: float = clampf(_vm_look_pitch / VM_LOOK_PITCH_RANGE, -1.0, 1.0)
	# The weapon camera is fixed at the origin of its own viewport with y-FOV 75
	# (HUDGUN_FOV_Y). AC sethudgunperspective() changes only the projection, so the
	# model-space transform is AC model scale alone: no FOV factor on model axes.
	for i in _slots.size():
		var slot: Node3D = _slots[i]
		var info: Dictionary = _slot_info[i] if i < _slot_info.size() else {}
		slot.visible = not scoped_now
		var kick := 0.0
		var k_rot := 0.0
		var k_back := 0.0
		var sway := Vector3.ZERO
		var la: float = _lastaction
		if current_gun == WeaponDB.AKIMBO:
			la = _akimbo_lastaction[clampi(i, 0, 1)]
		# AC weaponmove::calcmove() anim selection (hudgun.h): GUN_RELOAD while switching or
		# reloading, GUN_IDLE otherwise; GUN_SHOOT while modelattacking() (weapon.cpp).
		var anim_name := "gun idle"
		var anim_base: float = la
		var anim_loop := false
		if _switching_to >= 0:
			anim_name = "gun reload"
			anim_base = _switch_start
			var progress: float = clampf((_now - _switch_start) / WEAPONCHANGE_TIME, 0.0, 1.0)
			k_rot = -90.0 * sin(progress * PI)
		elif _reloading:
			anim_name = "gun reload"
			anim_base = _reload_start
			var rt: float = float(d["reloadtime"])
			var progress: float = clampf((_now - _reload_start) / maxf(rt, 1.0), 0.0, 1.0)
			k_rot = -90.0 * sin(progress * PI)
		else:
			var animtime: float = minf(_gunwait, float(d["attackdelay"]))
			if current_gun == WeaponDB.GRENADE and _nade_state == GST_THROWING and _nade_throw_start_ms >= 0.0 and _now - _nade_throw_start_ms <= GRENADE_THROW_WAIT:
				# grenades::modelanim(): GST_THROWING -> ANIM_GUN_THROW for throwwait.
				anim_name = "gun throw"
				anim_base = _nade_throw_start_ms
				anim_loop = false
			elif current_gun == WeaponDB.GRENADE and (_nade_state == GST_INHAND or (_now - _lastaction) < _nade_delay):
				# grenades::modelanim(): INHAND or within gunwait -> ANIM_GUN_SHOOT.
				anim_name = "gun shoot"
				anim_base = _lastaction
				anim_loop = true
			elif _lastattack_gun == current_gun and animtime > 0.0:
				var progress: float = clampf((_now - la) / animtime, 0.0, 1.0)
				kick = -sin(pow(1.5 * progress - 1.5, 3.0))
				if crouching:
					kick *= 0.75
				# gun::modelanim() = modelattacking() ? ANIM_GUN_SHOOT|ANIM_LOOP : ANIM_GUN_IDLE;
				# knife::modelanim() has no LOOP (weapon.cpp:1441, 1657).
				if _now - la < animtime:
					anim_name = "gun shoot"
					anim_loop = current_gun != WeaponDB.KNIFE
			if mkr != 0.0 or mkb != 0.0:
				k_rot = mkr * kick
				k_back = mkb * kick / 10.0
			var swayspeed: float = sin(_swaymillis / 105.0) / 20.0
			var swayupspeed: float = cos(_swaymillis / 105.0) / 20.0
			var plspeed: float = minf(1.0, sqrt(_vel.x * _vel.x + _vel.y * _vel.y))
			swayspeed *= plspeed / 2.0
			swayupspeed *= plspeed / 2.0
			sway = Vector3(aim_ac.y * swayspeed, -aim_ac.x * swayspeed, absf(swayupspeed))
			if crouching:
				sway *= 0.75
		# weaponmove::calcmove: pos = p->o + swaydir - aimdir*k_back - sway (AC world offset).
		var pos_ac: Vector3 = _swaydir - aim_ac * k_back - sway
		var off_g: Vector3 = Vector3(-pos_ac.x, pos_ac.z, -pos_ac.y)
		var lp: Vector3 = cam_inv * off_g
		# weapon::renderhudmodel(): yaw = p->yaw+90, pitch = p->pitch + k_rot -> model basis
		# Ry(90 - yaw) * Rz(-(pitch + k_rot)) in Godot space.
		var parg: float = _pitch + k_rot
		var gun_world_b: Basis = Basis(Vector3.UP, deg_to_rad(90.0 - _yaw)) * Basis(Vector3.BACK, deg_to_rad(-parg))
		var lb: Basis = cam_inv * gun_world_b
		# Aim feel: the gun trails the turn a little, then settles back (camera space).
		if alive and not scoped_now:
			lp += Vector3(-lag_yaw * VM_LOOK_SHIFT, -lag_pitch * VM_LOOK_SHIFT * 0.75, 0.0)
			# Landing dip pulls the gun down a little too (visual only).
			lp.y -= _land_dip * VM_LAND_SHIFT
			# Idle breathing: the gun floats and rolls a little (visual only).
			var breath: float = sin(_now * 0.001 * TAU * VM_BREATH_HZ)
			lp.y += breath * VM_BREATH_SHIFT
			var look_b: Basis = Basis(Vector3.UP, deg_to_rad(lag_yaw * VM_LOOK_YAW_DEG)) * Basis(Vector3.BACK, deg_to_rad(lag_yaw * VM_LOOK_ROLL_DEG + breath * VM_BREATH_ROLL_DEG)) * Basis(Vector3.RIGHT, deg_to_rad(-lag_pitch * VM_LOOK_PITCH_DEG))
			lb = look_b * lb
			# Movement bob: footstep-rate dip, side sway and roll while moving (visual only).
			var spd: float = 0.0
			if _onfloor:
				spd = clampf(sqrt(_vel.x * _vel.x + _vel.y * _vel.y), 0.0, 1.0)
			_vm_bob_amt = lerpf(_vm_bob_amt, spd, 1.0 - exp(-maxf(delta, 0.0001) / 0.12))
			_vm_bob_phase += maxf(delta, 0.0001) * TAU * VM_STEP_BOB_RATE * _vm_bob_amt
			if _vm_bob_amt > 0.01:
				lp.x += cos(_vm_bob_phase) * VM_STEP_BOB_SIDE * _vm_bob_amt
				lp.y += sin(_vm_bob_phase * 2.0) * VM_STEP_BOB_SHIFT * _vm_bob_amt
				var bob_b: Basis = Basis(Vector3.BACK, deg_to_rad(sin(_vm_bob_phase) * VM_STEP_BOB_ROLL_DEG * _vm_bob_amt))
				lb = bob_b * lb
		# ANIM_MIRROR (akimbo off-hand): AC scales model y by -1 -> Godot local z by -1.
		var mirror_z: float = -1.0 if (current_gun == WeaponDB.AKIMBO and i == 1) else 1.0
		var c0: Vector3 = lb.x * HUDGUN_BASE_SCALE
		var c1: Vector3 = lb.y * HUDGUN_BASE_SCALE
		var c2: Vector3 = lb.z * (HUDGUN_BASE_SCALE * mirror_z)
		slot.transform = Transform3D(Basis(c0, c1, c2), Vector3(lp.x, lp.y, lp.z))
		# ---- md3.cfg md3anim frames: vertmodel.h anpos::setframes(); rendermodel speed 40 ms ----
		var node: Node3D = info.get("node") as Node3D
		var fr1 := 0
		var fr2 := 0
		var ft := 0.0
		if node != null:
			var anims: Dictionary = info.get("anims", {})
			var ai: Dictionary = anims.get(anim_name, {"frame": 0, "range": 1, "speed": 0.0})
			var fstart: int = int(ai.get("frame", 0))
			var frange: int = maxi(1, int(ai.get("range", 1)))
			var frame_ms: float = 40.0
			if float(ai.get("speed", 0.0)) > 0.0:
				frame_ms = 1000.0 / float(ai["speed"])
			var rel: float = maxf(0.0, _now - anim_base)
			var fi: int = int(rel / frame_ms)
			ft = (rel - float(fi) * frame_ms) / frame_ms
			if anim_loop:
				fr1 = fi % frange + fstart
				fr2 = fr1 + 1
				if fr2 >= fstart + frange:
					fr2 = fstart
			else:
				fr1 = mini(fi, frange - 1) + fstart
				fr2 = mini(fr1 + 1, fstart + frange - 1)
			MD3Loader.apply_anim(node, fr1, fr2, ft)
		# ---- hudgun muzzle flash: renderparticles.cpp PT_HUDFLASH + md3emit tag_muzzle -----
		var flash: MeshInstance3D = info.get("flash") as MeshInstance3D
		if flash != null:
			var emit: Dictionary = info.get("emit", {})
			var show_flash: bool = false
			if alive and not scoped_now and _switching_to < 0 and not _reloading:
				if _lastattack_gun == current_gun and anim_name == "gun shoot":
					var dt_ms: float = _now - la
					# weapon::flashtime() = max(attackdelay, 120)/4; particle_emit needs dt < arg1 (50 ms).
					var flashtime: float = maxf(float(d["attackdelay"]), 120.0) / 4.0
					if dt_ms < float(emit.get("arg1", 50)) and dt_ms < flashtime:
						show_flash = true
			flash.visible = show_flash
			if show_flash and node != null:
				var tag_local: Variant = MD3Loader.sample_tag(node, str(emit.get("tag", "tag_muzzle")), fr1, fr2, ft)
				if tag_local != null:
					var cam_p: Vector3 = slot.transform * (tag_local as Vector3)
					# particle_emit: scale = arg2/100; PT_HUDFLASH sz = 0.7 -> half extent = 0.7*scale.
					var quad_sz: float = 2.0 * 0.7 * (float(emit.get("arg2", 75)) / 100.0)
					var ang_deg: int = (int(la) * 73 + int(_shots) * 151) % 360
					var fb: Basis = Basis(Vector3.BACK, deg_to_rad(float(ang_deg))) * Basis.from_scale(Vector3(quad_sz, quad_sz, quad_sz))
					flash.transform = Transform3D(fb, cam_p)


# ---- Damage ----------------------------------------------------------------

func take_damage(damage: int, gun_id: int, attacker_name: String, push_dir_g := Vector3.ZERO, gib := false) -> void:
	if not alive or game == null or game.round_over:
		return
	var d: Dictionary = WeaponDB.def(gun_id if gun_id >= 0 else WeaponDB.ASSAULT)
	var pierce: float = float(d["piercing"])
	# 4-level armour (entity.h playerstate::dodamage).
	var section := 0
	if armour > 25:
		section = 1
	if armour > 50:
		section = 2
	if armour > 75:
		section = 3
	var ad: int = damage
	match section:
		0:
			ad = int(16.0 / 25.0 * float(armour))
		1:
			ad = int(17.0 / 25.0 * float(armour)) - 1
		_:
			ad = int(4.0 / 25.0 * float(armour)) + 25
	var ra: int = int(float(ad) * float(damage) / 100.0)
	var rd: int = ra - int(float(ra) * (pierce / 100.0))
	armour = maxi(0, armour - ra)
	damage -= rd
	health -= damage
	if push_dir_g.length_squared() > 0.0001 and motion != null:
		# AC hitpush: vel += dir * (damage/100 * pushfactor), AC axes.
		var pf: float = float(d["push"])
		# Godot -> AC inverse of T(x,y,z)=(-x,z,-y): (x, y, z)_ac = (-gx, -gz, gy).
		var pd: Vector3 = Vector3(-push_dir_g.x, -push_dir_g.z, push_dir_g.y).normalized()
		motion.vel += pd * (float(damage) / 100.0) * pf
	if game.hud != null:
		game.hud.on_player_damaged(damage, attacker_name)
	# Visual-only hit flinch: a short camera jolt scaled by the damage taken.
	if damage > 0:
		var flinch: float = clampf(float(damage) / 35.0, 0.3, 1.0)
		_add_cam_kick(CAM_HIT_KICK_PITCH * flinch, randf_range(-CAM_HIT_KICK_YAW, CAM_HIT_KICK_YAW) * flinch, randf_range(-CAM_HIT_KICK_ROLL, CAM_HIT_KICK_ROLL) * flinch)
	if health <= 0:
		health = 0
		_die(attacker_name, gun_id, gib)
	else:
		Sfx.play(self, "res://assets/audio/player/pain6.ogg", -6.0, randf_range(0.97, 1.03))


func _die(by_name: String, gun_id: int, gib: bool) -> void:
	if not alive:
		return
	alive = false
	if motion != null:
		motion.alive = false
		motion.vel = Vector3.ZERO
		_death_pos_ac = motion.o
	_death_yaw = _yaw
	_death_ms = float(game.sim_ms) if game != null else _now
	_deathcam_active = true
	_pitch = 0.0
	_pitchvel = 0.0
	_attacking = false
	_reloading = false
	_scoped = false
	_switching_to = -1
	akimbo = false
	_akimbo_end_ms = 0.0
	# grenades::onownerdies(): reset state, drop an in-hand grenade at the owner eye.
	_qn_hold = false
	_qk_hold = false
	_qn_was_down = false
	_qk_was_down = false
	_fire_was_down = false
	_quicknade = false
	_nade_state = GST_NONE
	_nade_delay = 0.0
	_nade_throw_start_ms = -1.0
	if _nade_inhand != null:
		var dropped: GrenadeProjectile = _nade_inhand
		_nade_inhand = null
		dropped.prepare_throw(Vector3.ZERO, motion.o)
		if game != null:
			game.add_grenade(dropped)
	health = 0
	Sfx.play(self, "res://assets/audio/player/die%d.ogg" % (1 if randi() % 2 == 0 else 2), -3.0, randf_range(0.97, 1.03))
	died.emit(by_name, gun_id, gib)


# ---- Pickups ---------------------------------------------------------------

func _max_reserve(id: int) -> int:
	return int(WeaponDB.AMMO[id]["max"])


func can_apply_pickup(type: int) -> bool:
	if not alive:
		return false
	match type:
		ACMap.ENT_HEALTH:
			return health < 100
		ACMap.ENT_HELMET, ACMap.ENT_ARMOUR:
			return armour < 100
		ACMap.ENT_AKIMBO:
			return not akimbo
		ACMap.ENT_CLIPS:
			if akimbo and int(reserve.get(WeaponDB.AKIMBO, 0)) < _max_reserve(WeaponDB.AKIMBO):
				return true
			return int(reserve.get(WeaponDB.PISTOL, 0)) < _max_reserve(WeaponDB.PISTOL)
		ACMap.ENT_AMMO:
			return int(reserve.get(primary, 0)) < _max_reserve(primary)
		ACMap.ENT_GRENADE:
			return int(mag.get(WeaponDB.GRENADE, 0)) < 3
	return false


func apply_pickup(type: int) -> bool:
	if not can_apply_pickup(type):
		return false
	match type:
		ACMap.ENT_CLIPS:
			reserve[WeaponDB.PISTOL] = mini(_max_reserve(WeaponDB.PISTOL), int(reserve.get(WeaponDB.PISTOL, 0)) + 20)
			reserve[WeaponDB.AKIMBO] = mini(_max_reserve(WeaponDB.AKIMBO), int(reserve.get(WeaponDB.AKIMBO, 0)) + 100)
			Sfx.play(self, "res://assets/audio/misc/pickup_ammo_clip.ogg", -4.0)
		ACMap.ENT_AMMO:
			reserve[primary] = mini(_max_reserve(primary), int(reserve.get(primary, 0)) + int(WeaponDB.AMMO[primary]["add"]))
			Sfx.play(self, "res://assets/audio/misc/pickup_ammo_clip.ogg", -4.0)
		ACMap.ENT_HEALTH:
			health = mini(100, health + int(WeaponDB.PICKUP_ADD["health"]))
			Sfx.play(self, "res://assets/audio/misc/pickup_health.ogg", -4.0)
		ACMap.ENT_HELMET:
			armour = mini(100, armour + int(WeaponDB.PICKUP_ADD["helmet"]))
			Sfx.play(self, "res://assets/audio/misc/pickup_armour.ogg", -4.0)
		ACMap.ENT_ARMOUR:
			armour = mini(100, armour + int(WeaponDB.PICKUP_ADD["armour"]))
			Sfx.play(self, "res://assets/audio/misc/pickup_armour.ogg", -4.0)
		ACMap.ENT_AKIMBO:
			akimbo = true
			mag[WeaponDB.AKIMBO] = int(WeaponDB.def(WeaponDB.AKIMBO)["mag"])
			reserve[WeaponDB.AKIMBO] = mini(_max_reserve(WeaponDB.AKIMBO), int(reserve.get(WeaponDB.AKIMBO, 0)) + int(WeaponDB.AMMO[WeaponDB.AKIMBO]["add"]))
			_akimbo_end_ms = _now + 30000.0
			Sfx.play(self, "res://assets/audio/misc/tick9.ogg", -4.0)
			if alive and _switching_to < 0 and not _reloading and current_gun != WeaponDB.AKIMBO:
				_switch_to_gun(WeaponDB.AKIMBO)
		ACMap.ENT_GRENADE:
			mag[WeaponDB.GRENADE] = mini(3, int(mag.get(WeaponDB.GRENADE, 0)) + 1)
			Sfx.play(self, "res://assets/audio/misc/pickup_ammo_clip.ogg", -4.0)
		_:
			return false
	return true
