extends Node

signal affinity_changed(character: String, new_value: int)

var affinity: Dictionary = {}
var break_counts: Dictionary = {}
var last_conversation_character: String = ""

var floor_pressed: bool = false
var brenda_jealous: bool = false
var jealous_podium_done: bool = false
var nights_finished: int = 0
var notice_pending: bool = false
var notice_seen: bool = false

var _break_used: bool = false


func reset_break() -> void:
	_break_used = false
	last_conversation_character = ""


func can_talk_this_break() -> bool:
	return not _break_used


func note_floor_pressure() -> void:
	floor_pressed = true


func record_break(character: String) -> void:
	if character.is_empty():
		return
	_break_used = true
	last_conversation_character = character
	break_counts[character] = int(break_counts.get(character, 0)) + 1
	if character == GameState.rules.brenda:
		note_floor_pressure()
	if character in GameState.rules.staff and int(break_counts[character]) >= GameState.rules.jealousy_break_repeats:
		brenda_jealous = true


func staff_met_count(staff: PackedStringArray) -> int:
	var count := 0
	for person in staff:
		if int(break_counts.get(person, 0)) > 0:
			count += 1
	return count


func met_staff_names(staff: PackedStringArray) -> PackedStringArray:
	var names := PackedStringArray()
	for person in staff:
		if int(break_counts.get(person, 0)) > 0:
			names.append(person)
	return names


func add_affinity(character: String, amount: int) -> void:
	if character.is_empty() or amount == 0:
		return
	var current: int = int(affinity.get(character, 0))
	affinity[character] = current + amount
	affinity_changed.emit(character, affinity[character])


func get_affinity(character: String) -> int:
	return int(affinity.get(character, 0))
