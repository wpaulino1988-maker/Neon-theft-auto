@tool
extends RefCounted

## Spreads each change of grade over the neighbouring samples. The profile is sampled only
## every ~7 m, and the junction-overlap snap pins the samples near another road, so a climb
## could meet a flat junction or bridge end in one vertex: a crest that threw cars and a dip
## that shook them (road_surface_audit GRADE, lead dev's drive stage, 2026-12-22). Each free
## sample whose grade changes more than GRADE_EASE_MAX moves halfway to its neighbours' line;
## pinned samples and the two ends stay where they are.
const GRADE_EASE_MAX := 0.05
const GRADE_EASE_PASSES := 60
const GRADE_EASE_MAX_SHIFT_M := 1.0 # a sample rises at most this far, so road edges stay on their banks
const GRADE_EASE_MAX_DROP_M := 0.4 # in a cutting a sample sinks at most this far,
const GRADE_EASE_CUT_BANK_M := 0.9 # and only while the ground beside stands no higher than this over it: a deep cutting's bank wall would grow (sidewalk_level_audit, highlands_scenic_road at -273, -496)
const GRADE_EASE_MAX_DROP_FILL_M := 0.8 # but where the road stands on fill above the ground it may sink this far,
const GRADE_EASE_FILL_CLEAR_M := 1.0 # keeping this much over the ground under its centre and edges (crests by a flat junction)
const GRADE_EASE_HIGH_SHIFT_M := 2.0 # a road standing this high or more over the ground (over a cove) may rise twice as far:
const GRADE_EASE_HIGH_OVER_M := 1.0 # there is no bank beside it to outgrow (coast road dip by the cove, -268, -669)

## Round the short change in slope where two straight deck sections meet.
## The untouched sections retain their original height and approach grade.
static func _round_grade_transitions(pts: Array[Vector3], rights: Array[Vector3], ups: Array[Vector3]) -> void:
	for i in range(pts.size() - 2, 0, -1):
		var center := pts[i]
		var before := pts[i - 1] - center
		var after := pts[i + 1] - center
		var before_m := Vector2(before.x, before.z).length()
		var after_m := Vector2(after.x, after.z).length()
		if minf(before_m, after_m) < 0.05 or absf(before.y / before_m + after.y / after_m) < 0.12:
			continue
		var span := minf(3.0, minf(before_m, after_m) * 0.45)
		var start := center + before * (span / before_m)
		var end := center + after * (span / after_m)
		for row in range(5):
			var t := float(row) / 4.0
			var point := start.lerp(center, t).lerp(center.lerp(end, t), t)
			if row == 0:
				pts[i] = point
			else:
				pts.insert(i + row, point)
				rights.insert(i + row, rights[i])
				ups.insert(i + row, ups[i])


static func _ease_grade_breaks(pts: Array[Vector3], pinned: PackedByteArray, closed_loop: bool, ground := PackedFloat32Array()) -> void:
	var n := pts.size()
	if n < 3:
		return
	var last := n - 1
	var orig := PackedFloat32Array()
	orig.resize(n)
	var floor_y := PackedFloat32Array()
	floor_y.resize(n)
	var ceil_y := PackedFloat32Array()
	ceil_y.resize(n)
	for k in n:
		orig[k] = pts[k].y
		floor_y[k] = orig[k]
		if ground.size() == n and ground[k] > orig[k]:
			floor_y[k] = orig[k] - clampf(GRADE_EASE_CUT_BANK_M - (ground[k] - orig[k]), 0.0, GRADE_EASE_MAX_DROP_M)
		ceil_y[k] = orig[k] + GRADE_EASE_MAX_SHIFT_M
		if ground.size() == n and ground[k] > -INF and ground[k] < orig[k] - GRADE_EASE_HIGH_OVER_M:
			ceil_y[k] = orig[k] + GRADE_EASE_HIGH_SHIFT_M
		if ground.size() == n and ground[k] > -INF:
			floor_y[k] = minf(floor_y[k], maxf(orig[k] - GRADE_EASE_MAX_DROP_FILL_M, ground[k] + GRADE_EASE_FILL_CLEAR_M))
	for _pass in GRADE_EASE_PASSES:
		var moved := false
		for i in range(0 if closed_loop else 1, last if closed_loop else last):
			if pinned.size() == n and pinned[i] == 1:
				continue
			var ip := (i - 1 + last) % last if closed_loop else i - 1
			var inx := (i + 1) % last if closed_loop else i + 1
			var d0 := Vector2(pts[i].x - pts[ip].x, pts[i].z - pts[ip].z).length()
			var d1 := Vector2(pts[inx].x - pts[i].x, pts[inx].z - pts[i].z).length()
			if d0 < 0.05 or d1 < 0.05:
				continue
			var g0 := (pts[i].y - pts[ip].y) / d0
			var g1 := (pts[inx].y - pts[i].y) / d1
			# The break can also sit on a fixed neighbour, which can't move itself: a climb
			# leaving a flat pinned junction bends at the pinned sample (Southside, by the pawn shop).
			var fixed_break := false
			# Pinned samples only: a road's open end meets a pad the junction builder slopes to fit.
			if pinned.size() == n and pinned[ip] == 1:
				fixed_break = absf(g0 - (_carry(pts, pinned, ip, i, -1, n, closed_loop) - pts[ip].y) / d0) > GRADE_EASE_MAX
			if not fixed_break and pinned.size() == n and pinned[inx] == 1:
				fixed_break = absf(g1 - (pts[inx].y - _carry(pts, pinned, inx, i, 1, n, closed_loop)) / d1) > GRADE_EASE_MAX
			if absf(g1 - g0) <= GRADE_EASE_MAX and not fixed_break:
				continue
			var target := lerpf(pts[ip].y, pts[inx].y, d0 / (d0 + d1))
			var weight := 1.0
			# A fixed neighbour (pinned to another road, or the end at a flat junction) can't
			# move, so the break would stay on it: also pull towards carrying its grade on.
			if _fixed(pinned, ip, n, closed_loop):
				target += _carry(pts, pinned, ip, i, -1, n, closed_loop)
				weight += 1.0
			if _fixed(pinned, inx, n, closed_loop):
				target += _carry(pts, pinned, inx, i, 1, n, closed_loop)
				weight += 1.0
			pts[i].y = clampf(lerpf(pts[i].y, target / weight, 0.5), floor_y[i], ceil_y[i])
			moved = true
		if closed_loop:
			pts[last].y = pts[0].y
		if not moved:
			break
	_limit_bends(pts, pinned, closed_loop, floor_y, ceil_y)


## The halfway moves above even a profile out into straight runs, which leaves the whole
## bend on a pinned sample and the one beside it. This pass caps each bend at GRADE_BEND_MAX
## by moving the free sample, which pushes the excess on to its neighbours, so a crest off a
## flat junction becomes a rounded curve over several samples (Northgate link, -203, -481).
const GRADE_BEND_MAX := 0.09
const GRADE_BEND_PASSES := 80

static func _limit_bends(pts: Array[Vector3], pinned: PackedByteArray, closed_loop: bool, floor_y: PackedFloat32Array, ceil_y: PackedFloat32Array) -> void:
	var n := pts.size()
	var last := n - 1
	for _pass in GRADE_BEND_PASSES:
		var moved := false
		for i in range(0 if closed_loop else 1, last):
			if pinned.size() == n and pinned[i] == 1:
				continue
			var ip := (i - 1 + last) % last if closed_loop else i - 1
			var inx := (i + 1) % last if closed_loop else i + 1
			var d0 := Vector2(pts[i].x - pts[ip].x, pts[i].z - pts[ip].z).length()
			var d1 := Vector2(pts[inx].x - pts[i].x, pts[inx].z - pts[i].z).length()
			if d0 < 0.05 or d1 < 0.05:
				continue
			var g0 := (pts[i].y - pts[ip].y) / d0
			var g1 := (pts[inx].y - pts[i].y) / d1
			var bend := g1 - g0
			var delta := 0.0
			if absf(bend) > GRADE_BEND_MAX:
				delta = (bend - signf(bend) * GRADE_BEND_MAX) / (1.0 / d0 + 1.0 / d1)
			# A neighbour that can't move (pinned, or at its height limit the way it would
			# need to go) has its bend eased from this side (coast road east of the Glowworm).
			for side: int in [-1, 1]:
				if delta != 0.0:
					break
				var j := ip if side < 0 else inx
				var dj := d0 if side < 0 else d1
				var g_in := g0 if side < 0 else g1
				var bj := 0.0
				if pinned.size() == n and pinned[j] == 1:
					var g_out := (_carry(pts, pinned, j, i, side, n, closed_loop) - pts[j].y) / dj * float(-side)
					bj = (g_in - g_out) * float(-side)
				else:
					var k := j + side
					if closed_loop:
						k = (j + side + last) % last
					elif k < 0 or k > last or _fixed(pinned, j, n, closed_loop):
						continue
					var dk := Vector2(pts[k].x - pts[j].x, pts[k].z - pts[j].z).length()
					if dk < 0.05:
						continue
					var g_far := (pts[k].y - pts[j].y) / dk * float(side)
					bj = (g_far - g_in) * float(side)
					# Free to move the way it needs: it eases itself.
					var need_up := bj > 0.0
					if (need_up and pts[j].y < ceil_y[j] - 0.01) or (not need_up and pts[j].y > floor_y[j] + 0.01):
						continue
				if absf(bj) > GRADE_BEND_MAX:
					delta = -(bj - signf(bj) * GRADE_BEND_MAX) * dj
					# but never so far that this sample's own bend passes the cap.
					var k_i := 1.0 / d0 + 1.0 / d1
					var after := bend - delta * k_i
					if absf(after) > GRADE_BEND_MAX:
						delta = (bend - signf(after) * GRADE_BEND_MAX) / k_i
						if signf(delta) != signf(-(bj - signf(bj) * GRADE_BEND_MAX) * dj):
							delta = 0.0
			if absf(delta) < 0.002:
				continue
			var y := clampf(pts[i].y + delta * 0.5, floor_y[i], ceil_y[i])
			if absf(y - pts[i].y) > 0.001:
				pts[i].y = y
				moved = true
		if closed_loop:
			pts[last].y = pts[0].y
		if not moved:
			break


static func _fixed(pinned: PackedByteArray, j: int, n: int, closed_loop: bool) -> bool:
	return (not closed_loop and (j == 0 or j == n - 1)) or (pinned.size() == n and pinned[j] == 1)


## The height at sample `to` if the grade arriving at fixed sample `j` (from beyond it, on the
## side away from `to`) carried on. Ends of a road meet a flat junction pad: grade 0 there.
static func _carry(pts: Array[Vector3], pinned: PackedByteArray, j: int, to: int, side: int, n: int, closed_loop: bool) -> float:
	var last := n - 1
	var beyond := j + side
	if closed_loop:
		beyond = (j + side + last) % last
	var grade := 0.0
	if beyond >= 0 and beyond <= last and beyond != to:
		var db := Vector2(pts[j].x - pts[beyond].x, pts[j].z - pts[beyond].z).length()
		if db > 0.05:
			grade = (pts[j].y - pts[beyond].y) / db
	var dt := Vector2(pts[to].x - pts[j].x, pts[to].z - pts[j].z).length()
	return pts[j].y + grade * dt
