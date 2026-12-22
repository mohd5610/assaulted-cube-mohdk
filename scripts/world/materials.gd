class_name Materials
extends RefCounted
## Shared materials: CC textures from AC packages for walls, procedural textures for the rest.

static var _cache: Dictionary = {}


static func _hash(x: int, y: int) -> float:
	var h := (x * 73 + y * 151 + x * y * 7 + 17) % 977
	return float(h) / 977.0


static func _proc(key: String) -> ImageTexture:
	var ck := "proc_" + key
	if _cache.has(ck):
		return _cache[ck]
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var c := Color(0.5, 0.5, 0.5)
			var n := _hash(x, y) - 0.5
			match key:
				"floor":
					var tx := x % 16
					var ty := y % 16
					if tx == 0 or ty == 0:
						c = Color(0.19, 0.19, 0.2)
					else:
						var tile := _hash(x / 16, y / 16) - 0.5
						c = Color(0.4, 0.39, 0.37) + Color(0.05, 0.05, 0.05) * n + Color(0.04, 0.04, 0.04) * tile
				"crate":
					var plank := y % 12
					var seam := (y % 16 == 0) or (x % 16 == 0)
					if seam:
						c = Color(0.22, 0.15, 0.08)
					else:
						var pv := _hash(0, y / 16) - 0.5
						c = Color(0.52, 0.35, 0.19) + Color(0.06, 0.05, 0.03) * pv + Color(0.04, 0.035, 0.025) * n
					if plank == 0:
						c = c.darkened(0.12)
				"container":
					var stripe := (x / 4) % 2
					var base := Color(0.14, 0.4, 0.46) if stripe == 0 else Color(0.2, 0.5, 0.56)
					c = base + Color(0.04, 0.04, 0.04) * n
					if y % 32 < 2:
						c = Color(0.1, 0.16, 0.18)
				"cover":
					if y > 50:
						c = Color(0.3, 0.3, 0.3) + Color(0.04, 0.04, 0.04) * n
					else:
						c = Color(0.52, 0.52, 0.49) + Color(0.07, 0.07, 0.06) * n
						if x % 32 == 0 or y % 32 == 0:
							c = c.darkened(0.15)
				"pad":
					c = Color(0.2, 0.21, 0.24) + Color(0.06, 0.06, 0.06) * n
					if x % 16 == 0 or y % 16 == 0:
						c = Color(0.3, 0.31, 0.35)
				_:
					c = Color(0.5, 0.5, 0.5) + Color(0.08, 0.08, 0.08) * n
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[ck] = tex
	return tex


static func _wall_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is Texture2D:
			return r
	return null


static func _tri_mat(tex: Texture2D, scale_f: float, tint: Color = Color(1, 1, 1), rough: float = 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = tex
	m.roughness = rough
	m.metallic = 0.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale_f, scale_f, scale_f)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func get_mat(mat_name: String) -> StandardMaterial3D:
	if _cache.has(mat_name):
		return _cache[mat_name]
	var m: StandardMaterial3D = null
	match mat_name:
		"wall_stone":
			m = _tri_mat(_wall_tex("res://assets/textures/stonewall_4.jpg"), 0.32, Color(0.9, 0.88, 0.84))
			if m.albedo_texture == null:
				m.albedo_texture = _proc("cover")
				m.uv1_scale = Vector3(0.45, 0.45, 0.45)
		"wall_bricks":
			m = _tri_mat(_wall_tex("res://assets/textures/new_bricks_3.jpg"), 0.3, Color(0.92, 0.88, 0.84))
			if m.albedo_texture == null:
				m.albedo_texture = _proc("cover")
				m.uv1_scale = Vector3(0.45, 0.45, 0.45)
		"floor":
			m = _tri_mat(_proc("floor"), 0.33)
			m.roughness = 0.9
		"crate":
			m = _tri_mat(_proc("crate"), 0.55, Color(1, 1, 1), 0.8)
		"container":
			m = _tri_mat(_proc("container"), 0.4, Color(1, 1, 1), 0.6)
			m.metallic = 0.25
		"cover":
			m = _tri_mat(_proc("cover"), 0.45)
		"pad":
			m = _tri_mat(_proc("pad"), 0.5, Color(1, 1, 1), 0.5)
			m.metallic = 0.3
		"flash":
			var fm := StandardMaterial3D.new()
			fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			fm.billboard_keep_scale = true
			fm.albedo_color = Color(1, 0.9, 0.55)
			var tx = _wall_tex("res://assets/misc/muzzleflash.jpg")
			if tx != null:
				fm.albedo_texture = tx
			fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fm.cull_mode = BaseMaterial3D.CULL_DISABLED
			_cache[mat_name] = fm
			return fm
		_:
			m = _tri_mat(_proc("pad"), 0.5)
	if m == null:
		m = _tri_mat(_proc("pad"), 0.5)
	_cache[mat_name] = m
	return m


static func flat(color: Color, unshaded: bool = true) -> StandardMaterial3D:
	var key := "flat_%s_%s" % [color.to_html(true), str(unshaded)]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.55
	m.metallic = 0.1
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 0.25
	_cache[key] = m
	return m


static func glow(color: Color) -> StandardMaterial3D:
	var key := "glow_%s" % color.to_html(true)
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.4
	_cache[key] = m
	return m


static func additive_2d() -> CanvasItemMaterial:
	if _cache.has("add2d"):
		return _cache["add2d"]
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_cache["add2d"] = m
	return m


static func black_2d() -> CanvasItemMaterial:
	if _cache.has("black2d"):
		return _cache["black2d"]
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_cache["black2d"] = m
	return m
