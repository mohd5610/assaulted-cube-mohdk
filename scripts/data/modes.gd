class_name Modes
extends RefCounted
## Game modes (from AC protocol.h GMODE list) with single-player rule flags.

const TEAM_NAMES := ["CLA", "RVSF"]
const TEAM_COLORS := [Color(0.36, 0.62, 1.0), Color(1.0, 0.42, 0.36)]

const DATA := [
	{
		"id": "dm", "name": "Deathmatch", "team": false, "rounds": false,
		"no_items": false, "no_primary": false, "knife_only": false, "osok": false,
		"survivor": false, "flags": "", "score_limit": 20, "time_limit": 600,
		"desc": "Free-for-all. Every weapon and pickup. First to the frag limit wins."
	},
	{
		"id": "tdm", "name": "Team Deathmatch", "team": true, "rounds": false,
		"no_items": false, "no_primary": false, "knife_only": false, "osok": false,
		"survivor": false, "flags": "", "score_limit": 20, "time_limit": 600,
		"desc": "CLA vs RVSF. No friendly fire. Team with the most frags wins."
	},
	{
		"id": "surv", "name": "Survivor", "team": false, "rounds": true,
		"no_items": true, "no_primary": false, "knife_only": false, "osok": false,
		"survivor": true, "flags": "", "score_limit": 5, "time_limit": 600,
		"desc": "Round mode, free-for-all. 100 armour and 2 grenades. No pickups. Last alive wins the round."
	},
	{
		"id": "tsurv", "name": "Team Survivor", "team": true, "rounds": true,
		"no_items": true, "no_primary": false, "knife_only": false, "osok": false,
		"survivor": true, "flags": "", "score_limit": 5, "time_limit": 600,
		"desc": "Round mode, teams. 100 armour and 2 grenades. Eliminate the other team to win the round."
	},
	{
		"id": "ctf", "name": "Capture the Flag", "team": true, "rounds": false,
		"no_items": false, "no_primary": false, "knife_only": false, "osok": false,
		"survivor": false, "flags": "ctf", "score_limit": 5, "time_limit": 600,
		"desc": "Steal the enemy flag and bring it to your base while your own flag is home. Dropped flags return in 30 s."
	},
	{
		"id": "pf", "name": "Pistol Frenzy", "team": false, "rounds": false,
		"no_items": false, "no_primary": true, "knife_only": false, "osok": false,
		"survivor": false, "flags": "", "score_limit": 20, "time_limit": 600,
		"desc": "Free-for-all without primary weapons. Pistols, akimbo, grenades and knife only."
	},
	{
		"id": "tpf", "name": "Team Pistol Frenzy", "team": true, "rounds": false,
		"no_items": false, "no_primary": true, "knife_only": false, "osok": false,
		"survivor": false, "flags": "", "score_limit": 20, "time_limit": 600,
		"desc": "Team Pistol Frenzy. No primaries, no friendly fire."
	},
	{
		"id": "lss", "name": "Last Swiss Standing", "team": false, "rounds": true,
		"no_items": true, "no_primary": true, "knife_only": true, "osok": false,
		"survivor": false, "flags": "", "score_limit": 5, "time_limit": 600,
		"desc": "Round mode, free-for-all. Knife only, no pickups. Last alive wins the round."
	},
	{
		"id": "tlss", "name": "Team Last Swiss Standing", "team": true, "rounds": true,
		"no_items": true, "no_primary": true, "knife_only": true, "osok": false,
		"survivor": false, "flags": "", "score_limit": 5, "time_limit": 600,
		"desc": "Round mode, teams. Knife only, no pickups. Last team alive wins the round."
	},
	{
		"id": "osok", "name": "One Shot One Kill", "team": false, "rounds": false,
		"no_items": true, "no_primary": true, "knife_only": false, "osok": true,
		"survivor": false, "flags": "", "score_limit": 20, "time_limit": 600,
		"desc": "Free-for-all. Sniper and knife only, 1 health, no pickups."
	},
	{
		"id": "tosok", "name": "Team One Shot One Kill", "team": true, "rounds": false,
		"no_items": true, "no_primary": true, "knife_only": false, "osok": true,
		"survivor": false, "flags": "", "score_limit": 20, "time_limit": 600,
		"desc": "Teams. Sniper and knife only, 1 health, no pickups."
	},
	{
		"id": "htf", "name": "Hunt the Flag", "team": true, "rounds": false,
		"no_items": false, "no_primary": false, "knife_only": false, "osok": false,
		"survivor": false, "flags": "htf", "score_limit": 10, "time_limit": 600,
		"desc": "Your team flag is given to a carrier. Kill the carrier, then touch the dropped flag to score (double if you carry yours)."
	},
	{
		"id": "ktf", "name": "Keep the Flag", "team": false, "rounds": false,
		"no_items": false, "no_primary": false, "knife_only": false, "osok": false,
		"survivor": false, "flags": "ktf", "score_limit": 10, "time_limit": 600,
		"desc": "Free-for-all. Grab the active flag and hold it for 15 s to score. Flags swap after each score."
	},
	{
		"id": "tktf", "name": "Team Keep the Flag", "team": true, "rounds": false,
		"no_items": false, "no_primary": false, "knife_only": false, "osok": false,
		"survivor": false, "flags": "ktf", "score_limit": 10, "time_limit": 600,
		"desc": "Teams. Hold the active flag for 15 s to score for your team. Flags swap after each score."
	},
]


static func get_mode(id: String) -> Dictionary:
	for m in DATA:
		if str(m.id) == id:
			return m
	return DATA[0]


static func index_of(id: String) -> int:
	for i in DATA.size():
		if str(DATA[i].id) == id:
			return i
	return 0


static func build(id: String, score_limit: int = -1, time_limit: int = -1) -> Dictionary:
	var m: Dictionary = get_mode(id).duplicate(true)
	if score_limit > 0:
		m["score_limit"] = score_limit
	if time_limit > 0:
		m["time_limit"] = time_limit
	return m


static func mode_names() -> Array:
	var out: Array = []
	for m in DATA:
		out.append(str(m.name))
	return out


static func uses_ffa_spawns(m: Dictionary) -> bool:
	if not bool(m.get("team", false)):
		return true
	return str(m.get("flags", "")) == "ktf"
