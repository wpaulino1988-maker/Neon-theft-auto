class_name FishingEdge
extends RefCounted
## What's different about fishing at the edge of the world, beside the skeleton on the deck of Last
## Chance: the line hangs down past the lip, the odd finds bite here and do things, and once in a
## while it's the turtle that carries the island. You don't pull that up. It pulls you down, and the
## Edge of the World takes over from there (EdgeModule: the fall and the rescue bill).

const WHERE := "edge"
## On the deck beside the hut, a step behind the skeleton: his seat is taken.
const IN_FROM_CORNER := Vector2(0.46, 2.1)
const THROW := Vector3(0.8, 0.0, 0.6)
## The camera looks along the hut and past the skeleton; behind your back it would be in the wall.
const LOOK := Vector3(-0.2, 0.0, 0.98)
const TURTLE_AFTER := 4 # never in your first bites here
const TURTLE_ODDS := 0.06
const TURTLE := {"id": "turtle", "name": "The Turtle", "line": "", "weight": 1.0, "worth": 0, "pull": 1.0}
const PARKING_FINE := 28

static var test_turtle := false # tests don't wait for it


## Where your feet go: the shack's outer corner on the side away from the run.
static func feet() -> Vector3:
	var at := EdgeScenery.shack_transform().origin
	return at + Vector3(EdgeScenery.DECK_HALF.x - IN_FROM_CORNER.x, EdgeScenery.DECK_TOP, EdgeScenery.DECK_HALF.y - IN_FROM_CORNER.y)


static func turtle_bites(bites: int, rng: RandomNumberGenerator) -> bool:
	return test_turtle or bites > TURTLE_AFTER and rng.randf() < TURTLE_ODDS


## Over the lip with you, fast enough to be out from under the deck; falling is EdgeModule's.
static func pull_over(player: PlayerController) -> void:
	var out := EdgeMath.outward(player.global_position)
	player.global_position += out * 3.4 + Vector3.DOWN * 1.7
	player.velocity = out * 6.0 + Vector3.DOWN * 3.0


## Some finds do something the moment you hold them up. Returns what the screen says, or "".
static func does(find: Dictionary, at: Vector3) -> String:
	match str(find.get("does", "")):
		"one_star":
			var police := GameSession.get_module("police")
			if police != null and int(police.get("wanted_stars")) == 0:
				police.call("report_crime", 1, at)
				return "Everybody heard that."
		"pay_28":
			var fine := mini(PARKING_FINE, GameSession.cash)
			if fine > 0 and GameSession.spend_cash(fine):
				return "You paid the %s. It was yours." % GameSession.format_money(fine)
	return ""
