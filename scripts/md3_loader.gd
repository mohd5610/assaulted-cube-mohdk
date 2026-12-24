class_name MD3Loader
extends RefCounted
## Loader for AssaultCube's MD3 format (IDP3 v15; source/src/md3.h).
## md3vertex = 3 x int16 + int16 normal, little endian. AC coords: x = v[1]/64,
## y = v[0]/64, z = v[2]/64 (same axis swap as MD2), converted to Godot (x, z, -y).
## Animated models keep every frame; apply_anim() interpolates two frames (anpos::setframes).
## Materials are unshaded (AssaultCube has no dynamic lights): texture * light colour.
## AC draws world/models while tmu0 is set to "T * P x 2" (rendergl.cpp), so the final
## colour is min(1, 2 * texture * light) in gamma space; the shaders use source_color
## samplers and the light is pre-doubled by _skin_material().

## AC vertmodel.h renders models with the model's cullface flag (model.h default true).
## The skin texture is alpha-tested when it has 32-bit alpha and alphatest > 0
## (mdlalphaTest/mdl.cfg, model.h default 0.9). The port uses one shader for culled and
## one for double-sided models because render_mode is compile-time in Godot shaders.
const MODEL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 light_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_cutoff = 0.9;

// Dark-tone lift (visual only): AC skins are very dark, so plain texture * light is hard
// to see next to the lit room. Lift the dark tones, then apply the light colour.
const float MODEL_GAMMA = 0.60;
const float MODEL_GAIN = 1.35;

void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a <= alpha_cutoff) {
		discard;
	}
	vec3 fill = pow(max(c.rgb, vec3(0.0)), vec3(MODEL_GAMMA)) * MODEL_GAIN;
	ALBEDO = fill * light_color.rgb;
}
"""

const MODEL_SHADER_DOUBLE := """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 light_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_cutoff = 0.9;
const float MODEL_GAMMA = 0.60;
const float MODEL_GAIN = 1.35;

void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a <= alpha_cutoff) {
		discard;
	}
	vec3 fill = pow(max(c.rgb, vec3(0.0)), vec3(MODEL_GAMMA)) * MODEL_GAIN;
	ALBEDO = fill * light_color.rgb;
}
"""

# renderhudmodel() (rendergl.cpp drawhudgun / sethudgunperspective): AssaultCube keeps
# face culling ON and depth testing ON for the hudgun. The hudgun uses a separate projection
# (y-FOV 75, z scaled 0.5) and draws into the existing depth buffer, so the model must be
# depth-tested and back-face culled. The port renders it in a dedicated transparent viewport
# with its own depth buffer, so interior faces can never draw over exterior faces.
# T(x,y,z)=(-x,z,-y) is a reflection: unchanged MD3 triangles appear clockwise to Godot's
# clockwise front-face rule, so cull_back keeps the outer surfaces (AC keeps the same faces
# with glCullFace(GL_FRONT) under its reflected modelview).
const HUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 light_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_cutoff = 0.0;
// Per-instance warm light from a nearby map bulb (set by Player._update_viewmodel_bulb_light).
instance uniform vec4 bulb_color = vec4(0.0, 0.0, 0.0, 1.0);
// Dark-tone lift (visual only): AC weapon and hand skins are very dark.
const float HUD_GAMMA = 0.60;
const float HUD_GAIN = 1.45;

void fragment() {
	vec4 c = texture(tex, UV);
	// Premium first-person shading (visual only): soft top light and a thin rim light from
	// the triangle normal, on top of the AC light colour and the warm bulb light.
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 vdir = normalize(-VERTEX);
	if (dot(n, vdir) < 0.0) {
		n = -n;
	}
	vec3 up_view = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float top = clamp(dot(n, up_view) * 0.5 + 0.5, 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(n, vdir), 0.0, 1.0), 2.5);
	if (c.a <= alpha_cutoff) {
		discard;
	}
	vec3 fill = pow(max(c.rgb, vec3(0.0)), vec3(HUD_GAMMA)) * HUD_GAIN;
	vec3 lit = fill * light_color.rgb + fill * bulb_color.rgb;
	ALBEDO = lit * (0.84 + 0.26 * top) + fill * (rim * 0.18);
}
"""

static var _shader: Shader
static var _shader_double: Shader
static var _shader_hud: Shader
static var _mesh_cache := {}
static var _mat_cache := {}
static var _cfg_cache := {}
static var _anim_cache := {}
static var _emit_cache := {}
static var _model_cfg_cache := {}


## Model render flags from md3.cfg (rendermodel.cpp mdlcullface/mdlalphatest/mdlvertexlight).
static func get_model_cfg(skin_dir: String) -> Dictionary:
	if _model_cfg_cache.has(skin_dir):
		return _model_cfg_cache[skin_dir]
	var out := {"cullface": true, "alphatest": 0.9, "vertexlight": false}
	var cfg_path := skin_dir + "/md3.cfg"
	if FileAccess.file_exists(cfg_path):
		var f := FileAccess.open(cfg_path, FileAccess.READ)
		if f != null:
			while not f.eof_reached():
				var ln := f.get_line().strip_edges()
				if ln == "" or ln.begins_with("//"):
					continue
				var p := ln.split(" ", false)
				if p.size() < 2:
					continue
				match p[0]:
					"mdlcullface":
						out["cullface"] = int(p[1]) != 0
					"mdlalphatest":
						out["alphatest"] = clampf(float(p[1]) / 100.0, 0.0, 1.0)
					"mdlvertexlight":
						out["vertexlight"] = int(p[1]) != 0
	_model_cfg_cache[skin_dir] = out
	return out


static func _get_shader(hud_mode: int) -> Shader:
	if hud_mode == 1:
		if _shader_hud == null:
			_shader_hud = Shader.new()
			_shader_hud.code = HUD_SHADER
		return _shader_hud
	if hud_mode == 2:
		if _shader_double == null:
			_shader_double = Shader.new()
			_shader_double.code = MODEL_SHADER_DOUBLE
		return _shader_double
	if _shader == null:
		_shader = Shader.new()
		_shader.code = MODEL_SHADER
	return _shader


## Parses AC's md3.cfg `md3skin <mesh|*> <path>` lines (paths are relative to the model dir).
static func _cfg_skins(skin_dir: String) -> Dictionary:
	if _cfg_cache.has(skin_dir):
		return _cfg_cache[skin_dir]
	var out := {}
	var cfg_path := skin_dir + "/md3.cfg"
	if FileAccess.file_exists(cfg_path):
		var f := FileAccess.open(cfg_path, FileAccess.READ)
		if f != null:
			while not f.eof_reached():
				var ln := f.get_line().strip_edges()
				if ln.begins_with("md3skin"):
					var p := ln.split(" ", false)
					if p.size() >= 3:
						out[p[1].to_lower()] = (skin_dir + "/" + p[2].simplify_path()).simplify_path()
	_cfg_cache[skin_dir] = out
	return out


## Parses `md3anim "<name>" <startframe> <range> [speed]` lines (md3.h md3anim).
## Result: lowercase name -> {"frame": int, "range": int, "speed": float} (0 = unset).
static func get_anims(skin_dir: String) -> Dictionary:
	if _anim_cache.has(skin_dir):
		return _anim_cache[skin_dir]
	var out := {}
	var cfg_path := skin_dir + "/md3.cfg"
	if FileAccess.file_exists(cfg_path):
		var f := FileAccess.open(cfg_path, FileAccess.READ)
		if f != null:
			while not f.eof_reached():
				var ln := f.get_line().strip_edges()
				if not ln.begins_with("md3anim"):
					continue
				var rest := ln.substr(7).strip_edges()
				var name := ""
				if rest.begins_with("\""):
					var e := rest.find("\"", 1)
					if e < 0:
						continue
					name = rest.substr(1, e - 1)
					rest = rest.substr(e + 1).strip_edges()
				else:
					var sp := rest.split(" ", false)
					if sp.is_empty():
						continue
					name = sp[0]
					rest = rest.substr(name.length()).strip_edges()
				var nums := rest.split(" ", false)
				if nums.size() < 2:
					continue
				out[name.to_lower()] = {
					"frame": int(nums[0]),
					"range": maxi(1, int(nums[1])),
					"speed": float(nums[2]) if nums.size() >= 3 else 0.0,
				}
	_anim_cache[skin_dir] = out
	return out


## Parses `md3emit <tag> <type> <arg1> <arg2>` (md3.h md3emit).
## Result: {"tag": String, "type": String, "arg1": int, "arg2": int} or {}.
static func get_emit(skin_dir: String) -> Dictionary:
	if _emit_cache.has(skin_dir):
		return _emit_cache[skin_dir]
	var out := {}
	var cfg_path := skin_dir + "/md3.cfg"
	if FileAccess.file_exists(cfg_path):
		var f := FileAccess.open(cfg_path, FileAccess.READ)
		if f != null:
			while not f.eof_reached():
				var ln := f.get_line().strip_edges()
				if ln.begins_with("md3emit"):
					var p := ln.split(" ", false)
					if p.size() >= 5:
						out = {"tag": p[1], "type": p[2], "arg1": int(p[3]), "arg2": int(p[4])}
						break
	_emit_cache[skin_dir] = out
	return out


static func load_model(md3_path: String, skin_dir: String, default_skin := "", light := Color(1, 1, 1), animate := false, hud := false) -> Dictionary:
	var root := Node3D.new()
	root.name = md3_path.get_file().get_basename()
	var data := FileAccess.get_file_as_bytes(md3_path)
	if data.size() < 108:
		return {"node": root, "aabb": AABB(), "ok": false, "tags": {}, "frames": 0}
	var magic := data.slice(0, 4).get_string_from_ascii()
	if magic != "IDP3":
		return {"node": root, "aabb": AABB(), "ok": false, "tags": {}, "frames": 0}
	var num_frames_total := data.decode_s32(76)
	var num_tags := data.decode_s32(80)
	var num_meshes := data.decode_s32(84)
	var ofs_tags := data.decode_s32(96)
	var ofs_meshes := data.decode_s32(100)
	# Tags: md3tag = char name[64]; float pos[3]; float rot[3][3]; 112 bytes, one per frame.
	# AC: tags[i].pos = vec(tag.pos.y, tag.pos.x, tag.pos.z) -> Godot T2 = (-pos.y, pos.z, -pos.x).
	var tags := {}
	if num_tags > 0 and num_frames_total > 0 and ofs_tags > 0:
		for t in num_tags:
			var nm := _cstr(data, ofs_tags + t * 112, 64)
			if nm == "":
				continue
			var arr := PackedVector3Array()
			arr.resize(num_frames_total)
			for f in num_frames_total:
				var o := ofs_tags + (f * num_tags + t) * 112 + 64
				if o + 12 > data.size():
					break
				var rx := data.decode_float(o)
				var ry := data.decode_float(o + 4)
				var rz := data.decode_float(o + 8)
				arr[f] = Vector3(-ry, rz, -rx)
			tags[nm] = arr
	if not tags.is_empty():
		root.set_meta("md3_tags", tags)
	var mesh_off := ofs_meshes
	var bounds := AABB()
	var first := true
	var ok := false
	for mi in num_meshes:
		if mesh_off + 108 > data.size():
			break
		var mesh_size := data.decode_s32(mesh_off + 104)
		if mesh_size <= 0:
			break
		var mesh_name := _cstr(data, mesh_off + 4, 64)
		var mesh_frames := data.decode_s32(mesh_off + 72)
		var num_verts := data.decode_s32(mesh_off + 80)
		var num_tris := data.decode_s32(mesh_off + 84)
		var ofs_tris := data.decode_s32(mesh_off + 88)
		var ofs_uv := data.decode_s32(mesh_off + 96)
		var ofs_verts := data.decode_s32(mesh_off + 100)
		if num_verts > 0 and num_tris > 0 and mesh_frames > 0:
			var cache_key := md3_path + "|" + mesh_name
			var cached: Dictionary = _mesh_cache.get(cache_key, {})
			if not cached.has("frames"):
				var tri_base := mesh_off + ofs_tris
				var uv_base := mesh_off + ofs_uv
				var vert_base := mesh_off + ofs_verts
				var uv_arr := PackedVector2Array()
				uv_arr.resize(num_verts)
				for vi in num_verts:
					if uv_base + vi * 8 + 8 <= data.size():
						# md3.h reads tcverts raw and texture.cpp uploads SDL rows top-down: v=0 is the
						# image top, same as Godot. (A 1-v flip put the white bulb glass on the socket
						# and dark metal on the glass, and swapped pickup/gun skin regions.)
						uv_arr[vi] = Vector2(data.decode_float(uv_base + vi * 8), data.decode_float(uv_base + vi * 8 + 4))
				var tris := PackedInt32Array()
				for ti in num_tris:
					var to := tri_base + ti * 12
					if to + 12 > data.size():
						break
					var ia := data.decode_s32(to)
					var ib := data.decode_s32(to + 4)
					var ic := data.decode_s32(to + 8)
					if ia < 0 or ib < 0 or ic < 0 or ia >= num_verts or ib >= num_verts or ic >= num_verts:
						continue
					tris.append(ia); tris.append(ib); tris.append(ic)
				var frames_arr: Array = []
				frames_arr.resize(mesh_frames)
				var mb := AABB()
				var mb_first := true
				for f in mesh_frames:
					var pos := PackedVector3Array()
					pos.resize(num_verts)
					for vi in num_verts:
						var vo := vert_base + (f * num_verts + vi) * 8
						if vo + 8 > data.size():
							break
						var vx := data.decode_s16(vo)
						var vy := data.decode_s16(vo + 2)
						var vz := data.decode_s16(vo + 4)
						# AC: x=v1/64, y=v0/64, z=v2/64 -> Godot (x, z, -y)
						pos[vi] = Vector3(-vy / 64.0, vz / 64.0, -vx / 64.0)
						if f == 0:
							if mb_first:
								mb = AABB(pos[vi], Vector3.ZERO)
								mb_first = false
							else:
								mb = mb.expand(pos[vi])
					frames_arr[f] = pos
				cached = {"tris": tris, "uv": uv_arr, "frames": frames_arr, "aabb": mb}
				_mesh_cache[cache_key] = cached
				bounds = _merge_aabb(bounds, mb, first)
				first = false
			else:
				bounds = _merge_aabb(bounds, cached["aabb"], first)
				first = false
			if (cached["tris"] as PackedInt32Array).size() > 0:
				var am := ArrayMesh.new()
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _build_arrays(cached, 0, 0, 0.0))
				var mat: Material = _skin_material(skin_dir, mesh_name, default_skin, light, hud, get_model_cfg(skin_dir))
				am.surface_set_material(0, mat)
				var instance := MeshInstance3D.new()
				instance.name = "Mesh_" + mesh_name
				instance.mesh = am
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if animate:
					instance.set_meta("md3_anim", cached)
					instance.set_meta("md3_mat", mat)
				root.add_child(instance)
				ok = true
		mesh_off += mesh_size
	return {"node": root, "aabb": bounds, "ok": ok, "tags": tags, "frames": num_frames_total}


static func _build_arrays(cached: Dictionary, fr1: int, fr2: int, t: float) -> Array:
	var tris: PackedInt32Array = cached["tris"]
	var uv: PackedVector2Array = cached["uv"]
	var frames: Array = cached["frames"]
	var n: int = frames.size()
	if n <= 0:
		return []
	fr1 = clampi(fr1, 0, n - 1)
	fr2 = clampi(fr2, 0, n - 1)
	var p1: PackedVector3Array = frames[fr1]
	var p2: PackedVector3Array = frames[fr2]
	var nv: int = p1.size()
	var verts := PackedVector3Array()
	verts.resize(nv)
	var normals := PackedVector3Array()
	normals.resize(nv)
	if fr1 == fr2 or t <= 0.001:
		for i in nv:
			verts[i] = p1[i]
			normals[i] = Vector3.UP
	else:
		for i in nv:
			verts[i] = p1[i].lerp(p2[i], t)
			normals[i] = Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = tris
	return arrays


## vertmodel.h anpos::setframes() interpolation: blend mesh vertices of frame fr1 and fr2 by t.
static func apply_anim(root: Node3D, fr1: int, fr2: int, t: float) -> void:
	if root == null:
		return
	var ts: float = snappedf(t, 0.02)
	for ch in root.get_children():
		if not (ch is MeshInstance3D) or not ch.has_meta("md3_anim"):
			continue
		var inst: MeshInstance3D = ch as MeshInstance3D
		var key := Vector3(float(fr1), float(fr2), ts)
		if Vector3(inst.get_meta("md3_key", Vector3(-1, -1, -1))) == key:
			continue
		inst.set_meta("md3_key", key)
		var cached: Dictionary = inst.get_meta("md3_anim")
		var am: ArrayMesh = inst.mesh as ArrayMesh
		if am == null:
			continue
		am.clear_surfaces()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _build_arrays(cached, fr1, fr2, ts))
		am.surface_set_material(0, inst.get_meta("md3_mat") as Material)


## Returns the interpolated tag position (model space) or null when the tag is absent.
static func sample_tag(root: Node3D, tag_name: String, fr1: int, fr2: int, t: float) -> Variant:
	if root == null or not root.has_meta("md3_tags"):
		return null
	var td: Dictionary = root.get_meta("md3_tags")
	if not td.has(tag_name):
		return null
	var arr: PackedVector3Array = td[tag_name]
	var n: int = arr.size()
	if n <= 0:
		return null
	return arr[clampi(fr1, 0, n - 1)].lerp(arr[clampi(fr2, 0, n - 1)], t)


static func _merge_aabb(a: AABB, b: AABB, a_empty: bool) -> AABB:
	if a_empty:
		return b
	return a.merge(b)


static func _cstr(b: PackedByteArray, from: int, maxlen: int) -> String:
	var end := from
	var lim: int = min(from + maxlen, b.size())
	while end < lim and b[end] != 0:
		end += 1
	return b.slice(from, end).get_string_from_utf8()


static func _skin_material(skin_dir: String, mesh_name: String, default_skin: String, light: Color, hud := false, model_cfg: Dictionary = {}) -> ShaderMaterial:
	var lname := mesh_name.to_lower()
	var candidates := []
	var cfg := _cfg_skins(skin_dir)
	if cfg.has(lname):
		candidates.append(cfg[lname])
	if cfg.has("*"):
		candidates.append(cfg["*"])
	if default_skin != "":
		candidates.append(skin_dir + "/" + default_skin)
	candidates.append(skin_dir + "/skin_" + lname + ".jpg")
	candidates.append(skin_dir + "/skin_" + lname + ".png")
	candidates.append(skin_dir + "/" + lname + ".jpg")
	candidates.append(skin_dir + "/" + lname + ".png")
	candidates.append(skin_dir + "/skin.jpg")
	candidates.append(skin_dir + "/skin.png")
	candidates.append(skin_dir.get_base_dir() + "/knife/skin_hands.jpg")
	var chosen := ""
	for c in candidates:
		if ResourceLoader.exists(c):
			chosen = c
			break
	# AC world/model draw uses tmu0 "T * P x 2" (rendergl.cpp): result = min(1, 2 * texture * light).
	# Pass 2*light unclamped so bright cells (>0.5) can overbrighten the texture to white;
	# the framebuffer clamps the final colour. HUD viewmodel (light=1) keeps its existing scale.
	var q: Color
	if hud:
		q = Color(minf(1.0, light.r * 2.0), minf(1.0, light.g * 2.0), minf(1.0, light.b * 2.0))
	else:
		q = Color(light.r * 2.0, light.g * 2.0, light.b * 2.0)
	q = Color(snappedf(q.r, 0.02), snappedf(q.g, 0.02), snappedf(q.b, 0.02))
	var cull: bool = bool(model_cfg.get("cullface", true))
	var alpha_cut: float = float(model_cfg.get("alphatest", 0.9))
	var hud_mode: int = 1 if hud else (0 if cull else 2)
	var mkey := chosen + "|" + q.to_html(false) + "|" + str(hud_mode) + "|" + str(alpha_cut)
	if _mat_cache.has(mkey):
		return _mat_cache[mkey]
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader(hud_mode)
	if chosen != "":
		mat.set_shader_parameter("tex", load(chosen) as Texture2D)
	else:
		var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
		img.fill(Color(0.65, 0.65, 0.7))
		mat.set_shader_parameter("tex", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("light_color", q)
	mat.set_shader_parameter("alpha_cutoff", 0.0 if hud else alpha_cut)
	_mat_cache[mkey] = mat
	return mat
