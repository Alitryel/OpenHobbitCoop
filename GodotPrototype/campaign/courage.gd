extends RefCounted
## Meridian inventory slots CPTotal, LevelingCP and BilboLevel.
const STEP := 1000
const START_LEVEL := 3
const MAX_LEVEL := 30

static func level(total: int) -> int:
	return mini(MAX_LEVEL, START_LEVEL + maxi(0, total) / STEP)

static func meter_points(total: int) -> int:
	var consumed := (level(total) - START_LEVEL) * STEP
	return clampi(total - consumed, 0, STEP)
