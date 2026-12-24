extends Node
## Phase 5 dev-only probe: map loading, MD3 viewmodel animation and MD2 bot animation CPU cost.
## Run: godot --headless --path . res://tools/p5_perf_probe.tscn
## Headless: measures script-side CPU work only (no GPU upload or presentation).

const MAP_DIR := "res://assets/maps"


func _ready() -> void:
	await _run()
	get_tree().quit()


func _run() -> void:
	# ---- Map loading (all .acmap files in the project). ----
	var files: Array[String] = []
	var d := DirAccess.open(MAP_DIR)
	if d != null:
		for f in d.get_files():
			if f.ends_with(".acmap"):
				files.append(f)
	files.sort()
	var total_ms := 0.0
	var max_ms := 0.0
	var max_file := ""
	var cells_total := 0
	for f in files:
		var t0: int = Time.get_ticks_usec()
		var m := ACMap.new()
		var ok: bool = m.load_file(MAP_DIR + "/" + f)
		var el: float = float(Time.get_ticks_usec() - t0) / 1000.0
		if not ok:
			print("PERF MAPLOAD_FAIL ", f)
			continue
		total_ms += el
		cells_total += m.types.size()
		if el > max_ms:
			max_ms = el
			max_file = f
		if f == "ac_desert.acmap":
			print("PERF MAPLOAD ac_desert ms=", snappedf(el, 0.01), " cells=", m.types.size(), " spawns=", m.spawns.size(), " mapmodels=", m.mapmodels.size(), " lights=", m.lights.size())
	print("PERF MAPLOAD_ALL count=", files.size(), " total_ms=", snappedf(total_ms, 0.01), " avg_ms=", snappedf(total_ms / maxf(1.0, float(files.size())), 0.01), " max_ms=", snappedf(max_ms, 0.01), " max_file=", max_file, " cells_total=", cells_total)

	# ---- Game scene startup on ac_desert with 4 bots. ----
	var settings: Node = get_tree().root.get_node("Settings")
	settings.set("map_name", "ac_desert")
	settings.set("bot_count", 4)
	var t_gs: int = Time.get_ticks_usec()
	var gs: Node = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(gs)
	var build_ms: float = float(Time.get_ticks_usec() - t_gs) / 1000.0
	await get_tree().process_frame
	await get_tree().process_frame
	print("PERF GAME_BUILD ac_desert_bots4 ms=", snappedf(build_ms, 0.01), " nodes=", _count_nodes(gs))

	# ---- MD3 viewmodel animation. ----
	var p: Player = gs.get("player") as Player
	if p != null and not p._slot_info.is_empty():
		var info: Dictionary = p._slot_info[0]
		var node: Node3D = info.get("node") as Node3D
		var anims: Dictionary = info.get("anims", {}) as Dictionary
		var shoot: Dictionary = anims.get("gun shoot", {"frame": 0, "range": 1, "speed": 40.0}) as Dictionary
		var fstart: int = int(shoot.get("frame", 0))
		var frange: int = maxi(1, int(shoot.get("range", 1)))
		if node != null:
			# warm-up
			for i in 200:
				MD3Loader.apply_anim(node, fstart + (i % frange), fstart + ((i + 1) % frange), 0.5)
			var n := 4000
			var t0: int = Time.get_ticks_usec()
			for i in n:
				MD3Loader.apply_anim(node, fstart + (i % frange), fstart + ((i + 1) % frange), float(i % 10) / 10.0)
			var us_per: float = float(Time.get_ticks_usec() - t0) / float(n)
			var t1: int = Time.get_ticks_usec()
			for i in 500:
				var _tag: Variant = MD3Loader.sample_tag(node, str((info.get("emit", {}) as Dictionary).get("tag", "tag_muzzle")), fstart, fstart + 1, 0.5)
			var us_tag: float = float(Time.get_ticks_usec() - t1) / 500.0
			print("PERF MD3_APPLY_ANIM viewmodel_assault us_per_call=", snappedf(us_per, 0.001), " range=", frange, " sample_tag_us=", snappedf(us_tag, 0.001))
			# Full player view update path (camera, viewmodel transform, bounce, anim, tag).
			if p.has_method("_update_viewmodel"):
				for i in 100:
					p._update_viewmodel(0.016)
				var n2 := 2000
				var t2: int = Time.get_ticks_usec()
				for i in n2:
					p._update_viewmodel(0.016)
				print("PERF PLAYER_UPDATE_VIEWMODEL us_per_call=", snappedf(float(Time.get_ticks_usec() - t2) / float(n2), 0.001))

	# ---- MD2 bot animation. ----
	var bots: Array = gs.get("bots") as Array
	if not bots.is_empty():
		var b: Bot = bots[0] as Bot
		var now0: float = float(gs.get("sim_ms"))
		for i in 200:
			b._update_visual(now0 + float(i) * 8.0)
		var nb := 4000
		var tb: int = Time.get_ticks_usec()
		for i in nb:
			b._update_visual(now0 + float(i) * 8.0)
		var us_bot: float = float(Time.get_ticks_usec() - tb) / float(nb)
		# Moving state (RUN|LOOP) as well.
		b._move = 1.0
		b.motion.onfloor = true
		b._lastpain_ms = -100000.0
		b._lastaction_ms = -100000.0
		for i in 100:
			b._update_visual(now0 + float(i) * 8.0)
		var tb2: int = Time.get_ticks_usec()
		for i in nb:
			b._update_visual(now0 + float(i) * 8.0)
		var us_bot_moving: float = float(Time.get_ticks_usec() - tb2) / float(nb)
		b._move = 0.0
		print("PERF MD2_UPDATE_VISUAL bots=", bots.size(), " idle_us_per_call=", snappedf(us_bot, 0.001), " run_us_per_call=", snappedf(us_bot_moving, 0.001))

	# ---- Bot AI tick (sim) cost. ----
	if not bots.is_empty():
		var b2: Bot = bots[0] as Bot
		var nsim := 2000
		var ts: int = Time.get_ticks_usec()
		for i in nsim:
			b2.sim_tick(1.6, float(i) * 5.0)
		print("PERF BOT_SIM_TICK us_per_call=", snappedf(float(Time.get_ticks_usec() - ts) / float(nsim), 0.001))

	# ---- Memory. ----
	var st := FileAccess.open("/proc/self/status", FileAccess.READ)
	if st != null:
		while not st.eof_reached():
			var line := st.get_line()
			if line.begins_with("VmRSS:") or line.begins_with("VmHWM:"):
				print("PERF MEM ", line.strip_edges())


func _count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count_nodes(ch)
	return c
