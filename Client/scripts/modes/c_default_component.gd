class_name CDefaultComponent
extends "res://scripts/modes/c_component.gd"

## Classic default game mode component (CA.exe RTTI .?AVCDefaultComponent@@ @ 0xe23990,
## ctor sub_7DF28E, component_id = 0).

func _init(p_stage: Node = null) -> void:
	super._init(MODE_DEFAULT, p_stage)

func check_match_end(players: Array, remaining_ms: int) -> Dictionary:
	# Classic mode: match ends when <= 1 team has alive bombers (0x70B57D @ 0x70b7c2) or timer hits 0
	return super.check_match_end(players, remaining_ms)
