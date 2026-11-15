class_name SafeArea
extends RefCounted
## Computes portrait 1080x1920 safe-area margins from DisplayServer so notches,
## camera cutouts, and bottom gesture bars never clip top HUD or bottom buttons.

const DESIGN_SIZE := Vector2(1080.0, 1920.0)
const MAX_TOP_MARGIN := 220.0
const MAX_BOTTOM_MARGIN := 200.0
const MAX_SIDE_MARGIN := 120.0


## Computes safe-area margins in 1080x1920 canvas coordinates (for canvas_items + expand).
## Clamps invalid or oversized OS cutouts so HUD controls always remain usable.
static func compute_margins(safe_rect: Rect2i, screen_size: Vector2i, design_size: Vector2 = DESIGN_SIZE) -> Dictionary:
	if screen_size.x <= 0 or screen_size.y <= 0 or safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return _empty(design_size)
	if design_size.x <= 0.0 or design_size.y <= 0.0:
		return _empty(DESIGN_SIZE)

	var scale := minf(float(screen_size.x) / design_size.x, float(screen_size.y) / design_size.y)
	if scale <= 0.0:
		return _empty(design_size)

	var raw_left := maxi(safe_rect.position.x, 0)
	var raw_top := maxi(safe_rect.position.y, 0)
	var raw_right := maxi(screen_size.x - safe_rect.end.x, 0)
	var raw_bottom := maxi(screen_size.y - safe_rect.end.y, 0)

	var left := clampf(float(raw_left) / scale, 0.0, MAX_SIDE_MARGIN)
	var top := clampf(float(raw_top) / scale, 0.0, MAX_TOP_MARGIN)
	var right := clampf(float(raw_right) / scale, 0.0, MAX_SIDE_MARGIN)
	var bottom := clampf(float(raw_bottom) / scale, 0.0, MAX_BOTTOM_MARGIN)

	var viewport_size := Vector2(float(screen_size.x) / scale, float(screen_size.y) / scale)
	var rect := Rect2(
		Vector2(left, top),
		Vector2(maxf(viewport_size.x - left - right, 0.0), maxf(viewport_size.y - top - bottom, 0.0))
	)
	return {
		"top": top,
		"bottom": bottom,
		"left": left,
		"right": right,
		"viewport_size": viewport_size,
		"safe_rect": rect,
	}


## Queries the active DisplayServer safe area and converts it to 1080x1920 canvas margins.
static func current(design_size: Vector2 = DESIGN_SIZE) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return _empty(design_size)
	var screen := DisplayServer.screen_get_size()
	if screen.x <= 0 or screen.y <= 0:
		screen = DisplayServer.window_get_size()
	# In desktop windowed preview on a landscape monitor, the OS taskbar is outside the game window.
	if not OS.has_feature("mobile") and screen.x > screen.y:
		return _empty(design_size)
	var safe := DisplayServer.get_display_safe_area()
	return compute_margins(safe, screen, design_size)


static func safe_rect(margins: Dictionary = {}) -> Rect2:
	var m := margins if not margins.is_empty() else current()
	return m.get("safe_rect", Rect2(Vector2.ZERO, DESIGN_SIZE))


## Returns a top HUD Y coordinate that clears the top notch/status bar plus `min_pad`.
static func hud_top(base_y: float = 36.0, min_pad: float = 12.0, margins: Dictionary = {}) -> float:
	var m := margins if not margins.is_empty() else current()
	return maxf(base_y, float(m.get("top", 0.0)) + min_pad)


## Returns a bottom HUD control's top-left Y coordinate that clears the bottom gesture bar.
static func hud_bottom_y(control_height: float, base_margin: float = 34.0, min_pad: float = 12.0, margins: Dictionary = {}) -> float:
	var m := margins if not margins.is_empty() else current()
	var viewport: Vector2 = m.get("viewport_size", DESIGN_SIZE)
	var margin_bottom := maxf(base_margin, float(m.get("bottom", 0.0)) + min_pad)
	return viewport.y - margin_bottom - control_height


## Applies safe-area margins plus `base_padding` to a MarginContainer.
static func apply_padding(container: MarginContainer, base_padding: int = 0, margins: Dictionary = {}) -> void:
	if container == null:
		return
	var m := margins if not margins.is_empty() else current()
	container.add_theme_constant_override("margin_left", base_padding + roundi(float(m.get("left", 0.0))))
	container.add_theme_constant_override("margin_top", base_padding + roundi(float(m.get("top", 0.0))))
	container.add_theme_constant_override("margin_right", base_padding + roundi(float(m.get("right", 0.0))))
	container.add_theme_constant_override("margin_bottom", base_padding + roundi(float(m.get("bottom", 0.0))))


static func _empty(design_size: Vector2) -> Dictionary:
	return {
		"top": 0.0,
		"bottom": 0.0,
		"left": 0.0,
		"right": 0.0,
		"viewport_size": design_size,
		"safe_rect": Rect2(Vector2.ZERO, design_size),
	}
