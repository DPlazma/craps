extends Node

signal affinity_changed(character: String, new_value: int)

var affinity: Dictionary = {}
var last_conversation_character: String = ""

var _break_used: bool = false


func reset_break() -> void:
	_break_used = false
	last_conversation_character = ""


func can_talk_this_break() -> bool:
	return not _break_used


func mark_break_conversation(character: String) -> void:
	_break_used = true
	last_conversation_character = character


func add_affinity(character: String, amount: int) -> void:
	if character.is_empty():
		return
	var current: int = affinity.get(character, 0)
	affinity[character] = current + amount
	affinity_changed.emit(character, affinity[character])


func get_affinity(character: String) -> int:
	return affinity.get(character, 0)
