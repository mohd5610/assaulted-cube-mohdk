class_name Pathfinder
extends RefCounted
## Grid A* for bots. Bots move cell to cell (4 directions) with step limits: a step down
## of up to 4 cubes, a step up of 1 cube, and a +2 step as a costly jump edge (bots jump
## onto floor-2 boxes and the raised platform, see Bot._should_jump_for_path).

const JUMP_COST := 30   # extra cost of a +2 step; walking around is preferred when short

## A player or bot is 1.1 cubes wide and walks cell centres, so its 2.2-cube box covers the
## whole 3x3 footprint: a cell centre next to a blocking cell is out of reach. A neighbour
## blocks at a cell's own floor when it is not walkable, or when its floor is more than
## 1.26 cubes higher (physics.cpp collide(): step limit; a 2-cube box edge blocks walking).
static func _blocks(map: ACMap, cx: int, cy: int, floor_level: float) -> bool:
	if not map.is_walkable(cx, cy):
		return true
	return float(map.floors[map.idx_of(cx, cy)]) - floor_level > 1.26


## Number of the 8 neighbours that block an actor standing in cell (cx, cy).
static func wall_neighbors(map: ACMap, cx: int, cy: int) -> int:
	var blocked := 0
	var fl: float = map.floor_at(cx, cy)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			if _blocks(map, cx + dx, cy + dy, fl):
				blocked += 1
	return blocked


## True when an actor centre (radius 1.1) can stand on this cell centre: the cell is
## walkable, no neighbour blocks it, and (when from_floor is given) the cell is not more
## than one cube above the floor the actor walks on.
static func standable(map: ACMap, cx: int, cy: int, from_floor := -1000.0) -> bool:
	if not map.is_walkable(cx, cy):
		return false
	if from_floor > -999.0 and float(map.floors[map.idx_of(cx, cy)]) - from_floor > 1.0:
		return false
	return wall_neighbors(map, cx, cy) == 0


static func find_path(map: ACMap, start: Vector2i, goal: Vector2i, max_expansions := 6000) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not map.is_walkable(goal.x, goal.y):
		return result
	if not map.is_walkable(start.x, start.y):
		return result
	if start == goal:
		result.append(goal)
		return result
	var ssize := map.ssize
	var start_i := start.y * ssize + start.x
	var goal_i := goal.y * ssize + goal.x
	var open: Array = []
	var g := {start_i: 0}
	var came := {}
	var closed := {}
	var h0 := absi(start.x - goal.x) + absi(start.y - goal.y)
	_heap_push(open, [h0, start_i])
	var expansions := 0
	while not open.is_empty() and expansions < max_expansions:
		var top: Array = _heap_pop(open)
		var cur_i: int = top[1]
		if closed.has(cur_i):
			continue
		closed[cur_i] = true
		expansions += 1
		if cur_i == goal_i:
			var rev: Array[Vector2i] = []
			var c := goal_i
			while c != start_i:
				rev.append(Vector2i(c % ssize, floori(float(c) / float(ssize))))
				c = int(came[c])
			rev.reverse()
			return rev
		var cx := cur_i % ssize
		var cy := floori(float(cur_i) / float(ssize))
		var cur_g: int = g[cur_i]
		var cur_floor: int = map.floors[cur_i]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if not map.is_walkable(nx, ny):
				continue
			var ni := ny * ssize + nx
			if closed.has(ni):
				continue
			var nf: int = map.floors[ni]
			if nf - cur_floor > 2:
				# collide() blocks steps above 1.26 cubes: a +2 ledge needs a jump.
				continue
			if cur_floor - nf > 4:
				continue
			# Clearance penalty: keep a full cell between the path and blocking neighbours
			# (walls, corners, box/platform edges) whenever a route exists.
			var ng: int = cur_g + 1 + (2 if nf != cur_floor else 0) + 8 * wall_neighbors(map, nx, ny) + (JUMP_COST if nf - cur_floor > 1 else 0)
			if not g.has(ni) or ng < int(g[ni]):
				g[ni] = ng
				came[ni] = cur_i
				var h := absi(nx - goal.x) + absi(ny - goal.y)
				_heap_push(open, [ng + h, ni])
	return result


## Nearest cell an actor can stand on (full 1.1-cube clearance). When from_floor is given,
## cells more than one cube above that floor are skipped (a bot can not walk up +2 boxes or
## a raised platform). Falls back to the nearest walkable cell when no clear cell is in range.
static func nearest_walkable(map: ACMap, cell: Vector2i, radius := 3, from_floor := -1000.0) -> Vector2i:
	if standable(map, cell.x, cell.y, from_floor):
		return cell
	var best := Vector2i(-1, -1)
	var best_d := 1.0e12
	for r in range(1, radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				if not standable(map, cell.x + dx, cell.y + dy, from_floor):
					continue
				var d := dx * dx + dy * dy
				if d < best_d:
					best_d = d
					best = Vector2i(cell.x + dx, cell.y + dy)
		if best.x >= 0:
			return best
	if map.is_walkable(cell.x, cell.y) and (from_floor <= -999.0 or float(map.floor_at(cell.x, cell.y)) - from_floor <= 1.0):
		return cell
	for r in range(1, radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var nx: int = cell.x + dx
				var ny: int = cell.y + dy
				if map.is_walkable(nx, ny) and (from_floor <= -999.0 or float(map.floor_at(nx, ny)) - from_floor <= 1.0):
					return Vector2i(nx, ny)
	return Vector2i(-1, -1)


static func _heap_push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if int(heap[p][0]) <= int(heap[i][0]):
			break
		var t = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p


static func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		var n := heap.size()
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var smallest := i
			if l < n and int(heap[l][0]) < int(heap[smallest][0]):
				smallest = l
			if r < n and int(heap[r][0]) < int(heap[smallest][0]):
				smallest = r
			if smallest == i:
				break
			var t = heap[i]
			heap[i] = heap[smallest]
			heap[smallest] = t
			i = smallest
	return top
