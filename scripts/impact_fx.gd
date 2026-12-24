class_name ImpactFX
extends RefCounted
## Short-lived bullet impact puffs and tracers.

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


static func explosion(parent: Node, pos: Vector3) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	# AC particle_fireball + 50 sparks + two dynlights (we approximate with an unshaded flash).
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.6
	sm.height = 1.2
	sm.radial_segments = 10
	sm.rings = 6
	flash.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.82, 0.42, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flash)
	flash.global_position = pos
	flash.scale = Vector3.ONE * 0.8
	var tw := flash.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 4.5, 0.28)
	tw.tween_property(mat, "albedo_color", Color(1.0, 0.45, 0.1, 0.0), 0.28)
	tw.chain().tween_callback(flash.queue_free)
	for _i in 10:
		var off := Vector3(randf_range(-1.5, 1.5), randf_range(0.0, 2.0), randf_range(-1.5, 1.5))
		spark(parent, pos + off * 0.4, Color(1.0, 0.75, 0.35, 1.0), randf_range(0.2, 0.45))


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
