class_name GrenadeProjectile
extends RigidBody3D
## Thrown grenade: RigidBody3D physics, bounce, fuse and radial AC damage (200 * (1 - d/10)).

var thrower = null
var time_left := 2.0
var radius := 10.0
var max_damage := 200.0
var exploded := false
var _bounce_cd := 0.0
var _bounces := 0
var _mesh: MeshInstance3D


func setup(thrower_, velocity_: Vector3, fuse: float = 2.0) -> void:
	thrower = thrower_
	time_left = fuse
	collision_layer = 0
	collision_mask = 1
	mass = 0.4
	gravity_scale = 1.0
	linear_damp = 0.05
	angular_damp = 0.6
	contact_monitor = true
	max_contacts_reported = 4
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.42
	pm.friction = 0.7
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.12
	cs.shape = sh
	add_child(cs)
	_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.105
	sm.height = 0.21
	sm.radial_segments = 10
	sm.rings = 5
	_mesh.mesh = sm
	_mesh.material_override = Materials.flat(Color(0.2, 0.3, 0.16), false)
	add_child(_mesh)
	body_entered.connect(_on_body_entered)
	linear_velocity = velocity_
	angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))


func _on_body_entered(_body: Node) -> void:
	var sp := linear_velocity.length()
	if sp > 1.6 and _bounce_cd <= 0.0:
		_bounce_cd = 0.12
		_bounces += 1
		Sfx.play_at("weapon/grenade_bounce1" if _bounces % 2 == 1 else "weapon/grenade_bounce2", global_position, -8.0, randf_range(0.9, 1.1))


func _physics_process(delta: float) -> void:
	if exploded:
		return
	_bounce_cd = maxf(0.0, _bounce_cd - delta)
	time_left -= delta
	if time_left <= 0.0:
		explode()


func explode() -> void:
	if exploded:
		return
	exploded = true
	var pos := global_position
	if Game.effects != null:
		Game.effects.explosion(pos)
	if Game.main != null and Game.main.has_method("report_noise"):
		Game.main.report_noise(self, 2.0)
	for c in Game.combatants.duplicate():
		if not is_instance_valid(c) or not c.alive:
			continue
		var center: Vector3 = c.global_position + Vector3(0, 1.0, 0)
		var d := center.distance_to(pos)
		if d > radius:
			continue
		var is_self: bool = (c == thrower)
		if is_self and d < 2.0:
			c.take_damage(99999, Weapons.GRENADE, thrower, pos, false, true)
			continue
		var dmg := int(ceil(max_damage * (1.0 - d / radius)))
		if dmg > 0:
			c.take_damage(dmg, Weapons.GRENADE, thrower, pos, false, dmg >= 100)
	queue_free()
