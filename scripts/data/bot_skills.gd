class_name BotSkills
extends RefCounted
## Five bot skill levels (Best, Good, Medium, Worse, Bad), modelled on AC botmanager skills.

const SKILLS := [
	{
		"key": "best", "name": "Best", "reaction": 0.12, "turn_speed": 10.0, "aim_error": 0.7,
		"spread_mult": 0.8, "fov": 120.0, "detect_range": 62.0, "hearing": 24.0,
		"aggression": 1.0, "pickup_seek": 1.0, "predict": 0.5, "nade_chance": 0.5
	},
	{
		"key": "good", "name": "Good", "reaction": 0.2, "turn_speed": 7.0, "aim_error": 1.5,
		"spread_mult": 1.0, "fov": 112.0, "detect_range": 52.0, "hearing": 18.0,
		"aggression": 0.85, "pickup_seek": 0.8, "predict": 0.3, "nade_chance": 0.35
	},
	{
		"key": "medium", "name": "Medium", "reaction": 0.32, "turn_speed": 5.0, "aim_error": 2.6,
		"spread_mult": 1.2, "fov": 104.0, "detect_range": 44.0, "hearing": 13.0,
		"aggression": 0.7, "pickup_seek": 0.6, "predict": 0.15, "nade_chance": 0.2
	},
	{
		"key": "worse", "name": "Worse", "reaction": 0.5, "turn_speed": 3.2, "aim_error": 4.2,
		"spread_mult": 1.5, "fov": 94.0, "detect_range": 36.0, "hearing": 9.0,
		"aggression": 0.5, "pickup_seek": 0.4, "predict": 0.0, "nade_chance": 0.08
	},
	{
		"key": "bad", "name": "Bad", "reaction": 0.75, "turn_speed": 2.0, "aim_error": 6.5,
		"spread_mult": 2.0, "fov": 84.0, "detect_range": 28.0, "hearing": 5.0,
		"aggression": 0.35, "pickup_seek": 0.2, "predict": 0.0, "nade_chance": 0.0
	},
]


static func get_skill(idx: int) -> Dictionary:
	return SKILLS[clampi(idx, 0, SKILLS.size() - 1)]


static func names() -> Array:
	var out: Array = []
	for s in SKILLS:
		out.append(str(s.name))
	return out
