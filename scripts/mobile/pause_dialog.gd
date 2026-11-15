class_name PauseDialog
extends CanvasLayer
## Vietnamese "TẠM DỪNG" battle pause overlay with Tiếp tục, Cài đặt, and Rút lui / Về bản đồ.

signal resumed
signal settings_requested
signal quit_requested
signal closed

var on_resume: Callable
var on_quit: Callable
var settings: GameSettings
var free_on_close := true

var backdrop: ColorRect
var card_panel: PanelContainer
var resume_button: Button
var settings_button: Button
var quit_button: Button
var close_button: Button
var settings_dialog: SettingsDialog

var _closed := false
var _font: Font


func _init(p_on_resume := Callable(), p_on_quit := Callable(), p_settings: GameSettings = null) -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	on_resume = p_on_resume
	on_quit = p_on_quit
	settings = p_settings


func _ready() -> void:
	if settings == null:
		settings = GameSettings.shared()
	_font = SettingsDialog.ui_font()
	_build_ui()
	_animate_open()


func setup(p_on_resume := Callable(), p_on_quit := Callable(), p_settings: GameSettings = null) -> PauseDialog:
	on_resume = p_on_resume
	on_quit = p_on_quit
	settings = p_settings if p_settings != null else GameSettings.shared()
	return self


func resume() -> void:
	if _closed:
		return
	_closed = true
	Sfx.play(&"tick")
	resumed.emit()
	if on_resume.is_valid():
		on_resume.call()
	closed.emit()
	if free_on_close:
		queue_free()
	else:
		hide()


func open_settings() -> SettingsDialog:
	settings_requested.emit()
	if is_instance_valid(settings_dialog):
		return settings_dialog
	Sfx.play(&"tick")
	settings_dialog = SettingsDialog.new(settings)
	settings_dialog.closed.connect(_on_settings_closed)
	add_child(settings_dialog)
	return settings_dialog


func quit_battle() -> void:
	if _closed:
		return
	_closed = true
	Sfx.play(&"untick")
	quit_requested.emit()
	if on_quit.is_valid():
		on_quit.call()
	closed.emit()
	if free_on_close:
		queue_free()
	else:
		hide()


func handle_back() -> bool:
	if is_instance_valid(settings_dialog):
		return settings_dialog.handle_back()
	resume()
	return true


func _build_ui() -> void:
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root_ctrl)

	backdrop = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = SettingsDialog.DIM
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	root_ctrl.add_child(backdrop)

	var safe_margin := MarginContainer.new()
	safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	SafeArea.apply_padding(safe_margin, 32)
	root_ctrl.add_child(safe_margin)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_margin.add_child(center)

	card_panel = SettingsDialog.make_card(Vector2(780, 0), 40)
	center.add_child(card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	card_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(72, 72)
	header.add_child(spacer)

	var title := SettingsDialog.make_label("TẠM DỪNG", 56, SettingsDialog.INK, _font)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title)

	close_button = SettingsDialog.make_button(
		"✕",
		Vector2(72, 72),
		38,
		SettingsDialog.RIBBON,
		SettingsDialog.RIBBON_DARK,
		SettingsDialog.PAPER,
		_font
	)
	close_button.pressed.connect(resume)
	header.add_child(close_button)

	resume_button = SettingsDialog.make_button(
		"Tiếp tục",
		Vector2(0, 108),
		44,
		SettingsDialog.GREEN_ON,
		SettingsDialog.GREEN_ON_PRESSED,
		SettingsDialog.PAPER,
		_font
	)
	resume_button.pressed.connect(resume)
	vbox.add_child(resume_button)

	settings_button = SettingsDialog.make_button(
		"Cài đặt",
		Vector2(0, 96),
		40,
		SettingsDialog.PARCHMENT,
		SettingsDialog.PARCHMENT.darkened(0.12),
		SettingsDialog.INK,
		_font
	)
	settings_button.pressed.connect(open_settings)
	vbox.add_child(settings_button)

	quit_button = SettingsDialog.make_button(
		"Rút lui / Về bản đồ",
		Vector2(0, 96),
		38,
		SettingsDialog.RIBBON,
		SettingsDialog.RIBBON_DARK,
		SettingsDialog.PAPER,
		_font
	)
	quit_button.pressed.connect(quit_battle)
	vbox.add_child(quit_button)


func _on_settings_closed() -> void:
	settings_dialog = null


func _on_backdrop_input(event: InputEvent) -> void:
	if SettingsDialog.is_tap_event(event):
		get_viewport().set_input_as_handled()
		resume()


func _animate_open() -> void:
	if card_panel == null:
		return
	card_panel.pivot_offset = card_panel.size / 2.0
	card_panel.scale = Vector2(0.88, 0.88)
	var tween := create_tween()
	tween.tween_property(card_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
