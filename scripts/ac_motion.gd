class_name ACMotion
extends RefCounted
## AssaultCube first-person box physics over the cube grid.
## Source: physics.cpp moveplayer(), collide(), cornertest(), plcollide(), mmcollide(),
## resizephysent(), updatecrouch(), fixcamerarange(), raycube() (ray lives in ACMap).
##
## Coordinates are AC axes: x = east, y = north, z = up. Player origin `o` is the EYE
## position (AC playerent::o); Godot position = (x, z - eyeheight, -y).
## The simulation calls move_step() once per 5 ms tick (curtime = 5, moveres = 1).
##
## Approximation notes (recorded in IMPLEMENTATION_PLAN.md):
## - Corner cells are evaluated at base mip level (no recursive corner mipmap table).
##   Single-cell corners follow AC's quadrant (q) and matter rules; clustered corners
##   may differ from AC.
## - Tilted clip slabs (attr6 != 0) are treated as untilted; rotated clips (attr7 & 3 == 3)
##   use AC's formula from mmcollide().
## - Mapmodel collision uses rad/h/zoff from the mapmodel config.

const MAXEYE := 4.5          # physics.cpp default maxeyeheight
const ABOVEEYE := 0.7        # physics.cpp default aboveeye
const RADIUS := 1.1          # physics.cpp default radius
const MAXSPEED := 16.0       # physics.cpp default maxspeed
const TAG_CLIP := 0x40       # world.h TAGCLIP
const TAG_PLCLIP := 0x80     # world.h TAGPLCLIP
const TAG_ANYCLIP := 0xC0
const ENTSCALE10 := 10.0     # entity.h ENTSCALE10
const ENTSCALE5 := 5.0       # entity.h ENTSCALE5
const SQRT2 := 1.41421356

var map: ACMap
var game
var actor_node

var o := Vector3.ZERO        # eye position (AC axes)
var vel := Vector3.ZERO      # AC velocity (vel.z vertical)
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
var movroll := 0.0
var effroll := 0.0
var pitchvel := 0.0
var recoilbackfade := 0.0    # weapon info.recoilbackfade, used by pitch slide-back

var eyeheight := MAXEYE
var maxeyeheight := MAXEYE
var aboveeye := ABOVEEYE
var radius := RADIUS
var maxspeed := MAXSPEED
var eyeheightvel := 0.0
var crouching := false
var trycrouch := false
var crouchedinair := false
var onfloor := true
var onladder := false
var inwater := false
var timeinair := 0.0
var jumpnext := false
var lastjump := -100000.0
var lastjumpheight := 0.0
var move := 0.0
var strafe := 0.0
var k_up := false
var k_down := false
var alive := true
var is_player := false
var is_bot := false
var stuck := false
var now_ms := 0.0
var just_landed_ms := 0.0     # >0 when a landing happened (old timeinair), for audio
var just_jumped := false
var just_crouched := false
var just_uncrouched := false

var _corner_surface := 0
var _hit_player_actor = null
var _curtime := 5.0


func setup(p_map: ACMap, p_game, p_actor, p_is_player: bool, p_maxspeed: float = MAXSPEED, p_radius: float = RADIUS, p_eye: float = MAXEYE) -> void:
	map = p_map
	game = p_game
	actor_node = p_actor
	is_player = p_is_player
	is_bot = not p_is_player
	maxspeed = p_maxspeed
	radius = p_radius
	maxeyeheight = p_eye
	eyeheight = p_eye
	aboveeye = ABOVEEYE


func feet_pos() -> Vector3:
	## AC feet position (x, y, floor z) in AC axes.
	return Vector3(o.x, o.y, o.z - eyeheight)


## AC -> Godot world map T(x, y, z) = (-x, z, -y). AC renders with glScalef(1,-1,1)
## (rendergl.cpp transplayer), so screen-right at yaw 0 is AC +x; T mirrors x to keep the
## same image in right-handed Godot. Camera basis = Ry(PI - yaw) * Rx(pitch).
func godot_feet() -> Vector3:
	return Vector3(-o.x, o.z - eyeheight, -o.y)


func godot_eye() -> Vector3:
	return Vector3(-o.x, o.z, -o.y)


func set_from_feet_godot(feet: Vector3, p_eyeheight: float = -1.0) -> void:
	if p_eyeheight > 0.0:
		eyeheight = p_eyeheight
	o = Vector3(-feet.x, -feet.z, feet.y + eyeheight)


func fix_camera_range() -> void:
	pitch = clampf(pitch, -90.0, 90.0)
	while yaw < 0.0:
		yaw += 360.0
	while yaw >= 360.0:
		yaw -= 360.0


## physics.cpp mousemove(): dx, dy are raw mouse pixels for this tick.
func apply_mouse(dx: float, dy: float, sensitivity: float, scoped: bool, scope_scale: float, inv_mouse: bool = false) -> void:
	var cursens: float = sensitivity
	if scoped:
		cursens *= scope_scale
	cursens /= 33.0
	yaw += dx * cursens
	pitch -= dy * cursens * (-1.0 if inv_mouse else 1.0)
	fix_camera_range()


func _actor_motion(other):
	if other == null or other == actor_node:
		return null
	if other is Player:
		if not (other as Player).alive:
			return null
		return (other as Player).motion
	if other is Bot:
		if not (other as Bot).alive:
			return null
		return (other as Bot).motion
	return null


func _plcollide(other_m, hi_lo: Array) -> bool:
	## physics.cpp plcollide(); hi_lo = [hi, lo], mutated.
	var oo = other_m
	if oo == null or not oo.alive:
		return false
	var r: float = oo.radius + radius
	var dr := Vector2(oo.o.x - o.x, oo.o.y - o.y)
	var in_area := false
	if is_player and oo.is_player:
		in_area = dr.length_squared() < r * r
	else:
		in_area = absf(dr.x) < r and absf(dr.y) < r
	if in_area and (dr.x * vel.x + dr.y * vel.y) >= 0.0:
		var d_eye: float = eyeheight
		var o_eye: float = oo.eyeheight
		var hi: float = float(hi_lo[0])
		var lo: float = float(hi_lo[1])
		if o.z - d_eye < oo.o.z - o_eye:
			if oo.o.z - o_eye - 1.0 < hi:
				hi = oo.o.z - o_eye - 1.0
		elif oo.o.z + oo.aboveeye > lo:
			lo = oo.o.z + oo.aboveeye
		hi_lo[0] = hi
		hi_lo[1] = lo
		if absf(oo.o.z - o.z) < oo.aboveeye + d_eye:
			_hit_player_actor = other_m.actor_node
			return true
		var headspace: float = o.z - oo.o.z - oo.aboveeye - d_eye
		if headspace < 0.0:
			hi_lo[2] = 10.0
	return false


func _corner_block(x: int, y: int, fx1: float, fy1: float, fx2: float, fy2: float,
		x1: int, y1: int, x2: int, y2: int, z1: float, z2: float, tagclipped: bool) -> Dictionary:
	## physics.cpp cornertest()/collide() CORNER case at mip 0.
	## Returns {blocked, floor, ceil, surface, tagclipped}.
	# Neighbours used by cornertest (z = west, t = east, w = y-1, v = y+1).
	var solid_w: bool = is_solid_at(x - 1, y)
	var solid_t: bool = is_solid_at(x + 1, y)
	var solid_wy: bool = is_solid_at(x, y - 1)
	var solid_v: bool = is_solid_at(x, y + 1)
	var q := -1
	var h_exists := false
	var hx := x
	var hy := y
	if solid_w:
		if solid_wy:
			q = 2
		elif solid_v:
			q = 3
	elif solid_t:
		if solid_wy:
			q = 1
		elif solid_v:
			q = 0
	else:
		h_exists = true
		var wv: bool = (ceil_at(x, y - 1) - floor_at(x, y - 1)) < (ceil_at(x, y + 1) - floor_at(x, y + 1))
		hy = y + 1 if wv else y - 1
		if (ceil_at(x - 1, y) - floor_at(x - 1, y)) < (ceil_at(x + 1, y) - floor_at(x + 1, y)):
			q = 2 if wv else 3
		else:
			q = 1 if wv else 0
	var fl: float = floor_at(x, y)
	var ce: float = ceil_at(x, y)
	if q < 0:
		# physics.cpp collide(): mapper's fault (corner with insufficient solids) -> treat as solid.
		return {"blocked": true, "floor": fl, "ceil": ce, "surface": 0, "tagclipped": tagclipped}
	var match_q := false
	var matter := false
	match q:
		0:
			match_q = x == x2 and y == y2
			matter = (fx2 - float(x)) + (fy2 - float(y)) >= 1.0
		1:
			match_q = x == x2 and y == y1
			matter = (fx2 - float(x)) >= (fy1 - float(y))
		2:
			match_q = x == x1 and y == y1
			matter = (fx1 - float(x)) + (fy1 - float(y)) <= 1.0
		3:
			match_q = x == x1 and y == y2
			matter = (fx1 - float(x)) <= (fy2 - float(y))
	# cornersurface = (q & 1) ? 5 : 6 while testing this corner.
	var surface: int = 5 if (q & 1) != 0 else 6
	# AC: n = h && !matter ? h : ns; corner heights come from h (front of a non-solid corner)
	# unless the player actually crosses the corner quadrant.
	if h_exists and not matter:
		fl = floor_at(hx, hy)
		ce = ceil_at(hx, hy)
	if match_q and matter:
		if not h_exists:
			# We hit a corner between solids.
			return {"blocked": true, "floor": fl, "ceil": ce, "surface": surface, "tagclipped": tagclipped}
		# Corner between non-solids: blocks when the box is outside the corner cell's own span or tagclipped.
		if z1 < floor_at(x, y) or z2 > ceil_at(x, y) or tagclipped:
			return {"blocked": true, "floor": fl, "ceil": ce, "surface": surface, "tagclipped": tagclipped}
	# For corners between non-solids, tagclips extend the corner.
	if h_exists:
		tagclipped = false
	return {"blocked": false, "floor": fl, "ceil": ce, "surface": 0, "tagclipped": tagclipped}


func is_solid_at(x: int, y: int) -> bool:
	return map.is_solid(x, y)


func floor_at(x: int, y: int) -> float:
	return map.floor_at(x, y)


func ceil_at(x: int, y: int) -> float:
	return map.ceil_at(x, y)


func _mm_collide(hi_lo: Array) -> bool:
	## physics.cpp mmcollide(): clip entities + mapmodels.
	var eye_h: float = eyeheight
	var playerheight: float = eye_h + aboveeye
	var hi: float = float(hi_lo[0])
	var lo: float = float(hi_lo[1])
	var feet_z: float = o.z - eye_h
	var sqrt2half: float = SQRT2 * 0.5
	for e in map.clips:
		var etype: int = int(e["type"])
		if etype != ACMap.ENT_CLIP and etype != ACMap.ENT_PLCLIP:
			continue
		var ex: float = float(e["x"])
		var ey: float = float(e["y"])
		var a2: float = float(e["a2"]) / ENTSCALE5
		var a3: float = float(e["a3"]) / ENTSCALE5
		var hitarea := false
		var shape: int = int(e["a7"]) & 3
		if shape == 3:
			var rx: float = (ex - o.x) * sqrt2half
			var ry: float = (ey - o.y) * sqrt2half
			var rr: float = radius * SQRT2
			var a1v: float = absf(rx - ry) - a3 - rr
			var a2v: float = absf(rx + ry) - a2 - rr
			if a1v < 0.0 and a2v < 0.0:
				var a3v: float = a1v + a2v + rr
				if a3v < 0.0:
					hitarea = true
		else:
			hitarea = absf(ex - o.x) - (a2 + radius) < 1e-5 and absf(ey - o.y) - (a3 + radius) < 1e-5
		if not hitarea:
			continue
		var cz: float = floor_at(int(ex), int(ey)) + float(e["a1"]) / ENTSCALE10
		var ch: float = float(e["a4"]) / ENTSCALE5
		if feet_z < cz - 0.42:
			if cz < hi:
				hi = cz
		elif cz + ch > lo:
			lo = cz + ch
		if hi - lo < playerheight:
			hi_lo[0] = hi
			hi_lo[1] = lo
			return true
	for mm in map.resolved_mapmodels:
		var mh: float = float(mm["h"])
		if mh <= 0.0:
			continue
		var mmx: float = float(mm["x"])
		var mmy: float = float(mm["y"])
		var r: float = float(mm["rad"]) + radius
		if absf(mmx - o.x) < r and absf(mmy - o.y) < r:
			var mmz: float = float(mm["floor"]) + float(mm["zoff"]) + float(mm["attr3"]) / ENTSCALE5
			if feet_z < mmz - 0.42:
				if mmz < hi:
					hi = mmz
			elif mmz + mh > lo:
				lo = mmz + mh
			if hi - lo < playerheight:
				hi_lo[0] = hi
				hi_lo[1] = lo
				return true
	hi_lo[0] = hi
	hi_lo[1] = lo
	return false


## physics.cpp collide(d, spawn, drop, rise).
func collide(spawn: bool = false, drop: float = 0.0, rise: float = 0.0) -> bool:
	_corner_surface = 0
	var fx1: float = o.x - radius
	var fy1: float = o.y - radius
	var fx2: float = o.x + radius
	var fy2: float = o.y + radius
	var x1: int = int(fx1)
	var y1: int = int(fy1)
	var x2: int = int(fx2)
	var y2: int = int(fy2)
	var hi := 127.0
	var lo := -128.0
	var eye_h: float = eyeheight
	var playerheight: float = eye_h + aboveeye
	var z1: float = o.z - eye_h
	var z2: float = z1 + playerheight
	z1 += 1.26
	var applyclip: int = TAG_ANYCLIP if (is_bot or is_player) else TAG_CLIP
	for y in range(y1, y2 + 1):
		for x in range(x1, x2 + 1):
			if not map.in_bounds(x, y):
				return true
			var si: int = map.idx_of(x, y)
			var tagclipped: bool = (int(map.tags[si]) & applyclip) != 0
			var ce: float = float(map.ceils[si])
			var fl: float = float(map.floors[si])
			var st: int = int(map.types[si])
			if st == ACMap.TYPE_SOLID:
				return true
			if st == ACMap.TYPE_CORNER:
				var cinfo: Dictionary = _corner_block(x, y, fx1, fy1, fx2, fy2, x1, y1, x2, y2, z1, z2, tagclipped)
				if bool(cinfo["blocked"]):
					_corner_surface = int(cinfo["surface"])
					return true
				fl = float(cinfo["floor"])
				ce = float(cinfo["ceil"])
				tagclipped = bool(cinfo["tagclipped"])
			elif st == ACMap.TYPE_FHF:
				fl = map.fhf_floor(x, y)
			elif st == ACMap.TYPE_CHF:
				ce = map.chf_ceil(x, y)
			if tagclipped:
				return true
			if ce < hi:
				hi = ce
			if fl > lo:
				lo = fl
	if hi - lo < playerheight:
		return true

	var hi_lo: Array = [hi, lo, 10.0]
	if game != null:
		for other in game.actors():
			var om = _actor_motion(other)
			if om == null:
				continue
			if _plcollide(om, hi_lo):
				return true
	hi = float(hi_lo[0])
	lo = float(hi_lo[1])
	var headspace: float = float(hi_lo[2]) - 0.01
	if _mm_collide(hi_lo):
		return true
	hi = float(hi_lo[0])
	lo = float(hi_lo[1])

	if spawn:
		o.z = lo + eye_h
		onfloor = true
		return false

	var spacelo: float = o.z - eye_h - lo
	if spacelo < 0.0:
		if spacelo > -0.01:
			o.z = lo + eye_h
		elif spacelo > -1.26:
			o.z += rise
		else:
			return true
	else:
		o.z -= minf(minf(drop, spacelo), headspace)

	var spacehi: float = hi - (o.z + aboveeye)
	if spacehi < 0.0:
		if spacehi < -0.1:
			return true
		if spacelo > 0.1:
			o.z = hi - aboveeye
		vel.z = 0.0
	var floorclamp: float = 0.1 if (crouching and (lastjump <= 0.0 or now_ms - lastjump > 250.0)) else 0.01
	onfloor = (o.z - eye_h - lo) < floorclamp
	return false


## physics.cpp resizephysent(pl, moveres, curtime, min, max).
func _resize_physent(curtime: float, min_h: float, max_h: float, moveres: int = 1) -> void:
	if eyeheightvel == 0.0:
		return
	var water: bool = map.waterlevel > o.z
	var speed: float = curtime * maxspeed / (2000.0 if water else 1000.0)
	var h: float = eyeheightvel * speed / float(moveres)
	for _i in moveres:
		eyeheight += h
		o.z += h
		if collide(false, 0.0, 0.0):
			eyeheight -= h
			o.z -= h
			break
		if eyeheight < min_h:
			o.z += min_h - eyeheight
			eyeheight = min_h
			eyeheightvel = 0.0
			break
		if eyeheight > max_h:
			o.z -= eyeheight - max_h
			eyeheight = max_h
			eyeheightvel = 0.0
			break


## physics.cpp moveplayer(pl, moveres, local, curtime).
## AC calls moveplayer(player1, 10, ...) for the player (clientgame.cpp:525,530) and
## moveplayer(bot, 1, ...) for bots. Each call does moveres micro-steps of f = 1/moveres
## of the 5 ms frame (drop/rise divided by moveres too).
## Caller sets jumpnext/trycrouch/k_up/k_down before the call.
func move_step(curtime_ms: float, sim_ms: float, p_move: float, p_strafe: float,
		p_trycrouch: bool, p_k_up: bool = false, p_k_down: bool = false, moveres: int = 1) -> void:
	now_ms = sim_ms
	_curtime = curtime_ms
	just_landed_ms = 0.0
	just_jumped = false
	just_crouched = false
	just_uncrouched = false
	if not alive:
		return
	move = p_move
	strafe = p_strafe
	k_up = p_k_up
	k_down = p_k_down
	trycrouch = p_trycrouch
	var ct: float = curtime_ms
	var water: bool = map.waterlevel > o.z - 0.5
	var timeinair0: float = timeinair
	var mv: float = 0.0 if (onladder and not onfloor and move == -1.0) else move
	var chspeed: float = 0.4 if (onfloor or onladder or not crouchedinair) else 1.0
	var crouching_now: bool = crouching or (eyeheight < maxeyeheight and eyeheight > 1.1)
	var speed: float = ct / (2000.0 if water else 1000.0) * maxspeed * (chspeed if crouching_now else 1.0)
	var friction: float = 20.0 if water else (6.0 if onfloor else (1.5 if onladder else 30.0))
	var fpsfric: float = maxf(friction / ct * 20.0, 1.0)
	var yaw_rad: float = deg_to_rad(yaw)
	var dx: float = mv * cos(yaw_rad - PI * 0.5)
	var dy: float = mv * sin(yaw_rad - PI * 0.5)
	var dz := 0.0
	if water:
		var cp: float = cos(deg_to_rad(pitch))
		dx *= cp
		dy *= cp
		dz = mv * sin(deg_to_rad(pitch))
	dx += strafe * cos(yaw_rad - PI)
	dy += strafe * sin(yaw_rad - PI)
	var curfullspeed: float = sqrt(dx * dx + dy * dy)
	vel = (vel * (fpsfric - 1.0) + Vector3(dx, dy, dz)) / fpsfric
	# AC physics.cpp computes d = vel * speed BEFORE the jump/ladder branch; a jump impulse
	# (vel.z = 2) and double-jump scaling therefore take effect on the next tick.
	var d: Vector3 = vel * speed

	if onladder:
		var climbspeed := 1.0
		if is_bot and alive:
			vel.z = climbspeed
		elif is_player and alive:
			if k_up and move > 0.0:
				vel.z = climbspeed
			elif k_down and move < 0.0:
				vel.z = -climbspeed
		timeinair = 0.0
	else:
		if onfloor or water:
			if jumpnext:
				jumpnext = false
				just_jumped = true
				var doublejump: bool = lastjump > 0.0 and now_ms - lastjump < 250.0 and strafe != 0.0 and (o.z - eyeheight - lastjumpheight) > 0.2
				lastjumpheight = o.z - eyeheight
				vel.z = 2.0
				if doublejump and curfullspeed > 0.1:
					vel *= 1.25 / maxf(Vector2(vel.x, vel.y).length() / curfullspeed, 1.0)
				if water:
					vel.x /= 8.0
					vel.y /= 8.0
				lastjump = now_ms
			timeinair = 0.0
			crouchedinair = false
		else:
			timeinair += ct
			if trycrouch and not crouching and not crouchedinair:
				vel.z += 0.3
				crouchedinair = true

	var gravity := 20.0
	var dropf: float = (gravity - 1.0) + timeinair / 15.0
	if water:
		dropf = 5.0
		timeinair = 0.0
	if onladder:
		dropf = 0.0
		timeinair = 0.0
	var drop: float = dropf * ct / gravity / 100.0 / float(moveres)
	var rise: float = speed / float(moveres) / 1.2

	# physics.cpp moveplayer(): loopi(moveres) discrete collision steps and slides.
	var oldorigin := o
	var collided := false
	var f: float = 1.0 / float(moveres)
	for i in moveres:
		var o_null := o
		o.x += f * d.x
		o.y += f * d.y
		o.z += f * d.z
		_hit_player_actor = null
		if not collide(false, drop, rise):
			continue
		var cs1: int = _corner_surface
		var o_trying := o
		if cs1 == 0:
			var collx := 0
			var colly := 0
			o.x = o_null.x
			if collide(false, drop, rise):
				collx = _corner_surface
			o = o_trying
			o.y = o_null.y
			if collide(false, drop, rise):
				colly = _corner_surface
			cs1 = collx | colly
			if (cs1 & 3) == 3:
				cs1 = 0
			o = o_trying
		collided = true
		if _hit_player_actor != null:
			var om = _actor_motion(_hit_player_actor)
			if om != null:
				var dr := Vector2(om.o.x - o.x, om.o.y - o.y)
				var invdist: float = 1.0 / maxf(dr.length(), 0.0001)
				var dot: float = dr.x * d.x + dr.y * d.y
				var push: float = dot * 1.1 * invdist if invdist < 10.0 else dot * 11.0
				o.x -= f * d.x * push
				o.y -= f * d.y * push
				# physics.cpp moveplayer: bots get a yaw nudge on first contact (i == 0).
				if i == 0 and is_bot:
					yaw += 2.0 if (dr.x * d.y - dr.y * d.x) > 0.0 else -2.0
				if not collide(false, drop, rise):
					continue
				o.x += f * d.x * push
				o.y += f * d.y * push
		# the desired direction didn't work
		o.x = o_null.x
		o.y = o_null.y
		var o_nullxy := o
		# try sliding along a corner wall
		if cs1 != 0:
			var ct2f: float = -1.0 if (cs1 & 2) != 0 else 1.0
			var diag: float = absf(d.x + ct2f * d.y) * 0.5
			var vdx: float = diag if (d.y * ct2f + d.x >= 0.0) else -diag
			var vdy: float = diag if (d.x * ct2f + d.y >= 0.0) else -diag
			var ff: float = f / (42.0 if (cs1 & 4) != 0 else 333.0)
			o.x += f * vdx - ff * d.x
			o.y += f * vdy - ff * d.y
			if not collide(false, drop, rise):
				d.x = vdx
				d.y = vdy
				continue
			o = o_nullxy
		# try slide along y axis
		o.y = o_trying.y
		if not collide(false, drop, rise):
			d.x = 0.0
			continue
		o = o_nullxy
		# try x axis
		o.x = o_trying.x
		if not collide(false, drop, rise):
			d.y = 0.0
			continue
		o = o_nullxy
		# try just dropping down
		if not collide(false, drop, rise):
			d.x = 0.0
			d.y = 0.0
			continue
		o = o_null
		break
	_finish_move(oldorigin, collided, ct, timeinair0, moveres, water)


func _finish_move(oldorigin: Vector3, _collided: bool, ct: float, timeinair0: float, moveres: int = 1, water: bool = false) -> void:
	stuck = oldorigin == o
	# Landing sound (physics.cpp moveplayer: timeinair > 200 && !timeinair && inwater == water).
	just_landed_ms = timeinair0 if (timeinair0 > 200.0 and timeinair == 0.0 and inwater == water) else 0.0
	# Roll (physics.cpp moveplayer; maxroll cvar default ROLLMOVDEF 0 => movroll stays 0).
	const MAXROLL := 0.0
	var iir: float = 1.0 + sqrt(ct) / 25.0
	if strafe == 0.0:
		movroll /= iir
	else:
		movroll = clampf(movroll + strafe * ct / -30.0, -MAXROLL, MAXROLL)
	effroll /= iir
	roll = movroll + effroll
	# Smooth pitch.
	var fric: float = 6.0 / ct * 20.0
	pitch += pitchvel * (ct / 1000.0) * maxspeed * (0.75 if crouching else 1.0)
	pitchvel *= (fric - 3.0) / fric
	if pitchvel < 0.05 and pitchvel > 0.001:
		pitchvel -= recoilbackfade / 100.0
	if pitchvel != 0.0:
		fix_camera_range()
	# Water transition (physics.cpp moveplayer uses the water flag from the start of the move).
	if not inwater and water and is_player:
		vel.z = 0.0
	inwater = water
	# physics.cpp moveplayer tail (lines 767-772): updatecrouch() then resizephysent() every
	# moveplayer call for players/bots (even when the key state is unchanged).
	if crouching != trycrouch:
		crouching = trycrouch
		eyeheightvel = -0.6 if trycrouch else 0.6
		if trycrouch:
			just_crouched = true
		else:
			just_uncrouched = true
	_resize_physent(ct, maxeyeheight * 3.0 / 4.0, maxeyeheight, moveres)


## clientgame.cpp gotoplayerstart() + physics.cpp entinmap().
func enter_map_at(eye_x: float, eye_y: float, eye_z: float, p_yaw: float) -> void:
	o = Vector3(eye_x, eye_y, eye_z)
	yaw = p_yaw
	pitch = 0.0
	roll = 0.0
	movroll = 0.0
	effroll = 0.0
	eyeheight = maxeyeheight
	eyeheightvel = 0.0
	crouching = false
	trycrouch = false
	crouchedinair = false
	vel = Vector3.ZERO
	onfloor = true
	timeinair = 0.0
	jumpnext = false
	var orig := o
	for i in 100:
		if i > 0:
			var dx: float = float((randi() % 21) - 10) / 10.0 * float(i)
			var dy: float = float((randi() % 21) - 10) / 10.0 * float(i)
			o = Vector3(orig.x + dx, orig.y + dy, orig.z)
		if not collide(true, 0.0, 0.0):
			return
		o = orig
