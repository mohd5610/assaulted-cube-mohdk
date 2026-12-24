class_name GrenadeProjectile
extends RefCounted
## AC grenadeent (weapon.cpp:1098-1365, physics.cpp bounceent playerent::move).
## Activated at the owner's eye; explodes 2000 ms after activation regardless of
## cooking or flight. While thrown it uses AC bounce physics:
##   speed = curtime * maxspeed / (water ? 2000 : 1000), maxspeed 30
##   air friction 30 (no horizontal damping), floor friction 6, water 20
##   gravity 0.5*9.81/4 per 1000 ms (0.00122625 per ms)
##   rotspeed 6 * distance moved
##   collisions: horizontal bounce factor 0.7, vertical/other bounce factor 0.5

const MAXSPEED := 30.0
const ROTSPEED := 6.0
const RADIUS := 0.2
const TIMETOLIVE_MS := 2000.0
## Blast damage radius in cubes (AC EXPDAMRAD was 10; Phase 14 request: more range).
const EXPLOSION_RADIUS := 16.0
const GRAVITY_PER_MS := 0.5 * 9.81 / 4.0 / 1000.0
const MD2_PATH := "res://assets/models/weapons/grenade/static/tris.md2"
const CFG_PATH := "res://assets/models/weapons/grenade/static/md2.cfg"
const SKIN_PATH := "res://assets/models/weapons/grenade/static/skin.jpg"

var game
var map: ACMap
var owner_actor = null
var owner_name := ""
var is_bot_owner := false
var activated_ms := 0.0
var state := 0  # 0 = activated/in hand, 1 = thrown, 2 = exploded
var pos := Vector3.ZERO  # AC axes
var vel := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var onfloor := false
var inwater := false
var distsincebounce := 0.0
var exploded := false

var _visual: Node3D
var _mat: ShaderMaterial
var _md2: Dictionary = {}


func setup(p_game, p_map: ACMap, p_owner, p_owner_name: String, p_bot_owner: bool, start_pos: Vector3, p_activated_ms: float) -> void:
	game = p_game
	map = p_map
	owner_actor = p_owner
	owner_name = p_owner_name
	is_bot_owner = p_bot_owner
	pos = start_pos
	activated_ms = p_activated_ms
	state = 0


func _ensure_visual() -> void:
	if _visual != null:
		return
	_visual = Node3D.new()
	_visual.name = "GrenadeProjectile"
	_md2 = MD2Loader.get_model(MD2_PATH, CFG_PATH)
	if not bool(_md2.get("ok", false)):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.18
		sm.height = 0.36
		mi.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.3, 0.3, 0.25)
		mi.material_override = mat
		_visual.add_child(mi)
	else:
		var inst: MeshInstance3D = MD2Loader.make_instance(_md2)
		_mat = MD2Loader.make_material(_md2, SKIN_PATH, Color(1, 1, 1))
		inst.material_override = _mat
		_visual.add_child(inst)
	if game != null and game.world_root != null:
		game.world_root.add_child(_visual)


## AC grenadeent::moveoutsidebbox(): 10 x 10 ms moveplayer steps from the owner eye,
## then DNF-snap the resulting position. The projectile velocity stays the original
## rounded throw velocity (C++ passes vel by value to _throw()).
func prepare_throw(throw_vel: Vector3, owner_eye: Vector3) -> void:
	pos = owner_eye
	vel = throw_vel
	onfloor = false
	inwater = false
	distsincebounce = 0.0
	yaw = 0.0
	pitch = 0.0
	for _i in 10:
		_physics_step(10.0)
	pos = Vector3(float(int(pos.x * 100.0)) / 100.0, float(int(pos.y * 100.0)) / 100.0, float(int(pos.z * 100.0)) / 100.0)
	vel = throw_vel
	onfloor = false
	state = 1
	_ensure_visual()
	if _visual != null:
		_visual.visible = true
		_sync_visual()


func throw_to_game() -> void:
	state = 1
	_ensure_visual()
	if _visual != null:
		_visual.visible = true
		_sync_visual()


func tick(now_ms: float, tick_ms: float) -> void:
	if state != 1:
		return
	_physics_step(tick_ms)
	_sync_visual()


func _cell_free(x: float, y: float, z: float) -> bool:
	var cx: int = int(floor(x))
	var cy: int = int(floor(y))
	if map == null or not map.is_open(cx, cy):
		return false
	var fl: float = map.floor_at(cx, cy)
	var ce: float = map.ceil_at(cx, cy)
	return z >= fl + RADIUS - 0.001 and z <= ce - RADIUS + 0.001


func _physics_step(curtime: float) -> bool:
	if map == null:
		return false
	inwater = float(map.waterlevel) > pos.z
	var speed: float = curtime * MAXSPEED / (2000.0 if inwater else 1000.0)
	var friction: float = 20.0 if inwater else (6.0 if onfloor else 30.0)
	var fpsfric: float = maxf(friction * 20.0 / maxf(curtime, 1.0), 1.0)
	if onfloor:
		vel *= (fpsfric - 1.0) / fpsfric
	else:
		vel.z -= GRAVITY_PER_MS * curtime
	var d: Vector3 = vel * speed
	if inwater:
		d /= 6.0
	var rot: float = ROTSPEED * d.length()
	pitch += rot
	yaw += rot
	var start: Vector3 = pos
	var collided := false
	# Horizontal X.
	if absf(d.x) > 0.0:
		if _cell_free(pos.x + d.x, pos.y, pos.z):
			pos.x += d.x
		else:
			vel.x = -vel.x
			vel *= 0.7
			collided = true
	# Horizontal Y.
	if absf(d.y) > 0.0:
		if _cell_free(pos.x, pos.y + d.y, pos.z):
			pos.y += d.y
		else:
			vel.y = -vel.y
			vel *= 0.7
			collided = true
	# Vertical Z.
	if absf(d.z) > 0.0:
		var tz: float = pos.z + d.z
		if _cell_free(pos.x, pos.y, tz):
			pos.z = tz
			var cx: int = int(floor(pos.x))
			var cy: int = int(floor(pos.y))
			if map.is_open(cx, cy):
				var fl: float = map.floor_at(cx, cy)
				onfloor = pos.z <= fl + RADIUS + 0.02 and vel.z <= 0.0
		else:
			var cx2: int = int(floor(pos.x))
			var cy2: int = int(floor(pos.y))
			var fl2: float = map.floor_at(cx2, cy2) if map.in_bounds(cx2, cy2) else -1000.0
			var ce2: float = map.ceil_at(cx2, cy2) if map.in_bounds(cx2, cy2) else 1000.0
			if tz <= fl2 + RADIUS:
				pos.z = fl2 + RADIUS
				if vel.z < 0.0:
					vel.z = -vel.z * 0.5
				if vel.z <= 0.5:
					onfloor = true
					vel.z = 0.0
				else:
					onfloor = false
			elif tz >= ce2 - RADIUS:
				pos.z = ce2 - RADIUS
				if vel.z > 0.0:
					vel.z = -vel.z * 0.5
				onfloor = false
			else:
				if vel.z < 0.0:
					vel.z = -vel.z * 0.5
				else:
					vel.z = 0.0
				onfloor = false
			vel *= 0.5
			collided = true
	# Water exit maxspeed/=8 (AC moveplayer). Not needed for dry maps; keep water flag.
	if not inwater and float(map.waterlevel) > pos.z:
		pass
	var moved: float = (pos - start).length()
	distsincebounce += moved
	if collided:
		if distsincebounce >= 1.5:
			Sfx.play(game.world_root if game != null else null, "res://assets/audio/weapon/grenade_bounce%d.ogg" % (1 if (randi() & 1) == 0 else 2), -8.0, randf_range(0.96, 1.04))
		distsincebounce = 0.0
	return collided


func _sync_visual() -> void:
	if _visual == null or game == null:
		return
	_visual.position = Vector3(-pos.x, pos.z, -pos.y)
	# renderbounceents(): yaw = bounceent yaw + 90, pitch = bounceent pitch, rad 1.1.
	_visual.basis = Basis(Vector3.UP, deg_to_rad(90.0 - yaw)) * Basis(Vector3.BACK, deg_to_rad(-pitch))
	_visual.scale = Vector3.ONE * 1.1
	if _mat != null and map != null:
		var raw: Color = map.light_at_pos(_visual.position)
		# AC models are drawn with tmu0 = "T * P x 2": pass 2*light; output clamps in the shader target.
		_mat.set_shader_parameter("light_color", Color(raw.r * 2.0, raw.g * 2.0, raw.b * 2.0))


func destroy_visual() -> void:
	if _visual != null and is_instance_valid(_visual):
		_visual.queue_free()
	_visual = null
