extends Node

const SoundTableClass = preload("res://scripts/sound_table.gd")

var sound_table: RefCounted = SoundTableClass.new()
var _root_fx: String = ProjectSettings.globalize_path("res://Assets/fx")
var _root_emote: String = ProjectSettings.globalize_path("res://Assets/emote")
var _player: AudioStreamPlayer
var _current_bgm: String = ""
var _current_bgm_vol: int = SoundTableClass.DEFAULT_VOLUME
var _cache: Dictionary = {} # lower sound_path -> AudioStreamOggVorbis
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_vols: PackedInt32Array = PackedInt32Array()
var _sfx_idx: int = 0
var _sfx_cache: Dictionary = {} # lower sound_path -> AudioStreamOggVorbis
var _loop_players: Dictionary = {} # key -> {player: AudioStreamPlayer, path: String, vol: int}
var bgm_volume: float = 1.0
var sfx_volume: float = 1.0


func set_bgm_volume(v: float) -> void:
	bgm_volume = clampf(v, 0.0, 1.0)
	if _player:
		_player.volume_db = SoundTableClass.calc_volume_db(bgm_volume, _current_bgm_vol)


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	for i in _sfx_players.size():
		_sfx_players[i].volume_db = SoundTableClass.calc_volume_db(sfx_volume, _sfx_vols[i])
	for entry in _loop_players.values():
		var lp: AudioStreamPlayer = entry.player
		if is_instance_valid(lp):
			lp.volume_db = SoundTableClass.calc_volume_db(sfx_volume, int(entry.get("vol", SoundTableClass.DEFAULT_VOLUME)))


func _ready() -> void:
	sound_table.load_from_file()
	_player = AudioStreamPlayer.new()
	_player.bus = "Master"
	_player.volume_db = SoundTableClass.calc_volume_db(bgm_volume, _current_bgm_vol)
	add_child(_player)
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		p.volume_db = SoundTableClass.calc_volume_db(sfx_volume, SoundTableClass.DEFAULT_VOLUME)
		add_child(p)
		_sfx_players.append(p)
		_sfx_vols.append(SoundTableClass.DEFAULT_VOLUME)


func play_bgm_id(bgm_id: int) -> void:
	var entry: Dictionary = sound_table.get_mp3(bgm_id)
	if entry.is_empty():
		push_warning("BGM ID not found in sound_table: %d" % bgm_id)
		return
	_play_bgm_entry(str(entry["path"]), int(entry.get("volume", SoundTableClass.DEFAULT_VOLUME)))


func play_bgm(bgm_name: String) -> void:
	if bgm_name == "":
		stop_bgm()
		return
	var entry: Dictionary = sound_table.resolve_mp3(bgm_name)
	if entry.is_empty():
		stop_bgm()
		return
	_play_bgm_entry(str(entry["path"]), int(entry.get("volume", SoundTableClass.DEFAULT_VOLUME)))


func _play_bgm_entry(sound_path: String, entry_vol: int) -> void:
	var norm: String = sound_path.to_lower()
	if _current_bgm == norm and _player.playing:
		return
	_current_bgm = norm
	_current_bgm_vol = entry_vol

	var stream: AudioStreamOggVorbis = _cache.get(norm)
	if stream == null:
		var file_path: String = SoundTableClass.resolve_ogg_path(sound_path, _root_fx, _root_emote)
		if not FileAccess.file_exists(file_path):
			push_warning("BGM file not found: %s" % file_path)
			return
		stream = AudioStreamOggVorbis.load_from_file(file_path)
		if stream:
			stream.loop = true
			_cache[norm] = stream

	if stream:
		_player.volume_db = SoundTableClass.calc_volume_db(bgm_volume, _current_bgm_vol)
		_player.stream = stream
		_player.play()


func stop_bgm() -> void:
	_current_bgm = ""
	if _player:
		_player.stop()


func play_sfx_id(sfx_id: int) -> void:
	var entry: Dictionary = sound_table.get_wave(sfx_id)
	if entry.is_empty():
		push_warning("SFX ID not found in sound_table: %d" % sfx_id)
		return
	_play_sfx_entry(str(entry["path"]), int(entry.get("volume", SoundTableClass.DEFAULT_VOLUME)))


func play_sfx(sfx_name: String) -> void:
	if sfx_name == "":
		return
	var entry: Dictionary = sound_table.resolve_wave(sfx_name)
	if entry.is_empty():
		return
	_play_sfx_entry(str(entry["path"]), int(entry.get("volume", SoundTableClass.DEFAULT_VOLUME)))


func _play_sfx_entry(sound_path: String, entry_vol: int) -> void:
	var norm: String = sound_path.to_lower()
	var stream: AudioStreamOggVorbis = _sfx_cache.get(norm)
	if stream == null:
		var file_path: String = SoundTableClass.resolve_ogg_path(sound_path, _root_fx, _root_emote)
		if not FileAccess.file_exists(file_path):
			push_warning("SFX file not found: %s" % file_path)
			return
		stream = AudioStreamOggVorbis.load_from_file(file_path)
		if stream:
			stream.loop = false
			_sfx_cache[norm] = stream

	if stream and not _sfx_players.is_empty():
		var p: AudioStreamPlayer = _sfx_players[_sfx_idx]
		_sfx_vols[_sfx_idx] = entry_vol
		_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
		p.volume_db = SoundTableClass.calc_volume_db(sfx_volume, entry_vol)
		p.stream = stream
		p.play()


func play_loop_sfx_id(key: String, sfx_id: int) -> void:
	var entry: Dictionary = sound_table.get_wave(sfx_id)
	if entry.is_empty():
		return
	_play_loop_sfx_entry(key, str(entry["path"]), int(entry.get("volume", SoundTableClass.DEFAULT_VOLUME)))


func play_loop_sfx(key: String, sfx_name: String) -> void:
	if key == "" or sfx_name == "":
		return
	var entry: Dictionary = sound_table.resolve_wave(sfx_name)
	if entry.is_empty():
		return
	_play_loop_sfx_entry(key, str(entry["path"]), int(entry.get("volume", SoundTableClass.DEFAULT_VOLUME)))


func _play_loop_sfx_entry(key: String, sound_path: String, entry_vol: int) -> void:
	if key == "" or sound_path == "":
		return
	var norm: String = sound_path.to_lower()
	if _loop_players.has(key):
		var cur: Dictionary = _loop_players[key]
		var lp_cur: AudioStreamPlayer = cur.player
		if is_instance_valid(lp_cur) and str(cur.path) == norm and lp_cur.playing:
			return
	var file_path: String = SoundTableClass.resolve_ogg_path(sound_path, _root_fx, _root_emote)
	if not FileAccess.file_exists(file_path):
		return
	var stream: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_file(file_path)
	if stream == null:
		return
	stream.loop = true
	var lp: AudioStreamPlayer
	if _loop_players.has(key) and is_instance_valid(_loop_players[key].player):
		lp = _loop_players[key].player
	else:
		lp = AudioStreamPlayer.new()
		lp.bus = "Master"
		add_child(lp)
	lp.volume_db = SoundTableClass.calc_volume_db(sfx_volume, entry_vol)
	lp.stream = stream
	lp.play()
	_loop_players[key] = {"player": lp, "path": norm, "vol": entry_vol}


func stop_loop_sfx(key: String) -> void:
	if not _loop_players.has(key):
		return
	var lp: AudioStreamPlayer = _loop_players[key].player
	if is_instance_valid(lp):
		lp.stop()
