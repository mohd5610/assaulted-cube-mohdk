extends Node
## Bot behaviour probe: runs a full bot match on the current Settings.map_name map at
## max speed (direct 200 Hz ticks, no rendering) and prints per-second bot state plus a
## summary (time in each state, stuck time, frags, shots).
## Run: godot --headless --path . res://tools/bot_probe.tscn -- --secs=60 --bots=4 --seed=1
## Optional: --map=dev_test_map

var _fails := 0


func _ready() -> void:
	_run()


func _arg(name: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="):
			return a.substr(name.length() + 3)
	return def


func _run() -> void:
	var secs: int = int(_arg("secs", "60"))
	var nbots: int = int(_arg("bots", "4"))
	var m: String = _arg("map", str(Settings.map_name))
	seed(int(_arg("seed", "1")))
	Settings.map_name = m
	Settings.bot_count = nbots
	var gs = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(gs)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().physics_frame
	gs.set_physics_process(false)
	gs.frag_limit = 1000000  # keep the probe match running past the normal frag limit
	var bots: Array = gs.bots
	print("PROBE map=%s bots=%d secs=%d" % [str(gs.map.map_name), bots.size(), secs])
	var state_sec := {}
	var stuck_sec := {}
	var prev := {}
	var stuck_events: Array = []
	for b in bots:
		state_sec[b] = {"combat": 0, "hunt": 0, "wander": 0, "dead": 0}
		stuck_sec[b] = 0
		b.shots_total = 0
		b.jumps_made = 0
		b.pickups_taken = 0
		prev[b] = b.position
	var ticks: int = secs * 200
	for t in range(ticks):
		gs._sim_tick(5.0)
		if (t + 1) % 200 != 0:
			continue
		var now_s: int = (t + 1) / 200
		for b in bots:
			var st := "dead"
			if b.alive:
				if b._see_target and b._target_actor != null:
					st = "combat"
				elif b._hunting:
					st = "hunt"
				else:
					st = "wander"
			state_sec[b][st] += 1
			var moved: float = b.position.distance_to(prev[b])
			var intended: bool = (not is_zero_approx(b._ai_move)) or (not is_zero_approx(b._ai_strafe))
			if b.alive and intended and moved < 0.25:
				stuck_sec[b] += 1
				if stuck_events.size() < 40:
					var p: Vector3 = b.motion.o
					var sx: int = 1 if b._ai_move > 0.1 else (-1 if b._ai_move < -0.1 else 0)
					var blocking := []
					# Cells around the bot that are not walkable or are higher steps.
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var cx: int = floori(p.x) + d.x
						var cy: int = floori(p.y) + d.y
						if not gs.map.is_walkable(cx, cy):
							blocking.append("solid/short@%d,%d" % [cx, cy])
						elif gs.map.floor_at(cx, cy) - gs.map.floor_at(floori(p.x), floori(p.y)) > 1.26:
							blocking.append("step+@%d,%d" % [cx, cy])
					stuck_events.append("t=%d %s(%s) ac=(%.2f,%.2f,%.2f) state=%s move=%.2f strafe=%.2f yaw=%.0f goal=%s path=%d/%d blocking=%s" % [now_s, b.bot_name, b.team, p.x, p.y, p.z, st, b._ai_move, b._ai_strafe, b._yaw, str(b.goal_cell), b.path_index, b.path.size(), str(blocking)])
			var tgt := "-"
			if b._target_actor != null:
				tgt = str(b._target_actor.bot_name) if b._target_actor is Bot else "player"
			print("t=%d %s(T%d) %s hp=%d pos=(%.1f,%.1f) moved=%.2f%s tgt=%s mag=%d shots=%d hunt=%s" % [now_s, b.bot_name, b.team, st, b.health, b.motion.o.x, b.motion.o.y, moved, " INTENDED" if (b.alive and intended) else "", tgt, b.mag_count, b._shots_fired, str(b._hunt_ac) if b._hunting else "-"])
			prev[b] = b.position
		print("t=%d PLAYER %s hp=%d pos=(%.1f,%.1f)" % [now_s, "alive" if gs.player.alive else "dead", gs.player.health if gs.player.alive else 0, gs.player.motion.o.x, gs.player.motion.o.y])
	print("---- STUCK EVENTS ----")
	for e in stuck_events:
		print(e)
	print("---- SUMMARY ----")
	var tf: Array = gs.team_frags()
	print("TEAM FRAGS cla=%d rvsf=%d player_score=%d player_deaths=%d match_time=%.0f round_over=%s" % [tf[0], tf[1], gs.player_score, gs.player_deaths, gs.match_time, str(gs.round_over)])
	for b in bots:
		var ss: Dictionary = state_sec[b]
		print("BOT %s(T%d) frags=%d deaths=%d shots=%d jumps=%d picks=%d stuck_sec=%d combat=%d hunt=%d wander=%d dead=%d" % [b.bot_name, b.team, b.score, b.deaths, b.shots_total, b.jumps_made, b.pickups_taken, stuck_sec[b], ss["combat"], ss["hunt"], ss["wander"], ss["dead"]])
	print("PROBE DONE")
	get_tree().quit(0)
