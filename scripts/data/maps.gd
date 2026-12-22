class_name Maps
extends RefCounted
## Three grid arenas. Cell size 2 m. Chars:
## '#' wall 4.6 m, 'b' crate 1.7 m, 'B' container 3.1 m, 'c' low cover 1.0 m,
## 'S'/'s' team 0/1 spawns, '1'/'2' flag bases, '.' floor.

const CELL := 2.0
const DEFAULT_MAP := "ac_godot_arena"

const DATA := [
	{
		"id": "ac_godot_arena", "name": "Godot Arena", "wall": "wall_stone",
		"layout": [
			"#######################",
			"#.....#.........#.....#",
			"#..b..#..#...#..#..b..#",
			"#.....#...B.B...#.....#",
			"#.....#.........#.....#",
			"#..b...............b..#",
			"#.......b.c.c.b.......#",
			"#.S..c......b....c..s.#",
			"#.S.S......#......s.s.#",
			"#c.1....c..#..c....2.c#",
			"#.S.S......#......s.s.#",
			"#.S..c....b......c..s.#",
			"#.......b.c.c.b.......#",
			"#..b...............b..#",
			"#.....#.........#.....#",
			"#.....#...B.B...#.....#",
			"#..b..#..#...#..#..b..#",
			"#.....#.........#.....#",
			"#######################"
		],
		"pickups": [
			["health", 11, 2], ["health", 2, 16], ["health", 20, 16],
			["armour", 2, 3], ["armour", 20, 3], ["armour", 11, 16],
			["helmet", 7, 4], ["helmet", 15, 14],
			["clips", 6, 9], ["clips", 16, 9],
			["ammo", 11, 1], ["ammo", 11, 17],
			["grenade", 9, 9], ["grenade", 13, 9], ["grenade", 8, 2], ["grenade", 14, 16],
			["akimbo", 11, 4], ["akimbo", 11, 14]
		]
	},
	{
		"id": "ac_godot_depot", "name": "Godot Depot", "wall": "wall_bricks",
		"layout": [
			"#########################",
			"#.......................#",
			"#..####............###..#",
			"#..####BBB.....BBB.###..#",
			"#.S.........c.........s.#",
			"#.S......b............s.#",
			"#.b.S......BB.......s...#",
			"#..........BB...........#",
			"#...b...............b...#",
			"#1.S..c.b.c...c.b.c..s.2#",
			"#...b...............b...#",
			"#.......................#",
			"#...S......BB.......s.b.#",
			"#.S........BB..b......s.#",
			"#.S.........c.........s.#",
			"#..###.BBB.....BBB####..#",
			"#..###............####..#",
			"#.......................#",
			"#########################"
		],
		"pickups": [
			["health", 12, 2], ["health", 12, 17], ["health", 7, 6],
			["armour", 6, 5], ["armour", 18, 13], ["armour", 12, 8],
			["helmet", 9, 9], ["helmet", 15, 9],
			["clips", 12, 10], ["clips", 12, 3],
			["ammo", 8, 5], ["ammo", 16, 13],
			["grenade", 7, 9], ["grenade", 17, 9], ["grenade", 11, 11], ["grenade", 13, 7],
			["akimbo", 12, 1], ["akimbo", 12, 17]
		]
	},
	{
		"id": "ac_godot_dunes", "name": "Godot Dunes", "wall": "wall_stone",
		"layout": [
			"###########################",
			"#.........................#",
			"#B.......................B#",
			"#.........b.....b.....s...#",
			"#.S..####.........####....#",
			"#....####..c......####.s..#",
			"#.S..####...c.....####....#",
			"#..b...................b..#",
			"#........b................#",
			"#.........c.###...........#",
			"#.1..cSb....###....bsc..2.#",
			"#...........###.c.........#",
			"#................b........#",
			"#..b...................b..#",
			"#....####.....c...####..s.#",
			"#..S.####......c..####....#",
			"#....####.........####..s.#",
			"#...S.....b.....b.........#",
			"#B.......................B#",
			"#.........................#",
			"###########################"
		],
		"pickups": [
			["health", 13, 2], ["health", 13, 18], ["health", 9, 10],
			["armour", 3, 3], ["armour", 23, 17], ["armour", 17, 10],
			["helmet", 11, 9], ["helmet", 15, 11],
			["clips", 12, 7], ["clips", 14, 13],
			["ammo", 13, 6], ["ammo", 13, 14],
			["grenade", 9, 7], ["grenade", 17, 11], ["grenade", 12, 3], ["grenade", 14, 17],
			["akimbo", 13, 3], ["akimbo", 13, 17]
		]
	},
]


static func get_map(id: String) -> Dictionary:
	for m in DATA:
		if str(m.id) == id:
			return m
	return DATA[0]


static func index_of(id: String) -> int:
	for i in DATA.size():
		if str(DATA[i].id) == id:
			return i
	return 0


static func map_names() -> Array:
	var out: Array = []
	for m in DATA:
		out.append(str(m.name))
	return out


static func cell_to_world(cx: int, cz: int, cols: int, rows: int, cell: float = CELL) -> Vector3:
	return Vector3((float(cx) - float(cols - 1) * 0.5) * cell, 0.0, (float(cz) - float(rows - 1) * 0.5) * cell)
