class_name ComingSoonDialog
extends CanvasLayer
## Vietnamese "CÒN TIẾP…" modal shown after conquering the current final stage (level 36 or 58),
## plus a reusable "Sắp có" badge builder for locked Forge tabs/features.

signal closed

const DEFAULT_TITLE := "CÒN TIẾP…"
const DEFAULT_BODY := "Bạn đã chinh phục hết các màn hiện tại! Chương mới đang được hoàn thiện..."

var after_level: int = 36
var body_text: String = DEFAULT_BODY
var free_on_close := true

var backdrop: ColorRect
var card_panel: PanelContainer
var title_label: Label
var subtitle_label: Label
var body_label: Label
var ok_button: Button
var close_button: Button

var _closed := false
var _font: Font


func _init(p_after_level: int = 36, p_body: String = DEFAULT_BODY) -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	after_level = p_after_level
	body_text = p_body if not p_body.is_empty() else DEFAULT_BODY


func _ready() -> void:
	_font = SettingsDialog.ui_font()
	_build_ui()
	_refresh_copy()
	_animate_open()


func setup(p_after_level: int = 36, p_body: String = DEFAULT_BODY) -> ComingSoonDialog:
	after_level = p_after_level
	body_text = p_body if not p_body.is_empty() else DEFAULT_BODY
	if is_node_ready():
		_refresh_copy()
	return self


func close() -> void:
	if _closed:
		return
	_closed = true
	Sfx.play(&"tick")
	closed.emit()
	if free_on_close:
		queue_free()
	else:
		hide()


func handle_back() -> bool:
	close()
	return true


## Creates a styled "Sắp có" badge label for locked Forge tabs, gear tiers, or map stops.
static func make_locked_badge(label_text: String = "Sắp có", font_size: int = 24) -> Label:
	var badge := Label.new()
	badge.text = label_text
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_override("font", SettingsDialog.ui_font())
	badge.add_theme_font_size_override("font_size", font_size)
	badge.add_theme_color_override("font_color", SettingsDialog.GOLD)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(SettingsDialog.INK, 0.92)
	style.border_color = SettingsDialog.GOLD
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	badge.add_theme_stylebox_override("normal", style)
	return badge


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

	card_panel = SettingsDialog.make_card(Vector2(840, 0), 40)
	center.add_child(card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	card_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(72, 72)
	header.add_child(spacer)

	title_label = SettingsDialog.make_label(DEFAULT_TITLE, 56, SettingsDialog.RIBBON, _font)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title_label)

	close_button = SettingsDialog.make_button(
		"✕",
		Vector2(72, 72),
		38,
		SettingsDialog.RIBBON,
		SettingsDialog.RIBBON_DARK,
		SettingsDialog.PAPER,
		_font
	)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	subtitle_label = SettingsDialog.make_label("", 30, SettingsDialog.INK, _font)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(subtitle_label)

	var body_box := PanelContainer.new()
	var body_style := StyleBoxFlat.new()
	body_style.bg_color = SettingsDialog.PARCHMENT
	body_style.border_color = Color(SettingsDialog.INK, 0.35)
	body_style.set_border_width_all(3)
	body_style.set_corner_radius_all(28)
	body_style.set_content_margin_all(28)
	body_box.add_theme_stylebox_override("panel", body_style)
	vbox.add_child(body_box)

	body_label = SettingsDialog.make_label(body_text, 34, SettingsDialog.INK, _font)
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.custom_minimum_size = Vector2(700, 0)
	body_box.add_child(body_label)

	ok_button = SettingsDialog.make_button(
		"Về bản đồ",
		Vector2(0, 100),
		42,
		SettingsDialog.RIBBON,
		SettingsDialog.RIBBON_DARK,
		SettingsDialog.PAPER,
		_font
	)
	ok_button.pressed.connect(close)
	vbox.add_child(ok_button)


func _refresh_copy() -> void:
	if body_label:
		body_label.text = body_text
	if subtitle_label:
		match after_level:
			36:
				subtitle_label.text = "Hoàn thành Hồi 2 · Hồi 3: Rừng Đen sắp ra mắt!"
			58:
				subtitle_label.text = "Hoàn thành Hồi 3 · Hồi 4: Vùng Núi sắp ra mắt!"
			_:
				subtitle_label.text = "Hành trình Brickbound Hero sẽ sớm tiếp tục!"


func _on_backdrop_input(event: InputEvent) -> void:
	if SettingsDialog.is_tap_event(event):
		get_viewport().set_input_as_handled()
		close()


func _animate_open() -> void:
	if card_panel == null:
		return
	card_panel.pivot_offset = card_panel.size / 2.0
	card_panel.scale = Vector2(0.88, 0.88)
	var tween := create_tween()
	tween.tween_property(card_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
