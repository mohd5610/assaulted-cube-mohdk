extends Node
## "Net" autoload: phase-2 networking stub. Offline single-player never depends on it.
##
## Phase-2 plan (ENetMultiplayerPeer):
##   1. host_game(port): create ENetMultiplayerPeer.create_server(port, max_clients), assign multiplayer.multiplayer_peer.
##   2. join_game(addr, port): create_client(addr, port), wait for connected_to_server.
##   3. Server is authoritative for Combatant.try_shoot / take_damage, Main._on_combatant_died,
##      FlagManager scoring, Pickup consume/respawn, spawn and round flow.
##   4. Each of those call sites is already centralized (Main, Combatant, FlagManager, Pickup),
##      so an RPC wrapper can be added there without touching gameplay logic.
##   5. Send state snapshots (position, yaw, pitch, health, weapon, ammo) at 20 Hz and
##      reliable events (fire, hit, death, pickup, flag, round) as needed.
## Single-player calls Net.send_event() which only emits a local signal.

signal peer_event(event: String, data: Dictionary)

var enabled := false
var is_host := false
var local_peer_id := 1
var _peer: ENetMultiplayerPeer = null


func host_game(_port: int = 28765) -> int:
	push_warning("Net: online play is a phase-2 feature in this build (single-player only).")
	return ERR_UNAVAILABLE


func join_game(_address: String = "127.0.0.1", _port: int = 28765) -> int:
	push_warning("Net: online play is a phase-2 feature in this build (single-player only).")
	return ERR_UNAVAILABLE


func close() -> void:
	if _peer != null:
		_peer.close()
		_peer = null
	enabled = false
	is_host = false


func is_online() -> bool:
	return enabled


func send_event(event: String, data: Dictionary = {}) -> void:
	# Phase-2 hook: if enabled, broadcast via rpc("_rpc_event", event, data) and return.
	peer_event.emit(event, data)
