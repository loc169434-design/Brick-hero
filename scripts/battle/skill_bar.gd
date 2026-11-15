class_name SkillBar
extends Node2D
## The hero's rage bar and skill button, in the strip under the board where a thumb rests.
## The bar fills as squares clear; full, the button lights up and a tap (or Space) asks for the
## skill with `pressed`. The BattleManager decides whether it goes off.
## K switches the skill for this fight, to try them; on the campaign the forge picks it.
##
## Art, if present: assets/ui/rage_bar_frame.png and rage_bar_fill.png for the bar,
## assets/ui/skill_<id>.png for the button. Without it both are drawn.

## The skill button was tapped.
signal pressed
## The second skill button (unlocked after Act 3) was tapped.
signal second_pressed

const UI_DIR := "res://assets/ui/"
const BAR := Rect2(40, 92, 760, 34)
const BAR_RADIUS := 10
const BAR_RIM := 4
const BUTTON_CENTER := Vector2(935, 105)
const BUTTON_RADIUS := 82.0
## The button's ring of progress, outside its rim.
const RING_WIDTH := 10.0
const LABEL_SIZE := 26
## The bar's fill slides to a new value over this long.
const FILL_TIME := 0.45

const RAGE := Color(1.0, 0.5, 0.1)
const RAGE_HOT := Color(1.0, 0.85, 0.3)
const RIM := Color(0.17, 0.1, 0.05)
const EMPTY := Color(0.08, 0.05, 0.04, 0.92)
const TEXT := Color(0.92, 0.92, 0.96)
const TEXT_DIM := Color(0.6, 0.6, 0.7)
const OUTLINE := Color(0.1, 0.07, 0.05)

var state: BattleState

## The rage the bar shows, sliding toward state.rage.
var _shown := 0.0
var _fill_tween: Tween
## Shakes the button when it's tapped before it's charged.
var _nudge := 0.0
var _box := StyleBoxFlat.new()
var _frame: Texture2D
var _fill: Texture2D


func _ready() -> void:
	_frame = _load(UI_DIR + "rage_bar_frame.png")
	_fill = _load(UI_DIR + "rage_bar_fill.png")
	_box.shadow_color = Color(0, 0, 0, 0.35)


func show_state(p_state: BattleState) -> void:
	state = p_state
	if _fill_tween:
		_fill_tween.kill()
	_shown = state.rage
	queue_redraw()


## Slides the bar to the state's rage after a move or a skill.
func refresh() -> void:
	if not state:
		return
	if _fill_tween:
		_fill_tween.kill()
	_fill_tween = create_tween()
	_fill_tween.tween_method(func(v: float) -> void: _shown = v, _shown, float(state.rage), FILL_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## The skill isn't charged: the button shakes its head.
func refuse() -> void:
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void: _nudge = sin(t * TAU * 3.0) * 10.0 * (1.0 - t), 0.0, 1.0, 0.35)


func _has_second() -> bool:
	return state != null and not state.rules.unarmed and BattleState.SKILLS.has(state.skill_for_slot(2))


func _bar_rect() -> Rect2:
	return Rect2(BAR.position, Vector2(600.0, BAR.size.y)) if _has_second() else BAR


func _button_center(slot: int) -> Vector2:
	if not _has_second():
		return BUTTON_CENTER
	return Vector2(765.0, BUTTON_CENTER.y) if slot == 1 else Vector2(950.0, BUTTON_CENTER.y)


func _button_radius() -> float:
	return 70.0 if _has_second() else BUTTON_RADIUS


func _unhandled_input(event: InputEvent) -> void:
	if not state or state.outcome != BattleState.Outcome.ONGOING or state.rules.unarmed:
		return
	var r := _button_radius() + RING_WIDTH
	if event is InputEventScreenTouch and event.pressed:
		var local := to_local(event.position)
		if local.distance_to(_button_center(1)) <= r:
			get_viewport().set_input_as_handled()
			pressed.emit()
		elif _has_second() and local.distance_to(_button_center(2)) <= r:
			get_viewport().set_input_as_handled()
			second_pressed.emit()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				get_viewport().set_input_as_handled()
				pressed.emit()
			KEY_L, KEY_2:
				if _has_second():
					get_viewport().set_input_as_handled()
					second_pressed.emit()
			KEY_K:
				get_viewport().set_input_as_handled()
				var ids := BattleState.SKILLS.keys()
				state.rules.skill = ids[(ids.find(state.rules.skill) + 1) % ids.size()]


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not state:
		return
	if state.rules.unarmed:
		_rounded(BAR.grow(BAR_RIM), RIM, BAR_RADIUS + BAR_RIM, 6)
		_rounded(BAR, EMPTY, BAR_RADIUS)
		var label := "TAY KHÔNG — KHÔNG KỸ NĂNG"
		_text(label, BAR.position + Vector2((BAR.size.x - _width(label, LABEL_SIZE)) / 2, -12), LABEL_SIZE, TEXT_DIM)
		return
	var fraction := clampf(_shown / state.rules.rage_max, 0.0, 1.0)
	var charged_1 := state.skill_ready(1)
	var charged_2 := _has_second() and state.skill_ready(2)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
	_draw_bar(fraction, charged_1 or charged_2, pulse)
	_draw_button_slot(1, fraction, charged_1, pulse)
	if _has_second():
		_draw_button_slot(2, fraction, charged_2, pulse)


## A framed bar like the health bars above, filling with fire; full, it glows and throbs.
func _draw_bar(fraction: float, charged: bool, pulse: float) -> void:
	var bar := _bar_rect()
	_text("NỘ", bar.position + Vector2(4, -12), LABEL_SIZE, RAGE_HOT)
	var count := "%d/%d" % [roundi(_shown), state.rules.rage_max]
	_text(count, bar.position + Vector2(bar.size.x - _width(count, LABEL_SIZE) - 4, -12), LABEL_SIZE, TEXT)
	if _frame and _fill:
		draw_texture_rect(_frame, bar.grow(BAR_RIM), false)
		var source := Rect2(Vector2.ZERO, Vector2(_fill.get_width() * fraction, _fill.get_height()))
		draw_texture_rect_region(_fill, Rect2(bar.position, Vector2(bar.size.x * fraction, bar.size.y)), source)
		return
	_rounded(bar.grow(BAR_RIM), RIM, BAR_RADIUS + BAR_RIM, 6)
	_rounded(bar, EMPTY, BAR_RADIUS)
	var filled := Rect2(bar.position, Vector2(bar.size.x * fraction, bar.size.y))
	_rounded(filled, RAGE.lerp(RAGE_HOT, pulse * 0.6) if charged else RAGE, BAR_RADIUS)
	_rounded(Rect2(filled.position + Vector2(5, 4), Vector2(filled.size.x - 10, bar.size.y * 0.3)), Color(1, 1, 1, 0.3), 4)


## A round button: dim with a ring of progress around it while the bar fills, then bright,
## swelling and ringed with fire. Its name sits underneath.
func _draw_button_slot(slot: int, fraction: float, charged: bool, pulse: float) -> void:
	var skill_id := state.skill_for_slot(slot)
	var center := _button_center(slot) + Vector2(_nudge, 0)
	var radius := _button_radius() * (1.0 + (0.05 * pulse if charged else 0.0))
	draw_circle(center + Vector2(0, 6), radius + BAR_RIM + RING_WIDTH, Color(0, 0, 0, 0.35))
	draw_circle(center, radius + BAR_RIM + RING_WIDTH, RIM)
	if charged:
		draw_arc(center, radius + RING_WIDTH / 2, 0, TAU, 64, RAGE.lerp(RAGE_HOT, pulse), RING_WIDTH, true)
	elif fraction > 0.0:
		draw_arc(center, radius + RING_WIDTH / 2, -PI / 2, -PI / 2 + TAU * fraction, 64, RAGE, RING_WIDTH, true)
	draw_circle(center, radius, Color(0.32, 0.12, 0.05) if charged else EMPTY)
	draw_icon(self, skill_id, center, radius, RAGE_HOT if charged else TEXT_DIM, Color.WHITE if charged else Color(0.45, 0.45, 0.5))
	var label: String = BattleState.SKILLS.get(skill_id, "")
	_text(label, center + Vector2(-_width(label, LABEL_SIZE) / 2, -radius - RING_WIDTH - 12), LABEL_SIZE, RAGE_HOT if charged else TEXT_DIM)


## `skill`'s button art on `canvas`, filling a circle of `radius` at `center`, shaded by `tint`.
## Without the art it draws an emblem in `color`: a cracked shield for Phá Giáp, a cross for
## Hồi Quang. The forge uses it too.
static func draw_icon(canvas: CanvasItem, skill: String, center: Vector2, radius: float, color: Color, tint := Color.WHITE) -> void:
	var icon := _load("%sskill_%s.png" % [UI_DIR, skill])
	if icon:
		var size := Vector2.ONE * radius * 1.8
		canvas.draw_texture_rect(icon, Rect2(center - size / 2, size), false, tint)
		return
	var size := radius * 0.55
	match skill:
		"armor_breaker":
			var shield := PackedVector2Array([center + Vector2(-size, -size * 0.8), center + Vector2(size, -size * 0.8), center + Vector2(size * 0.85, size * 0.3), center + Vector2(0, size), center + Vector2(-size * 0.85, size * 0.3)])
			canvas.draw_colored_polygon(shield, color)
			canvas.draw_polyline(PackedVector2Array([center + Vector2(0.1 * size, -size * 0.8), center + Vector2(-0.2 * size, -0.1 * size), center + Vector2(0.2 * size, 0.2 * size), center + Vector2(-0.05 * size, size * 0.9)]), RIM, maxf(size * 0.15, 2.0))
		"second_wind":
			canvas.draw_rect(Rect2(center - Vector2(size * 0.3, size), Vector2(size * 0.6, size * 2)), color)
			canvas.draw_rect(Rect2(center - Vector2(size, size * 0.3), Vector2(size * 2, size * 0.6)), color)
		"thunder_slash":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(size * 0.2, -size), center + Vector2(-size * 0.55, size * 0.1), center + Vector2(-0.02 * size, size * 0.1), center + Vector2(-size * 0.25, size), center + Vector2(size * 0.6, -size * 0.2), center + Vector2(size * 0.05, -size * 0.2)]), color)
		"iron_guard":
			var shield := PackedVector2Array([center + Vector2(-size, -size * 0.8), center + Vector2(size, -size * 0.8), center + Vector2(size * 0.85, size * 0.3), center + Vector2(0, size), center + Vector2(-size * 0.85, size * 0.3)])
			canvas.draw_colored_polygon(shield, color)
			canvas.draw_arc(center, size * 0.45, 0, TAU, 24, RIM, maxf(size * 0.14, 2.0))
		"blade_vortex":
			for k in 3:
				canvas.draw_arc(center, size * (0.35 + 0.3 * k), k * 2.1, k * 2.1 + 3.6, 20, color, maxf(size * 0.16, 2.0))
		"starfall_strike":
			var points := PackedVector2Array()
			for k in 10:
				var r := size if k % 2 == 0 else size * 0.42
				points.append(center + Vector2(0, -r).rotated(k * TAU / 10))
			canvas.draw_colored_polygon(points, color)
		"tumble_cut":
			# A roll, and the cut coming out of it.
			canvas.draw_arc(center, size * 0.7, 0.6, 5.2, 20, color, maxf(size * 0.2, 2.0))
			canvas.draw_line(center + Vector2(-size * 0.2, size * 0.5), center + Vector2(size, -size), color, maxf(size * 0.22, 2.0))
		"shield_charge":
			# A shield driven forward.
			var shield := PackedVector2Array([center + Vector2(-size, -size * 0.8), center + Vector2(size * 0.4, -size * 0.8), center + Vector2(size * 0.3, size * 0.3), center + Vector2(-size * 0.3, size), center + Vector2(-size * 0.9, size * 0.3)])
			canvas.draw_colored_polygon(shield, color)
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(size * 0.55, -size * 0.45), center + Vector2(size, 0), center + Vector2(size * 0.55, size * 0.45)]), color)
		"royal_rally":
			# A crown.
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-size, size * 0.6), center + Vector2(-size, -size * 0.5), center + Vector2(-size * 0.5, size * 0.05), center + Vector2(0, -size * 0.8), center + Vector2(size * 0.5, size * 0.05), center + Vector2(size, -size * 0.5), center + Vector2(size, size * 0.6)]), color)
		"obsidian_cleave":
			# A heavy blade coming down slantwise.
			var blade := PackedVector2Array([center + Vector2(size * 0.8, -size), center + Vector2(size, -size * 0.75), center + Vector2(-size * 0.55, size), center + Vector2(-size, size * 0.55)])
			canvas.draw_colored_polygon(blade, color)
			canvas.draw_line(center + Vector2(size * 0.35, -size * 0.85), center + Vector2(size * 0.95, -size * 0.2), color, maxf(size * 0.2, 2.0))
		"frost_nova":
			# A snowflake.
			for k in 3:
				var arm := Vector2(0, -size).rotated(k * PI / 3)
				canvas.draw_line(center - arm, center + arm, color, maxf(size * 0.18, 2.0))
				for end in [arm, -arm]:
					canvas.draw_line(center + end * 0.6, center + end * 0.6 + end.rotated(0.8) * 0.3, color, maxf(size * 0.12, 1.5))
					canvas.draw_line(center + end * 0.6, center + end * 0.6 + end.rotated(-0.8) * 0.3, color, maxf(size * 0.12, 1.5))
		"root_bind":
			# Intertwined roots curling tight.
			for k in [-1.0, 1.0]:
				canvas.draw_arc(center + Vector2(k * size * 0.25, 0), size * 0.65, -1.2, 2.0, 18, color, maxf(size * 0.22, 2.5))
			canvas.draw_line(center + Vector2(-size * 0.85, size * 0.4), center + Vector2(size * 0.85, -size * 0.4), color, maxf(size * 0.2, 2.0))


func _rounded(rect: Rect2, color: Color, radius: int, shadow := 0) -> void:
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return
	_box.bg_color = color
	_box.set_corner_radius_all(radius)
	_box.shadow_size = shadow
	_box.shadow_offset = Vector2(0, shadow * 0.6)
	_box.draw(get_canvas_item(), rect)


## Text sits on painted backgrounds, so it gets a dark outline to stay readable.
func _text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(OUTLINE, color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _width(text: String, font_size: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


static func _load(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null
