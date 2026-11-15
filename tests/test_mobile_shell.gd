extends SceneTree
## Headless verification suite for Stage A Mobile & Store Shell deliverables.
## Run directly:
##   godot --headless --path . -s res://tests/test_mobile_shell.gd

const TEST_CFG := "user://test_mobile_settings.cfg"

var failures: PackedStringArray = []
var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var tests := [
		"test_settings_persistence",
		"test_sfx_bgm_and_haptics_integration",
		"test_safe_area_computation",
		"test_mobile_shell_back_stack_and_lifecycle",
		"test_dialogs_instantiation_and_signals",
		"test_export_presets_and_docs_validation",
	]
	for test_name: String in tests:
		failures.clear()
		await call(test_name)
		if failures.is_empty():
			_passed += 1
		else:
			_failed += 1
			print("FAIL test_mobile_shell.gd :: %s" % test_name)
			for f in failures:
				print("    " + f)
	_cleanup_runtime()
	print("%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func assert_true(condition: bool, message := "") -> void:
	if not condition:
		failures.append("expected true" + (" (%s)" % message if message else ""))


func assert_eq(actual: Variant, expected: Variant, message := "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("expected %s, got %s%s" % [str(expected), str(actual), (" (%s)" % message if message else "")])


func _remove_test_cfg() -> void:
	var abs_path := ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(abs_path)


func _cleanup_runtime() -> void:
	_remove_test_cfg()
	Sfx.muted = false
	Bgm.stop(0.0)
	Bgm.set_paused(false)
	Bgm.set_enabled(true, 0.0)
	Haptics.set_enabled(true)
	Haptics.reset_tracking()
	GameSettings.reset_shared()


func test_settings_persistence() -> void:
	_remove_test_cfg()
	var s := GameSettings.new(TEST_CFG, false, false)
	assert_eq(s.sfx_enabled, true, "default sfx")
	assert_eq(s.music_enabled, true, "default music")
	assert_eq(s.vibration_enabled, true, "default vibration")

	var state := {"changed": 0, "sfx": true, "music": true, "vib": true}
	s.changed.connect(func() -> void: state["changed"] += 1)
	s.sfx_changed.connect(func(v: bool) -> void: state["sfx"] = v)
	s.music_changed.connect(func(v: bool) -> void: state["music"] = v)
	s.vibration_changed.connect(func(v: bool) -> void: state["vib"] = v)

	s.set_sfx_enabled(false)
	s.set_music_enabled(false)
	s.set_vibration_enabled(false)
	assert_eq(state["changed"], 3, "changed emitted per update")
	assert_eq(state["sfx"], false)
	assert_eq(state["music"], false)
	assert_eq(state["vib"], false)
	assert_true(s.has_file(), "settings file written")

	assert_eq(s.toggle_sfx(), true, "toggle_sfx flips back to true")
	assert_eq(s.toggle_music(), true, "toggle_music flips back to true")
	assert_eq(s.toggle_vibration(), true, "toggle_vibration flips back to true")
	s.set_sfx_enabled(false)
	s.reset_defaults()
	assert_eq(s.sfx_enabled, true, "reset_defaults restores sfx")
	assert_eq(s.music_enabled, true, "reset_defaults restores music")
	assert_eq(s.vibration_enabled, true, "reset_defaults restores vibration")
	s.set_sfx_enabled(false)
	s.set_music_enabled(false)
	s.set_vibration_enabled(false)

	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TEST_CFG), OK, "ConfigFile loads saved settings")
	assert_eq(cfg.get_value(GameSettings.SECTION, "sfx_enabled"), false)
	assert_eq(cfg.get_value(GameSettings.SECTION, "music_enabled"), false)
	assert_eq(cfg.get_value(GameSettings.SECTION, "vibration_enabled"), false)

	var reloaded := GameSettings.new(TEST_CFG, true, false)
	assert_eq(reloaded.sfx_enabled, false, "sfx persisted")
	assert_eq(reloaded.music_enabled, false, "music persisted")
	assert_eq(reloaded.vibration_enabled, false, "vibration persisted")

	# Missing keys in a file fall back cleanly to defaults without errors.
	var f := FileAccess.open(TEST_CFG, FileAccess.WRITE)
	f.store_string("[other]\nunused=1\n")
	f.close()
	var recovered := GameSettings.new(TEST_CFG, true, false)
	assert_eq(recovered.sfx_enabled, true, "missing key defaults sfx")
	assert_eq(recovered.music_enabled, true, "missing key defaults music")
	assert_eq(recovered.vibration_enabled, true, "missing key defaults vibration")
	_remove_test_cfg()


func test_sfx_bgm_and_haptics_integration() -> void:
	_remove_test_cfg()
	Haptics.reset_tracking()
	var s := GameSettings.new(TEST_CFG, false, true)
	s.apply()

	assert_eq(Sfx.is_enabled(), true)
	assert_eq(Sfx.muted, false)
	s.set_sfx_enabled(false)
	assert_eq(Sfx.muted, true, "Sfx muted when sfx_enabled=false")
	assert_eq(Sfx.is_enabled(), false)
	s.set_sfx_enabled(true)
	assert_eq(Sfx.muted, false, "Sfx unmuted when sfx_enabled=true")
	Sfx.play(&"tick")

	# Procedural BGM track generation checks.
	assert_eq(Bgm.names(), [&"map", &"battle"])
	for mood: StringName in Bgm.names():
		var stream := Bgm.build_track(mood)
		assert_true(stream != null, "track built for %s" % mood)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD)
		assert_true(stream.get_length() >= 4.0, "%s length >= 4s" % mood)
		var peak := 0
		for i in range(0, stream.data.size(), 2):
			peak = maxi(peak, absi(stream.data.decode_s16(i)))
		assert_true(peak > 1500, "%s track is audible (peak %d)" % [mood, peak])

	# Runtime Bgm playback & smooth mute/resume sync.
	Bgm.play(&"map", 0.0)
	await process_frame
	await process_frame
	assert_eq(Bgm.current_mood, &"map")
	assert_true(Bgm.is_playing(), "Bgm playing map mood")

	Bgm.play(&"battle", 0.0)
	await process_frame
	assert_eq(Bgm.current_mood, &"battle")
	assert_true(Bgm.is_playing(), "Bgm switched to battle mood")

	s.set_music_enabled(false)
	await process_frame
	assert_eq(Bgm.is_enabled(), false)
	assert_eq(Bgm.is_playing(), false, "Bgm paused/muted when music_enabled=false")

	s.set_music_enabled(true)
	await process_frame
	assert_eq(Bgm.is_enabled(), true)
	assert_true(Bgm.is_playing(), "Bgm resumes current mood when music_enabled=true")

	# Haptics gating checks.
	assert_true(Haptics.vibrate(45), "Haptics fires when enabled")
	assert_eq(Haptics.last_duration_ms, 45)
	var before_count := Haptics.trigger_count
	s.set_vibration_enabled(false)
	assert_eq(Haptics.is_enabled(), false)
	assert_eq(Haptics.vibrate(60), false, "Haptics suppressed when disabled")
	assert_eq(Haptics.trigger_count, before_count, "disabled haptics did not increment trigger count")
	s.set_vibration_enabled(true)
	assert_true(Haptics.tap(), "Haptics tap fires when re-enabled")
	assert_true(Haptics.impact(0.8), "Haptics impact fires")
	_cleanup_runtime()


func test_safe_area_computation() -> void:
	# Exact 1080x1920 without cutouts.
	var plain := SafeArea.compute_margins(Rect2i(0, 0, 1080, 1920), Vector2i(1080, 1920))
	assert_eq(plain["top"], 0.0)
	assert_eq(plain["bottom"], 0.0)
	assert_eq(plain["left"], 0.0)
	assert_eq(plain["right"], 0.0)
	assert_eq(plain["safe_rect"], Rect2(0, 0, 1080, 1920))

	# Modern tall portrait phone with Dynamic Island + home indicator (1179x2556).
	var notched := SafeArea.compute_margins(Rect2i(0, 177, 1179, 2277), Vector2i(1179, 2556))
	assert_true(notched["top"] > 155.0 and notched["top"] < 170.0, "scaled top notch margin")
	assert_true(notched["bottom"] > 88.0 and notched["bottom"] < 98.0, "scaled bottom gesture margin")
	assert_eq(notched["left"], 0.0)
	assert_eq(notched["right"], 0.0)
	assert_true(SafeArea.hud_top(36.0, 12.0, notched) >= notched["top"] + 12.0, "top HUD clears notch")
	var btn_y := SafeArea.hud_bottom_y(96.0, 34.0, 12.0, notched)
	assert_true(btn_y + 96.0 <= notched["viewport_size"].y - notched["bottom"] - 12.0, "bottom button clears gesture bar")

	# Android 1080x2400 with 96px top cutout & 72px bottom gesture bar.
	var android := SafeArea.compute_margins(Rect2i(0, 96, 1080, 2232), Vector2i(1080, 2400))
	assert_eq(android["top"], 96.0)
	assert_eq(android["bottom"], 72.0)

	# Extreme OS cutouts are clamped safely.
	var clamped := SafeArea.compute_margins(Rect2i(300, 600, 480, 700), Vector2i(1080, 1920))
	assert_eq(clamped["top"], SafeArea.MAX_TOP_MARGIN)
	assert_eq(clamped["bottom"], SafeArea.MAX_BOTTOM_MARGIN)
	assert_eq(clamped["left"], SafeArea.MAX_SIDE_MARGIN)
	assert_eq(clamped["right"], SafeArea.MAX_SIDE_MARGIN)

	# Zero/invalid sizes do not crash.
	var invalid := SafeArea.compute_margins(Rect2i(), Vector2i.ZERO)
	assert_eq(invalid["top"], 0.0)
	assert_eq(invalid["safe_rect"], Rect2(Vector2.ZERO, SafeArea.DESIGN_SIZE))


func test_mobile_shell_back_stack_and_lifecycle() -> void:
	_remove_test_cfg()
	var s := GameSettings.new(TEST_CFG, false, true)
	var shell := MobileShell.new(s)
	shell.quit_on_confirm = false
	root.add_child(shell)
	await process_frame

	assert_eq(MobileShell.instance(), shell, "MobileShell instance registered")

	var events: Array[String] = []
	var counters := {"saves": 0, "quit": false}
	shell.register_save_callback(&"campaign", func() -> void: counters["saves"] += 1)

	# Pause / focus-out / close notifications immediately invoke save callbacks.
	Bgm.play(&"map", 0.0)
	await process_frame
	shell.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_eq(counters["saves"], 1, "save callback runs immediately on APPLICATION_PAUSED")
	assert_eq(Bgm.paused, true, "BGM paused on APPLICATION_PAUSED")

	shell.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(Bgm.paused, false, "BGM resumed on APPLICATION_RESUMED")

	shell.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_eq(counters["saves"], 2, "save callback runs immediately on APPLICATION_FOCUS_OUT")

	shell.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(counters["saves"], 3, "save callback runs immediately on WM_CLOSE_REQUEST")

	# Back stack ordering: map < screen < modal < confirm.
	shell.push_back_handler(&"map", func() -> bool:
		events.append("map_back")
		shell.open_quit_confirm()
		return true, MobileShell.PRIORITY_MAP)

	shell.push_back_handler(&"battle", func() -> bool:
		events.append("battle_back")
		shell.open_pause(
			func() -> void: events.append("resumed"),
			func() -> void: events.append("left_battle"),
			true
		)
		return true, MobileShell.PRIORITY_SCREEN)

	# 1. Back while in battle opens PauseDialog.
	shell.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(events, ["battle_back"])
	assert_true(is_instance_valid(shell.active_pause), "PauseDialog opened via back stack")

	# 2. Opening Settings from Pause, then opening Privacy: Back unwinds Privacy -> Settings -> Pause.
	var settings_dlg := shell.active_pause.open_settings()
	await process_frame
	settings_dlg.show_privacy()
	assert_true(settings_dlg.is_privacy_visible())

	shell.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(settings_dlg.is_privacy_visible(), false, "first back hides privacy view")
	assert_true(is_instance_valid(shell.active_pause), "PauseDialog still open")

	shell.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	assert_true(not is_instance_valid(shell.active_pause.settings_dialog), "second back closes SettingsDialog")
	assert_true(is_instance_valid(shell.active_pause), "PauseDialog remains open after Settings closes")

	shell.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	assert_true(not is_instance_valid(shell.active_pause), "third back resumes and closes PauseDialog")
	assert_true(events.has("resumed"))

	# 3. Leaving battle -> confirm -> map back -> quit confirm -> cancel -> confirm_quit.
	shell.pop_back_handler(&"battle")
	shell.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_true(events.has("map_back"), "map handler invoked once screen popped")
	assert_true(is_instance_valid(shell.active_confirm), "quit confirm modal opened")
	assert_eq(shell.top_back_handler_id(), &"quit_confirm")

	shell.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	assert_true(not is_instance_valid(shell.active_confirm), "back dismisses quit confirm modal")

	shell.quit_confirmed.connect(func() -> void: counters["quit"] = true)
	shell.confirm_quit()
	assert_true(counters["quit"], "quit_confirmed emitted")
	assert_eq(counters["saves"], 4, "confirm_quit flushes saves")

	shell.queue_free()
	await process_frame
	_cleanup_runtime()


func test_dialogs_instantiation_and_signals() -> void:
	_remove_test_cfg()
	var s := GameSettings.new(TEST_CFG, false, true)

	# SettingsDialog
	var sd := SettingsDialog.new(s)
	root.add_child(sd)
	await process_frame
	assert_eq(sd.title_label.text, "CÀI ĐẶT")
	assert_eq(sd.sfx_button.text, "BẬT")
	assert_eq(sd.music_button.text, "BẬT")
	assert_eq(sd.vibration_button.text, "BẬT")

	var sd_events: Array[String] = []
	sd.sfx_toggled.connect(func(v: bool) -> void: sd_events.append("sfx:%s" % v))
	sd.music_toggled.connect(func(v: bool) -> void: sd_events.append("music:%s" % v))
	sd.vibration_toggled.connect(func(v: bool) -> void: sd_events.append("vib:%s" % v))
	sd.privacy_requested.connect(func() -> void: sd_events.append("privacy"))
	sd.closed.connect(func() -> void: sd_events.append("closed"))

	sd.sfx_button.pressed.emit()
	sd.music_button.pressed.emit()
	sd.vibration_button.pressed.emit()
	assert_eq(sd.sfx_button.text, "TẮT")
	assert_eq(sd.music_button.text, "TẮT")
	assert_eq(sd.vibration_button.text, "TẮT")
	assert_eq(s.sfx_enabled, false)
	assert_eq(s.music_enabled, false)
	assert_eq(s.vibration_enabled, false)

	sd.privacy_button.pressed.emit()
	assert_true(sd.is_privacy_visible())
	sd.privacy_back_button.pressed.emit()
	assert_eq(sd.is_privacy_visible(), false)
	sd.close_button.pressed.emit()
	assert_eq(sd_events, ["sfx:false", "music:false", "vib:false", "privacy", "closed"])
	await process_frame

	# PauseDialog
	var pd_events: Array[String] = []
	var pd := PauseDialog.new(
		func() -> void: pd_events.append("cb_resume"),
		func() -> void: pd_events.append("cb_quit"),
		s
	)
	root.add_child(pd)
	await process_frame
	pd.resumed.connect(func() -> void: pd_events.append("sig_resume"))
	pd.settings_requested.connect(func() -> void: pd_events.append("sig_settings"))
	pd.quit_requested.connect(func() -> void: pd_events.append("sig_quit"))
	pd.closed.connect(func() -> void: pd_events.append("sig_closed"))

	pd.settings_button.pressed.emit()
	await process_frame
	assert_true(is_instance_valid(pd.settings_dialog), "PauseDialog opened SettingsDialog")
	pd.settings_dialog.close()
	await process_frame

	pd.quit_button.pressed.emit()
	assert_eq(pd_events, ["sig_settings", "sig_quit", "cb_quit", "sig_closed"])
	await process_frame

	var pd2 := PauseDialog.new(func() -> void: pd_events.append("cb_resume2"), Callable(), s)
	root.add_child(pd2)
	await process_frame
	pd2.resume_button.pressed.emit()
	assert_true(pd_events.has("cb_resume2"))
	await process_frame

	# ComingSoonDialog + make_locked_badge()
	var cs := ComingSoonDialog.new(36)
	root.add_child(cs)
	await process_frame
	assert_eq(cs.title_label.text, "CÒN TIẾP…")
	assert_true(
		cs.body_label.text.contains("Bạn đã chinh phục hết các màn hiện tại! Chương mới đang được hoàn thiện..."),
		"ComingSoonDialog shows required Vietnamese message"
	)
	var cs_state := {"closed": false}
	cs.closed.connect(func() -> void: cs_state["closed"] = true)
	cs.ok_button.pressed.emit()
	assert_true(cs_state["closed"], "ComingSoonDialog emits closed")
	await process_frame

	var cs58 := ComingSoonDialog.new(58)
	root.add_child(cs58)
	await process_frame
	assert_true(cs58.subtitle_label.text.contains("Hồi 3"), "ComingSoonDialog supports level 58")
	cs58.close()
	await process_frame

	var badge := ComingSoonDialog.make_locked_badge()
	assert_true(badge is Label, "locked badge is a Label")
	assert_eq(badge.text, "Sắp có", "locked badge text")
	assert_true(badge.get_theme_stylebox("normal") is StyleBoxFlat, "locked badge has StyleBoxFlat styling")
	badge.free()

	_cleanup_runtime()


func test_export_presets_and_docs_validation() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK, "export_presets.cfg parses cleanly")

	# Android preset checks.
	assert_eq(cfg.get_value("preset.0", "name"), "Android")
	assert_eq(cfg.get_value("preset.0", "platform"), "Android")
	assert_true(String(cfg.get_value("preset.0", "export_path", "")).ends_with(".aab"), "Android exports .aab")
	assert_eq(cfg.get_value("preset.0.options", "gradle_build/use_gradle_build"), true)
	assert_eq(cfg.get_value("preset.0.options", "gradle_build/export_format"), 1, "export_format=1 (AAB)")
	assert_eq(cfg.get_value("preset.0.options", "architectures/arm64-v8a"), true, "arm64-v8a enabled")
	assert_eq(cfg.get_value("preset.0.options", "architectures/armeabi-v7a"), false, "32-bit armeabi-v7a disabled")
	assert_eq(cfg.get_value("preset.0.options", "architectures/x86"), false)
	assert_eq(cfg.get_value("preset.0.options", "architectures/x86_64"), false)
	assert_eq(cfg.get_value("preset.0.options", "gradle_build/min_sdk"), "24")
	assert_eq(cfg.get_value("preset.0.options", "gradle_build/target_sdk"), "35")
	assert_eq(cfg.get_value("preset.0.options", "package/unique_name"), "com.brickbound.hero")
	assert_eq(cfg.get_value("preset.0.options", "permissions/internet"), false, "no internet permission needed")

	# iOS preset checks.
	assert_eq(cfg.get_value("preset.1", "name"), "iOS")
	assert_eq(cfg.get_value("preset.1", "platform"), "iOS")
	assert_eq(cfg.get_value("preset.1.options", "application/bundle_identifier"), "com.brickbound.hero")
	var plist := String(cfg.get_value("preset.1.options", "application/additional_plist_content", ""))
	assert_true(plist.contains("ITSAppUsesNonExemptEncryption"), "iOS non-exempt encryption key present")
	assert_true(plist.contains("<false/>"), "iOS non-exempt encryption set to false")
	assert_eq(cfg.get_value("preset.1.options", "privacy/tracking_enabled"), false)

	# Portrait orientation verified in project.godot.
	var proj := ConfigFile.new()
	assert_eq(proj.load("res://project.godot"), OK)
	assert_eq(proj.get_value("display", "window/handheld/orientation"), 1, "portrait orientation=1")

	# Verify privacy policy & store listing exist and contain no forbidden word.
	var forbidden := ""
	for code: int in [116, 101, 116, 114, 105, 115]:
		forbidden += char(code)
	var files_to_check := [
		"res://export_presets.cfg",
		"res://docs/privacy_policy.md",
		"res://docs/store_listing_vi.md",
		"res://scripts/core/settings.gd",
		"res://scripts/feel/sfx.gd",
		"res://scripts/feel/haptics.gd",
		"res://scripts/feel/bgm.gd",
		"res://scripts/mobile/safe_area.gd",
		"res://scripts/mobile/mobile_shell.gd",
		"res://scripts/mobile/settings_dialog.gd",
		"res://scripts/mobile/pause_dialog.gd",
		"res://scripts/mobile/coming_soon_dialog.gd",
	]
	for path: String in files_to_check:
		assert_true(FileAccess.file_exists(path), "%s exists" % path)
		var text := FileAccess.get_file_as_string(path).to_lower()
		assert_eq(text.find(forbidden), -1, "%s must not contain forbidden word" % path)
