class_name CPrepareStrategyDefault
extends "res://scripts/prepare/c_prepare_strategy.gd"
## Default PvP waiting room strategy (CA.exe RTTI .?AVCPrepareStrategyDefault@@ @ 0xe3de18,
## ctor 0x6D43FC, factory 0x6D54B8).

func _init(p_component_id: int = 0) -> void:
	super._init(p_component_id, "default", false)

func get_team_picker_mode(team_arrange: int = 0) -> String:
	if component_id == MODE_CLOVER:
		return "clover2"
	if team_arrange == 1:
		return "team4"
	return "basic8"

func requires_multiple_teams() -> bool:
	return true
