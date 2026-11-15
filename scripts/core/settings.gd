class_name GameSettings
extends RefCounted
## Persistent user preferences stored in user://settings.cfg.
## Keeps audio (SFX & BGM) and haptics state synced across sessions and UI dialogs.

signal changed
signal sfx_changed(enabled: bool)
signal music_changed(enabled: bool)
signal vibration_changed(enabled: bool)

const SAVE_PATH := "user://settings.cfg"
const SECTION := "settings"

static var _shared: GameSettings

var path: String = SAVE_PATH
var auto_save: bool = true
var sync_runtime: bool = true
var _loading: bool = false

var sfx_enabled: bool = true:
	set(value):
		if sfx_enabled == value:
			return
		sfx_enabled = value
		_on_setting_updated(&"sfx", value)

var music_enabled: bool = true:
	set(value):
		if music_enabled == value:
			return
		music_enabled = value
		_on_setting_updated(&"music", value)

var vibration_enabled: bool = true:
	set(value):
		if vibration_enabled == value:
			return
		vibration_enabled = value
		_on_setting_updated(&"vibration", value)


func _init(p_path: String = SAVE_PATH, p_load_now: bool = false, p_sync_runtime: bool = true) -> void:
	path = p_path
	sync_runtime = p_sync_runtime
	if p_load_now:
		load_settings(path)


## Lazily returns the shared runtime GameSettings instance, loading user://settings.cfg once.
static func shared() -> GameSettings:
	if _shared == null:
		_shared = GameSettings.new(SAVE_PATH, true, true)
		_shared.apply()
	return _shared


static func reset_shared() -> void:
	_shared = null


func has_file(p_path: String = path) -> bool:
	return FileAccess.file_exists(p_path)


func load_settings(p_path: String = path) -> int:
	_loading = true
	var cfg := ConfigFile.new()
	var err := OK
	if FileAccess.file_exists(p_path):
		err = cfg.load(p_path)
	if err == OK:
		sfx_enabled = bool(cfg.get_value(SECTION, "sfx_enabled", true))
		music_enabled = bool(cfg.get_value(SECTION, "music_enabled", true))
		vibration_enabled = bool(cfg.get_value(SECTION, "vibration_enabled", true))
	else:
		sfx_enabled = true
		music_enabled = true
		vibration_enabled = true
	_loading = false
	if sync_runtime:
		apply()
	return err


func save(p_path: String = path) -> int:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, "sfx_enabled", sfx_enabled)
	cfg.set_value(SECTION, "music_enabled", music_enabled)
	cfg.set_value(SECTION, "vibration_enabled", vibration_enabled)
	return cfg.save(p_path)


func apply() -> void:
	Sfx.set_enabled(sfx_enabled)
	Bgm.set_enabled(music_enabled)
	Haptics.set_enabled(vibration_enabled)


func set_sfx_enabled(value: bool) -> void:
	self.sfx_enabled = value


func set_music_enabled(value: bool) -> void:
	self.music_enabled = value


func set_vibration_enabled(value: bool) -> void:
	self.vibration_enabled = value


func toggle_sfx() -> bool:
	self.sfx_enabled = not sfx_enabled
	return sfx_enabled


func toggle_music() -> bool:
	self.music_enabled = not music_enabled
	return music_enabled


func toggle_vibration() -> bool:
	self.vibration_enabled = not vibration_enabled
	return vibration_enabled


func reset_defaults() -> void:
	var prev_auto := auto_save
	auto_save = false
	self.sfx_enabled = true
	self.music_enabled = true
	self.vibration_enabled = true
	auto_save = prev_auto
	if sync_runtime:
		apply()
	if auto_save:
		save()
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"sfx_enabled": sfx_enabled,
		"music_enabled": music_enabled,
		"vibration_enabled": vibration_enabled,
	}


func _on_setting_updated(key: StringName, value: bool) -> void:
	if _loading:
		return
	if sync_runtime:
		match key:
			&"sfx":
				Sfx.set_enabled(value)
			&"music":
				Bgm.set_enabled(value)
			&"vibration":
				Haptics.set_enabled(value)
	match key:
		&"sfx":
			sfx_changed.emit(value)
		&"music":
			music_changed.emit(value)
		&"vibration":
			vibration_changed.emit(value)
	changed.emit()
	if auto_save:
		save()
