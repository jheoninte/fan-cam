extends Node
## Lightweight mobile haptics (no-op on desktop).

const PATTERNS := {
	"tap": [[0, 8, 0.25]],
	"switch": [[0, 10, 0.3]],
	"static": [[0, 8, 0.4], [40, 8, 0.3]],
}


func play(pattern: String) -> void:
	if not Settings.haptics_on or not OS.has_feature("mobile"):
		return
	for p in PATTERNS.get(pattern, []):
		_pulse(int(p[0]), int(p[1]), float(p[2]))


func _pulse(delay_ms: int, dur_ms: int, amp: float) -> void:
	if delay_ms > 0:
		await get_tree().create_timer(delay_ms / 1000.0).timeout
	Input.vibrate_handheld(dur_ms, amp)
