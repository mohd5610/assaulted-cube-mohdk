class_name Pickup
extends Area3D
## Map pickup: health, armour, helmet, clips, ammo, grenade, akimbo.

const RESPAWN_TIME := 15.0

var type := "health"
var active := true
var timer := 0.0
var _visual: Node3D
var _t := 0.0


func setup(type_: String, _mode: Dictionary) -> void:
	type = type_
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.05
	cs.shape = sh
	cs.position = Vector3(0, 0.7, 0)
	add_child(cs)
	_build_visual()


func color_of(type_: String) -> Color:
	match type_:
		"health":
			return Color(0.25, 0.95, 0.4)
		"armour":
			return Color(0.3, 0.6, 1.0)
		"helmet":
			return Color(0.7, 0.78, 0.9)
		"clips":
			return Color(1.0, 0.85, 0.25)
		"ammo":
			return Color(1.0, 0.55, 0.2)
		"grenade":
			return Color(0.4, 0.7, 0.3)
		"akimbo":
			return Color(0.78, 0.45, 1.0)
	return Color.WHITE


func sound_of(type_: String) -> String:
	match type_:
		"health":
			return "misc/pickup_health"
		"armour":
			return "misc/pickup_armour"
		"helmet":
			return "misc/pickup_helmet"
		"clips", "ammo":
			return "misc/pickup_ammo_clip"
		"grenade":
			return "misc/tick9"
		"akimbo":
			return "misc/tick11"
	return "misc/tick9"


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Materials.glow(color)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _add_sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = Materials.glow(color)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_visual() -> void:
	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.55
	pm.bottom_radius = 0.62
	pm.height = 0.05
	pm.radial_segments = 20
	pad.mesh = pm
	pad.material_override = Materials.glow(color_of(type).darkened(0.55))
	pad.position = Vector3(0, 0.03, 0)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pad)

	_visual = Node3D.new()
	_visual.position = Vector3(0, 0.9, 0)
	add_child(_visual)
	var c := color_of(type)
	match type:
		"health":
			_add_box(_visual, Vector3(0.5, 0.15, 0.15), Vector3.ZERO, c)
			_add_box(_visual, Vector3(0.15, 0.5, 0.15), Vector3.ZERO, c)
		"armour":
			_add_box(_visual, Vector3(0.44, 0.5, 0.22), Vector3.ZERO, c)
			_add_box(_visual, Vector3(0.5, 0.16, 0.24), Vector3(0, 0.2, 0), c.lightened(0.2))
		"helmet":
			_add_sphere(_visual, 0.24, Vector3.ZERO, c)
			_add_box(_visual, Vector3(0.56, 0.07, 0.3), Vector3(0, -0.1, 0.02), c.darkened(0.2))
		"clips":
			_add_box(_visual, Vector3(0.1, 0.34, 0.13), Vector3(-0.11, 0, 0), c)
			_add_box(_visual, Vector3(0.1, 0.34, 0.13), Vector3(0.11, 0, 0), c)
		"ammo":
			_add_box(_visual, Vector3(0.5, 0.3, 0.32), Vector3.ZERO, c)
			_add_box(_visual, Vector3(0.3, 0.1, 0.2), Vector3(0, 0.2, 0), c.lightened(0.25))
		"grenade":
			_add_sphere(_visual, 0.19, Vector3.ZERO, c)
			_add_box(_visual, Vector3(0.08, 0.12, 0.08), Vector3(0, 0.2, 0), c.darkened(0.3))
		"akimbo":
			_add_box(_visual, Vector3(0.32, 0.15, 0.11), Vector3(-0.15, 0, 0), c)
			_add_box(_visual, Vector3(0.32, 0.15, 0.11), Vector3(0.15, 0, 0), c)
			_add_box(_visual, Vector3(0.1, 0.16, 0.1), Vector3(-0.22, -0.13, 0), c.darkened(0.25))
			_add_box(_visual, Vector3(0.1, 0.16, 0.1), Vector3(0.22, -0.13, 0), c.darkened(0.25))


func _process(delta: float) -> void:
	if not active or _visual == null:
		return
	_t += delta
	_visual.position.y = 0.9 + sin(_t * 2.2) * 0.11
	_visual.rotation.y += delta * 1.3


func _physics_process(delta: float) -> void:
	if not active:
		timer -= delta
		if timer <= 0.0:
			_set_active(true)
		return
	if not monitoring:
		return
	for body in get_overlapping_bodies():
		if body is Combatant and body.alive:
			if body.give_pickup(type):
				_consume(body)
				break


func _consume(who) -> void:
	_set_active(false)
	timer = RESPAWN_TIME
	Sfx.play_at(sound_of(type), global_position + Vector3(0, 0.8, 0), -3.0)
	if Game.effects != null:
		Game.effects.pickup_burst(global_position + Vector3(0, 0.9, 0), color_of(type))
	if Game.main != null and who == Game.player:
		Game.announce.emit("Picked up %s" % type, color_of(type))


func _set_active(on: bool) -> void:
	active = on
	visible = on
	set_deferred("monitoring", on)
	if on:
		timer = 0.0


func reset_pickup() -> void:
	timer = 0.0
	_set_active(true)
