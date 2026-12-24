class_name SmokeFX
extends Node3D
## Realistic smoke plume and flying embers after a grenade explosion (visual only).
## The blast throws soft billboard puffs outward; they slow down, rise and cool:
## orange-lit near the flash, then thick dark grey, then thin light grey haze.
## Plain quads simulated in _process(), so it needs no GPU particles, works the same
## in headless tests, and never changes gameplay state.

const PUFFS_PER_BLAST := 34
const EMBERS_PER_BLAST := 22
const LIFETIME_MIN := 4.2
const LIFETIME_MAX := 6.8
const EMBER_LIFE_MIN := 0.45
const EMBER_LIFE_MAX := 1.15
const PUFF_DRAG_TAU := 0.55
const RISE_START := 1.1
const RISE_BOOST := 0.85
const WIND := Vector3(0.30, 0.0, 0.14)
const REF_RADIUS := 16.0
const CLOUD_TEX_SIZE := 112

static var _cloud_tex: ImageTexture
static var _ember_mesh: SphereMesh
static var _ember_mat: StandardMaterial3D

var radius := REF_RADIUS
var puffs: Array = []
var embers: Array = []
var _finished := false


## Adds one smoke plume at `pos` (world space) and returns it. `p_radius` is the blast
## radius in cubes; it scales the puff sizes and how far the smoke bursts outward.
static func spawn(parent: Node, pos: Vector3, p_radius: float = REF_RADIUS) -> SmokeFX:
	if parent == null or not is_instance_valid(parent):
		return null
	var fx := SmokeFX.new()
	fx.name = "ExplosionSmoke"
	fx.radius = maxf(p_radius, 1.0)
	fx.position = pos
	parent.add_child(fx)
	fx.add_to_group("explosion_smoke")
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


## True once every puff and ember has ended; safe to check after stepping in tests.
func _process(delta: float) -> void:
	_step(delta)


## Advances the smoke by `dt` seconds. Called by _process(); tests call it directly.
func _step(dt: float) -> void:
	if _finished:
		return
	var alive_any := false
	for p in puffs:
		if bool(p.get("done", false)):
			continue
		var age: float = float(p["age"]) + dt
		p["age"] = age
		var delay: float = float(p["delay"])
		if age < delay:
			alive_any = true
			continue
		var a: float = age - delay
		var life: float = float(p["life"])
		var node: MeshInstance3D = p["node"]
		if a >= life:
			node.visible = false
			p["done"] = true
			continue
		alive_any = true
		node.visible = true
		var t: float = clampf(a / life, 0.0, 1.0)
		# Outward burst with drag, gentle wind, then buoyant rise that slows as it cools.
		var drag: float = 1.0 - exp(-a / PUFF_DRAG_TAU)
		var dir: Vector3 = p["dir"]
		var pos: Vector3 = (p["origin"] as Vector3) + dir * (float(p["speed"]) * PUFF_DRAG_TAU * drag) + WIND * a
		pos.y += float(p["rise"]) * a + RISE_BOOST * a * a * (1.0 - 0.55 * t)
		node.position = pos
		# Fast early growth, then a slow billow.
		var grow: float = 1.0 - pow(1.0 - t, 3.2)
		var sc: float = lerpf(float(p["size0"]), float(p["size1"]), grow)
		node.scale = Vector3(sc, sc, sc)
		node.rotation.z = float(p["rot"]) + float(p["rot_speed"]) * a
		# Colour: hot orange near the flash, then dark grey, then light grey haze.
		var dark := Color(0.13, 0.12, 0.11)
		var mid := Color(0.36, 0.35, 0.35)
		var light := Color(0.60, 0.61, 0.64)
		var col: Color
		if t < 0.34:
			col = dark.lerp(mid, t / 0.34)
		else:
			col = mid.lerp(light, (t - 0.34) / 0.66)
		var heat: float = exp(-a / 0.17)
		col = col.lerp(Color(1.0, 0.52, 0.20), heat * 0.85)
		var sh: float = float(p["shade"])
		col = Color(col.r * sh, col.g * sh, col.b * sh, 1.0)
		var alpha: float = float(p["peak"]) * smoothstep(0.0, 0.08, a) * pow(1.0 - t, 0.9)
		alpha = clampf(alpha, 0.0, 1.0)
		var mat: StandardMaterial3D = p["mat"]
		mat.albedo_color = Color(col.r, col.g, col.b, alpha)
	for e in embers:
		if bool(e.get("done", false)):
			continue
		var age2: float = float(e["age"]) + dt
		e["age"] = age2
		var life2: float = float(e["life"])
		var node2: MeshInstance3D = e["node"]
		if age2 >= life2:
			node2.visible = false
			e["done"] = true
			continue
		alive_any = true
		var vel: Vector3 = e["vel"]
		vel.y -= 16.0 * dt
		vel *= exp(-dt / 0.9)
		e["vel"] = vel
		node2.visible = true
		node2.position += vel * dt
		var et: float = age2 / life2
		var es: float = float(e["size"]) * (1.0 - et) * 2.0
		node2.scale = Vector3.ONE * maxf(es, 0.01)
	if not alive_any:
		_finished = true
		queue_free()


func _build() -> void:
	var tex: ImageTexture = cloud_texture()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var k: float = radius / REF_RADIUS
	var spread: float = minf(radius * 0.34, 6.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	for i in PUFFS_PER_BLAST:
		var dir2 := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		if dir2.length() > 1.0:
			dir2 = dir2.normalized() * rng.randf_range(0.3, 1.0)
		else:
			dir2 = dir2 * rng.randf_range(0.35, 1.0)
		var dir_g := Vector3(dir2.x, 0.0, dir2.y)
		var start_g := dir_g * rng.randf_range(0.0, 0.85) * spread + Vector3(0.0, rng.randf_range(-0.25, 0.9), 0.0)
		var out_speed: float = lerpf(6.4, 1.1, clampf(start_g.length() / maxf(spread, 0.1), 0.0, 1.0)) * rng.randf_range(0.75, 1.2) * k
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.albedo_texture = tex
		mat.albedo_color = Color(0.3, 0.3, 0.3, 0.0)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.disable_receive_shadows = true
		mat.disable_ambient_light = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mi := MeshInstance3D.new()
		mi.name = "Puff%d" % i
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = start_g
		mi.visible = false
		add_child(mi)
		puffs.append({
			"node": mi, "mat": mat,
			"origin": start_g, "dir": dir_g, "speed": out_speed,
			"life": rng.randf_range(LIFETIME_MIN, LIFETIME_MAX), "delay": rng.randf_range(0.0, 0.16),
			"size0": rng.randf_range(0.5, 1.1) * k, "size1": rng.randf_range(3.2, 6.2) * k,
			"rot": rng.randf_range(-PI, PI), "rot_speed": rng.randf_range(-0.45, 0.45),
			"rise": rng.randf_range(0.85, 1.5), "shade": rng.randf_range(0.82, 1.12),
			"peak": rng.randf_range(0.62, 0.84), "age": 0.0, "done": false,
		})
	if _ember_mesh == null:
		_ember_mesh = SphereMesh.new()
		_ember_mesh.radius = 0.06
		_ember_mesh.height = 0.12
		_ember_mesh.radial_segments = 4
		_ember_mesh.rings = 2
		_ember_mat = StandardMaterial3D.new()
		_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ember_mat.albedo_color = Color(1.0, 0.62, 0.22, 1.0)
		_ember_mat.disable_receive_shadows = true
		_ember_mat.disable_ambient_light = true
	for i in EMBERS_PER_BLAST:
		var az: float = rng.randf_range(0.0, TAU)
		var el: float = rng.randf_range(0.08, 1.15)
		var sp: float = rng.randf_range(5.0, 13.0) * sqrt(k)
		var v := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el)) * sp
		var mi := MeshInstance3D.new()
		mi.name = "Ember%d" % i
		mi.mesh = _ember_mesh
		mi.material_override = _ember_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		embers.append({
			"node": mi, "vel": v, "age": 0.0,
			"life": rng.randf_range(EMBER_LIFE_MIN, EMBER_LIFE_MAX),
			"size": rng.randf_range(0.7, 1.8), "done": false,
		})


## Soft lumpy cloud sprite (white RGB, radial alpha that reaches 0 at the quad border).
## Built once and shared by every puff.
static func cloud_texture() -> ImageTexture:
	if _cloud_tex != null:
		return _cloud_tex
	var n: int = CLOUD_TEX_SIZE
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u: float = (float(x) + 0.5) / float(n)
			var v: float = (float(y) + 0.5) / float(n)
			var dx: float = u - 0.5
			var dy: float = v - 0.5
			var r: float = sqrt(dx * dx + dy * dy) * 2.0
			var warp: float = _fbm(u * 3.4, v * 3.4, 7) * 0.55 + _fbm(u * 7.5, v * 7.5, 19) * 0.45
			# Lumpy radius: noise pushes the silhouette in and out, then a soft edge.
			var body: float = 1.0 - r / (0.52 + 0.52 * warp)
			var a: float = smoothstep(0.0, 0.62, body)
			a *= 0.45 + 0.55 * warp
			var edge: float = maxf(absf(dx), absf(dy))
			a *= 1.0 - smoothstep(0.38, 0.5, edge)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	_cloud_tex = ImageTexture.create_from_image(img)
	return _cloud_tex


static func _hash2(ix: int, iy: int, seed_val: int) -> float:
	var h: int = (ix * 374761393 + iy * 668265263 + seed_val * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0


static func _vnoise(x: float, y: float, seed_val: int) -> float:
	var ix: int = floori(x)
	var iy: int = floori(y)
	var fx: float = x - float(ix)
	var fy: float = y - float(iy)
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uy: float = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _hash2(ix, iy, seed_val)
	var b: float = _hash2(ix + 1, iy, seed_val)
	var c: float = _hash2(ix, iy + 1, seed_val)
	var d: float = _hash2(ix + 1, iy + 1, seed_val)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


static func _fbm(x: float, y: float, seed_val: int) -> float:
	return _vnoise(x, y, seed_val) * 0.6 + _vnoise(x * 2.1 + 3.7, y * 2.1 + 1.3, seed_val + 101) * 0.4
