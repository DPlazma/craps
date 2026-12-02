extends Control

signal break_finished

@onready var _character_list: VBoxContainer = $Panel/Margin/VBox/CharacterList
@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _subtitle: Label = $Panel/Margin/VBox/Subtitle
@onready var _skip_button: Button = $Panel/Margin/VBox/SkipButton

var _talking_to: String = ""


func _ready() -> void:
	RelationshipStore.reset_break()
	_title.text = GameState.clock_text()
	var cast := GameState.current_break_cast()
	if cast.is_empty():
		_subtitle.text = "Nobody you know is off the floor. You eat, and the twenty minutes pass."
	else:
		_subtitle.text = "Off with you: %s. One conversation, then back." % ", ".join(cast)
	_skip_button.pressed.connect(_on_skip_pressed)
	_build_character_list(cast)


func _build_character_list(cast: PackedStringArray) -> void:
	for child in _character_list.get_children():
		child.queue_free()

	for person in cast:
		var btn := Button.new()
		var role := GameState.rules.role_of(person)
		var hearts := _affinity_hearts(person)
		if role.is_empty():
			btn.text = "%s%s" % [person, hearts]
		else:
			btn.text = "%s — %s%s" % [person, role, hearts]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_on_character_selected.bind(person))
		_character_list.add_child(btn)


func _affinity_hearts(character: String) -> String:
	var aff := RelationshipStore.get_affinity(character)
	if aff <= 0:
		return ""
	if aff < 3:
		return "  ♡"
	if aff < 6:
		return "  ♡♡"
	return "  ♡♡♡"


func _on_character_selected(character_name: String) -> void:
	if not RelationshipStore.can_talk_this_break():
		return
	_panel_set_busy(true)
	_talking_to = character_name
	if not Dialogic.Choices.choice_selected.is_connected(_on_choice_selected):
		Dialogic.Choices.choice_selected.connect(_on_choice_selected)
	if not Dialogic.timeline_ended.is_connected(_on_dialogue_finished):
		Dialogic.timeline_ended.connect(_on_dialogue_finished)
	Dialogic.start(GameState.rules.timeline_for(character_name))


func _on_choice_selected(info: Dictionary) -> void:
	var amount := int(str(info.get("affinity", "0")))
	RelationshipStore.add_affinity(_talking_to, amount)


func _on_dialogue_finished() -> void:
	_disconnect_dialogic()
	if not _talking_to.is_empty():
		RelationshipStore.record_break(_talking_to)
	_talking_to = ""
	break_finished.emit()


func _on_skip_pressed() -> void:
	var talking := not _talking_to.is_empty()
	_disconnect_dialogic()
	if talking and Dialogic.current_timeline != null:
		Dialogic.end_timeline(true)
	break_finished.emit()


func _disconnect_dialogic() -> void:
	if Dialogic.Choices.choice_selected.is_connected(_on_choice_selected):
		Dialogic.Choices.choice_selected.disconnect(_on_choice_selected)
	if Dialogic.timeline_ended.is_connected(_on_dialogue_finished):
		Dialogic.timeline_ended.disconnect(_on_dialogue_finished)


func _panel_set_busy(busy: bool) -> void:
	_character_list.visible = not busy
	_skip_button.visible = not busy
	for child in _character_list.get_children():
		if child is Button:
			child.disabled = busy


func _exit_tree() -> void:
	_disconnect_dialogic()
