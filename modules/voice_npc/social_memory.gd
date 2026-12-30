extends RefCounted
## Only small, typed personal facts and confirmed encounter codes survive a save.
const MANNERS := [
	"Warm and curious. Ask one thoughtful follow-up occasionally.",
	"Dry humour. Understate trouble and leave room for silence.",
	"Kind but brisk. Lead with a practical answer.",
	"Wary of strangers. Open up slowly, without hostility.",
	"Playfully competitive. Enjoy friendly challenges.",
	"Observant and patient. Notice small details before offering advice.",
	"Blunt and plain-spoken. Acknowledge kindness without fuss.",
	"Easy-going storyteller. Give a vivid detail, then get to the point."
]
const INTERESTS := ["restoring old engines", "night fishing", "street food", "local bands", "coastal weather", "football", "photography", "aviation", "street racing", "city architecture", "surfing", "gardening"]
const HABITS := ["short clauses", "an occasional wry aside", "a gentle question", "a quiet joke", "precise everyday language", "casual contractions", "a quick comparison"]
const LABEL := {"name": "Name", "like": "Likes", "dislike": "Dislikes"}
const OUTCOMES := {
	"thanks": "They thanked you last time.",
	"apology": "They apologised to you before.",
	"discount": "You agreed to a discount before. It may have expired.",
	"alarm": "You had to sound the alarm during a previous encounter.",
	"kick_out": "You asked this person to leave before.",
	"escalate": "An earlier encounter ended with a call for backup.",
	"let_go": "You let this person go once.",
	"bribe_ok": "You accepted money from this person before. Keep that private.",
	"drop_tip": "You gave this caller a tip before.",
	"hang_up": "You ended a call with this caller before.",
	"job_tip": "This person has asked you about local jobs.",
}
const LIMIT := 512
var _people := {}

func context(key: String, role: String) -> Dictionary:
	var seed_value := (key + "/" + role).hash()
	var person: Dictionary = _people.get(key, {})
	var facts: Array = []
	for item: Dictionary in person.get("facts", []):
		facts.append("%s: %s" % [LABEL[item.op], item.value])
	var memories: Array = []
	var events: Array = person.get("events", [])
	for event: String in events.slice(maxi(0, events.size() - 2)):
		memories.append(OUTCOMES[event])
	var style := "%s Enjoys %s. Speech habit: %s. Never force a catchphrase or hobby into conversation." % [
		MANNERS[seed_value % MANNERS.size()], INTERESTS[(seed_value >> 5) % INTERESTS.size()],
		HABITS[(seed_value >> 12) % HABITS.size()]]
	return {"personality": style, "familiarity": person.get("familiarity", 0), "trust": person.get("trust", 0),
		"facts": facts, "memories": memories}

func _fact(facts: Array, item: Dictionary) -> void:
	var op := str(item.get("op", ""))
	var value := str(item.get("value", "")).strip_edges()
	if op == "forget_all":
		facts.clear()
		return
	if op == "forget_last":
		if not facts.is_empty():
			facts.pop_back()
		return
	if op not in ["forget_name", "forget_item"] and not LABEL.has(op):
		return
	if op != "forget_name":
		if value.is_empty() or value.length() > 48:
			return
		for c in value:
			if not (c.to_lower() != c.to_upper() or c in [" ", "-", "'", "’"]):
				return
	for i in range(facts.size() - 1, -1, -1):
		var saved: Dictionary = facts[i]
		if op in ["name", "forget_name"]:
			if saved.op == "name":
				facts.remove_at(i)
		elif saved.op != "name" and value.to_lower() == str(saved.value).to_lower():
			facts.remove_at(i)
	if LABEL.has(op):
		facts.append({"op": op, "value": value})
	if facts.size() > 6 + int(facts.any(func(f: Dictionary) -> bool: return f.op == "name")):
		facts.remove_at(1 if facts[0].op == "name" else 0)

func remember(key: String, ops: Array, intent: String) -> void:
	if key.is_empty():
		return
	var person: Dictionary = _people.get(key, {"facts": [], "events": [], "trust": 0, "familiarity": 0})
	for item: Variant in ops.slice(0, 10):
		if item is Dictionary:
			_fact(person.facts, item)
	person.familiarity = mini(999, int(person.familiarity) + 1)
	if OUTCOMES.has(intent):
		var repeated: bool = intent in ["thanks", "apology"] and person.events.has(intent)
		person.events.erase(intent)
		person.events.append(intent)
		if person.events.size() > 8:
			person.events.pop_front()
		var shift := -1 if intent in ["alarm", "kick_out", "escalate", "hang_up"] else 1
		if repeated:
			shift = 0
		person.trust = clampi(int(person.trust) + shift, -3, 3)
	_people.erase(key)
	_people[key] = person
	if _people.size() > LIMIT:
		_people.erase(_people.keys()[0])

func dump() -> Dictionary:
	var result := {}
	for key: String in _people:
		if not key.begins_with("temporary:"):
			result[key] = (_people[key] as Dictionary).duplicate(true)
	return result

func restore(data: Dictionary) -> void:
	_people.clear()
	for key: Variant in data:
		if _people.size() >= LIMIT:
			break
		if not key is String or key.length() > 160 or key.begins_with("temporary:") or not data[key] is Dictionary:
			continue
		var src: Dictionary = data[key]
		var facts: Array = []
		var events: Array = []
		if src.get("facts") is Array:
			for entry: Variant in src.facts.slice(0, 7):
				if entry is Dictionary and LABEL.has(entry.get("op")):
					_fact(facts, entry)
		if src.get("events") is Array:
			for event: Variant in src.events.slice(0, 8):
				if OUTCOMES.has(event):
					events.append(event)
		_people[key] = {"facts": facts, "events": events, "trust": clampi(str(src.get("trust", 0)).to_int(), -3, 3),
			"familiarity": clampi(str(src.get("familiarity", 0)).to_int(), 0, 999)}
