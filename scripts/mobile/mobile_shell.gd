class_name MobileShell
extends Node
## Central mobile lifecycle & modal navigation coordinator.
## Handles Android Back navigation (stack-based), pause/focus-out/close auto-saving,
## audio pause/resume, and opening Settings / Pause / ComingSoon / Confirm dialogs.

signal back_handled(id: StringName)
signal app_paused
signal app_resumed
signal close_requested
signal saves_flushed(count: int)
signal quit_confirmed

const PRIORITY_MAP := 0
const PRIORITY_SCREEN := 10
const PRIORITY_MODAL := 20
const PRIORITY_CONFIRM := 30

static var _instance: MobileShell

var settings: GameSettings
var quit_on_confirm := true

var active_settings: SettingsDialog
var active_pause: PauseDialog
var active_coming_soon: ComingSoonDialog
var active_confirm: CanvasLayer

var _save_callbacks := {}
var _back_stack: Array[Dictionary] = []
var _next_seq := 0


func _init(p_settings: GameSettings = null) -> void:
	name = "MobileShell"
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings = p_settings


func _enter_tree() -> void:
	if _instance == null:
		_instance = self


func _ready() -> void:
	if settings == null:
		settings = GameSettings.shared()
	settings.apply()
	var tree := get_tree()
	if tree:
		tree.set_quit_on_go_back(false)


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


static func instance() -> MobileShell:
	return _instance


static func ensure(parent: Node = null, p_settings: GameSettings = null) -> MobileShell:
	if is_instance_valid(_instance):
		return _instance
	var shell := MobileShell.new(p_settings)
	if parent:
		parent.add_child(shell)
	else:
		var tree := Engine.get_main_loop() as SceneTree
		if tree and tree.root:
			tree.root.add_child.call_deferred(shell)
	return shell


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			handle_back_request()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			flush_saves()
			Bgm.set_paused(true)
			Sfx.pause_all(true)
			app_paused.emit()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			Bgm.set_paused(false)
			Sfx.pause_all(false)
			app_resumed.emit()
		NOTIFICATION_WM_CLOSE_REQUEST:
			flush_saves()
			close_requested.emit()


## Registers an idempotent save callback by name. Invoked on pause, focus-out, close, and quit.
func register_save_callback(id: StringName, callback: Callable) -> void:
	if callback.is_valid():
		_save_callbacks[id] = callback


func unregister_save_callback(id: StringName) -> void:
	_save_callbacks.erase(id)


func flush_saves() -> int:
	var count := 0
	for id: StringName in _save_callbacks.keys():
		var cb: Callable = _save_callbacks[id]
		if cb.is_valid():
			cb.call()
			count += 1
		else:
			_save_callbacks.erase(id)
	saves_flushed.emit(count)
	return count


## Pushes a back handler onto the priority stack. Highest priority (then most recent) handles Back first.
func push_back_handler(id: StringName, handler: Callable, priority: int = PRIORITY_SCREEN) -> void:
	pop_back_handler(id)
	if not handler.is_valid():
		return
	_next_seq += 1
	_back_stack.append({
		"id": id,
		"handler": handler,
		"priority": priority,
		"seq": _next_seq,
	})
	_back_stack.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["priority"]) != int(b["priority"]):
			return int(a["priority"]) < int(b["priority"])
		return int(a["seq"]) < int(b["seq"]))


func pop_back_handler(id: StringName) -> bool:
	for i in range(_back_stack.size() - 1, -1, -1):
		if _back_stack[i]["id"] == id:
			_back_stack.remove_at(i)
			return true
	return false


func has_back_handler(id: StringName) -> bool:
	for entry in _back_stack:
		if entry["id"] == id:
			return true
	return false


func top_back_handler_id() -> StringName:
	return _back_stack.back()["id"] if not _back_stack.is_empty() else &""


func clear_back_handlers() -> void:
	_back_stack.clear()


## Delegates a back press down the active handler stack. Returns true if consumed.
func handle_back_request() -> bool:
	for i in range(_back_stack.size() - 1, -1, -1):
		if i >= _back_stack.size():
			continue
		var entry: Dictionary = _back_stack[i]
		var id: StringName = entry["id"]
		var handler: Callable = entry["handler"]
		if not handler.is_valid():
			_back_stack.remove_at(i)
			continue
		var result: Variant = handler.call()
		var consumed := true if not (result is bool) else bool(result)
		if consumed:
			back_handled.emit(id)
			return true
	return false


func open_settings() -> SettingsDialog:
	if is_instance_valid(active_settings):
		return active_settings
	var s := settings if settings != null else GameSettings.shared()
	var dialog := SettingsDialog.new(s)
	active_settings = dialog
	add_child(dialog)
	push_back_handler(&"settings_dialog", dialog.handle_back, PRIORITY_MODAL)
	dialog.closed.connect(func() -> void:
		pop_back_handler(&"settings_dialog")
		if active_settings == dialog:
			active_settings = null)
	return dialog


func open_pause(on_resume := Callable(), on_quit := Callable(), confirm_quit := false) -> PauseDialog:
	if is_instance_valid(active_pause):
		return active_pause
	var s := settings if settings != null else GameSettings.shared()
	var quit_action := on_quit
	if confirm_quit and on_quit.is_valid():
		quit_action = func() -> void:
			open_leave_confirm(
				"Rời trận đấu?",
				"Rút lui lúc này sẽ chưa tính thắng màn. Bạn muốn về bản đồ không?",
				on_quit
			)
	var dialog := PauseDialog.new(on_resume, quit_action, s)
	active_pause = dialog
	add_child(dialog)
	push_back_handler(&"pause_dialog", dialog.handle_back, PRIORITY_MODAL)
	dialog.closed.connect(func() -> void:
		pop_back_handler(&"pause_dialog")
		if active_pause == dialog:
			active_pause = null)
	return dialog


func open_coming_soon(after_level: int = 36, body: String = ComingSoonDialog.DEFAULT_BODY) -> ComingSoonDialog:
	if is_instance_valid(active_coming_soon):
		return active_coming_soon
	var dialog := ComingSoonDialog.new(after_level, body)
	active_coming_soon = dialog
	add_child(dialog)
	push_back_handler(&"coming_soon_dialog", dialog.handle_back, PRIORITY_MODAL)
	dialog.closed.connect(func() -> void:
		pop_back_handler(&"coming_soon_dialog")
		if active_coming_soon == dialog:
			active_coming_soon = null)
	return dialog


func open_leave_confirm(title: String, message: String, on_confirm: Callable) -> CanvasLayer:
	return open_confirm(title, message, "Đồng ý", "Ở lại", on_confirm, Callable(), &"leave_confirm")


func open_quit_confirm() -> CanvasLayer:
	return open_confirm(
		"Thoát trò chơi?",
		"Bạn muốn thoát Brickbound Hero? Tiến trình đã được lưu trên thiết bị.",
		"Thoát",
		"Ở lại",
		confirm_quit,
		Callable(),
		&"quit_confirm"
	)


func confirm_quit() -> void:
	flush_saves()
	quit_confirmed.emit()
	if quit_on_confirm and is_inside_tree():
		get_tree().quit()


## Opens a reusable Vietnamese confirmation modal on top of all other UI.
func open_confirm(
	title: String,
	message: String,
	confirm_text := "Đồng ý",
	cancel_text := "Hủy",
	on_confirm := Callable(),
	on_cancel := Callable(),
	handler_id: StringName = &"confirm_dialog"
) -> CanvasLayer:
	if is_instance_valid(active_confirm):
		active_confirm.queue_free()
		active_confirm = null

	var modal := CanvasLayer.new()
	modal.layer = 25
	modal.process_mode = Node.PROCESS_MODE_ALWAYS
	active_confirm = modal
	add_child(modal)

	var font := SettingsDialog.ui_font()
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.add_child(root_ctrl)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = SettingsDialog.DIM
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	root_ctrl.add_child(backdrop)

	var safe_margin := MarginContainer.new()
	safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	SafeArea.apply_padding(safe_margin, 32)
	root_ctrl.add_child(safe_margin)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_margin.add_child(center)

	var card := SettingsDialog.make_card(Vector2(800, 0), 38)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	card.add_child(vbox)

	var title_lbl := SettingsDialog.make_label(title, 48, SettingsDialog.INK, font)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(title_lbl)

	var msg_lbl := SettingsDialog.make_label(message, 32, SettingsDialog.INK, font)
	msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.custom_minimum_size = Vector2(680, 0)
	vbox.add_child(msg_lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	vbox.add_child(row)

	var cancel_btn := SettingsDialog.make_button(
		cancel_text,
		Vector2(0, 92),
		36,
		SettingsDialog.PARCHMENT,
		SettingsDialog.PARCHMENT.darkened(0.12),
		SettingsDialog.INK,
		font
	)
	cancel_btn.name = "CancelButton"
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cancel_btn)

	var ok_btn := SettingsDialog.make_button(
		confirm_text,
		Vector2(0, 92),
		36,
		SettingsDialog.RIBBON,
		SettingsDialog.RIBBON_DARK,
		SettingsDialog.PAPER,
		font
	)
	ok_btn.name = "ConfirmButton"
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ok_btn)

	var state := {"closed": false}
	var close_modal := func(accepted: bool) -> void:
		if state["closed"]:
			return
		state["closed"] = true
		pop_back_handler(handler_id)
		if active_confirm == modal:
			active_confirm = null
		modal.queue_free()
		if accepted:
			Sfx.play(&"tick")
			if on_confirm.is_valid():
				on_confirm.call()
		else:
			Sfx.play(&"untick")
			if on_cancel.is_valid():
				on_cancel.call()

	cancel_btn.pressed.connect(func() -> void: close_modal.call(false))
	ok_btn.pressed.connect(func() -> void: close_modal.call(true))
	backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if SettingsDialog.is_tap_event(event):
			modal.get_viewport().set_input_as_handled()
			close_modal.call(false))

	push_back_handler(handler_id, func() -> bool:
		close_modal.call(false)
		return true, PRIORITY_CONFIRM)
	return modal
