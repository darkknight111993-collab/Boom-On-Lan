class_name SoundTable
extends RefCounted
## Sound ID / path / volume lookup backed by Client/Assets/fx/SoundTable/sound_table.json.
## Parity: CSoundManRenew::InitTables (0x674AF6), GetWaveInfo (0x6737F5), PlayBgmByPath (0x673045).

const DEFAULT_JSON_RES_PATH := "res://Assets/fx/SoundTable/sound_table.json"
const DEFAULT_VOLUME: int = 76 # sub_673045 @ 0x673060 (vol_level 4 in dword_C4B790)

var volume_table: PackedInt32Array = PackedInt32Array([0, 35, 56, 68, 76, 82, 86, 96, 100])
var _wave_by_id: Dictionary = {}   # int -> {id, path, vol_level, volume}
var _mp3_by_id: Dictionary = {}    # int -> {id, path, vol_level, volume}
var _wave_by_path: Dictionary = {} # lower path -> entry
var _mp3_by_path: Dictionary = {}  # lower path -> entry
var loaded: bool = false


func load_from_file(path: String = "") -> bool:
	var target: String = path if path != "" else ProjectSettings.globalize_path(DEFAULT_JSON_RES_PATH)
	if not FileAccess.file_exists(target):
		push_warning("SoundTable JSON not found: %s" % target)
		return false
	var raw_text: String = FileAccess.get_file_as_string(target)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("SoundTable JSON invalid: %s" % target)
		return false
	return load_from_dict(parsed as Dictionary)


func load_from_dict(data: Dictionary) -> bool:
	_wave_by_id.clear()
	_mp3_by_id.clear()
	_wave_by_path.clear()
	_mp3_by_path.clear()

	var vt_raw: Variant = data.get("volume_table", null)
	if vt_raw is Array and not (vt_raw as Array).is_empty():
		var vt := PackedInt32Array()
		for v in vt_raw as Array:
			vt.append(int(v))
		volume_table = vt

	_ingest_section(data.get("wave", {}), _wave_by_id, _wave_by_path)
	_ingest_section(data.get("mp3", {}), _mp3_by_id, _mp3_by_path)
	loaded = true
	return true


func _ingest_section(section: Variant, by_id: Dictionary, by_path: Dictionary) -> void:
	if not (section is Dictionary):
		return
	for k in (section as Dictionary).keys():
		var sid: int = int(str(k))
		var raw: Variant = (section as Dictionary)[k]
		var sound_path: String = ""
		var vol_level: int = 4
		var vol: int = DEFAULT_VOLUME
		if raw is Dictionary:
			var d: Dictionary = raw as Dictionary
			sound_path = str(d.get("path", ""))
			vol_level = int(d.get("vol_level", 4))
			if d.has("volume") and d["volume"] != null:
				vol = int(d["volume"])
			elif vol_level >= 0 and vol_level < volume_table.size():
				vol = volume_table[vol_level]
		elif raw is String:
			sound_path = raw as String
		if sound_path == "":
			continue
		var entry: Dictionary = {
			"id": sid,
			"path": sound_path,
			"vol_level": vol_level,
			"volume": vol,
		}
		by_id[sid] = entry
		var key_lower: String = sound_path.to_lower()
		if not by_path.has(key_lower):
			by_path[key_lower] = entry


func get_wave(sfx_id: int) -> Dictionary:
	return _wave_by_id.get(sfx_id, {})


func get_mp3(bgm_id: int) -> Dictionary:
	return _mp3_by_id.get(bgm_id, {})


func get_wave_count() -> int:
	return _wave_by_id.size()


func get_mp3_count() -> int:
	return _mp3_by_id.size()


## Resolve Wave by short name ("Bt_c_Click") or full path ("Wave/Bt_c_Click").
func resolve_wave(name_or_path: String) -> Dictionary:
	var trimmed: String = name_or_path.strip_edges()
	if trimmed == "":
		return {}
	var full: String = trimmed if trimmed.to_lower().begins_with("wave/") else ("Wave/" + trimmed)
	var hit: Variant = _wave_by_path.get(full.to_lower(), null)
	if hit is Dictionary:
		return hit as Dictionary
	return {"id": -1, "path": full, "vol_level": 4, "volume": DEFAULT_VOLUME}


## Resolve BGM by short name ("Village"), "Mp3/Village", or "Wave/Itm_Devil_bdg" (0x673045).
func resolve_mp3(name_or_path: String) -> Dictionary:
	var trimmed: String = name_or_path.strip_edges()
	if trimmed == "":
		return {}
	var low: String = trimmed.to_lower()
	var full: String = trimmed
	if not low.begins_with("mp3/") and not low.begins_with("wave/"):
		full = "Mp3/" + trimmed
	var hit: Variant = _mp3_by_path.get(full.to_lower(), null)
	if hit is Dictionary:
		return hit as Dictionary
	return {"id": -1, "path": full, "vol_level": 4, "volume": DEFAULT_VOLUME}


## Map a sound_table path ("Mp3/Bonus", "Wave/Bt_c_Buy", "Wave/Fanfare000") to its .ogg file.
static func resolve_ogg_path(sound_path: String, root_fx: String, root_emote: String = "") -> String:
	var low: String = sound_path.to_lower()
	if low.begins_with("mp3/"):
		return root_fx.path_join("MP3").path_join(sound_path.substr(4)).path_join("sound.ogg")
	if low.begins_with("wave/"):
		var sub: String = sound_path.substr(5)
		var fx_candidate: String = root_fx.path_join("Wave").path_join(sub).path_join("sound.ogg")
		if FileAccess.file_exists(fx_candidate) or root_emote == "":
			return fx_candidate
		var emote_candidate: String = root_emote.path_join("Wave").path_join(sub).path_join("sound.ogg")
		if FileAccess.file_exists(emote_candidate):
			return emote_candidate
		return fx_candidate
	return root_fx.path_join("MP3").path_join(sound_path).path_join("sound.ogg")


static func calc_volume_db(master_vol: float, entry_volume: int = DEFAULT_VOLUME) -> float:
	var linear: float = clampf(master_vol, 0.0, 1.0) * (clampf(float(entry_volume), 0.0, 100.0) / 100.0)
	return linear_to_db(linear) if linear > 0.001 else -80.0
