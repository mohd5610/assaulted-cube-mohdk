class_name WorldBuilder
extends RefCounted
## Builds render meshes from an ACMap (visual only).
## Gameplay collision is ACMotion's cube-grid collide()/raycube(); no trimesh collision is used.
## Lighting is AssaultCube's per-cube baked light (see tools/bake_light.py, ported from worldlight.cpp):
## unshaded texture * per-vertex colour, no dynamic lights, no shadows.

const TEX_SCALE := 32.0
## Horizontal reach (AC units) of the warm light from a map light bulb on a character.
## Visual only: bulbs never change the simulation.
const BULB_LIGHT_RADIUS := 6.0

var _map: ACMap
var _batches := {}
var _tri_count := 0
var _scales := {}
var _light_r := PackedByteArray()
var _light_g := PackedByteArray()
var _light_b := PackedByteArray()
var _light_ok := false
var _amb := Color(0.06, 0.06, 0.06)


func build(map: ACMap) -> Dictionary:
	_map = map
	_batches = {}
	_tri_count = 0
	_scales = {}
	_light_ok = map.light_ok
	_light_r = map.light_r
	_light_g = map.light_g
	_light_b = map.light_b
	_amb = map.cell_light(-1, -1)
	var root := Node3D.new()
	root.name = "MapGeometry"
	var s := map.ssize
	var types := map.types
	var floors := map.floors
	var ceils := map.ceils
	var wtex := map.wtex
	var ftex := map.ftex
	var ctex := map.ctex
	var utex := map.utex
	var vdelta := map.vdelta

	for y in s:
		for x in s:
			var i := y * s + x
			var t := types[i]
			if t == ACMap.TYPE_SOLID or t == ACMap.TYPE_SEMISOLID:
				continue
			var fl := floors[i]
			var ce := ceils[i]
			var lc := _cell_color(x, y)
			if t == ACMap.TYPE_FHF:
				var hcur := float(fl) - float(vdelta[i]) * 0.25
				var h00 := _fh(x, y, hcur)
				var h10 := _fh(x + 1, y, hcur)
				var h11 := _fh(x + 1, y + 1, hcur)
				var h01 := _fh(x, y + 1, hcur)
				_add_quad_heights(ftex[i], x, y, h00, h10, h11, h01, true, lc)
				_add_flat_quad(ctex[i], x, y, ce, false, lc)
			elif t == ACMap.TYPE_CHF:
				_add_flat_quad(ftex[i], x, y, fl, true, lc)
				var gcur := float(ce) + float(vdelta[i]) * 0.25
				var g00 := _gh(x, y, gcur)
				var g10 := _gh(x + 1, y, gcur)
				var g11 := _gh(x + 1, y + 1, gcur)
				var g01 := _gh(x, y + 1, gcur)
				_add_quad_heights(ctex[i], x, y, g00, g10, g11, g01, false, lc)
			else:
				_add_flat_quad(ftex[i], x, y, fl, true, lc)
				_add_flat_quad(ctex[i], x, y, ce, false, lc)

			# Walls against the four neighbours.
			for d in 4:
				var nx := x
				var ny := y
				var p0x := x
				var p0y := y
				var p1x := x
				var p1y := y
				var nrm := Vector3.ZERO
				if d == 0:
					nx = x - 1
					p0x = x; p0y = y; p1x = x; p1y = y + 1
					nrm = Vector3(-1, 0, 0)  # inward toward cell (Godot -X)
				elif d == 1:
					nx = x + 1
					p0x = x + 1; p0y = y; p1x = x + 1; p1y = y + 1
					nrm = Vector3(1, 0, 0)  # inward toward cell (Godot +X)
				elif d == 2:
					ny = y - 1
					p0x = x; p0y = y; p1x = x + 1; p1y = y
					nrm = Vector3(0, 0, -1)  # inward toward cell (Godot -Z)
				else:
					ny = y + 1
					p0x = x; p0y = y + 1; p1x = x + 1; p1y = y + 1
					nrm = Vector3(0, 0, 1)  # inward toward cell (Godot +Z)
				if not _map.in_bounds(nx, ny):
					_add_wall(2, p0x, p0y, p1x, p1y, float(fl), float(fl), float(ce), float(ce), nrm, lc)
					continue
				var j := ny * s + nx
				var nt := types[j]
				if nt == ACMap.TYPE_SOLID or nt == ACMap.TYPE_SEMISOLID:
					_add_wall(wtex[j], p0x, p0y, p1x, p1y, float(fl), float(fl), float(ce), float(ce), nrm, lc)
				else:
					var nf := floors[j]
					var nc := ceils[j]
					if fl < nf:
						_add_wall(wtex[j], p0x, p0y, p1x, p1y, float(fl), float(fl), float(nf), float(nf), nrm, lc)
					if ce > nc:
						_add_wall(utex[j], p0x, p0y, p1x, p1y, float(nc), float(nc), float(ce), float(ce), nrm, lc)

	# Create ArrayMesh batches per texture slot.
	for slot in _batches.keys():
		var b: Dictionary = _batches[slot]
		if b["v"].is_empty():
			continue
		var mat := StandardMaterial3D.new()
		var tex: Texture2D = _map.get_texture(slot)
		if tex != null:
			mat.albedo_texture = tex
		else:
			mat.albedo_color = Color(0.75, 0.2, 0.75)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		# AC multiplies the texture byte by the baked light byte in gamma space
		# (rendercubes.cpp glColor3ub(light) * texture). Marking the vertex colour sRGB
		# makes Godot convert it to linear before multiplying, which reproduces that
		# byte-exact gamma-space product on the sRGB output.
		mat.vertex_color_is_srgb = true
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(b["v"])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(b["n"])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(b["uv"])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray(b["c"])
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		am.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.name = "Tex_%d" % slot
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

	return {"root": root, "body": null, "triangles": _tri_count, "textures": _batches.size()}


func _cell_color(x: int, y: int) -> Color:
	if not _map.in_bounds(x, y):
		return Color(minf(1.0, _amb.r * 2.0), minf(1.0, _amb.g * 2.0), minf(1.0, _amb.b * 2.0))
	if _light_ok:
		var i := y * _map.ssize + x
		# AC world strips use setuptmu(0, "T * P x 2") (rendergl.cpp): colour = min(1, 2 * texture * light).
		return Color(minf(1.0, _light_r[i] / 127.5), minf(1.0, _light_g[i] / 127.5), minf(1.0, _light_b[i] / 127.5))
	return Color(minf(1.0, _amb.r * 2.0), minf(1.0, _amb.g * 2.0), minf(1.0, _amb.b * 2.0))


func _fh(cx: int, cy: int, fallback: float) -> float:
	if not _map.in_bounds(cx, cy):
		return fallback
	var j := cy * _map.ssize + cx
	var t := _map.types[j]
	if t == ACMap.TYPE_SOLID or t == ACMap.TYPE_SEMISOLID:
		return fallback
	return float(_map.floors[j]) - float(_map.vdelta[j]) * 0.25


func _gh(cx: int, cy: int, fallback: float) -> float:
	if not _map.in_bounds(cx, cy):
		return fallback
	var j := cy * _map.ssize + cx
	var t := _map.types[j]
	if t == ACMap.TYPE_SOLID or t == ACMap.TYPE_SEMISOLID:
		return fallback
	return float(_map.ceils[j]) + float(_map.vdelta[j]) * 0.25


func _scale_for(slot: int) -> Vector2:
	if _scales.has(slot):
		return _scales[slot]
	var sc := Vector2(0.5, 0.5)
	var tex: Texture2D = _map.get_texture(slot) if slot > 0 else null
	if tex != null:
		sc = Vector2(TEX_SCALE / float(tex.get_width()), TEX_SCALE / float(tex.get_height()))
	_scales[slot] = sc
	return sc


func _batch(slot: int) -> Dictionary:
	if not _batches.has(slot):
		_batches[slot] = {"v": [], "n": [], "uv": [], "c": []}
	return _batches[slot]


func _emit_poly(slot: int, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3,
		uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2, c0: Color, c1: Color, c2: Color, c3: Color) -> void:
	_tri_count += 2
	if slot <= 0 or slot >= _map.texture_paths.size():
		return
	# n points toward the open cell that must see this face. Godot's front face is
	# clockwise, so each triangle's (b-a)x(c-a) must point away from n. Check each
	# triangle separately: sloped FHF/CHF quads are not planar, so the second triangle
	# can fold to the opposite side of the quad normal if only the first is checked.
	var ps := [p0, p1, p2, p3]
	var uvs_in := [uv0, uv1, uv2, uv3]
	var cols_in := [c0, c1, c2, c3]
	var b := _batch(slot)
	var vs: Array = b["v"]
	var ns: Array = b["n"]
	var uvs: Array = b["uv"]
	var cs: Array = b["c"]
	# AC rendercubes.cpp render_flat(): each corner uses its own cell light l1..l4,
	# interpolated across the quad by OpenGL (smooth room lighting, no per-cell seams).
	for tri in [[0, 1, 2], [0, 2, 3]]:
		var ia: int = int(tri[0])
		var ib: int = int(tri[1])
		var ic: int = int(tri[2])
		if ((ps[ib] as Vector3) - (ps[ia] as Vector3)).cross((ps[ic] as Vector3) - (ps[ia] as Vector3)).dot(n) > 0.0:
			var t := ib
			ib = ic
			ic = t
		for idx in [ia, ib, ic]:
			vs.append(ps[idx])
			ns.append(n)
			uvs.append(uvs_in[idx])
			cs.append(cols_in[idx])


func _add_flat_quad(slot: int, x: int, y: int, z: float, up: bool, col: Color) -> void:
	# AC -> Godot T(x,y,z)=(-x,z,-y): AC (x,y) -> Godot (-x,-y).
	var p0 := Vector3(-x, z, -y)
	var p1 := Vector3(-(x + 1), z, -y)
	var p2 := Vector3(-(x + 1), z, -(y + 1))
	var p3 := Vector3(-x, z, -(y + 1))
	var n := Vector3(0, 1, 0) if up else Vector3(0, -1, 0)
	var sc := _scale_for(slot)
	var uv0 := Vector2(x * sc.x, y * sc.y)
	var uv1 := Vector2((x + 1) * sc.x, y * sc.y)
	var uv2 := Vector2((x + 1) * sc.x, (y + 1) * sc.y)
	var uv3 := Vector2(x * sc.x, (y + 1) * sc.y)
	var c0 := _cell_color(x, y)
	var c1 := _cell_color(x + 1, y)
	var c2 := _cell_color(x + 1, y + 1)
	var c3 := _cell_color(x, y + 1)
	_emit_poly(slot, p0, p1, p2, p3, n, uv0, uv1, uv2, uv3, c0, c1, c2, c3)


func _add_quad_heights(slot: int, x: int, y: int, h00: float, h10: float, h11: float, h01: float, floor_face: bool, col: Color) -> void:
	var p0 := Vector3(-x, h00, -y)
	var p1 := Vector3(-(x + 1), h10, -y)
	var p2 := Vector3(-(x + 1), h11, -(y + 1))
	var p3 := Vector3(-x, h01, -(y + 1))
	var n := (p1 - p0).cross(p3 - p0).normalized()
	if floor_face:
		if n.y < 0.0:
			n = -n
	else:
		if n.y > 0.0:
			n = -n
	if n.length_squared() < 0.5:
		n = Vector3(0, 1 if floor_face else -1, 0)
	var sc := _scale_for(slot)
	var uv0 := Vector2(x * sc.x, y * sc.y)
	var uv1 := Vector2((x + 1) * sc.x, y * sc.y)
	var uv2 := Vector2((x + 1) * sc.x, (y + 1) * sc.y)
	var uv3 := Vector2(x * sc.x, (y + 1) * sc.y)
	var c0 := _cell_color(x, y)
	var c1 := _cell_color(x + 1, y)
	var c2 := _cell_color(x + 1, y + 1)
	var c3 := _cell_color(x, y + 1)
	_emit_poly(slot, p0, p1, p2, p3, n, uv0, uv1, uv2, uv3, c0, c1, c2, c3)


func _add_wall(slot: int, x0: int, y0: int, x1: int, y1: int,
		zlo0: float, zlo1: float, zhi0: float, zhi1: float, n: Vector3, col: Color) -> void:
	var p0 := Vector3(-x0, zlo0, -y0)
	var p1 := Vector3(-x1, zlo1, -y1)
	var p2 := Vector3(-x1, zhi1, -y1)
	var p3 := Vector3(-x0, zhi0, -y0)
	var sc := _scale_for(slot)
	var u0: float
	var u1: float
	# AC texturescale = 32; UV = coord * (32 / texture_size). _scale_for() already contains
	# 32/texw, so applying TEX_SCALE again here doubled every wall texture.
	if x0 == x1:
		u0 = float(y0) * sc.x
		u1 = float(y1) * sc.x
	else:
		u0 = float(x0) * sc.x
		u1 = float(x1) * sc.x
	var v0lo := -zlo0 * sc.y
	var v1lo := -zlo1 * sc.y
	var v0hi := -zhi0 * sc.y
	var v1hi := -zhi1 * sc.y
	_emit_poly(slot, p0, p1, p2, p3, n, Vector2(u0, v0lo), Vector2(u1, v1lo), Vector2(u1, v1hi), Vector2(u0, v0hi), col, col, col, col)


# ---- Mapmodels ------------------------------------------------------------

func build_mapmodels(map: ACMap) -> Node3D:
	var root := Node3D.new()
	root.name = "MapModels"
	for mm in map.resolved_mapmodels:
		var mm_name: String = str(mm["name"])
		var dir := "res://assets/models/mapmodels/" + mm_name
		var md3_path := dir + "/tris.md3"
		var cfg := _read_model_cfg(dir + "/md3.cfg")
		var md3_file := str(cfg.get("md3load", "tris.md3"))
		if FileAccess.file_exists(dir + "/" + md3_file):
			md3_path = dir + "/" + md3_file
		if not FileAccess.file_exists(md3_path):
			continue
		var pos: Vector3 = mm["pos"]
		# entities.cpp rendermapmodels()/rendermodel.cpp: model light is the baked light of the
		# mapmodel's own map cell (glColor3ub(s->r, s->g, s->b)), not white.
		var mlight: Color = map.cell_light(int(mm["x"]), int(mm["y"]))
		var md := MD3Loader.load_model(md3_path, dir, "skin.jpg", mlight)
		if not bool(md["ok"]):
			continue
		var node: Node3D = md["node"]
		var holder := Node3D.new()
		holder.name = "MM_" + mm_name.replace("/", "_")
		holder.add_child(node)
		# AC load(): MD3 vertices are stored /64 and scaled by mdlscale/16 in the model,
		# then by the mapmodel slot scale.
		var mdl_scale: float = float(cfg.get("mdlscale", 100.0)) / 1600.0 * float(mm["scale"])
		var trans: Vector3 = cfg.get("mdltrans", Vector3.ZERO)
		node.scale = Vector3(mdl_scale, mdl_scale, mdl_scale)
		# mdltrans is in AC axes (x, y, z) -> Godot (-x, z, -y); scaled like the model.
		node.position = Vector3(-trans.x, trans.z, -trans.y) * mdl_scale
		holder.position = pos
		# rendermodel(): quat(-yaw-180, pitch).roll(roll) -> AC Rz(yaw+180) Ry(-pitch) Rx(-roll);
		# conjugated by T: Ry(180 - yaw) Rz(-pitch) Rx(-roll).
		var mm_yaw: float = float(mm["yaw"])
		var mm_pitch: float = float(mm["pitch"])
		var mm_roll: float = float(mm["roll"])
		holder.basis = Basis(Vector3.UP, deg_to_rad(180.0 - mm_yaw)) * Basis(Vector3.BACK, deg_to_rad(-mm_pitch)) * Basis(Vector3.RIGHT, deg_to_rad(-mm_roll))
		root.add_child(holder)
		# Mapmodel gameplay collision is handled by ACMotion._mm_collide() (AC mmcollide),
		# so no Godot StaticBody is created here.
	return root


## Map light bulbs (not AC; AC has no visible lamps, only baked light): a small warm
## unshaded bulb with a socket, an additive halo that faces the camera, and a soft additive
## light pool on the floor under it. They add only a little light and never change the
## simulation. Candidate spots: a 3x3 grid of open, roomy cells (32/64/96 on a 128 map).
func build_lights(map: ACMap) -> Node3D:
	var root := Node3D.new()
	root.name = "MapLights"
	var bulbs: Array = []
	var cells: Array = _bulb_cells(map)
	if cells.is_empty():
		root.set_meta("bulbs", bulbs)
		return root
	var grad := _glow_texture()
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(1.0, 0.95, 0.78)
	var sock_mat := StandardMaterial3D.new()
	sock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sock_mat.albedo_color = Color(0.15, 0.15, 0.16)
	var halo_mat: StandardMaterial3D = _glow_mat(grad, Color(1.0, 0.86, 0.62, 0.5))
	halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	halo_mat.billboard_keep_scale = true
	var pool_mat: StandardMaterial3D = _glow_mat(grad, Color(1.0, 0.84, 0.6, 0.2))
	pool_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.2
	bulb_mesh.height = 0.4
	bulb_mesh.radial_segments = 12
	bulb_mesh.rings = 6
	var sock_mesh := CylinderMesh.new()
	sock_mesh.top_radius = 0.09
	sock_mesh.bottom_radius = 0.16
	sock_mesh.height = 0.45
	sock_mesh.radial_segments = 8
	sock_mesh.rings = 1
	for cell in cells:
		var vc: Vector2i = cell as Vector2i
		var ceil_y: float = map.ceil_at(vc.x, vc.y)
		var floor_y: float = map.floor_at(vc.x, vc.y)
		var holder := Node3D.new()
		holder.name = "Bulb_%d_%d" % [vc.x, vc.y]
		holder.position = Vector3(-(float(vc.x) + 0.5), ceil_y - 0.55, -(float(vc.y) + 0.5))
		root.add_child(holder)
		bulbs.append(holder.position)
		var bulb := MeshInstance3D.new()
		bulb.name = "Bulb"
		bulb.mesh = bulb_mesh
		bulb.material_override = bulb_mat
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(bulb)
		var sock := MeshInstance3D.new()
		sock.name = "Socket"
		sock.mesh = sock_mesh
		sock.material_override = sock_mat
		sock.position = Vector3(0.0, 0.34, 0.0)
		sock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(sock)
		var halo := MeshInstance3D.new()
		halo.name = "Halo"
		var hq := QuadMesh.new()
		hq.size = Vector2(1.7, 1.7)
		halo.mesh = hq
		halo.material_override = halo_mat
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(halo)
		var pool := MeshInstance3D.new()
		pool.name = "Pool"
		var pool_size: float = clampf((ceil_y - floor_y) * 0.55, 4.0, 9.0)
		var pq := QuadMesh.new()
		pq.size = Vector2(pool_size, pool_size)
		pool.mesh = pq
		pool.material_override = pool_mat
		pool.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		pool.position = Vector3(0.0, floor_y + 0.06 - holder.position.y, 0.0)
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(pool)
	root.set_meta("bulbs", bulbs)
	return root


## Warm light from the map bulbs at a world position, 0..1 (1 = right below a bulb).
## Bulbs hang from the ceiling, so only the horizontal distance counts. Visual only.
static func bulb_warmth(pos: Vector3, bulbs: Array) -> float:
	var best := 0.0
	for b in bulbs:
		var bp: Vector3 = b as Vector3
		# The bulb must hang above the character, not in a room on another floor.
		if bp.y <= pos.y or bp.y - pos.y > 24.0:
			continue
		var d: float = Vector2(pos.x - bp.x, pos.z - bp.z).length()
		if d >= BULB_LIGHT_RADIUS:
			continue
		var w: float = 1.0 - d / BULB_LIGHT_RADIUS
		best = maxf(best, w * w * (3.0 - 2.0 * w))
	return best


func _bulb_cells(map: ACMap) -> Array:
	var out: Array = []
	for gy in 3:
		for gx in 3:
			var cx: int = int(round(float(map.ssize) * float(gx + 1) / 4.0))
			var cy: int = int(round(float(map.ssize) * float(gy + 1) / 4.0))
			if not map.is_walkable(cx, cy, 6):
				continue
			if map.ceil_at(cx, cy) - map.floor_at(cx, cy) < 6.0:
				continue
			out.append(Vector2i(cx, cy))
	return out


func _glow_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	g.add_point(0.4, Color(1.0, 1.0, 1.0, 0.5))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 64
	t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


func _glow_mat(grad: Texture2D, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = grad
	m.albedo_color = col
	m.disable_receive_shadows = true
	m.disable_ambient_light = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


func _read_model_cfg(path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	var txt := FileAccess.get_file_as_string(path)
	for raw_line in txt.split("\n"):
		var line := raw_line.strip_edges()
		if line == "" or line.begins_with("//"):
			continue
		var parts := line.split(" ", false)
		if parts.is_empty():
			continue
		if parts[0] == "mdlscale" and parts.size() >= 2:
			out["mdlscale"] = float(parts[1])
		elif parts[0] == "mdltrans" and parts.size() >= 4:
			out["mdltrans"] = Vector3(float(parts[1]), float(parts[2]), float(parts[3]))
		elif parts[0] == "md3load" and parts.size() >= 2:
			out["md3load"] = parts[1]
	return out
