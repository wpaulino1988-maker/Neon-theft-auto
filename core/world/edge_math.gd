class_name EdgeMath
extends RefCounted
## Edge of the World: every number and pure rule (design in docs/superpowers/specs). The sea is a
## disc that ends at a waterfall; how fast you go over the lip picks the ending.

enum Ending { SLOW, MEDIUM, FLAT_OUT }

const LIP_R := 2400.0 # m from the island's middle to the lip
const CURRENT_M := 300.0 # the current sets in this far before the lip (the "Seriously" sign)
const CURRENT_RAMP_M := 60.0
const DRIFT_MPS := 4.0
const SLOW_BELOW := 10.0 # m/s outward over the lip: 22 mph
const FLAT_OUT_FROM := 38.0 # 85 mph, only the speedboat gets there
const SCORE_DROP_M := 60.0 # the leap is how far out you are once you have dropped this far
const FEE_FIRST := 50
const FEE_STEP := 25
const FEE_CAP := 200
const G := 9.81


## Flat direction from the island's middle to `rel`.
static func outward(rel: Vector3) -> Vector3:
	var flat := Vector3(rel.x, 0.0, rel.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.BACK


static func ending_for(out_speed: float) -> Ending:
	if out_speed < SLOW_BELOW:
		return Ending.SLOW
	return Ending.FLAT_OUT if out_speed >= FLAT_OUT_FROM else Ending.MEDIUM


## Seconds to drop SCORE_DROP_M, leaving the lip at `up_speed`.
static func drop_time(up_speed: float) -> float:
	return (up_speed + sqrt(up_speed * up_speed + 2.0 * G * SCORE_DROP_M)) / G


static func leap_m(out_speed: float, up_speed: float) -> float:
	return maxf(0.0, out_speed * drop_time(up_speed))


## The rescue bill for the player's nth fall (from 1).
static func fee(fall_number: int) -> int:
	return mini(FEE_FIRST + FEE_STEP * maxi(fall_number - 1, 0), FEE_CAP)


## How fast the water itself moves (m/s) at `rel` from the middle of a sea with a round edge.
## It carries a slow boat out at DRIFT_MPS and leaves a faster one alone.
static func lip_current(rel: Vector3, edge_radius: float, vel: Vector3) -> Vector3:
	var into := Vector2(rel.x, rel.z).length() - (edge_radius - CURRENT_M)
	if edge_radius <= 0.0 or into <= 0.0:
		return Vector3.ZERO
	var out := outward(rel)
	return out * DRIFT_MPS * minf(into / CURRENT_RAMP_M, 1.0) * (1.0 - smoothstep(DRIFT_MPS, 6.0, vel.dot(out)))
