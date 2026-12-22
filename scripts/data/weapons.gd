class_name Weapons
extends RefCounted
## AssaultCube weapon table (stats from AC 1.3 server.h guns[] / ammostats[]).

const KNIFE := 0
const PISTOL := 1
const CARBINE := 2
const SHOTGUN := 3
const SUBGUN := 4
const SNIPER := 5
const ASSAULT := 6
const GRENADE := 7
const AKIMBO := 8

const SLOT_PRIMARY := 1
const SLOT_PISTOL := 2
const SLOT_GRENADE := 3
const SLOT_KNIFE := 4

const PRIMARY_KEYS := ["assault", "carbine", "shotgun", "subgun", "sniper"]

const DATA := [
	{
		"id": 0, "key": "knife", "name": "Knife",
		"fire_sound": "weapon/knife", "reload_sound": "",
		"damage": 50.0, "pellets": 1, "spread": 0.0, "spread_max": 0.0, "spread_grow": 0.0,
		"recoil": 0.0, "attack_delay": 0.5, "reload_time": 0.0, "mag_size": 0,
		"ammo_start": 0, "ammo_max": 0, "ammo_add": 0,
		"auto": false, "melee": true, "range": 2.2, "scope": false, "piercing": 100,
		"falloff": false, "close_bonus": 0.0, "verb": "slashed", "verb_head": ""
	},
	{
		"id": 1, "key": "pistol", "name": "Pistol",
		"fire_sound": "weapon/usp", "reload_sound": "weapon/pistol_reload",
		"damage": 18.0, "pellets": 1, "spread": 5.0, "spread_max": 5.0, "spread_grow": 0.0,
		"recoil": 0.9, "attack_delay": 0.16, "reload_time": 1.4, "mag_size": 10,
		"ammo_start": 50, "ammo_max": 90, "ammo_add": 20,
		"auto": false, "melee": false, "range": 120.0, "scope": false, "piercing": 0,
		"falloff": false, "close_bonus": 0.0, "verb": "busted", "verb_head": ""
	},
	{
		"id": 2, "key": "carbine", "name": "TMP-M&A CB",
		"fire_sound": "weapon/carbine", "reload_sound": "weapon/carbine_reload",
		"damage": 60.0, "pellets": 1, "spread": 1.0, "spread_max": 1.0, "spread_grow": 0.0,
		"recoil": 2.2, "attack_delay": 0.72, "reload_time": 1.8, "mag_size": 10,
		"ammo_start": 20, "ammo_max": 30, "ammo_add": 15,
		"auto": false, "melee": false, "range": 120.0, "scope": false, "piercing": 40,
		"falloff": false, "close_bonus": 0.0, "verb": "picked off", "verb_head": ""
	},
	{
		"id": 3, "key": "shotgun", "name": "V-19 CS",
		"fire_sound": "weapon/shotgun", "reload_sound": "weapon/shotgun_reload",
		"damage": 6.5, "pellets": 12, "spread": 5.0, "spread_max": 5.0, "spread_grow": 0.0,
		"recoil": 2.4, "attack_delay": 0.88, "reload_time": 2.4, "mag_size": 7,
		"ammo_start": 21, "ammo_max": 35, "ammo_add": 14,
		"auto": false, "melee": false, "range": 120.0, "scope": false, "piercing": 0,
		"falloff": true, "close_bonus": 28.0, "close_range": 5.5, "verb": "peppered", "verb_head": ""
	},
	{
		"id": 4, "key": "subgun", "name": "A-ARD/10 SMG",
		"fire_sound": "weapon/sub", "reload_sound": "weapon/sub_reload",
		"damage": 16.0, "pellets": 1, "spread": 4.0, "spread_max": 6.5, "spread_grow": 0.55,
		"recoil": 0.55, "attack_delay": 0.08, "reload_time": 1.65, "mag_size": 30,
		"ammo_start": 60, "ammo_max": 90, "ammo_add": 60,
		"auto": true, "melee": false, "range": 120.0, "scope": false, "piercing": 0,
		"falloff": false, "close_bonus": 0.0, "verb": "sprayed", "verb_head": ""
	},
	{
		"id": 5, "key": "sniper", "name": "AD-81 SR",
		"fire_sound": "weapon/sniper", "reload_sound": "weapon/sniper_reload",
		"damage": 82.0, "pellets": 1, "spread": 4.5, "spread_scoped": 0.03, "spread_max": 4.5, "spread_grow": 0.0,
		"recoil": 2.6, "attack_delay": 1.5, "reload_time": 1.95, "mag_size": 5,
		"ammo_start": 15, "ammo_max": 25, "ammo_add": 10,
		"auto": false, "melee": false, "range": 150.0, "scope": true, "piercing": 25,
		"falloff": false, "close_bonus": 0.0, "verb": "punctured", "verb_head": "headshot"
	},
	{
		"id": 6, "key": "assault", "name": "MTP-57 AR",
		"fire_sound": "weapon/auto", "reload_sound": "weapon/auto_reload",
		"damage": 22.0, "pellets": 1, "spread": 1.8, "spread_max": 3.6, "spread_grow": 0.25,
		"recoil": 0.75, "attack_delay": 0.12, "reload_time": 2.0, "mag_size": 20,
		"ammo_start": 40, "ammo_max": 60, "ammo_add": 40,
		"auto": true, "melee": false, "range": 120.0, "scope": false, "piercing": 0,
		"falloff": false, "close_bonus": 0.0, "verb": "shredded", "verb_head": ""
	},
	{
		"id": 7, "key": "grenade", "name": "Grenades",
		"fire_sound": "weapon/grenade_throw", "reload_sound": "",
		"damage": 200.0, "pellets": 1, "spread": 0.0, "spread_max": 0.0, "spread_grow": 0.0,
		"recoil": 0.0, "attack_delay": 0.65, "reload_time": 0.0, "mag_size": 0,
		"ammo_start": 0, "ammo_max": 3, "ammo_add": 1,
		"auto": false, "melee": false, "range": 10.0, "scope": false, "piercing": 0,
		"falloff": false, "close_bonus": 0.0, "fuse": 2.0, "throw_speed": 15.0,
		"verb": "gibbed", "verb_head": ""
	},
	{
		"id": 8, "key": "akimbo", "name": "Akimbo",
		"fire_sound": "weapon/usp", "reload_sound": "weapon/pistol_akreload",
		"damage": 18.0, "pellets": 1, "spread": 5.0, "spread_max": 5.0, "spread_grow": 0.0,
		"recoil": 0.55, "attack_delay": 0.08, "reload_time": 1.4, "mag_size": 20,
		"ammo_start": 80, "ammo_max": 100, "ammo_add": 100,
		"auto": true, "melee": false, "range": 120.0, "scope": false, "piercing": 0,
		"falloff": false, "close_bonus": 0.0, "verb": "busted", "verb_head": ""
	},
]


static func get_def(id: int) -> Dictionary:
	return DATA[clampi(id, 0, DATA.size() - 1)]


static func is_primary(id: int) -> bool:
	return id == CARBINE or id == SHOTGUN or id == SUBGUN or id == SNIPER or id == ASSAULT


static func is_reloadable(id: int) -> bool:
	return id != KNIFE and id != GRENADE


static func id_from_key(key: String) -> int:
	for w in DATA:
		if str(w.key) == key:
			return int(w.id)
	return ASSAULT


static func primary_id_from_key(key: String) -> int:
	var id := id_from_key(key)
	if is_primary(id):
		return id
	return ASSAULT


static func primary_key(id: int) -> String:
	if is_primary(id):
		return str(get_def(id).key)
	return "assault"


static func primary_names() -> Array:
	var out: Array = []
	for k in PRIMARY_KEYS:
		out.append(str(get_def(id_from_key(k)).name))
	return out


static func slot_of(id: int) -> int:
	match id:
		KNIFE:
			return SLOT_KNIFE
		GRENADE:
			return SLOT_GRENADE
		PISTOL, AKIMBO:
			return SLOT_PISTOL
		_:
			return SLOT_PRIMARY
