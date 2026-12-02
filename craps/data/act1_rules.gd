class_name Act1Rules
extends Resource

## Editable Act 1 night. Empty break slots are drawn. A filled slot is used as written.
## Names in a slot are comma-separated, in break order: the first slot is the 12:00 break.

@export_group("Clock")
## 24-hour clock. The night shift starts in the evening and ends the next morning.
@export_range(0, 23) var shift_start_hour := 23
@export_range(0, 59) var shift_start_minute := 0
@export_range(0, 23) var shift_end_hour := 7
@export_range(0, 59) var shift_end_minute := 0
@export var block_minutes := 20
@export var stint_blocks := 3
@export var break_blocks := 1

@export_group("Who is off when you are")
@export var staff: PackedStringArray = ["Maya", "Lexi", "Elena", "Roxy"]
@export var brenda := "Brenda"
## How many staff share a drawn break. The draw picks between 1 and this number.
@export_range(1, 3) var companions_per_break := 2
## Brenda is added to this many breaks a night, on top of the staff draw.
@export var brenda_breaks_per_night := 1
## After she gets jealous, she puts herself on this many of your breaks.
@export var brenda_breaks_when_jealous := 2
## Comma-separated names. Blank means draw this break. One entry per break, in order.
@export var break_overrides: PackedStringArray = ["", "", "", "", "", ""]

@export_group("Stints")
## Which stints are a full table. Any other hour is a single click: you deal, time passes.
## 0 is 11:00. Clear this list to skip every table. Fill 0 through 5 to play every hour.
@export var played_stint_indexes: PackedInt32Array = PackedInt32Array([0, 3])
## Full stints that are a roulette wheel. Any other full stint is blackjack.
@export var roulette_stint_indexes: PackedInt32Array = PackedInt32Array([0])
## Chance Sterling is already at your table when a full stint starts.
@export_range(0.0, 1.0) var sterling_stint_chance := 0.4

@export_group("Brenda")
## Chance she keeps you at the podium for an ordinary word before the first stint.
@export_range(0.0, 1.0) var podium_chance := 0.35
## Real breaks with the same staff member before she keeps you at the podium out of jealousy.
@export var jealousy_break_repeats := 2

@export_group("End of Act 1")
## The notice waits until the routine exists: this many finished nights, this many staff actually talked to, and one moment of floor pressure.
@export var min_nights := 4
@export var min_staff_met := 3
## The notice posts on this night even if the player has been avoiding people.
@export var night_ceiling := 8

@export_group("Scenes")
@export var timeline_dir := "res://Timelines"
@export_file("*.dtl") var podium_timeline := "res://Timelines/BrendaPodium.dtl"
@export_file("*.dtl") var jealous_timeline := "res://Timelines/BrendaJealous.dtl"
@export_file("*.dtl") var notice_timeline := "res://Timelines/Act1Notice.dtl"
@export var roles := {
	"Maya": "Waitress",
	"Lexi": "Bar staff",
	"Elena": "Floor staff",
	"Roxy": "Reception",
	"Brenda": "Pit boss",
}


func shift_length_minutes() -> int:
	var start := shift_start_hour * 60 + shift_start_minute
	var end := shift_end_hour * 60 + shift_end_minute
	if end <= start:
		end += 24 * 60
	return end - start


func start_minutes() -> int:
	return shift_start_hour * 60 + shift_start_minute


func break_count() -> int:
	var cycle := (stint_blocks + break_blocks) * block_minutes
	if cycle <= 0:
		return 1
	return maxi(1, int(shift_length_minutes() / float(cycle)))


func is_full_stint(index: int) -> bool:
	return index in played_stint_indexes


func is_roulette_stint(index: int) -> bool:
	return index in roulette_stint_indexes


func role_of(person: String) -> String:
	return str(roles.get(person, ""))


func timeline_for(person: String) -> String:
	return timeline_dir.path_join("%s.dtl" % person)


func format_clock(total_minutes: int) -> String:
	var wrapped := posmod(total_minutes, 24 * 60)
	var hour := int(wrapped / 60.0)
	var mins := wrapped % 60
	var suffix := "am" if hour < 12 else "pm"
	var hour12 := hour % 12
	if hour12 == 0:
		hour12 = 12
	return "%d:%02d %s" % [hour12, mins, suffix]


## One cast per break. Overrides win. Drawn breaks include every staff member at least once when there is room, then Brenda.
func build_break_casts(jealous: bool, rng: RandomNumberGenerator) -> Array:
	var count := break_count()
	var casts: Array = []
	casts.resize(count)
	for i in count:
		casts[i] = _parse_override(i)

	var open: Array[int] = []
	var already: Dictionary = {}
	for i in count:
		var cast: PackedStringArray = casts[i]
		if cast.is_empty():
			open.append(i)
		for person in cast:
			already[person] = true

	var pending: Array[String] = []
	for person in staff:
		if not already.has(person):
			pending.append(person)
	_shuffle(pending, rng)

	if not open.is_empty():
		for i in pending.size():
			var slot: int = open[i % open.size()]
			casts[slot] = _append_unique(casts[slot], pending[i])

	for slot in open:
		var target := rng.randi_range(1, companions_per_break)
		var guard := 0
		while (casts[slot] as PackedStringArray).size() < target and guard < 8:
			guard += 1
			var options: Array[String] = []
			for person in staff:
				if person not in casts[slot]:
					options.append(person)
			if options.is_empty():
				break
			casts[slot] = _append_unique(casts[slot], options[rng.randi() % options.size()])

	var brenda_already := 0
	var candidates: Array[int] = []
	for i in count:
		if brenda in casts[i]:
			brenda_already += 1
		else:
			candidates.append(i)
	_shuffle_ints(candidates, rng)
	var want := brenda_breaks_when_jealous if jealous else brenda_breaks_per_night
	var extras := maxi(0, want - brenda_already)
	for k in mini(extras, candidates.size()):
		casts[candidates[k]] = _append_unique(casts[candidates[k]], brenda)

	return casts


func _parse_override(index: int) -> PackedStringArray:
	var names := PackedStringArray()
	if index >= break_overrides.size():
		return names
	var raw := break_overrides[index].strip_edges()
	if raw.is_empty():
		return names
	for part in raw.split(","):
		var person := part.strip_edges()
		if not person.is_empty():
			names = _append_unique(names, person)
	return names


func _append_unique(cast: PackedStringArray, person: String) -> PackedStringArray:
	if person in cast:
		return cast
	cast.append(person)
	return cast


func _shuffle(items: Array[String], rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := items[i]
		items[i] = items[j]
		items[j] = swap


func _shuffle_ints(items: Array[int], rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := items[i]
		items[i] = items[j]
		items[j] = swap
