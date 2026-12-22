class_name ViewModel
extends Node3D
## Procedural first-person weapon model with recoil, reload, switch and bob animation.

const BASE_POS := Vector3(0.2, -0.2, -0.4)

var weapon_id := Weapons.ASSAULT
var _model: Node3D = null
var _kick := 0.0
var _reload_t := 0.0
var _reload_total := 0.0
var _switch_t := 0.0
var _switch_total := 0.22
var _bob_t := 0.0
var _sway := Vector2.ZERO
var _last_anim_pos := Vector3.ZERO


func _ready() -> void:
	position = BASE_POS
	rotation = Vector3.ZERO
	set_weapon(weapon_id)


func _mat(color: Color, metallic: float = 0.35) -> StandardMaterial3D:
	var key := "vm_%s_%s" % [color.to_html(true), str(metallic)]
	if Materials._cache.has(key):
		return Materials._cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.5
	m.metallic = metallic
	Materials._cache[key] = m
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, metallic: float = 0.35) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color, metallic)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, metallic: float = 0.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = _mat(color, metallic)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func set_weapon(id: int) -> void:
	weapon_id = id
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	_model = Node3D.new()
	_model.name = "GunModel"
	add_child(_model)
	match id:
		Weapons.KNIFE:
			_build_knife(_model)
		Weapons.PISTOL:
			_build_pistol(_model, Vector3.ZERO)
		Weapons.CARBINE:
			_build_carbine(_model)
		Weapons.SHOTGUN:
			_build_shotgun(_model)
		Weapons.SUBGUN:
			_build_subgun(_model)
		Weapons.SNIPER:
			_build_sniper(_model)
		Weapons.ASSAULT:
			_build_assault(_model)
		Weapons.GRENADE:
			_build_grenade(_model)
		Weapons.AKIMBO:
			_build_pistol(_model, Vector3(-0.11, 0.0, 0.02))
			_build_pistol(_model, Vector3(0.11, -0.01, 0.0))
		_:
			_build_assault(_model)


func _build_knife(m: Node3D) -> void:
	_box(m, Vector3(0.03, 0.085, 0.34), Vector3(0, 0.03, -0.25), Color(0.78, 0.8, 0.84), Vector3(0, 0, 8), 0.8)
	_box(m, Vector3(0.12, 0.03, 0.03), Vector3(0, 0.0, -0.07), Color(0.15, 0.15, 0.17), Vector3.ZERO, 0.6)
	_box(m, Vector3(0.045, 0.055, 0.14), Vector3(0, 0, 0.02), Color(0.22, 0.16, 0.1), Vector3.ZERO, 0.1)


func _build_pistol(m: Node3D, off: Vector3) -> void:
	var p := Node3D.new()
	p.position = off
	m.add_child(p)
	_box(p, Vector3(0.055, 0.07, 0.26), Vector3(0, 0.04, -0.14), Color(0.16, 0.17, 0.19), Vector3.ZERO, 0.7)
	_box(p, Vector3(0.05, 0.15, 0.075), Vector3(0, -0.07, 0.0), Color(0.12, 0.12, 0.13), Vector3(-12, 0, 0), 0.2)
	_box(p, Vector3(0.03, 0.05, 0.05), Vector3(0, -0.01, -0.07), Color(0.16, 0.17, 0.19), Vector3.ZERO, 0.7)
	_cyl(p, 0.012, 0.05, Vector3(0, 0.04, -0.29), Color(0.08, 0.08, 0.09), Vector3(90, 0, 0))


func _build_carbine(m: Node3D) -> void:
	_box(m, Vector3(0.06, 0.09, 0.46), Vector3(0, 0.02, -0.2), Color(0.2, 0.22, 0.25), Vector3.ZERO, 0.5)
	_cyl(m, 0.018, 0.3, Vector3(0, 0.04, -0.56), Color(0.1, 0.1, 0.11), Vector3(90, 0, 0), 0.8)
	_box(m, Vector3(0.05, 0.09, 0.2), Vector3(0, 0.0, 0.12), Color(0.16, 0.17, 0.19), Vector3.ZERO, 0.4)
	_box(m, Vector3(0.04, 0.17, 0.07), Vector3(0, -0.11, -0.14), Color(0.13, 0.13, 0.15), Vector3(8, 0, 0), 0.4)
	_box(m, Vector3(0.04, 0.1, 0.06), Vector3(0, -0.07, 0.02), Color(0.12, 0.12, 0.13), Vector3(-10, 0, 0), 0.2)
	_box(m, Vector3(0.025, 0.035, 0.14), Vector3(0, 0.085, -0.2), Color(0.1, 0.1, 0.11), Vector3.ZERO, 0.7)


func _build_shotgun(m: Node3D) -> void:
	_box(m, Vector3(0.07, 0.09, 0.6), Vector3(0, 0.02, -0.28), Color(0.36, 0.24, 0.13), Vector3.ZERO, 0.1)
	_cyl(m, 0.025, 0.5, Vector3(0, 0.07, -0.6), Color(0.14, 0.14, 0.16), Vector3(90, 0, 0), 0.8)
	_box(m, Vector3(0.075, 0.06, 0.16), Vector3(0, -0.025, -0.42), Color(0.15, 0.15, 0.17), Vector3.ZERO, 0.5)
	_box(m, Vector3(0.06, 0.1, 0.22), Vector3(0, -0.01, 0.16), Color(0.33, 0.22, 0.12), Vector3.ZERO, 0.1)


func _build_subgun(m: Node3D) -> void:
	_box(m, Vector3(0.06, 0.1, 0.36), Vector3(0, 0.02, -0.16), Color(0.17, 0.18, 0.21), Vector3.ZERO, 0.5)
	_box(m, Vector3(0.035, 0.2, 0.06), Vector3(0, -0.12, -0.2), Color(0.12, 0.12, 0.14), Vector3(4, 0, 0), 0.4)
	_cyl(m, 0.015, 0.16, Vector3(0, 0.04, -0.42), Color(0.1, 0.1, 0.11), Vector3(90, 0, 0), 0.8)
	_box(m, Vector3(0.03, 0.05, 0.2), Vector3(0, 0.03, 0.12), Color(0.14, 0.15, 0.17), Vector3.ZERO, 0.5)
	_box(m, Vector3(0.04, 0.1, 0.06), Vector3(0, -0.07, 0.02), Color(0.12, 0.12, 0.13), Vector3(-10, 0, 0), 0.2)


func _build_sniper(m: Node3D) -> void:
	_box(m, Vector3(0.06, 0.09, 0.66), Vector3(0, 0.01, -0.3), Color(0.24, 0.28, 0.2), Vector3.ZERO, 0.3)
	_cyl(m, 0.02, 0.56, Vector3(0, 0.05, -0.82), Color(0.12, 0.12, 0.13), Vector3(90, 0, 0), 0.8)
	_cyl(m, 0.045, 0.3, Vector3(0, 0.17, -0.3), Color(0.1, 0.1, 0.11), Vector3(90, 0, 0), 0.6)
	_cyl(m, 0.038, 0.02, Vector3(0, 0.17, -0.455), Color(0.25, 0.6, 0.9), Vector3(90, 0, 0), 0.9)
	_box(m, Vector3(0.06, 0.12, 0.24), Vector3(0, -0.01, 0.2), Color(0.22, 0.26, 0.18), Vector3.ZERO, 0.2)
	_box(m, Vector3(0.03, 0.05, 0.08), Vector3(0, 0.11, -0.3), Color(0.1, 0.1, 0.11), Vector3.ZERO, 0.6)
	_box(m, Vector3(0.04, 0.1, 0.06), Vector3(0, -0.07, 0.02), Color(0.12, 0.12, 0.13), Vector3(-10, 0, 0), 0.2)


func _build_assault(m: Node3D) -> void:
	_box(m, Vector3(0.06, 0.1, 0.5), Vector3(0, 0.02, -0.22), Color(0.18, 0.19, 0.22), Vector3.ZERO, 0.5)
	_box(m, Vector3(0.055, 0.07, 0.22), Vector3(0, 0.02, -0.52), Color(0.32, 0.27, 0.19), Vector3.ZERO, 0.2)
	_cyl(m, 0.016, 0.22, Vector3(0, 0.04, -0.72), Color(0.1, 0.1, 0.11), Vector3(90, 0, 0), 0.8)
	_box(m, Vector3(0.04, 0.18, 0.075), Vector3(0, -0.11, -0.16), Color(0.13, 0.13, 0.15), Vector3(10, 0, 0), 0.4)
	_box(m, Vector3(0.05, 0.09, 0.22), Vector3(0, 0.01, 0.14), Color(0.16, 0.17, 0.19), Vector3.ZERO, 0.4)
	_box(m, Vector3(0.04, 0.1, 0.06), Vector3(0, -0.07, 0.02), Color(0.12, 0.12, 0.13), Vector3(-10, 0, 0), 0.2)
	_box(m, Vector3(0.02, 0.04, 0.2), Vector3(0, 0.085, -0.22), Color(0.1, 0.1, 0.11), Vector3.ZERO, 0.7)


func _build_grenade(m: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = _mat(Color(0.22, 0.32, 0.18), 0.2)
	mi.position = Vector3(0, -0.02, -0.12)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(mi)
	_cyl(m, 0.024, 0.04, Vector3(0, 0.06, -0.12), Color(0.2, 0.2, 0.22), Vector3.ZERO, 0.7)
	_box(m, Vector3(0.015, 0.07, 0.03), Vector3(0.035, 0.045, -0.12), Color(0.55, 0.55, 0.58), Vector3.ZERO, 0.7)


func kick(amount: float) -> void:
	_kick = maxf(_kick, clampf(0.035 + amount * 0.012, 0.035, 0.12))


func start_reload(duration: float) -> void:
	_reload_total = maxf(duration, 0.05)
	_reload_t = _reload_total


func stop_reload() -> void:
	_reload_t = 0.0
	_reload_total = 0.0


func start_switch() -> void:
	_switch_t = _switch_total


func animate(delta: float, move_frac: float, look_delta: Vector2) -> void:
	_switch_t = maxf(0.0, _switch_t - delta)
	_reload_t = maxf(0.0, _reload_t - delta)
	_kick = lerpf(_kick, 0.0, clampf(1.0 - exp(-16.0 * delta), 0.0, 1.0))
	_sway = _sway.lerp(Vector2(clampf(-look_delta.x * 0.0012, -0.03, 0.03), clampf(look_delta.y * 0.0012, -0.03, 0.03)), clampf(10.0 * delta, 0.0, 1.0))
	var bob := Vector2.ZERO
	if move_frac > 0.05:
		_bob_t += delta * (6.5 + 4.5 * move_frac)
		bob = Vector2(sin(_bob_t) * 0.012, absf(cos(_bob_t)) * 0.011) * move_frac
	var pos := BASE_POS + Vector3(bob.x + _sway.x, -bob.y + _sway.y - _kick * 0.25, _kick)
	var rx := _kick * 2.2 + _sway.y
	var rz := 0.0
	if _reload_total > 0.0 and _reload_t > 0.0:
		var p := 1.0 - _reload_t / _reload_total
		var dip := sin(clampf(p, 0.0, 1.0) * PI)
		pos.y -= 0.2 * dip
		rx -= 0.75 * dip
		rz += 0.35 * dip
	if _switch_t > 0.0:
		var sp := _switch_t / _switch_total
		pos.y -= 0.28 * sp
		rx -= 0.5 * sp
	position = pos
	rotation = Vector3(rx, _sway.x * 2.0, rz)
	if _model != null:
		_model.position = Vector3(0, 0, 0)
