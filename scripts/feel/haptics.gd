class_name Haptics
extends RefCounted
## Safe handheld vibration wrapper gated by GameSettings.
## Keeps desktop and headless runs silent/no-op while preserving testable tracking state.

const LIGHT_MS := 20
const MEDIUM_MS := 45
const HEAVY_MS := 85
const MAX_DURATION_MS := 500

static var enabled: bool = true
static var last_duration_ms: int = 0
static var trigger_count: int = 0


static func set_enabled(value: bool) -> void:
	enabled = value


static func is_enabled() -> bool:
	return enabled


static func reset_tracking() -> void:
	last_duration_ms = 0
	trigger_count = 0


## Triggers a gentle haptic buzz if vibration is enabled. Returns whether it fired.
static func vibrate(duration_ms: int = MEDIUM_MS, amplitude: float = -1.0) -> bool:
	if not enabled or duration_ms <= 0:
		return false
	var clamped_ms := clampi(duration_ms, 1, MAX_DURATION_MS)
	var clamped_amp := clampf(amplitude, 0.0, 1.0) if amplitude >= 0.0 else -1.0
	last_duration_ms = clamped_ms
	trigger_count += 1
	if DisplayServer.get_name() != "headless":
		Input.vibrate_handheld(clamped_ms, clamped_amp)
	return true


static func tap() -> bool:
	return vibrate(LIGHT_MS, 0.4)


static func impact(strength: float = 0.5) -> bool:
	var s := clampf(strength, 0.0, 1.0)
	return vibrate(roundi(30.0 + 70.0 * s), maxf(s, 0.2))


static func heavy() -> bool:
	return vibrate(HEAVY_MS, 0.9)
