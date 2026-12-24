extends Node
## Global settings shared between the menu and the game (autoload).

## Development mode: start on and only offer the simple flat map `dev_test_map`
## (assets/maps/dev_test_map.acmap, built by tools/make_dev_map.py).
## Set DEV_MAP_ONLY to false to restore the original map selection and the ac_desert default.
const DEV_MAP_ONLY := true
const DEV_MAP := "dev_test_map"

var map_name: String = DEV_MAP if DEV_MAP_ONLY else "ac_desert"
var bot_count := 4
var difficulty := 1 # 0 easy, 1 normal, 2 hard
## AC default sensitivity is 3.0 (physics.cpp FVARP(sensitivity, 1e-3f, 3.0f, 1000.0f)).
var mouse_sensitivity := 3.0
var frag_limit := 20
var player_name := "Player"

## AC HUD defaults (renderhud.cpp): crosshairsize 15, crosshairfx 1 (assault expands 1.4x).
var crosshairsize := 15.0
var crosshairfx := 1


func difficulty_label() -> String:
	return ["Easy", "Normal", "Hard"][clampi(difficulty, 0, 2)]


## AC bot skill level (0 = best .. 4 = bad; bot_skill.cfg [SKILL1..5]). The menu has
## three choices: Easy -> Worse (3), Normal -> Good (1, AC default), Hard -> Best (0).
func bot_skill_index() -> int:
	return [3, 1, 0][clampi(difficulty, 0, 2)]
