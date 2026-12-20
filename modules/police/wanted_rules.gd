class_name WantedRules
extends RefCounted
## Pure, scene-tree-free wanted-level escalation, star clamping, spawn budgets, and evade cooldown math.

const MAX_STARS: int = 5
## Hidden this long (s) drops one star, down to one; the evade timer then clears the last.
const STAR_DROP_SEC: float = 12.0

var stars: int = 0
var evade_cooldown: float = 0.0
var has_los: bool = false
var _hidden_t: float = 0.0

func report_crime(severity: int) -> bool:
	has_los = true
	_hidden_t = 0.0
	var next_stars: int = clampi(maxi(stars + maxi(severity, 0), 1), 0, MAX_STARS)
	evade_cooldown = 28.0 + float(next_stars) * 6.0
	if next_stars != stars:
		stars = next_stars
		return true
	return false

func clear() -> void:
	stars = 0
	has_los = false
	evade_cooldown = 0.0
	_hidden_t = 0.0

func reduce_stars(amount: int) -> bool:
	if stars <= 0 or has_los or amount <= 0:
		return false
	stars = maxi(0, stars - amount)
	_hidden_t = 0.0
	if stars == 0:
		clear()
	return true

func step_cooldown(delta: float, los_active: bool) -> bool:
	if stars <= 0:
		return false
	has_los = los_active
	if not has_los:
		evade_cooldown -= delta
		_hidden_t += delta
		while _hidden_t >= STAR_DROP_SEC and stars > 1:
			_hidden_t -= STAR_DROP_SEC
			stars -= 1
		if evade_cooldown <= 0.0:
			clear()
			return true
	else:
		_hidden_t = 0.0
		evade_cooldown = maxf(evade_cooldown, 18.0 + float(stars) * 4.0)
	return false

func target_officer_count() -> int:
	if stars <= 0:
		return 0
	return mini(stars * 2, 8)

func target_cruiser_count() -> int:
	if stars < 2:
		return 0
	if stars == 2:
		return 1
	if stars == 3:
		return 2
	return 3
