class_name CaptureRunner
extends Node
## Debug helper: runs a match in a real window, saves PNG screenshots and quits.
## Usage: godot --path . -- --capture --capture-dir=/tmp/acshots

var _outdir := "user://"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture-dir="):
			_outdir = a.substr(14)
	call_deferred("_run")


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("CAPTURE failed (no image): ", file_name)
		return
	var path := _outdir.path_join(file_name)
	var err := img.save_png(path)
	print("CAPTURE ", path, " ", img.get_width(), "x", img.get_height(), " err=", err)


func _run() -> void:
	var main := get_parent() as AcMain
	await _wait(30)
	await _save("shot_menu.png")
	main.menu.show_page("play")
	await _wait(4)
	await _save("shot_menu_play.png")
	main.menu.show_page("main")
	main.start_match({"mode_id": "tdm", "map_id": "ac_godot_arena", "primary_key": "assault", "bots": 5, "skill": 1, "score_limit": 20, "time_limit": 600})
	await _wait(120)
	var p: Player = main.player
	p.aim_yaw += 0.35
	await _wait(10)
	await _save("shot_game.png")
	Input.action_press("scoreboard")
	await _wait(6)
	await _save("shot_scoreboard.png")
	Input.action_release("scoreboard")
	await _wait(3)
	# sniper scoped view
	main.start_match({"mode_id": "dm", "map_id": "ac_godot_depot", "primary_key": "sniper", "bots": 5, "skill": 1, "score_limit": 20, "time_limit": 600})
	await _wait(60)
	p = main.player
	p.try_scope(true)
	await _wait(20)
	await _save("shot_scope.png")
	p.try_scope(false)
	await _wait(4)
	# pause overlay
	main.pause_game()
	await _wait(6)
	await _save("shot_pause.png")
	main.resume_game()
	await _wait(3)
	# CTF with flags
	main.start_match({"mode_id": "ctf", "map_id": "ac_godot_dunes", "primary_key": "subgun", "bots": 5, "skill": 1, "score_limit": 5, "time_limit": 600})
	await _wait(90)
	p = main.player
	p.aim_yaw += 0.5
	await _wait(8)
	await _save("shot_ctf.png")
	get_tree().quit(0)
