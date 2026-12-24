class_name BloodFX
extends Node3D
## Light gore (visual only): a small dark red blood splat when a character gets shot.
## A few soft dark-red splat patches burst out at the hit point and fade in about half a
## second, with small droplets that fly, fall and vanish. The blood sprays back toward
## the shooter (out of the wound), so it stays in view instead of hiding in the body.
## Plain quads and spheres
## driven by _step(), so it needs no GPU particles, works in headless tests, and never
## changes gameplay state.

const SPLAT_TEX_SIZE := 72
const GRAVITY := 22.0
const SUPER_DARK := Color(0.22, 0.015, 0.015)
const SPLAT_DARK := Color(0.30, 0.02, 0.02)
const SPLAT_MID := Color(0.45, 0.03, 0.025)
const DROP_COLOR := Color(0.36, 0.02, 0.02)
const DROP_LIFE_MIN := 0.28
const DROP_LIFE_MAX := 0.55

static var _splat_tex: ImageTexture
static var _drop_mesh: SphereMesh
static var _drop_mat: StandardMaterial3D

var amount := 1.0
var dir := Vector3(0.0, 0.0, -1.0)
var puffs: Array = []
var drops: Array = []
var _finished := false


## Adds one blood splat at `pos` (world space), thrown along `p_dir` (world direction of
## the shot). `p_amount` 1.0 is a normal hit; 1.45 a heavy hit (sniper, shotgun); 1.2 a
## head hit; 0.85 a knife slash; 0.0 skips the splat. Returns the effect or null.
static func spawn(parent: Node, pos: Vector3, p_dir: Vector3 = Vector3.ZERO, p_amount: float = 1.0) -> BloodFX:
	if parent == null or not is_instance_valid(parent):
		return null
	if p_amount <= 0.0:
		return null
	var fx := BloodFX.new()
	fx.name = "BloodSplat"
	fx.position = pos
	fx.amount = clampf(p_amount, 0.5, 2.0)
	fx.dir = p_dir.normalized() if p_dir.length_squared() > 0.0001 else Vector3(0.0, 0.25, -1.0).normalized()
	parent.add_child(fx)
	fx.add_to_group("blood_fx")
	fx._build()
	return fx


func is_done() -> bool:
	return _finished


func active_puffs() -> int:
	var n := 0
	for p in puffs:
		if bool(p.get("node", null).visible):
			n += 1
	return n


func active_drops() -> int:
	var n := 0
	for d in drops:
		if bool(d.get("node", null).visible):
			n += 1
	return n


## True once every splat patch and droplet has ended; safe to check after stepping in tests.
func _process(delta: float) -> void:
	_step(delta)


## Advances the splat by `dt` seconds. Called by _process(); tests call it directly.
func _step(dt: float) -> void:
	if _finished:
		return
	var alive_any := false
	for p in puffs:
		if bool(p.get("done", false)):
			continue
		var age: float = float(p["age"]) + dt
		p["age"] = age
		var life: float = float(p["life"])
		var node: MeshInstance3D = p["node"]
		if age >= life:
			node.visible = false
			p["done"] = true
			continue
		alive_any = true
		node.visible = true
		var t: float = clampf(age / life, 0.0, 1.0)
		var grow: float = 1.0 - pow(1.0 - t, 3.0)
		var sc: float = lerpf(float(p["size0"]), float(p["size1"]), grow)
		node.scale = Vector3(sc, sc, sc)
		node.position = (p["origin"] as Vector3) + (p["dir"] as Vector3) * (float(p["speed"]) * age)
		node.rotation.z = float(p["rot"]) + float(p["rot_speed"]) * age
		var dark: Color = p["col0"]
		var mid: Color = p["col1"]
		var col: Color = dark.lerp(mid, t)
		var alpha: float = float(p["peak"]) * smoothstep(0.0, 0.045, age) * pow(1.0 - t, 1.15)
		(p["mat"] as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0))
	for d in drops:
		if bool(d.get("done", false)):
			continue
		var age2: float = float(d["age"]) + dt
		d["age"] = age2
		var life2: float = float(d["life"])
		var node2: MeshInstance3D = d["node"]
		if age2 >= life2:
			node2.visible = false
			d["done"] = true
			continue
		alive_any = true
		var vel: Vector3 = d["vel"]
		vel.y -= GRAVITY * dt
		vel *= exp(-dt / 0.45)
		d["vel"] = vel
		node2.visible = true
		node2.position += vel * dt
		var dt_t: float = age2 / life2
		var ds: float = float(d["size"]) * (1.0 - 0.75 * dt_t)
		node2.scale = Vector3.ONE * maxf(ds, 0.01)
	if not alive_any:
		_finished = true
		queue_free()


func _build() -> void:
	var tex: ImageTexture = splat_texture()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var k: float = clampf((amount - 0.8) / 0.65, 0.0, 1.0)
	var n_puffs: int = int(round(lerpf(2.0, 4.0, k)))
	var n_drops: int = int(round(lerpf(5.0, 10.0, k)))
	var size_k: float = lerpf(0.85, 1.25, k)
	for i in n_puffs:
		var off := -dir * rng.randf_range(0.04, 0.16) + Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(-0.16, 0.16), rng.randf_range(-0.16, 0.16))
		var spread := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * 0.45
		var pdir: Vector3 = (-dir + spread).normalized()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.albedo_texture = tex
		mat.albedo_color = Color(SPLAT_DARK.r, SPLAT_DARK.g, SPLAT_DARK.b, 0.0)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.disable_receive_shadows = true
		mat.disable_ambient_light = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.render_priority = 1
		var mi := MeshInstance3D.new()
		mi.name = "Splat%d" % i
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = off
		mi.visible = false
		add_child(mi)
		puffs.append({
			"node": mi, "mat": mat, "origin": off, "dir": pdir,
			"speed": rng.randf_range(0.5, 1.4),
			"life": rng.randf_range(0.32, 0.50),
			"size0": rng.randf_range(0.26, 0.42) * size_k, "size1": rng.randf_range(0.85, 1.25) * size_k,
			"rot": rng.randf_range(-PI, PI), "rot_speed": rng.randf_range(-2.2, 2.2),
			"peak": rng.randf_range(0.78, 0.92),
			"col0": SPLAT_DARK.lerp(SUPER_DARK, rng.randf_range(0.0, 0.5)),
			"col1": SPLAT_MID.lerp(SPLAT_DARK, rng.randf_range(0.0, 0.6)),
			"age": 0.0, "done": false,
		})
	if _drop_mesh == null:
		_drop_mesh = SphereMesh.new()
		_drop_mesh.radius = 0.5
		_drop_mesh.height = 1.0
		_drop_mesh.radial_segments = 5
		_drop_mesh.rings = 2
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_drop_mat.albedo_color = DROP_COLOR
		_drop_mat.disable_receive_shadows = true
		_drop_mat.disable_ambient_light = true
	for i in n_drops:
		var az: float = rng.randf_range(0.0, TAU)
		var el: float = rng.randf_range(-0.9, 0.9)
		var side := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el))
		var v: Vector3 = -dir * rng.randf_range(2.2, 5.2) + side * rng.randf_range(1.0, 2.6) + Vector3(0.0, rng.randf_range(0.3, 1.6), 0.0)
		var mi2 := MeshInstance3D.new()
		mi2.name = "Drop%d" % i
		mi2.mesh = _drop_mesh
		mi2.material_override = _drop_mat
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi2.visible = false
		add_child(mi2)
		drops.append({
			"node": mi2, "vel": v, "age": 0.0,
			"life": rng.randf_range(DROP_LIFE_MIN, DROP_LIFE_MAX),
			"size": rng.randf_range(0.10, 0.22) * size_k, "done": false,
		})


## Irregular splat mask (white RGB, alpha 0 at the quad border): a round blob with a few
## radial fingers and two small holes. Built once and shared by every splat patch.
static func splat_texture() -> ImageTexture:
	if _splat_tex != null:
		return _splat_tex
	var n: int = SPLAT_TEX_SIZE
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u: float = (float(x) + 0.5) / float(n)
			var v: float = (float(y) + 0.5) / float(n)
			var dx: float = u - 0.5
			var dy: float = v - 0.5
			var ang: float = atan2(dy, dx)
			var r: float = sqrt(dx * dx + dy * dy) * 2.0
			var fingers: float = pow(absf(cos(ang * 2.0 + 0.6)), 10.0) * 0.20 + pow(absf(cos(ang * 3.0 - 1.1)), 14.0) * 0.16
			var wob: float = 0.07 * sin(ang * 5.0 + 0.9) + 0.04 * sin(ang * 9.0 - 0.4)
			var edge: float = 0.44 + fingers + wob
			var body: float = 1.0 - r / maxf(edge, 0.05)
			var a: float = smoothstep(0.0, 0.34, body)
			var h1: float = Vector2(dx - 0.09, dy + 0.07).length() * 2.0
			var h2: float = Vector2(dx + 0.08, dy - 0.08).length() * 2.0
			a *= smoothstep(0.07, 0.16, h1) * smoothstep(0.05, 0.13, h2) * 0.35 + 0.65
			var box: float = maxf(absf(dx), absf(dy))
			a *= 1.0 - smoothstep(0.40, 0.5, box)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	_splat_tex = ImageTexture.create_from_image(img)
	return _splat_tex
