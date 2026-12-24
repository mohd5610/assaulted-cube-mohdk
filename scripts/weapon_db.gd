class_name WeaponDB
extends RefCounted
## AssaultCube weapon tables, copied from source/src/server.h (guns[], ammostats[], powerupstats[]).
## All timings are milliseconds, angles in degrees, distances in cubes.

const KNIFE := 0
const PISTOL := 1
const CARBINE := 2
const SHOTGUN := 3
const SUBGUN := 4
const SNIPER := 5
const ASSAULT := 6
const GRENADE := 7
const AKIMBO := 8
const NUM := 9

const ORDER: Array[int] = [ASSAULT, PISTOL, KNIFE, CARBINE, SHOTGUN, SUBGUN, SNIPER, AKIMBO]
# AC config/resetbinds.cfg: 1 primary, 2 secondary, 3 grenades, 4 melee (5-8 unbound).
# KEY_1 is handled separately in player.gd because the primary weapon is dynamic.
const SELECT_KEYS := {
	KEY_2: PISTOL,
	KEY_3: GRENADE,
	KEY_4: KNIFE,
}

# guns[] from server.h: title, sound, reload_sound, reloadtime, attackdelay, damage, piercing,
# spread, recoil, mag, mKR (mdl_kick_rot), mKB (mdl_kick_back), reI (recoilincrease),
# reB (recoilbase), reM (maxrecoil), reF (recoilbackfade), push (pushfactor), auto
const DEFS := {
	KNIFE: {
		"title": "Knife", "model": "knife", "sound": "knife", "reload_sound": "",
		"reloadtime": 0, "attackdelay": 500, "damage": 50, "piercing": 100, "spread": 1,
		"recoil": 1, "mag": 1, "mKR": 0, "mKB": 0, "reI": 0, "reB": 0, "reM": 0, "reF": 0,
		"push": 1, "auto": false, "melee": true, "scope": false, "pellets": 1,
	},
	PISTOL: {
		"title": "Pistol", "model": "pistol", "sound": "usp", "reload_sound": "pistol_reload",
		"reloadtime": 1400, "attackdelay": 160, "damage": 18, "piercing": 0, "spread": 53,
		"recoil": 10, "mag": 10, "mKR": 6, "mKB": 5, "reI": 6, "reB": 35, "reM": 58, "reF": 125,
		"push": 1, "auto": false, "melee": false, "scope": false, "pellets": 1,
	},
	CARBINE: {
		"title": "TMP-M&A CB", "model": "carbine", "sound": "carbine", "reload_sound": "carbine_reload",
		"reloadtime": 1800, "attackdelay": 720, "damage": 60, "piercing": 40, "spread": 10,
		"recoil": 60, "mag": 10, "mKR": 4, "mKB": 4, "reI": 10, "reB": 60, "reM": 60, "reF": 150,
		"push": 1, "auto": false, "melee": false, "scope": false, "pellets": 1,
	},
	SHOTGUN: {
		"title": "V-19 CS", "model": "shotgun", "sound": "shotgun", "reload_sound": "shotgun_reload",
		"reloadtime": 2400, "attackdelay": 880, "damage": 1, "piercing": 0, "spread": 1,
		"recoil": 35, "mag": 7, "mKR": 9, "mKB": 9, "reI": 10, "reB": 140, "reM": 140, "reF": 125,
		"push": 1, "auto": false, "melee": false, "scope": false, "pellets": 63,
	},
	SUBGUN: {
		"title": "A-ARD/10 SMG", "model": "subgun", "sound": "sub", "reload_sound": "sub_reload",
		"reloadtime": 1650, "attackdelay": 80, "damage": 16, "piercing": 0, "spread": 45,
		"recoil": 15, "mag": 30, "mKR": 1, "mKB": 2, "reI": 5, "reB": 25, "reM": 50, "reF": 188,
		"push": 1, "auto": true, "melee": false, "scope": false, "pellets": 1,
	},
	SNIPER: {
		"title": "AD-81 SR", "model": "sniper", "sound": "sniper", "reload_sound": "sniper_reload",
		"reloadtime": 1950, "attackdelay": 1500, "damage": 82, "piercing": 25, "spread": 50,
		"recoil": 50, "mag": 5, "mKR": 4, "mKB": 4, "reI": 10, "reB": 85, "reM": 85, "reF": 100,
		"push": 1, "auto": false, "melee": false, "scope": true, "pellets": 1,
	},
	ASSAULT: {
		"title": "MTP-57 AR", "model": "assault", "sound": "auto", "reload_sound": "auto_reload",
		"reloadtime": 2000, "attackdelay": 120, "damage": 22, "piercing": 0, "spread": 18,
		"recoil": 30, "mag": 20, "mKR": 0, "mKB": 2, "reI": 3, "reB": 25, "reM": 50, "reF": 115,
		"push": 1, "auto": true, "melee": false, "scope": false, "pellets": 1,
	},
	GRENADE: {
		"title": "Grenades", "model": "grenade", "sound": "", "reload_sound": "",
		"reloadtime": 1000, "attackdelay": 650, "damage": 200, "piercing": 0, "spread": 1,
		"recoil": 1, "mag": 1, "mKR": 3, "mKB": 1, "reI": 0, "reB": 0, "reM": 0, "reF": 0,
		"push": 3, "auto": false, "melee": false, "scope": false, "pellets": 1,
	},
	AKIMBO: {
		"title": "Akimbo", "model": "pistol", "sound": "usp", "reload_sound": "pistol_akreload",
		"reloadtime": 1400, "attackdelay": 80, "damage": 18, "piercing": 0, "spread": 50,
		"recoil": 10, "mag": 20, "mKR": 6, "mKB": 5, "reI": 4, "reB": 15, "reM": 25, "reF": 115,
		"push": 1, "auto": true, "melee": false, "scope": false, "pellets": 1,
	},
}

# ammostats[]: add, start, max
const AMMO := {
	KNIFE: {"add": 1, "start": 1, "max": 1},
	PISTOL: {"add": 20, "start": 60, "max": 100},
	CARBINE: {"add": 15, "start": 30, "max": 30},
	SHOTGUN: {"add": 14, "start": 28, "max": 21},
	SUBGUN: {"add": 60, "start": 90, "max": 90},
	SNIPER: {"add": 10, "start": 20, "max": 15},
	ASSAULT: {"add": 40, "start": 60, "max": 60},
	GRENADE: {"add": 1, "start": 0, "max": 3},
	AKIMBO: {"add": 100, "start": 0, "max": 100},
}

# powerupstats[]: health, helmet, armour
const PICKUP_ADD := {"health": 33, "helmet": 25, "armour": 50}

# killmessages[headshot?][weapon]
const KILLMSG: Array = [
	["", "busted", "picked off", "peppered", "sprayed", "punctured", "shredded", "", "busted"],
	["slashed", "", "", "splattered", "", "headshot", "", "gibbed", ""],
]


static func def(id: int) -> Dictionary:
	return DEFS.get(id, DEFS[ASSAULT])


static func make_spawn_state(primary: int = ASSAULT) -> Dictionary:
	# entity.h spawnstate(): singleprimary stores: pistol full, primary full, everything else empty.
	var mag := {}
	var reserve := {}
	for id in range(NUM):
		mag[id] = 0
		reserve[id] = 0
	# pistol: start mag 10, reserve = start - mag = 50
	mag[PISTOL] = int(DEFS[PISTOL]["mag"])
	reserve[PISTOL] = int(AMMO[PISTOL]["start"]) - int(DEFS[PISTOL]["mag"])
	# knife always has its single "mag"
	mag[KNIFE] = 1
	if primary != KNIFE and primary != GRENADE:
		mag[primary] = int(DEFS[primary]["mag"])
		reserve[primary] = int(AMMO[primary]["start"]) - int(DEFS[primary]["mag"])
	return {"mag": mag, "reserve": reserve, "primary": primary}
