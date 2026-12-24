class_name MD2Loader
extends RefCounted
## Faithful AssaultCube MD2 model loader (Quake II MD2 + md2.cfg).
## Sources: AC source/src/md2.h (md2part::load/getdefaultanim), vertmodel.h
## (scaleverts, anpos::setframes, calcanimstate, render), rendermodel.cpp (renderclient).
##
## All animation frames are kept on the GPU in an RGBF texture (width = unique
## glcommand vertices, height = frames). The vertex shader picks two frames
## (fr1/fr2) and interpolates them, with optional blending from a previous
## animation state (AC animationinterpolationtime = 150 ms), so MD2's baked
## vertex animation plays exactly like the original engine without CPU meshes.
##
## Coordinates: AC (x, y, z) -> Godot local T(x,y,z) = (-x, z, -y).
## Vertices are scaled exactly like AC vertmodel::scaleverts():
##   v = (v_raw + (mdltrans.x, -mdltrans.y, mdltrans.z)) * (mdlscale / 100) / 16
## with v_raw already converted by md2part::load to (x, -y, z).

const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D skin_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D frames_tex : filter_nearest, repeat_disable;
uniform vec4 light_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float frame_w = 1.0;
uniform float frame_h = 1.0;
uniform float fr1 = 0.0;
uniform float fr2 = 0.0;
uniform float ft = 0.0;
uniform float pfr1 = 0.0;
uniform float pfr2 = 0.0;
uniform float pft = 0.0;
uniform float blend = 0.0;

// Character fill (visual only): the AC player skins are very dark (mean sRGB about 0.10),
// so texture * light alone looks near black next to the lit room. Lift the dark tones
// with a gamma curve and a small gain before the map light and the top/rim shading.
const float CHAR_GAMMA = 0.58;
const float CHAR_GAIN = 1.35;

vec3 mdl_sample(float frame, float idx) {
	vec2 uv = vec2((idx + 0.5) / frame_w, (frame + 0.5) / frame_h);
	return texture(frames_tex, uv).rgb;
}

void vertex() {
	float idx = UV2.x;
	vec3 cur = mix(mdl_sample(fr1, idx), mdl_sample(fr2, idx), ft);
	if (blend > 0.0) {
		vec3 prev = mix(mdl_sample(pfr1, idx), mdl_sample(pfr2, idx), pft);
		cur = mix(prev, cur, blend);
	}
	VERTEX = cur;
}

void fragment() {
	vec3 c = texture(skin_tex, UV).rgb;
	vec3 fill = pow(max(c, vec3(0.0)), vec3(CHAR_GAMMA)) * CHAR_GAIN;
	// Premium character shading (visual only): a soft top light and a thin rim light from
	// the triangle normal (screen-space derivatives), so the model reads as 3D instead of
	// a flat textured sprite. light_color stays the baked map light + bulb warmth.
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 vdir = normalize(-VERTEX);
	if (dot(n, vdir) < 0.0) {
		n = -n;
	}
	vec3 up_view = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float top = clamp(dot(n, up_view) * 0.5 + 0.5, 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(n, vdir), 0.0, 1.0), 2.5);
	float bright = clamp(dot(light_color.rgb, vec3(0.3333)) * 0.5, 0.35, 1.0);
	vec3 lit = fill * light_color.rgb;
	ALBEDO = lit * (0.82 + 0.30 * top) + fill * (rim * 0.22 * bright);
}
"""

static var _shader: Shader
static var _model_cache := {}


static func _cstr(b: PackedByteArray, from: int, maxlen: int) -> String:
	var end := from
	var lim: int = mini(from + maxlen, b.size())
	while end < lim and b[end] != 0:
		end += 1
	return b.slice(from, end).get_string_from_utf8()


## Parses AssaultCube's md2.cfg subset used by models: mdlscale, mdltrans, md2tag.
static func _parse_cfg(cfg_path: String) -> Dictionary:
	var out := {"scale": 100.0, "translate": Vector3.ZERO, "tags": {}}
	if not FileAccess.file_exists(cfg_path):
		return out
	for raw_line in FileAccess.get_file_as_string(cfg_path).split("\n"):
		var line: String = raw_line.strip_edges()
		if line == "" or line.begins_with("//") or line.begins_with("#"):
			continue
		var p: PackedStringArray = line.split(" ", false)
		if p.is_empty():
			continue
		match p[0]:
			"mdlscale":
				if p.size() >= 2:
					out["scale"] = float(p[1])
			"mdltrans":
				if p.size() >= 4:
					out["translate"] = Vector3(float(p[1]), float(p[2]), float(p[3]))
			"md2tag":
				if p.size() >= 3:
					var idx: Array[int] = []
					for k in range(2, mini(p.size(), 6)):
						idx.append(int(p[k]))
					out["tags"][p[1]] = idx
	return out


## Loads and caches an MD2 model. Returns:
## {ok, mesh, frames_tex, num_verts, num_frames, aabb, tags, anims}
static func get_model(md2_path: String, cfg_path: String = "") -> Dictionary:
	if _model_cache.has(md2_path):
		return _model_cache[md2_path]
	var fail := {"ok": false, "mesh": null, "num_verts": 0, "num_frames": 0}
	var data := FileAccess.get_file_as_bytes(md2_path)
	if data.size() < 68 or data.slice(0, 4).get_string_from_ascii() != "IDP2" or data.decode_s32(4) != 8:
		_model_cache[md2_path] = fail
		return fail
	var framesize: int = data.decode_s32(16)
	var num_rawverts: int = data.decode_s32(24)
	var num_glcmds: int = data.decode_s32(36)
	var num_frames: int = data.decode_s32(40)
	var ofs_frames: int = data.decode_s32(56)
	var ofs_glc: int = data.decode_s32(60)
	if framesize <= 40 or num_rawverts <= 0 or num_glcmds <= 0 or num_frames <= 0:
		_model_cache[md2_path] = fail
		return fail
	var cfg: Dictionary = _parse_cfg(cfg_path if cfg_path != "" else md2_path.get_base_dir() + "/md2.cfg")
	var mdl_scale: float = float(cfg["scale"]) / 100.0 / 16.0
	var tr_cfg: Vector3 = cfg["translate"] as Vector3
	# vertmodel::load(): vec(translate.x, -translate.y, translate.z)
	var translate := Vector3(tr_cfg.x, -tr_cfg.y, tr_cfg.z)

	# gentcverts(): dedupe (u, v, vindex), triangles as fans/strips.
	var tc_u: Array[float] = []
	var tc_v: Array[float] = []
	var tc_vi: Array[int] = []
	var key_map := {}
	var tris: Array[int] = []
	var pos: int = ofs_glc
	var guard := 0
	while pos + 4 <= data.size() and guard < 400000:
		guard += 1
		var cmd: int = data.decode_s32(pos)
		pos += 4
		if cmd == 0:
			break
		var is_fan: bool = cmd < 0
		var n: int = absi(cmd)
		if n > 8192 or pos + n * 12 > data.size():
			break
		var idxs: Array[int] = []
		for _k in n:
			var ubits: int = data.decode_s32(pos)
			var vbits: int = data.decode_s32(pos + 4)
			var vindex: int = data.decode_s32(pos + 8)
			pos += 12
			var key := "%d,%d,%d" % [ubits, vbits, vindex]
			var ti: int = int(key_map.get(key, -1))
			if ti < 0:
				ti = tc_u.size()
				key_map[key] = ti
				tc_u.append(_bits_to_float(ubits))
				tc_v.append(_bits_to_float(vbits))
				tc_vi.append(vindex)
			idxs.append(ti)
		for i in range(n - 2):
			if is_fan:
				tris.append(idxs[0]); tris.append(idxs[i + 1]); tris.append(idxs[i + 2])
			elif (i & 1) == 1:
				tris.append(idxs[i]); tris.append(idxs[i + 2]); tris.append(idxs[i + 1])
			else:
				tris.append(idxs[i]); tris.append(idxs[i + 1]); tris.append(idxs[i + 2])
	var nv: int = tc_u.size()
	if nv == 0 or tris.is_empty():
		_model_cache[md2_path] = fail
		return fail

	# Frames: md2.h md2part::load() -> per tcvert j: raw = tmp[vgen[j]];
	# (v.x*sx+tx, -(v.y*sy+ty), v.z*sz+tz), then scaleverts() -> (v+translate)*mdl_scale.
	var img := Image.create(nv, num_frames, false, Image.FORMAT_RGBF)
	var verts0 := PackedVector3Array()
	verts0.resize(nv)
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for f in num_frames:
		var fo: int = ofs_frames + f * framesize
		var sc := Vector3(data.decode_float(fo), data.decode_float(fo + 4), data.decode_float(fo + 8))
		var tr := Vector3(data.decode_float(fo + 12), data.decode_float(fo + 16), data.decode_float(fo + 20))
		var vb: int = fo + 40
		var row := PackedFloat32Array()
		row.resize(nv * 3)
		for j in nv:
			var vo: int = vb + tc_vi[j] * 4
			var vx: float = float(data[vo])
			var vy: float = float(data[vo + 1])
			var vz: float = float(data[vo + 2])
			var ac := Vector3(vx * sc.x + tr.x, -(vy * sc.y + tr.y), vz * sc.z + tr.z)
			ac = (ac + translate) * mdl_scale
			var g := Vector3(-ac.x, ac.z, -ac.y)
			row[j * 3 + 0] = g.x
			row[j * 3 + 1] = g.y
			row[j * 3 + 2] = g.z
			img.set_pixel(j, f, Color(g.x, g.y, g.z))
			mn = mn.min(g)
			mx = mx.max(g)
			if f == 0:
				verts0[j] = g
	var ftex: ImageTexture = ImageTexture.create_from_image(img)

	# Base mesh (frame 0 positions; the shader replaces VERTEX from frames_tex).
	var uv_arr := PackedVector2Array()
	var uv2_arr := PackedVector2Array()
	for j in nv:
		uv_arr.append(Vector2(tc_u[j], 1.0 - tc_v[j]))
		uv2_arr.append(Vector2(float(j), 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts0
	arrays[Mesh.ARRAY_TEX_UV] = uv_arr
	arrays[Mesh.ARRAY_TEX_UV2] = uv2_arr
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(tris)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var md := {
		"ok": true,
		"mesh": am,
		"frames_tex": ftex,
		"num_verts": nv,
		"num_frames": num_frames,
		"aabb": AABB(mn, mx - mn),
		"tags": cfg["tags"],
	}
	_model_cache[md2_path] = md
	return md


static func _bits_to_float(bits: int) -> float:
	var arr := PackedByteArray()
	arr.resize(4)
	arr.encode_s32(0, bits)
	return arr.decode_float(0)


static func make_instance(md: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = md["mesh"] as ArrayMesh
	mi.custom_aabb = md["aabb"] as AABB
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## New ShaderMaterial for one actor (animation uniforms are per instance).
static func make_material(md: Dictionary, skin_path: String, light: Color) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("frames_tex", md["frames_tex"])
	mat.set_shader_parameter("frame_w", float(md["num_verts"]))
	mat.set_shader_parameter("frame_h", float(md["num_frames"]))
	if skin_path != "" and ResourceLoader.exists(skin_path):
		mat.set_shader_parameter("skin_tex", load(skin_path))
	mat.set_shader_parameter("light_color", light)
	mat.set_shader_parameter("fr1", 0.0)
	mat.set_shader_parameter("fr2", 0.0)
	mat.set_shader_parameter("ft", 0.0)
	mat.set_shader_parameter("pfr1", 0.0)
	mat.set_shader_parameter("pfr2", 0.0)
	mat.set_shader_parameter("pft", 0.0)
	mat.set_shader_parameter("blend", 0.0)
	return mat
