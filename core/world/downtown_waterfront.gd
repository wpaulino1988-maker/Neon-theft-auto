@tool
extends RefCounted
## Shared map switch for the road, terrain and future district placement.
## Leave disabled for the original island capture. Values are world metres.
const ENABLED := false
# Temporary opt-in for isolated Downtown reviews. Normal launches use the original map.
static var active: bool = ENABLED or OS.get_environment("NTA_DOWNTOWN_REVIEW") == "1"

const GRADE := 1.50
const PAVING := GRADE + 0.10
const LANDING_NORTH := Vector3(-225.0, PAVING, -116.0)
const LANDING_SOUTH := Vector3(-225.0, PAVING, -19.0)
const MILL := Vector3(-196.0, GRADE, -56.5)
const PLAYGROUND := Vector3(-238.0, PAVING, -43.0)
const QUAY_X := -255.0
# Southern edge of the Bridgeview pad at Z -145, radius 18.
const PAD_EDGE_Z := -127.0
const TERRACE := Rect2(QUAY_X, -120.0, 75.0, 105.0)

## The quay lies on the 7.5 m height-map lattice. Only the chunk containing
## the park needs the tighter grid, including before deferred road carving.
static func contains_terrace(x0: float, z0: float, size: float) -> bool:
	return Rect2(x0, z0, size, size).intersects(TERRACE)


## Apply after the old river cut and before roads carve into the new surface.
## Leave the deep channel, bridge axis, upstream forecourt and opposite bank.
static func grade_bank(x: float, z: float, river_x: float, original: float) -> float:
	if z <= PAD_EDGE_Z or z >= -7.5 or x <= QUAY_X - 15.0 or x >= -165.0:
		return original
	# Keep the Z -120 lattice row by the forecourt unchanged as well.
	# A triangle reaching into the flat pad could otherwise pick up that row.
	var driveway := smoothstep(-217.5, -210.0, x)
	var start := lerpf(PAD_EDGE_Z, -120.0, driveway)
	var along := smoothstep(start, TERRACE.position.y + 15.0 * driveway, z)
	along *= 1.0 - smoothstep(TERRACE.end.y, -7.5, z)
	var across := 1.0 - smoothstep(TERRACE.end.x, -165.0, x)
	# Retain at least the original 24 m half-channel at every river bend.
	var bed_edge := maxf(QUAY_X - 15.0, river_x + 24.0)
	var bank_weight := smoothstep(bed_edge, QUAY_X, x)
	return lerpf(original, GRADE, bank_weight * across * along)
