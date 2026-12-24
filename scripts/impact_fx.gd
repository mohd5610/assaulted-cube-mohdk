class_name ImpactFX
extends RefCounted
## Short-lived bullet impact puffs, tracers and the grenade explosion (flash + shock ring
## + sparks + SmokeFX plume).

static func spark(parent: Node, pos: Vector3, color := Color(1.0, 0.82, 0.4, 1.0), size := 0.22) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_property(mat, "albedo_color", Color(color.r, color.g, color.b, 0.0), 0.2)
	tw.chain().tween_callback(mi.queue_free)


## One additive fireball layer: a sphere that expands and fades out.
static func _flash(parent: Node, pos: Vector3, from_scale: float, to_scale: float, color: Color, fade: Color, dur: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 14
	sm.rings = 8
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.disable_receive_shadows = true
	mat.disable_ambient_light = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * from_scale
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * to_scale, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mat, "albedo_color", fade, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.chain().tween_callback(mi.queue_free)


## Expanding warm shock ring on the floor under the blast (additive, fades out).
static func _shock_ring(parent: Node, pos: Vector3, floor_y: float, radius: float) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.72, Color(1, 1, 1, 0.8))
	g.add_point(0.9, Color(1, 1, 1, 0.3))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 96
	tex.height = 96
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	mat.albedo_color = Color(1.0, 0.55, 0.22, 0.5)
	mat.disable_receive_shadows = true
	mat.disable_ambient_light = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "ShockRing"
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = Vector3(pos.x, floor_y + 0.06, pos.z)
	mi.scale = Vector3.ONE * radius * 0.18
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius * 1.25, 0.36).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color", Color(1.0, 0.3, 0.08, 0.0), 0.44).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.chain().tween_callback(mi.queue_free)


## Grenade blast visuals. `radius` is the blast radius in cubes (it scales the fireball
## and the smoke); `floor_y` is the floor height in Godot units for the ground ring
## (pass NAN when unknown). Smoke leaves the blast right after the flash.
static func explosion(parent: Node, pos: Vector3, radius := 16.0, floor_y := NAN) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	# AC particle_fireball + 50 sparks + two dynlights: three additive layers (white-hot
	# core, orange fireball, dark red glow) that expand and fade.
	var r: float = maxf(radius, 4.0)
	var f: float = clampf(r / 10.0, 0.6, 2.6)
	_flash(parent, pos, 0.24 * f, 1.55 * f, Color(1.0, 0.96, 0.82, 1.0), Color(1.0, 0.86, 0.58, 0.0), 0.20)
	_flash(parent, pos, 0.34 * f, 3.4 * f, Color(1.0, 0.55, 0.16, 0.95), Color(1.0, 0.28, 0.06, 0.0), 0.46)
	_flash(parent, pos, 0.5 * f, 4.6 * f, Color(0.55, 0.12, 0.02, 0.55), Color(0.25, 0.05, 0.01, 0.0), 0.62)
	if not is_nan(floor_y) and floor_y <= pos.y + 1.5 and floor_y >= pos.y - 3.0:
		_shock_ring(parent, pos, floor_y, r)
	for _i in int(14 * f):
		var off := Vector3(randf_range(-1.5, 1.5), randf_range(0.0, 2.0), randf_range(-1.5, 1.5))
		spark(parent, pos + off * (0.4 * f), Color(1.0, 0.75, 0.35, 1.0), randf_range(0.2, 0.45) * f)
	SmokeFX.spawn(parent, pos, r)


static func tracer(parent: Node, from: Vector3, to: Vector3, color := Color(1.0, 0.9, 0.55, 0.65)) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var diff := to - from
	var length := diff.length()
	if length < 0.1:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.025
	cm.height = 1.0
	cm.radial_segments = 4
	cm.rings = 0
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var dir := diff / length
	var mid := from + diff * 0.5
	mi.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)).scaled(Vector3(1, length, 1)), mid)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color", Color(color.r, color.g, color.b, 0.0), 0.07)
	tw.tween_callback(mi.queue_free)
