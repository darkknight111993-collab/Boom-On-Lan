extends SceneTree

const SoundTableClass = preload("res://scripts/sound_table.gd")
const AudioManagerClass = preload("res://scripts/audio_manager.gd")

func _init() -> void:
	print("[TEST] Running SoundTable & AudioManager parity tests...")

	var st := SoundTableClass.new()
	var am_check: Node = AudioManagerClass.new()
	assert(am_check != null and am_check.has_method("play_bgm_id") and am_check.has_method("play_sfx_id") and am_check.has_method("play_loop_sfx_id"), "AudioManager must compile and expose ID playback methods")
	am_check.free()
	assert(st.load_from_file(), "sound_table.json must load cleanly from Assets/fx/SoundTable/sound_table.json")
	assert(st.volume_table.size() == 9 and st.volume_table[4] == 76 and st.volume_table[8] == 100, "volume_table must match dword_C4B790")
	assert(st.get_wave_count() == 522, "expected 522 Wave entries, got %d" % st.get_wave_count())
	assert(st.get_mp3_count() == 99, "expected 99 MP3 entries, got %d" % st.get_mp3_count())
	print("  [PASS] TV-SND1: Table counts & volume_table (0xBF8CAF, 0xBFE1A4, 0xC4B790)")

	# TV-SND2: Exact IDs including Wave ID 0, gap 513/514, and last ID 523
	var w0: Dictionary = st.get_wave(0)
	assert(str(w0.get("path", "")) == "Wave/Ui_BasketDisplayItem" and int(w0.get("volume", -1)) == 76, "Wave ID 0 must not be overwritten by empty slots")
	var w7: Dictionary = st.get_wave(7)
	assert(str(w7.get("path", "")) == "Wave/Cha_BombExplode", "Wave ID 7 = Wave/Cha_BombExplode")
	assert(st.get_wave(513).is_empty() and st.get_wave(514).is_empty(), "Wave IDs 513 and 514 must be absent (gap)")
	assert(str(st.get_wave(523).get("path", "")) == "Wave/M_Switch_SnowBall", "Wave ID 523 = Wave/M_Switch_SnowBall")
	print("  [PASS] TV-SND2: Wave ID lookup & 513/514 gap preservation")

	# TV-SND3: MP3 IDs including Wave-prefixed BGM tracks (15, 46) and reused path (35)
	assert(str(st.get_mp3(0).get("path", "")) == "Mp3/Bonus", "MP3 ID 0 = Mp3/Bonus")
	var m15: Dictionary = st.get_mp3(15)
	assert(str(m15.get("path", "")) == "Wave/Itm_Devil_bdg" and int(m15.get("volume", -1)) == 56, "MP3 ID 15 = Wave/Itm_Devil_bdg vol 56")
	var m46: Dictionary = st.get_mp3(46)
	assert(str(m46.get("path", "")) == "Wave/Itm_superman_bdg" and int(m46.get("volume", -1)) == 68, "MP3 ID 46 = Wave/Itm_superman_bdg vol 68")
	assert(str(st.get_mp3(35).get("path", "")) == "Mp3/BreakTime", "MP3 ID 35 = Mp3/BreakTime")
	assert(str(st.get_mp3(98).get("path", "")) == "Mp3/WinterMainTheme", "MP3 ID 98 = Mp3/WinterMainTheme")
	print("  [PASS] TV-SND3: MP3 ID lookup (incl. Wave-prefixed BGM 15/46 & reused 35)")

	# TV-SND4: Name-based lookup + fallback volume 76 for unlisted map BGM (sub_673045 @ 0x673060)
	var m_cookie: Dictionary = st.resolve_mp3("cookie")
	assert(int(m_cookie.get("id", -1)) == 13 and int(m_cookie.get("volume", -1)) == 68, "resolve_mp3('cookie') -> ID 13, vol 68")
	var m_aqua: Dictionary = st.resolve_mp3("Aqua")
	assert(str(m_aqua.get("path", "")) == "Mp3/Aqua" and int(m_aqua.get("volume", -1)) == 76, "unlisted map BGM falls back to vol 76")
	var w_click: Dictionary = st.resolve_wave("bt_c_buy")
	assert(int(w_click.get("id", -1)) == 13 and int(w_click.get("volume", -1)) == 82, "resolve_wave case-insensitive match (vol_level 5 -> 82)")
	print("  [PASS] TV-SND4: Name/path lookup & default vol 76 fallback (0x673045)")

	# TV-SND5: Real .ogg resolution on disk (fx/MP3, fx/Wave, emote/Wave) & volume dB math
	var root_fx: String = ProjectSettings.globalize_path("res://Assets/fx")
	var root_emote: String = ProjectSettings.globalize_path("res://Assets/emote")
	assert(FileAccess.file_exists(SoundTableClass.resolve_ogg_path("Mp3/Bonus", root_fx, root_emote)), "Mp3/Bonus ogg must exist")
	assert(FileAccess.file_exists(SoundTableClass.resolve_ogg_path("Mp3/Aqua", root_fx, root_emote)), "Mp3/Aqua ogg must exist")
	assert(FileAccess.file_exists(SoundTableClass.resolve_ogg_path("Wave/Bt_c_Buy", root_fx, root_emote)), "Wave/Bt_c_Buy ogg must exist")
	assert(FileAccess.file_exists(SoundTableClass.resolve_ogg_path("Wave/Fanfare000", root_fx, root_emote)), "emote Wave/Fanfare000 ogg must exist")
	assert(is_equal_approx(SoundTableClass.calc_volume_db(0.0, 100), -80.0), "muted -> -80 dB")
	assert(is_equal_approx(SoundTableClass.calc_volume_db(1.0, 100), 0.0), "full volume -> 0 dB")
	assert(is_equal_approx(SoundTableClass.calc_volume_db(1.0, 76), linear_to_db(0.76)), "vol 76 -> linear_to_db(0.76)")
	print("  [PASS] TV-SND5: On-disk .ogg resolution & volume dB scaling")

	print("[TEST] ALL SoundTable TESTS PASSED!")
	quit(0)
