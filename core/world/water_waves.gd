class_name WaterWaves
extends RefCounted
## Waves for floating things (Milestone 1 Task 1.6a). The water mesh has 68 m cells and the
## coast is built for a 0.13 m crest, so waves are long and gentle: calm sea stays within
## 0.13 m, and a storm swell (up to about 1 m) builds only in water deeper than a few metres,
## fading to calm towards the shore. Showing bigger waves on screen is a look change for Will.

const G := 9.81
const CALM_A1 := 0.06
const CALM_L1 := 60.0
const CALM_A2 := 0.05
const CALM_L2 := 44.0
const CALM_A3 := 0.02
const CALM_L3 := 75.0
const SWELL_A := 1.05
const SWELL_L := 90.0
const SWELL_FULL_DEPTH := 15.0 # metres of water for the full storm swell
const SWELL_START_DEPTH := 3.0 # shallower than this the swell is gone


static func _wave(x: float, z: float, t: float, amp: float, wavelength: float, dir: Vector2) -> float:
	var k := TAU / wavelength
	var w := sqrt(G * k) # deep-water waves: longer waves travel faster
	return amp * sin(k * (dir.x * x + dir.y * z) - w * t)


## Height of the water surface above its flat level at pos, time t (seconds), storm 0..1 and
## water depth (metres). No allocation.
static func height_at(pos: Vector3, t: float, storm: float, depth: float) -> float:
	var h := _wave(pos.x, pos.z, t, CALM_A1, CALM_L1, Vector2(0.8, 0.6))
	h += _wave(pos.x, pos.z, t * 1.07, CALM_A2, CALM_L2, Vector2(-0.3, 0.95))
	h += _wave(pos.x, pos.z, t * 0.93, CALM_A3, CALM_L3, Vector2(0.99, -0.14))
	var deep := clampf((depth - SWELL_START_DEPTH) / (SWELL_FULL_DEPTH - SWELL_START_DEPTH), 0.0, 1.0)
	var swell_amp := SWELL_A * clampf(storm, 0.0, 1.0) * deep
	if swell_amp > 0.0:
		h += _wave(pos.x, pos.z, t, swell_amp, SWELL_L, Vector2(0.71, 0.71))
	return h
