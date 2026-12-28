class_name SpeedStats
extends RefCounted
## Frame-time statistics of the speed test. A value nobody measured stays null and is
## shown as "not available"; nothing is filled in.
##   average fps = frames / total time
##   1 % low     = fps of the average of the slowest 1 % of frames (at least one frame)
##   99th percentile frame time = nearest rank


static func summarise(frame_ms: PackedFloat64Array) -> Dictionary:
	var n := frame_ms.size()
	if n == 0:
		return {"frames": 0, "seconds": 0.0, "avg_fps": null, "low1_fps": null, "avg_ms": null, "p99_ms": null}
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var total := 0.0
	for x in sorted:
		total += x
	var worst := ceili(n / 100.0)
	var worst_total := 0.0
	for i in worst:
		worst_total += sorted[n - 1 - i]
	return {"frames": n, "seconds": total / 1000.0, "avg_fps": 1000.0 * n / total, "low1_fps": 1000.0 * worst / worst_total,
		"avg_ms": total / n, "p99_ms": sorted[clampi(ceili(0.99 * n) - 1, 0, n - 1)]}


## Mean of the values the driver gave (> 0); null if it gave none.
static func mean_given(values: PackedFloat64Array) -> Variant:
	var sum := 0.0
	var n := 0
	for x in values:
		if x > 0.0:
			sum += x
			n += 1
	return sum / n if n > 0 else null


static func show(value: Variant, format := "%.1f") -> String:
	return "not available" if value == null or (value is String and value == "") else format % value
