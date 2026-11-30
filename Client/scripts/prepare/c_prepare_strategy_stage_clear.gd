class_name CPrepareStrategyStageClear
extends "res://scripts/prepare/c_prepare_strategy.gd"
## Monster Arena / StageClear (14) & Zzolman (19) waiting room strategy
## (CA.exe RTTI .?AVCPrepareStrategyStageClear@@ @ 0xe3e0d8, ctor 0x6D593C, factory 0x6D5505).

func _init(p_component_id: int = MODE_STAGE_CLEAR) -> void:
	super._init(p_component_id, "stage_clear", false)

func get_background_sprite(_channel_strategy: String = "normal") -> String:
	# sub_6C3C22 @ 0x6c3cfc / 0x6c3d3a -> Prepare/CAStageMonster_1
	return "Prepare/CAStageMonster_1"

func get_team_picker_mode(_team_arrange: int = 0) -> String:
	return "none"

func requires_multiple_teams() -> bool:
	# PvE Co-op: 1 or more players on the same team can start immediately
	return false

func get_max_slots() -> int:
	return 4

static func resolve_event_widget(group_id: int) -> Dictionary:
	# Exact CPrepareStrategyStageClear::OnEventMapInfo (sub_6D5B3A)
	if group_id in [131, 134, 247]:
		return {
			"kind": "event_golem",
			"origin": Vector2(465, 255),
			"bg_sprite": "Prepare/EventGolem_Prepare_Dlg",
			"count_sprite": "Prepare/EventGolem_Prepare_Count",
			"count_offset": Vector2(98, 33),
			"button_sprite": "Prepare/EventGolem_Prepare_Bt",
			"button_offset": Vector2(179, 26),
			"button_id": 3900,
		}
	if group_id == 244:
		return {
			"kind": "antarctic",
			"origin": Vector2(465, 255),
			"bg_sprite": "Antarctic/Antarctic_Prepare_Dlg_01",
			"count_sprite": "Antarctic/Result_Time_Number",
			"count_offset": Vector2(88, 33),
			"button_sprite": "Antarctic/Antarctic_Prepare_Bt",
			"button_offset": Vector2(156, 21),
			"button_id": 3901,
		}
	return {}

static func can_select_event_map(group_id: int, local_players: int) -> Dictionary:
	# Exact 2PCannotEnterGolemRun guard in sub_6C3557 (0x6c35ea)
	if group_id == 247 and local_players >= 2:
		return {"ok": false, "error": "2PCannotEnterGolemRun"}
	return {"ok": true, "error": ""}

static func format_clear_time(record_sec: int) -> String:
	# Exact CMapSelectStageClearStrategy::GetClearTimeText (sub_64C1B9)
	if record_sec < 0:
		return "-"
	return "%02d:%02d" % [record_sec / 60, record_sec % 60]
