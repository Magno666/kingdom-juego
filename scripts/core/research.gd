class_name Research
extends RefCounted
## Tech tree state, loaded from data/techs.json and data/recipes.json.
## Rules (docs/TECNOLOGIA.md): seeing or holding a material gives you the
## *idea* of the techs that use it; researching costs materials (paid once,
## up front) and time of a thinking mind (you); progress is kept if you stop.

signal idea_found(tech: String)
signal completed(tech: String)

const TECHS_FILE := "res://data/techs.json"
const RECIPES_FILE := "res://data/recipes.json"

var techs := {}
var recipes := {}
var known := {}
var seen := {}
var progress := {}
var paid := {}
## What your sages work on (the last tech you started).
var current := ""
## Techs waiting their turn (already paid). When the current one finishes,
## the next starts by itself.
var queue: Array = []
var _announced := {}


func _init() -> void:
	techs = _load_json(TECHS_FILE)
	recipes = _load_json(RECIPES_FILE)


func has(tech: String) -> bool:
	return known.has(tech)


## A material was seen on the map or got into the inventory.
func see(material: String) -> void:
	if seen.has(material):
		return
	seen[material] = true
	_announce_new_ideas()


func is_idea(tech: String) -> bool:
	if known.has(tech) or not techs.has(tech):
		return false
	var t: Dictionary = techs[tech]
	for r in t["requires"]:
		if not known.has(r):
			return false
	var ideas: Array = t["ideas"]
	if ideas.is_empty():
		return true
	for m in ideas:
		if seen.has(m):
			return true
	return false


func ideas() -> Array[String]:
	var out: Array[String] = []
	for id in techs.keys():
		if is_idea(id):
			out.append(id)
	return out


func undiscovered_count() -> int:
	var n := 0
	for id in techs.keys():
		if not known.has(id) and not is_idea(id):
			n += 1
	return n


func tech_name(tech: String) -> String:
	return techs[tech]["name"] if techs.has(tech) else tech


func minutes(tech: String) -> float:
	return float(techs[tech]["hours"]) * 60.0


func fraction(tech: String) -> float:
	return clampf(float(progress.get(tech, 0.0)) / minutes(tech), 0.0, 1.0)


func cost(tech: String) -> Dictionary:
	return techs[tech]["cost"]


func add_progress(tech: String, mins: float) -> bool:
	progress[tech] = float(progress.get(tech, 0.0)) + mins
	if progress[tech] >= minutes(tech):
		complete(tech)
		return true
	return false


func complete(tech: String) -> void:
	known[tech] = true
	queue.erase(tech)
	if current == tech:
		current = ""
		_next_in_queue()
	progress.erase(tech)
	paid.erase(tech)
	completed.emit(tech)
	_announce_new_ideas()


func _next_in_queue() -> void:
	while not queue.is_empty():
		var t: String = queue.pop_front()
		if not known.has(t) and paid.has(t):
			current = t
			return


## Add a paid tech to the queue (or make it current if nothing is going).
func enqueue(tech: String) -> void:
	if known.has(tech) or tech == current or tech in queue:
		return
	if current == "":
		current = tech
	else:
		queue.append(tech)


func dequeue(tech: String) -> void:
	queue.erase(tech)


func available_recipes() -> Array[String]:
	var out: Array[String] = []
	for id in recipes.keys():
		if known.has(recipes[id]["requires"]):
			out.append(id)
	return out


func save_state() -> Dictionary:
	return {"known": known, "seen": seen, "progress": progress, "paid": paid, "announced": _announced, "current": current,
		"queue": queue}


func load_state(d: Dictionary) -> void:
	known = d.get("known", {})
	seen = d.get("seen", {})
	progress = d.get("progress", {})
	paid = d.get("paid", {})
	_announced = d.get("announced", {})
	current = d.get("current", "")
	queue = d.get("queue", [])


func _announce_new_ideas() -> void:
	for id in techs.keys():
		if is_idea(id) and not _announced.has(id):
			_announced[id] = true
			idea_found.emit(id)


static func _load_json(path: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	return _ints(d)


## JSON numbers come as floats ("3" -> 3.0); amounts must be whole numbers.
static func _ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if is_equal_approx(v, roundf(v)) else v
		TYPE_DICTIONARY:
			var out := {}
			for k in v.keys():
				out[k] = _ints(v[k])
			return out
		TYPE_ARRAY:
			var arr := []
			for x in v:
				arr.append(_ints(x))
			return arr
	return v
