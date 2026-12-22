class_name Effects
extends Node3D
## Tracers, muzzle flashes, impacts, blood, explosions and pickup bursts.

const MAX_FX := 150

var enabled := true


func _ready() -> void:
	enabled = DisplayServer.get_name() != "headless"


func _can_spawn() -> bool:
	return enabled and get_child_count() < MAX_FX


func _mi(mesh: Mesh, color: Color, glow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Materials.glow(color) if glow else Materials.flat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _spawn_fx(pos: Vector3, fx_life: float, scale_from: float = 1.0, scale_to: float = 1.0) -> Fx:
	var f := Fx.new()
	f.life = fx_life
	f.scale_from = scale_from
	f.scale_to = scale_to
	add_child(f)
	f.global_position = pos
	f.scale = Vector3.ONE * scale_from
	return f


func tracer(from: Vector3, to: Vector3, color: Color = Color(1.0, 0.9, 0.55)) -> void:
	if not _can_spawn():
		return
	var dist := from.distance_to(to)
	if dist < 0.6:
		return
	var f := _spawn_fx(from, 0.07, 1.0, 0.6)
	var dir := (to - from).normalized()
	if absf(dir.dot(Vector3.UP)) > 0.98:
		f.look_at(to, Vector3.FORWARD)
	else:
		f.look_at(to, Vector3.UP)
	var mi := _mi(_box(Vector3(0.035, 0.035, dist)), color)
	mi.position = Vector3(0, 0, -dist * 0.5)
	f.add_child(mi)


func _box(size: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = size
	return bm


func _sphere(radius: float) -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	return sm


func impact(pos: Vector3, normal: Vector3, kind: String = "world") -> void:
	if not _can_spawn():
		return
	var col := Color(0.9, 0.88, 0.8) if kind == "world" else Color(0.85, 0.08, 0.06)
	var f := _spawn_fx(pos, 0.22, 0.8, 2.2)
	f.velocity = normal * 0.7
	f.add_child(_mi(_sphere(0.07), col))
	for i in 3:
		var f2 := _spawn_fx(pos, 0.28, 1.0, 0.3)
		f2.velocity = (normal + Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 0.9), randf_range(-0.8, 0.8))).normalized() * randf_range(1.5, 3.5)
		f2.gravity = 9.0
		f2.add_child(_mi(_box(Vector3(0.035, 0.035, 0.035)), col.lightened(0.2)))
	if kind == "world" and randf() < 0.35:
		Sfx.play_at("misc/impact_h" if randf() < 0.5 else "misc/impact_t", pos, -14.0, randf_range(0.9, 1.15))


func muzzle_flash(pos: Vector3, dir: Vector3) -> void:
	if not _can_spawn():
		return
	var f := _spawn_fx(pos, 0.05, 1.0, 0.7)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.42, 0.42)
	var mi := MeshInstance3D.new()
	mi.mesh = qm
	mi.material_override = Materials.get_mat("flash")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(mi)
	f.global_position = pos + dir * 0.1


func pickup_burst(pos: Vector3, color: Color) -> void:
	if not _can_spawn():
		return
	for i in 5:
		var f := _spawn_fx(pos, 0.45, 1.0, 0.2)
		f.velocity = Vector3(randf_range(-1.6, 1.6), randf_range(1.5, 3.2), randf_range(-1.6, 1.6))
		f.gravity = 7.0
		f.add_child(_mi(_box(Vector3(0.06, 0.06, 0.06)), color))


func death_burst(pos: Vector3, color: Color) -> void:
	if not _can_spawn():
		return
	for i in 6:
		var f := _spawn_fx(pos, 0.5, 1.0, 0.2)
		f.velocity = Vector3(randf_range(-2.2, 2.2), randf_range(1.2, 3.4), randf_range(-2.2, 2.2))
		f.gravity = 9.0
		f.add_child(_mi(_box(Vector3(0.07, 0.07, 0.07)), color.darkened(randf() * 0.25)))


func explosion(pos: Vector3) -> void:
	Sfx.play_at("weapon/grenade_exp", pos, 3.0, randf_range(0.95, 1.05))
	if not _can_spawn():
		return
	var f := _spawn_fx(pos, 0.38, 0.4, 3.4)
	f.add_child(_mi(_sphere(0.55), Color(1.0, 0.55, 0.12)))
	var f2 := _spawn_fx(pos, 0.22, 0.3, 2.0)
	f2.add_child(_mi(_sphere(0.45), Color(1.0, 0.95, 0.75)))
	var flash := _spawn_fx(pos + Vector3(0, 0.4, 0), 0.24, 1.0, 1.0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.25)
	light.light_energy = 7.0
	light.omni_range = 14.0
	flash.add_child(light)
	for i in 10:
		var f3 := _spawn_fx(pos + Vector3(0, 0.3, 0), 0.6, 1.0, 0.15)
		f3.velocity = Vector3(randf_range(-6.0, 6.0), randf_range(1.5, 7.0), randf_range(-6.0, 6.0))
		f3.gravity = 14.0
		f3.add_child(_mi(_box(Vector3(0.07, 0.07, 0.07)), Color(1.0, 0.6, 0.2)))
	var ring := _spawn_fx(pos + Vector3(0, 0.08, 0), 0.3, 0.4, 4.0)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.4
	cm.bottom_radius = 0.4
	cm.height = 0.05
	cm.radial_segments = 18
	ring.add_child(_mi(cm, Color(0.9, 0.85, 0.75)))
