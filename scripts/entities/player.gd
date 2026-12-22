class_name Player
extends Combatant
## First-person player controller: input, camera, viewmodel, scope, footsteps.

var cam: Camera3D
var viewmodel: ViewModel
var _eye_h := EYE_STAND
var _bob_t := 0.0
var _step_t := 0.0
var _was_on_floor := true
var _last_vy := 0.0
var _look_delta := Vector2.ZERO


func _ready() -> void:
	is_player = true
	super._ready()
	cam = Camera3D.new()
	cam.name = "PlayerCamera"
	cam.fov = float(Game.settings.get("fov", 100.0))
	cam.near = 0.04
	cam.far = 280.0
	cam.position = Vector3(0, EYE_STAND, 0)
	add_child(cam)
	cam.make_current()
	viewmodel = ViewModel.new()
	viewmodel.name = "ViewModel"
	cam.add_child(viewmodel)
	viewmodel.position = ViewModel.BASE_POS
	viewmodel.set_weapon(current_weapon)


func _chosen_primary() -> int:
	return Weapons.primary_id_from_key(str(Game.settings.get("primary", "assault")))


func _unhandled_input(event: InputEvent) -> void:
	if Game.state != Game.State.PLAYING or not alive:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var sens := Game.DEFAULT_SENS * float(Game.settings.get("mouse_sens", 1.0))
			if scoped:
				sens *= 0.35
			aim_yaw = wrapf(aim_yaw - event.relative.x * sens, -PI, PI)
			var inv := -1.0 if bool(Game.settings.get("invert_y", false)) else 1.0
			aim_pitch = clampf(aim_pitch - event.relative.y * sens * inv, -1.45, 1.45)
			_look_delta += event.relative
		return
	if event.is_action_pressed("fire"):
		press_fire()
	elif event.is_action_released("fire"):
		release_fire()
	elif event.is_action_pressed("aim"):
		try_scope(true)
	elif event.is_action_released("aim"):
		try_scope(false)
	elif event.is_action_pressed("reload"):
		start_reload()
	elif event.is_action_pressed("weapon_1"):
		select_slot(Weapons.SLOT_PRIMARY)
	elif event.is_action_pressed("weapon_2"):
		select_slot(Weapons.SLOT_PISTOL)
	elif event.is_action_pressed("weapon_3"):
		select_slot(Weapons.SLOT_GRENADE)
	elif event.is_action_pressed("weapon_4"):
		select_slot(Weapons.SLOT_KNIFE)
	elif event.is_action_pressed("last_weapon"):
		last_weapon_switch()
	elif event.is_action_pressed("quick_nade"):
		quick_nade()
	elif event.is_action_pressed("weapon_next"):
		cycle_weapon(1)
	elif event.is_action_pressed("weapon_prev"):
		cycle_weapon(-1)


func try_scope(on: bool) -> void:
	if not alive:
		scoped = false
		return
	if on:
		var def := Weapons.get_def(current_weapon)
		if bool(def.scope) and reload_time_left <= 0.0:
			scoped = true
			scope_time = 0.0
	else:
		scoped = false
		scope_time = 0.0


func _physics_process(delta: float) -> void:
	if Game.state != Game.State.PLAYING:
		move_input = Vector3.ZERO
		super._physics_process(delta)
		return
	if alive:
		var ix := Input.get_axis("move_left", "move_right")
		var iz := Input.get_axis("move_forward", "move_back")
		var dir := Vector3(ix, 0.0, iz)
		if dir.length_squared() > 1.0:
			dir = dir.normalized()
		dir = dir.rotated(Vector3.UP, aim_yaw)
		move_input = dir
		var want_crouch := Input.is_action_pressed("crouch") and is_on_floor()
		if want_crouch != crouching:
			crouching = want_crouch
			_set_crouch_collider(crouching)
			Sfx.play_at("player/crouch_in" if crouching else "player/crouch_out", global_position, -16.0)
		if Input.is_action_just_pressed("jump") and not crouching:
			want_jump = true
	else:
		move_input = Vector3.ZERO
	rotation.y = aim_yaw
	super._physics_process(delta)
	if alive:
		_post_move_player(delta)
	else:
		_update_dead_camera(delta)


func _post_move_player(delta: float) -> void:
	aim_pitch = clampf(aim_pitch, -1.45, 1.45)
	var target_eye := EYE_CROUCH if crouching else EYE_STAND
	_eye_h = lerpf(_eye_h, target_eye, 1.0 - exp(-14.0 * delta))
	var speed2d := Vector2(velocity.x, velocity.z).length()
	var move_frac := clampf(speed2d / MOVE_SPEED, 0.0, 1.0)
	var bob_y := 0.0
	if is_on_floor() and move_frac > 0.08:
		_bob_t += delta * (6.5 + 4.0 * move_frac)
		bob_y = absf(sin(_bob_t)) * 0.03 * move_frac
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = 0.55 if crouching else 0.36
			Sfx.play_at("player/footsteps" if randf() < 0.5 else "player/step", global_position, -20.0, randf_range(0.9, 1.1))
	else:
		_step_t = 0.0
	if _just_jumped:
		Sfx.play_at("player/jump", global_position, -8.0)
	if is_on_floor() and not _was_on_floor and _last_vy < -3.5:
		Sfx.play_at("player/land", global_position, -8.0, randf_range(0.95, 1.05))
	_was_on_floor = is_on_floor()
	_last_vy = velocity.y
	cam.position = Vector3(0, _eye_h + bob_y, 0)
	cam.rotation.x = aim_pitch
	var base_fov := float(Game.settings.get("fov", 100.0))
	var target_fov := 30.0 if scoped else base_fov
	cam.fov = lerpf(cam.fov, target_fov, 1.0 - exp(-16.0 * delta))
	if viewmodel != null:
		viewmodel.visible = alive and not scoped
		viewmodel.animate(delta, move_frac if is_on_floor() else 0.0, _look_delta)
	_look_delta = Vector2.ZERO


func _update_dead_camera(delta: float) -> void:
	if cam == null:
		return
	cam.position = Vector3(0, 0.55, 0)
	cam.rotation.x = lerpf(cam.rotation.x, 0.12, clampf(6.0 * delta, 0.0, 1.0))
	cam.fov = lerpf(cam.fov, float(Game.settings.get("fov", 100.0)), clampf(8.0 * delta, 0.0, 1.0))


func _on_weapon_changed() -> void:
	scoped = false
	scope_time = 0.0
	if viewmodel != null:
		viewmodel.set_weapon(current_weapon)
		viewmodel.start_switch()


func _on_reload_started() -> void:
	if viewmodel != null:
		viewmodel.start_reload(reload_total)


func _on_reload_finished() -> void:
	if viewmodel != null:
		viewmodel.stop_reload()


func _on_fired(weapon_id: int) -> void:
	var def := Weapons.get_def(weapon_id)
	if viewmodel != null:
		viewmodel.kick(float(def.recoil))
	if weapon_id == Weapons.GRENADE or weapon_id == Weapons.KNIFE:
		return
	var r := float(def.recoil)
	aim_pitch = clampf(aim_pitch + deg_to_rad(r), -1.45, 1.45)
	aim_yaw = wrapf(aim_yaw + deg_to_rad(randf_range(-0.35, 0.35) * r), -PI, PI)


func _on_spawn_visual() -> void:
	scoped = false
	scope_time = 0.0
	_eye_h = EYE_STAND
	_was_on_floor = true
	_last_vy = 0.0
	if cam != null:
		cam.position = Vector3(0, EYE_STAND, 0)
		cam.rotation = Vector3.ZERO
		cam.fov = float(Game.settings.get("fov", 100.0))
		cam.make_current()
	if viewmodel != null:
		viewmodel.visible = true
		viewmodel.stop_reload()
		viewmodel.set_weapon(current_weapon)
		viewmodel.start_switch()


func _on_death_visual() -> void:
	scoped = false
	if viewmodel != null:
		viewmodel.visible = false
	firing_held = false
