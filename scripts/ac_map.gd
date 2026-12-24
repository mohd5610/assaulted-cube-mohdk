class_name ACMap
extends RefCounted
## Loader for AssaultCube CUBE maps (raw .acmap = decompressed .cgz).

const TYPE_SOLID := 0
const TYPE_CORNER := 1
const TYPE_FHF := 2
const TYPE_CHF := 3
const TYPE_SPACE := 4
const TYPE_SEMISOLID := 5

const ENT_NONE := 0
const ENT_LIGHT := 1
const ENT_PLAYERSTART := 2
const ENT_CLIPS := 3
const ENT_AMMO := 4
const ENT_GRENADE := 5
const ENT_HEALTH := 6
const ENT_HELMET := 7
const ENT_ARMOUR := 8
const ENT_AKIMBO := 9
const ENT_MAPMODEL := 10
const ENT_CARROT := 11
const ENT_LADDER := 12
const ENT_CTF_FLAG := 13
const ENT_SOUND := 14
const ENT_CLIP := 15
const ENT_PLCLIP := 16

var map_name := ""
var title := "Unknown Map"
var version := 0
var header_size := 0
var sfactor := 8
var ssize := 256
var numents := 0
var waterlevel := -100000
var watercolor := Color(0.2, 0.4, 0.7)
var ambient := 0
var flags := 0
var fog_dist := 0.0
var fog_color := Color(0.55, 0.5, 0.45)
var sky := ""
var config_text := ""
var texture_paths: PackedStringArray = PackedStringArray()

var types := PackedByteArray()
var floors := PackedInt32Array()
var ceils := PackedInt32Array()
var wtex := PackedByteArray()
var ftex := PackedByteArray()
var ctex := PackedByteArray()
var utex := PackedByteArray()
## vdelta is `uchar` in AC's sqr struct (world.h), range 0..255. Only FHF/CHF cubes use it:
## render heightfields use floor - vdelta/4 (FHF) and ceil + vdelta/4 (CHF).
var vdelta := PackedInt32Array()
var tags := PackedByteArray()

var spawns: Array[Dictionary] = []
var items: Array[Dictionary] = []
var lights: Array[Dictionary] = []
var mapmodels: Array[Dictionary] = []
var clips: Array[Dictionary] = []
var ladders: Array[Dictionary] = []
var mapmodel_slots: Array[Dictionary] = []
var resolved_mapmodels: Array[Dictionary] = []
var light_r := PackedByteArray()
var light_g := PackedByteArray()
var light_b := PackedByteArray()
var light_ok := false
var _raw_spawns: Array[Dictionary] = []
var _raw_items: Array[Dictionary] = []
var _tex_cache := {}

const ITEM_NAMES := {
	ENT_CLIPS: "Ammo Clips",
	ENT_AMMO: "Ammo Box",
	ENT_GRENADE: "Grenade",
	ENT_HEALTH: "Health",
	ENT_HELMET: "Helmet",
	ENT_ARMOUR: "Armour",
	ENT_AKIMBO: "Akimbo",
}


static func read_header_info(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var b := f.get_buffer(980)
	if b.size() < 980:
		return {}
	var t := _cstr(b, 20, 128)
	var sf := b.decode_s32(12)
	return {"path": path, "name": path.get_file().get_basename(), "title": t, "sfactor": sf}


static func _cstr(b: PackedByteArray, from: int, maxlen: int) -> String:
	var end := from
	var lim: int = min(from + maxlen, b.size())
	while end < lim and b[end] != 0:
		end += 1
	if end <= from:
		return ""
	return b.slice(from, end).get_string_from_utf8()


static func _read_uint(b: PackedByteArray, p: int) -> Array:
	var v := b[p] & 0x7F
	p += 1
	if b[p - 1] & 0x80:
		var c := b[p]
		p += 1
		v += (c << 7) - 0x80
		if c & 0x80:
			c = b[p]
			p += 1
			v += (c << 14) - (1 << 14)
			if c & 0x80:
				c = b[p]
				p += 1
				v += (c << 21) - (1 << 21)
	return [v, p]


func load_file(path: String) -> bool:
	map_name = path.get_file().get_basename()
	var data := FileAccess.get_file_as_bytes(path)
	if data.size() < 980:
		push_error("ACMap: file too small: " + path)
		return false
	if not parse(data):
		map_name = path.get_file().get_basename()
		return false
	return true


func parse(data: PackedByteArray) -> bool:
	var magic := data.slice(0, 4).get_string_from_ascii()
	if magic != "ACMP" and magic != "CUBE":
		return false
	version = data.decode_s32(4)
	header_size = data.decode_s32(8)
	sfactor = data.decode_s32(12)
	numents = data.decode_s32(16)
	title = _cstr(data, 20, 128).strip_edges()
	if title == "":
		title = map_name
	waterlevel = data.decode_s32(916)
	watercolor = Color8(data[920], data[921], data[922])
	ambient = data.decode_s32(928)
	flags = data.decode_s32(932)
	if header_size < 980 or header_size > data.size():
		return false

	# Extras: length-prefixed records. Type 5 = embedded map config text.
	var p := 980
	config_text = ""
	while p + 2 <= header_size and p < data.size():
		var r1 := _read_uint(data, p)
		var length: int = r1[0]
		p = r1[1]
		if p >= data.size():
			break
		var r2 := _read_uint(data, p)
		var eflags: int = r2[0]
		p = r2[1]
		if length < 0 or p + length > data.size() or p + length > header_size:
			break
		if (eflags & 7) == 5:
			config_text += data.slice(p, p + length).get_string_from_utf8() + "\n"
		p += length
	_parse_config()

	# Entities.
	_raw_spawns.clear()
	_raw_items.clear()
	lights.clear()
	mapmodels.clear()
	clips.clear()
	ladders.clear()
	p = header_size
	for i in numents:
		var o := header_size + i * 16
		if o + 16 > data.size():
			break
		var ex := data.decode_s16(o)
		var ey := data.decode_s16(o + 2)
		var ez := data.decode_s16(o + 4)
		var a1s := data.decode_s16(o + 6)
		var a1 := a1s & 0xFFFF
		var et := data[o + 8]
		var a2 := data[o + 9]
		var a3 := data[o + 10]
		var a4 := data[o + 11]
		var a5 := data.decode_s16(o + 12)
		var a6 := data.decode_s8(o + 14)
		var a7 := data[o + 15]
		match et:
			ENT_PLAYERSTART:
				_raw_spawns.append({"x": ex, "y": ey, "z": ez, "a1": a1s, "a2": a2})
			ENT_CLIPS, ENT_AMMO, ENT_GRENADE, ENT_HEALTH, ENT_HELMET, ENT_ARMOUR, ENT_AKIMBO:
				_raw_items.append({"type": et, "x": ex, "y": ey, "z": ez, "a1": a1s})
			ENT_LIGHT:
				# AC world coordinates: light origin is integer (e.x, e.y), not a cell center.
				lights.append({"x": ex, "y": ey, "z": ez, "reach": a1, "r": a2, "g": a3, "b": a4, "pos": Vector3(-ex, ez, -ey), "radius": a1})
			ENT_MAPMODEL:
				mapmodels.append({"x": ex, "y": ey, "z": ez, "a1": a1s, "slot": a2, "elev": a3, "skin": a4, "pitch": a5, "roll": a6, "a7": a7})
			ENT_LADDER:
				ladders.append({"x": ex, "y": ey, "z": ez, "attr1": a1s, "cell": Vector2i(ex, ey)})
			ENT_CLIP, ENT_PLCLIP:
				clips.append({"type": et, "x": ex, "y": ey, "z": ez, "a1": a1s, "a2": a2, "a3": a3, "a4": a4, "a5": a5, "a6": a6, "a7": a7})

	# Cubes (RLE encoded columns), starting after the entity list.
	ssize = 1 << sfactor
	var n := ssize * ssize
	types.resize(n)
	floors.resize(n)
	ceils.resize(n)
	wtex.resize(n)
	ftex.resize(n)
	ctex.resize(n)
	utex.resize(n)
	vdelta.resize(n)
	tags.resize(n)
	var idx := 0
	p = header_size + numents * 16
	var dsize := data.size()
	while idx < n and p < dsize:
		var typ := data[p]
		p += 1
		if typ == 255:
			if p >= dsize:
				break
			var count := data[p]
			p += 1
			if idx == 0:
				break
			var src := idx - 1
			for k in count:
				if idx >= n:
					break
				types[idx] = types[src]
				floors[idx] = floors[src]
				ceils[idx] = ceils[src]
				wtex[idx] = wtex[src]
				ftex[idx] = ftex[src]
				ctex[idx] = ctex[src]
				utex[idx] = utex[src]
				vdelta[idx] = vdelta[src]
				tags[idx] = tags[src]
				idx += 1
			continue
		var t := typ
		var fl := 0
		var ce := 16
		var wt := 2
		var ft := 3
		var ct := 4
		var ut := 2
		var vd := 0
		var tg := 0
		if typ == 0:
			if p + 2 > dsize:
				break
			wt = data[p]
			vd = data[p + 1]
			ut = wt
			p += 2
		elif typ == 254:
			# Legacy pre-v6 cube encoding (worldio.cpp rldecodecubes). Shipped maps are v10;
			# stop cleanly instead of reading garbage if an old map is ever loaded.
			push_warning("ACMap %s: legacy RLE 254 cube (version %d) is not supported" % [map_name, version])
			break
		elif typ == 253 or typ < 253:
			if p + 8 > dsize:
				break
			var bfl := data[p]
			var bce := data[p + 1]
			fl = bfl - 256 if bfl > 127 else bfl
			ce = bce - 256 if bce > 127 else bce
			wt = data[p + 2]
			ft = data[p + 3]
			ct = data[p + 4]
			vd = data[p + 5]
			ut = data[p + 6]
			tg = data[p + 7]
			p += 8
			if typ == 253:
				t = TYPE_SOLID
			# worldio.cpp rldecodecubes(): clamp inverted floor/ceiling (also sky cells).
			if fl >= ce:
				fl = ce - 1
		else:
			break
		types[idx] = t
		floors[idx] = fl
		ceils[idx] = ce
		wtex[idx] = wt
		ftex[idx] = ft
		ctex[idx] = ct
		utex[idx] = ut
		vdelta[idx] = vd
		tags[idx] = tg
		idx += 1
	if idx < n:
		# Pad missing columns with solid to keep the grid valid.
		for k in range(idx, n):
			types[k] = TYPE_SOLID
			wtex[k] = 2
			utex[k] = 2
			ftex[k] = 3
			ctex[k] = 4

	_resolve_entities()
	load_baked_light()
	return true


func _parse_config() -> void:
	texture_paths = PackedStringArray()
	mapmodel_slots.clear()
	sky = ""
	fog_dist = 0.0
	fog_color = Color(0.55, 0.5, 0.45)
	var in_mm_list := false
	for raw_line in config_text.split("\n"):
		var line := raw_line.strip_edges()
		if line == "" or line.begins_with("//"):
			continue
		if line.begins_with("mapmodelreset"):
			mapmodel_slots.clear()
			in_mm_list = true
		elif line.begins_with("mapmodel ") and in_mm_list:
			var q1 := line.find("\"")
			var q2 := line.find("\"", q1 + 1) if q1 >= 0 else -1
			if q1 >= 0 and q2 > q1:
				var parts := line.substr(0, q1).split(" ", false)
				if parts.size() >= 5:
					mapmodel_slots.append({
						"rad": int(parts[1]), "h": int(parts[2]),
						"zoff": float(parts[3]), "scale": float(parts[4]),
						"name": line.substr(q1 + 1, q2 - q1 - 1).replace("\\", "/"),
					})
		elif line.begins_with("texture "):
			var q1 := line.find("\"")
			var q2 := line.find("\"", q1 + 1) if q1 >= 0 else -1
			if q1 >= 0 and q2 > q1:
				var tp := line.substr(q1 + 1, q2 - q1 - 1).replace("\\", "/")
				texture_paths.append("res://assets/textures/" + tp)
		elif line.begins_with("texturereset"):
			texture_paths = PackedStringArray()
		elif line.begins_with("loadsky"):
			var q1 := line.find("\"")
			var q2 := line.find("\"", q1 + 1) if q1 >= 0 else -1
			if q1 >= 0 and q2 > q1:
				sky = line.substr(q1 + 1, q2 - q1 - 1)
		elif line.begins_with("fogcolour"):
			var hexpos := line.find("0x")
			if hexpos < 0:
				hexpos = line.find("0X")
			if hexpos >= 0:
				var hexstr := line.substr(hexpos + 2).strip_edges().split(" ")[0]
				var v := hexstr.hex_to_int()
				fog_color = Color8((v >> 16) & 255, (v >> 8) & 255, v & 255)
		elif line.begins_with("fog"):
			var parts := line.split(" ", false)
			if parts.size() >= 2:
				fog_dist = float(parts[1])
		elif line.begins_with("ambient"):
			var parts2 := line.split(" ", false)
			if parts2.size() >= 2:
				var v2 := parts2[1].trim_prefix("0x").hex_to_int()
				ambient = v2


func _resolve_entities() -> void:
	# Entities keep AC's integer map coordinates (entities.cpp renderent/rendermapmodels).
	# No relocation happens here: map positions are authoritative. Player spawn relocation
	# happens at spawn time through ACMotion.enter_map() (AC entinmap()).
	spawns.clear()
	for rs in _raw_spawns:
		var sx := int(rs["x"])
		var sy := int(rs["y"])
		spawns.append({
			"cell": Vector2i(sx, sy), "x": sx, "y": sy, "z": float(rs["z"]),
			"yaw": fposmod(float(rs["a1"]) / 10.0, 360.0), "team": int(rs["a2"]),
			"pos": Vector3(-sx, floor_at(sx, sy), -sy),
		})
	if spawns.is_empty():
		# Fallback for maps without PLAYERSTART entities: scatter open cells.
		var added := 0
		var step: int = max(1, ssize / 16)
		for cy in range(step / 2, ssize, step):
			for cx in range(step / 2, ssize, step):
				if is_open(cx, cy) and ceils[idx_of(cx, cy)] - floors[idx_of(cx, cy)] >= 6:
					spawns.append({"cell": Vector2i(cx, cy), "x": cx, "y": cy, "z": floor_at(cx, cy) + 4.5, "yaw": 0.0, "team": 100, "pos": Vector3(-cx, floor_at(cx, cy), -cy)})
					added += 1
					if added >= 16:
						break
			if added >= 16:
				break

	items.clear()
	for ri in _raw_items:
		var ix := int(ri["x"])
		var iy := int(ri["y"])
		if not in_bounds(ix, iy):
			continue
		var fl := floor_at(ix, iy)
		var elev := float(ri["a1"]) / 10.0
		# entities.cpp renderent(): vec(e.x, e.y, 1 + sin(...)/20 + floor + attr1/10).
		items.append({
			"type": int(ri["type"]), "x": ix, "y": iy, "a1": int(ri["a1"]), "floor": fl,
			"cell": Vector2i(ix, iy), "pos": Vector3(-ix, fl + elev, -iy),
		})
	resolved_mapmodels.clear()
	for rm in mapmodels:
		var slot := int(rm["slot"])
		if slot < 0 or slot >= mapmodel_slots.size():
			continue
		var ms: Dictionary = mapmodel_slots[slot]
		if str(ms["name"]) == "":
			continue
		var mx := int(rm["x"])
		var my := int(rm["y"])
		if not in_bounds(mx, my):
			continue
		var fl2 := floor_at(mx, my)
		var scale_: float = float(ms["scale"])
		if scale_ <= 0.0 or scale_ < 0.25 or scale_ > 4.0:
			scale_ = 1.0
		# entities.cpp rendermapmodels(): (e.x, e.y, floor + mmi->zoff + attr3/ENTSCALE5).
		resolved_mapmodels.append({
			"name": str(ms["name"]), "rad": int(ms["rad"]), "h": int(ms["h"]),
			"zoff": float(ms["zoff"]), "scale": scale_, "x": mx, "y": my,
			"floor": fl2, "attr3": int(rm["elev"]),
			"pos": Vector3(-mx, fl2 + float(ms["zoff"]) + float(rm["elev"]) / 5.0, -my),
			"yaw": float(int(rm["a1"])) / 10.0, "pitch": float(int(rm["pitch"])) / 10.0,
			"roll": float(int(rm["roll"])), "skin": int(rm["skin"]), "cell": Vector2i(mx, my),
		})


func _nearest_open_cell(cx: int, cy: int, radius: int) -> Vector2i:
	if is_open(cx, cy):
		return Vector2i(cx, cy)
	for r in range(1, radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				if is_open(cx + dx, cy + dy):
					return Vector2i(cx + dx, cy + dy)
	return Vector2i(-1, -1)


func idx_of(cx: int, cy: int) -> int:
	return cy * ssize + cx


func load_baked_light() -> bool:
	light_ok = false
	var path := "res://assets/maps/" + map_name + ".light"
	if not FileAccess.file_exists(path):
		return false
	var bytes := FileAccess.get_file_as_bytes(path)
	var n := ssize * ssize
	if bytes.size() < 8 + n * 3 or bytes.slice(0, 4).get_string_from_ascii() != "ACL1":
		return false
	if bytes.decode_s32(4) != ssize:
		return false
	light_r = bytes.slice(8, 8 + n)
	light_g = bytes.slice(8 + n, 8 + n * 2)
	light_b = bytes.slice(8 + n * 2, 8 + n * 3)
	light_ok = true
	return true


func cell_light(cx: int, cy: int) -> Color:
	if not light_ok or not in_bounds(cx, cy):
		var a := ((ambient >> 16) & 255) / 255.0
		var g := ((ambient >> 8) & 255) / 255.0
		var b := (ambient & 255) / 255.0
		if a == 0.0 and g == 0.0:
			if b == 0.0:
				b = 10.0 / 255.0
			a = b
			g = b
		return Color(a, g, b)
	var i := cy * ssize + cx
	return Color(light_r[i] / 255.0, light_g[i] / 255.0, light_b[i] / 255.0)


func light_at_pos(p: Vector3) -> Color:
	var c := cell_of_pos(p)
	if not in_bounds(c.x, c.y):
		return Color(0.06, 0.06, 0.06)
	return cell_light(c.x, c.y)


## Smooth map light: blends the 4 nearest cell lights by position, so a moving model
## never snaps in brightness when it crosses a cell border (visual only).
func light_at_pos_smooth(p: Vector3) -> Color:
	var ax: float = -p.x
	var ay: float = -p.z
	# Blend between the 4 nearest cell centres (cell centres sit at +0.5), so the light
	# is exact at a cell centre and changes smoothly across the border between cells.
	var gx: float = ax - 0.5
	var gy: float = ay - 0.5
	var x0: int = floori(gx)
	var y0: int = floori(gy)
	if x0 < 0 or y0 < 0 or x0 + 1 >= ssize or y0 + 1 >= ssize:
		return light_at_pos(p)
	var tx: float = gx - float(x0)
	var ty: float = gy - float(y0)
	var c00: Color = cell_light(x0, y0)
	var c10: Color = cell_light(x0 + 1, y0)
	var c01: Color = cell_light(x0, y0 + 1)
	var c11: Color = cell_light(x0 + 1, y0 + 1)
	var a: Color = c00.lerp(c10, tx)
	var b: Color = c01.lerp(c11, tx)
	return a.lerp(b, ty)


func in_bounds(cx: int, cy: int) -> bool:
	return cx >= 0 and cy >= 0 and cx < ssize and cy < ssize


func is_solid(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return true
	var t := types[idx_of(cx, cy)]
	return t == TYPE_SOLID or t == TYPE_SEMISOLID


func is_open(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var t := types[idx_of(cx, cy)]
	return t != TYPE_SOLID and t != TYPE_SEMISOLID


func is_walkable(cx: int, cy: int, headroom := 5) -> bool:
	if not is_open(cx, cy):
		return false
	var i := idx_of(cx, cy)
	return (ceils[i] - floors[i]) >= headroom


func floor_at(cx: int, cy: int) -> float:
	if not in_bounds(cx, cy):
		return 0.0
	return float(floors[idx_of(cx, cy)])


func ceil_at(cx: int, cy: int) -> float:
	if not in_bounds(cx, cy):
		return 0.0
	return float(ceils[idx_of(cx, cy)])


func vdelta_at(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return int(vdelta[idx_of(cx, cy)])


## physics.cpp collide(): FHF floor -= (vdelta + x+1 + y+1 + x+1,y+1) / 16.
func fhf_floor(cx: int, cy: int) -> float:
	var sum: int = vdelta_at(cx, cy) + vdelta_at(cx + 1, cy) + vdelta_at(cx, cy + 1) + vdelta_at(cx + 1, cy + 1)
	return floor_at(cx, cy) - float(sum) / 16.0


## physics.cpp collide(): CHF ceil += (vdelta + x+1 + y+1 + x+1,y+1) / 16.
func chf_ceil(cx: int, cy: int) -> float:
	var sum: int = vdelta_at(cx, cy) + vdelta_at(cx + 1, cy) + vdelta_at(cx, cy + 1) + vdelta_at(cx + 1, cy + 1)
	return ceil_at(cx, cy) + float(sum) / 16.0


## AC physics.cpp raycube(): ray in AC coordinates (x, y, z). Returns
## {hit: bool, dist: float, normal: Vector3}. Mapmodels are not tested (AC hitscan ignores them).
func ray_cube(o: Vector3, ray: Vector3) -> Dictionary:
	var surface := Vector3.ZERO
	if ray.length_squared() == 0.0:
		return {"hit": false, "dist": -1.0, "normal": surface}
	var v := o
	var dist := 0.0
	var dx := 0.0
	var dy := 0.0
	var dz := 0.0
	for nr in 512:
		var x := int(v.x)
		var y := int(v.y)
		if x < 0 or y < 0 or x >= ssize or y >= ssize:
			return {"hit": false, "dist": -1.0, "normal": surface}
		var si := y * ssize + x
		var ce_f: float = float(ceils[si])
		var fl_f: float = float(floors[si])
		var st := types[si]
		if st == TYPE_FHF:
			fl_f -= vdelta[si] / 4.0
		if st == TYPE_CHF:
			ce_f += vdelta[si] / 4.0
		if st == TYPE_SOLID or v.z < fl_f or v.z > ce_f:
			if (dx == 0.0 and dy == 0.0) or wtex[si] == 0 or (st != TYPE_SOLID and v.z > ce_f and ctex[si] == 0):
				return {"hit": false, "dist": -1.0, "normal": surface}
			if st != TYPE_CORNER:
				if dx < dy:
					surface.x = -1.0 if ray.x > 0.0 else 1.0
				else:
					surface.y = -1.0 if ray.y > 0.0 else 1.0
				var nx := x + int(surface.x)
				var ny := y + int(surface.y)
				if is_solid(nx, ny) or (v.z < fl_f and v.z < floor_at(nx, ny)) or (v.z > ce_f and v.z > ceil_at(nx, ny)):
					surface = Vector3(0.0, -1.0 if ray.y > 0.0 else 1.0, 0.0) if dx < dy else Vector3(-1.0 if ray.x > 0.0 else 1.0, 0.0, 0.0)
					var nx2 := x + int(surface.x)
					var ny2 := y + int(surface.y)
					if is_solid(nx2, ny2) or (v.z < fl_f and v.z < floor_at(nx2, ny2)) or (v.z > ce_f and v.z > ceil_at(nx2, ny2)):
						surface = Vector3(0.0, 0.0, -1.0 if ray.z > 0.0 else 1.0)
			dist = maxf(dist - 0.1, 0.0)
			return {"hit": true, "dist": dist, "normal": surface}
		dx = (float(x + (1 if ray.x > 0.0 else 0)) - v.x) / ray.x if ray.x != 0.0 else 1.0e16
		dy = (float(y + (1 if ray.y > 0.0 else 0)) - v.y) / ray.y if ray.y != 0.0 else 1.0e16
		dz = ((ce_f if ray.z > 0.0 else fl_f) - v.z) / ray.z if ray.z != 0.0 else 1.0e16
		if dz < dx and dz < dy:
			if ray.z > 0.0 and ctex[si] == 0:
				return {"hit": false, "dist": -1.0, "normal": surface}
			if st != TYPE_FHF and st != TYPE_CHF:
				surface.z = -1.0 if ray.z > 0.0 else 1.0
			dist += dz
			return {"hit": true, "dist": dist, "normal": surface}
		var disttonext: float = 0.1 + minf(dx, dy)
		v += ray * disttonext
		dist += disttonext
	return {"hit": false, "dist": -1.0, "normal": surface}


## physics.cpp raycubelos(from, to, margin): true when the line is not blocked.
func ray_clear(from_ac: Vector3, to_ac: Vector3, margin := 0.0) -> bool:
	var dir := to_ac - from_ac
	var limit := dir.length()
	if limit <= 0.00001:
		return true
	dir /= limit
	var r: Dictionary = ray_cube(from_ac, dir)
	if not bool(r["hit"]):
		return true
	return float(r["dist"]) > maxf(limit - margin, 0.0)


## Godot world uses T(x,y,z) = (-x, z, -y); AC cell = (floor(AC x), floor(AC y)) = (-p.x, -p.z).
func cell_of_pos(p: Vector3) -> Vector2i:
	return Vector2i(floori(-p.x), floori(-p.z))


func floor_at_pos(p: Vector3) -> float:
	var c := cell_of_pos(p)
	if not in_bounds(c.x, c.y):
		return -1000.0
	return floor_at(c.x, c.y)


func texture_path(slot: int) -> String:
	if slot <= 0 or slot >= texture_paths.size():
		return ""
	return texture_paths[slot]


func get_texture(slot: int) -> Texture2D:
	if _tex_cache.has(slot):
		return _tex_cache[slot]
	var path := texture_path(slot)
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[slot] = tex
	return tex


func sky_texture_path() -> String:
	if sky == "":
		return ""
	return "res://assets/skies/" + sky.replace("/", "_") + ".jpg"


func find_spawn_far(from: Vector3, min_dist := 14.0) -> Dictionary:
	var best: Array[Dictionary] = []
	var farthest: Dictionary = {}
	var far_d := -1.0
	for sp in spawns:
		var p: Vector3 = sp["pos"]
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d > far_d:
			far_d = d
			farthest = sp
		if d >= min_dist and absf(p.y - from.y) < 12.0:
			best.append(sp)
	if not best.is_empty():
		return best[randi() % best.size()]
	if not farthest.is_empty():
		return farthest
	return {}
