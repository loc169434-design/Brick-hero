class_name SettingsDialog
extends CanvasLayer
## Vietnamese "CÀI ĐẶT" modal overlay matching the game's warm parchment-and-ink aesthetic.
## Controls SFX, background music, haptic vibration, and an inline Privacy Policy view.

signal closed
signal sfx_toggled(enabled: bool)
signal music_toggled(enabled: bool)
signal vibration_toggled(enabled: bool)
signal privacy_requested

const FONT_PATH := "res://assets/fonts/baloo_2_extra_bold.ttf"
const INK := Color(0.16, 0.1, 0.06)
const PAPER := Color(1.0, 0.97, 0.88)
const PARCHMENT := Color(0.95, 0.89, 0.76)
const GOLD := Color(1.0, 0.8, 0.25)
const RIBBON := Color(0.75, 0.2, 0.15)
const RIBBON_DARK := Color(0.55, 0.12, 0.1)
const GREEN_ON := Color(0.24, 0.62, 0.3)
const GREEN_ON_PRESSED := Color(0.18, 0.48, 0.23)
const OFF_BG := Color(0.5, 0.44, 0.38)
const OFF_BG_PRESSED := Color(0.38, 0.33, 0.28)
const DIM := Color(0.0, 0.0, 0.0, 0.58)

const PRIVACY_SUMMARY_VI := (
	"Brickbound Hero là game chơi đơn ngoại tuyến.\n\n"
	+ "• Không thu thập, lưu trữ hay chia sẻ dữ liệu cá nhân.\n"
	+ "• Không có tài khoản đăng nhập, quảng cáo theo dõi hay phân tích bên thứ ba.\n"
	+ "• Tiến trình màn chơi và cài đặt chỉ lưu cục bộ ngay trên thiết bị của bạn.\n\n"
	+ "Tài liệu đầy đủ: docs/privacy_policy.md"
)

var settings: GameSettings
var free_on_close := true
var close_on_backdrop := true

var backdrop: ColorRect
var card_panel: PanelContainer
var main_box: VBoxContainer
var privacy_panel: VBoxContainer
var title_label: Label
var sfx_button: Button
var music_button: Button
var vibration_button: Button
var privacy_button: Button
var privacy_back_button: Button
var close_button: Button
var done_button: Button

var _closed := false
var _font: Font


func _init(p_settings: GameSettings = null) -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings = p_settings


func _ready() -> void:
	if settings == null:
		settings = GameSettings.shared()
	_font = ui_font()
	_build_ui()
	_refresh_toggles()
	if not settings.changed.is_connected(_refresh_toggles):
		settings.changed.connect(_refresh_toggles)
	_animate_open()


func setup(p_settings: GameSettings) -> SettingsDialog:
	if settings and settings.changed.is_connected(_refresh_toggles):
		settings.changed.disconnect(_refresh_toggles)
	settings = p_settings if p_settings != null else GameSettings.shared()
	if is_node_ready():
		if not settings.changed.is_connected(_refresh_toggles):
			settings.changed.connect(_refresh_toggles)
		_refresh_toggles()
	return self


func show_privacy() -> void:
	privacy_requested.emit()
	if main_box and privacy_panel:
		main_box.visible = false
		privacy_panel.visible = true
		title_label.text = "CHÍNH SÁCH BẢO MẬT"
		Sfx.play(&"tick")


func hide_privacy() -> void:
	if main_box and privacy_panel:
		privacy_panel.visible = false
		main_box.visible = true
		title_label.text = "CÀI ĐẶT"
		Sfx.play(&"untick")


func is_privacy_visible() -> bool:
	return privacy_panel != null and privacy_panel.visible


func close() -> void:
	if _closed:
		return
	_closed = true
	Sfx.play(&"untick")
	closed.emit()
	if free_on_close:
		queue_free()
	else:
		hide()


## Handles Back action: closes Privacy subview first if open, otherwise closes dialog.
func handle_back() -> bool:
	if is_privacy_visible():
		hide_privacy()
		return true
	close()
	return true


func _build_ui() -> void:
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root_ctrl)

	backdrop = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = DIM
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

	card_panel = make_card(Vector2(860, 0))
	center.add_child(card_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 24)
	card_panel.add_child(outer)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	outer.add_child(header)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(72, 72)
	header.add_child(spacer)

	title_label = make_label("CÀI ĐẶT", 52, INK, _font)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title_label)

	close_button = make_button("✕", Vector2(72, 72), 38, RIBBON, RIBBON_DARK, PAPER, _font)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	main_box = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 20)
	outer.add_child(main_box)

	sfx_button = _add_toggle_row(main_box, "Âm thanh", _on_sfx_pressed)
	music_button = _add_toggle_row(main_box, "Nhạc nền", _on_music_pressed)
	vibration_button = _add_toggle_row(main_box, "Rung", _on_vibration_pressed)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 3)
	divider.color = Color(INK, 0.16)
	main_box.add_child(divider)

	privacy_button = make_button("Chính sách bảo mật", Vector2(0, 88), 34, PARCHMENT, PARCHMENT.darkened(0.12), INK, _font)
	privacy_button.pressed.connect(show_privacy)
	main_box.add_child(privacy_button)

	done_button = make_button("ĐÓNG", Vector2(0, 96), 40, RIBBON, RIBBON_DARK, PAPER, _font)
	done_button.pressed.connect(close)
	main_box.add_child(done_button)

	privacy_panel = VBoxContainer.new()
	privacy_panel.visible = false
	privacy_panel.add_theme_constant_override("separation", 24)
	outer.add_child(privacy_panel)

	var summary_box := PanelContainer.new()
	var summary_style := StyleBoxFlat.new()
	summary_style.bg_color = PARCHMENT
	summary_style.border_color = Color(INK, 0.35)
	summary_style.set_border_width_all(3)
	summary_style.set_corner_radius_all(24)
	summary_style.set_content_margin_all(24)
	summary_box.add_theme_stylebox_override("panel", summary_style)
	privacy_panel.add_child(summary_box)

	var summary := make_label(PRIVACY_SUMMARY_VI, 30, INK, _font)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size = Vector2(720, 0)
	summary_box.add_child(summary)

	privacy_back_button = make_button("QUAY LẠI", Vector2(0, 92), 38, RIBBON, RIBBON_DARK, PAPER, _font)
	privacy_back_button.pressed.connect(hide_privacy)
	privacy_panel.add_child(privacy_back_button)


func _add_toggle_row(parent: VBoxContainer, label_text: String, handler: Callable) -> Button:
	var row_panel := PanelContainer.new()
	var row_style := StyleBoxFlat.new()
	row_style.bg_color = PARCHMENT
	row_style.border_color = Color(INK, 0.3)
	row_style.set_border_width_all(3)
	row_style.set_corner_radius_all(28)
	row_style.content_margin_left = 28
	row_style.content_margin_right = 18
	row_style.content_margin_top = 14
	row_style.content_margin_bottom = 14
	row_panel.add_theme_stylebox_override("panel", row_style)
	parent.add_child(row_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	row_panel.add_child(hbox)

	var lbl := make_label(label_text, 38, INK, _font)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(lbl)

	var toggle := make_button("BẬT", Vector2(190, 76), 34, GREEN_ON, GREEN_ON_PRESSED, PAPER, _font)
	toggle.pressed.connect(handler)
	hbox.add_child(toggle)
	return toggle


func _refresh_toggles() -> void:
	if settings == null:
		return
	_style_toggle(sfx_button, settings.sfx_enabled)
	_style_toggle(music_button, settings.music_enabled)
	_style_toggle(vibration_button, settings.vibration_enabled)


func _style_toggle(btn: Button, is_on: bool) -> void:
	if btn == null:
		return
	btn.text = "BẬT" if is_on else "TẮT"
	var bg := GREEN_ON if is_on else OFF_BG
	var pressed_bg := GREEN_ON_PRESSED if is_on else OFF_BG_PRESSED
	apply_button_styles(btn, bg, pressed_bg, PAPER, 38)


func _on_sfx_pressed() -> void:
	var next := settings.toggle_sfx()
	sfx_toggled.emit(next)
	if next:
		Sfx.play(&"tick")


func _on_music_pressed() -> void:
	var next := settings.toggle_music()
	music_toggled.emit(next)
	Sfx.play(&"tick" if next else &"untick")


func _on_vibration_pressed() -> void:
	var next := settings.toggle_vibration()
	vibration_toggled.emit(next)
	Sfx.play(&"tick" if next else &"untick")
	if next:
		Haptics.tap()


func _on_backdrop_input(event: InputEvent) -> void:
	if not close_on_backdrop:
		return
	if is_tap_event(event):
		get_viewport().set_input_as_handled()
		close()


static func is_tap_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	return false


func _animate_open() -> void:
	if card_panel == null:
		return
	card_panel.pivot_offset = card_panel.size / 2.0
	card_panel.scale = Vector2(0.88, 0.88)
	var tween := create_tween()
	tween.tween_property(card_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Shared UI builders reused across mobile shell dialogs.
static func ui_font() -> Font:
	return load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font


static func make_card(min_size := Vector2(860, 0), pad := 36) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = INK
	style.set_border_width_all(8)
	style.set_corner_radius_all(48)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = 18
	style.set_content_margin_all(pad)
	panel.add_theme_stylebox_override("panel", style)
	return panel


static func make_label(text: String, font_size: int, color := INK, font: Font = null) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", font if font else ui_font())
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


static func make_button(
	text: String,
	min_size: Vector2,
	font_size: int,
	bg := RIBBON,
	pressed_bg := RIBBON_DARK,
	text_color := PAPER,
	font: Font = null
) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", font if font else ui_font())
	btn.add_theme_font_size_override("font_size", font_size)
	var radius := int(min_size.y / 2.0) if min_size.y > 0.0 else 44
	apply_button_styles(btn, bg, pressed_bg, text_color, radius)
	return btn


static func apply_button_styles(btn: Button, bg: Color, pressed_bg: Color, text_color: Color, radius: int) -> void:
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", text_color)
	btn.add_theme_color_override("font_pressed_color", text_color)
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = pressed_bg if state == "pressed" else (bg.lightened(0.06) if state == "hover" else bg)
		style.border_color = INK
		style.set_border_width_all(6)
		style.set_corner_radius_all(radius)
		style.content_margin_left = 24
		style.content_margin_right = 24
		style.content_margin_top = 12
		style.content_margin_bottom = 12
		btn.add_theme_stylebox_override(state, style)
