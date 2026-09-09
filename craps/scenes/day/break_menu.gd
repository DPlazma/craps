extends Control

signal break_finished

const VNScene := preload("res://scenes/vn/dialogue_box.tscn")

const ROSTER := [
	{"name": "Maya", "role": "Waitress", "group": "Staff"},
	{"name": "Lexi", "role": "Bar staff", "group": "Staff"},
	{"name": "Elena", "role": "Floor staff", "group": "Staff"},
	{"name": "Roxy", "role": "Reception", "group": "Staff"},
	{"name": "Chanel", "role": "High roller's wife", "group": "Floor"},
	{"name": "Sterling", "role": "High roller", "group": "Floor"},
	{"name": "Brenda", "role": "Pit boss", "group": "Floor"},
]

@onready var _character_list: VBoxContainer = $Panel/Margin/VBox/CharacterList
@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _subtitle: Label = $Panel/Margin/VBox/Subtitle
@onready var _skip_button: Button = $Panel/Margin/VBox/SkipButton

var _vn: Control = null
var _talking_to: String = ""


func _ready() -> void:
	RelationshipStore.reset_break()
	_title.text = "Break — Day %d" % GameState.day_number
	_subtitle.text = "Talk to someone before your shift resumes."
	_skip_button.pressed.connect(_on_skip_pressed)
	_build_character_list()


func _build_character_list() -> void:
	for child in _character_list.get_children():
		child.queue_free()

	var current_group := ""
	for entry in ROSTER:
		if entry.group != current_group:
			current_group = entry.group
			var header := Label.new()
			header.text = current_group
			header.add_theme_font_size_override("font_size", 13)
			header.add_theme_color_override("font_color", Color(0.75, 0.8, 0.85))
			_character_list.add_child(header)

		var name: String = entry.name
		var btn := Button.new()
		var hearts := _affinity_hearts(name)
		btn.text = "%s — %s%s" % [name, entry.role, hearts]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_on_character_selected.bind(name))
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
	_title.text = "%s" % character_name
	_subtitle.text = "..."
	if _vn:
		_vn.queue_free()
	_talking_to = character_name
	_vn = VNScene.instantiate()
	add_child(_vn)
	_vn.dialogue_finished.connect(_on_dialogue_finished)
	var lines := BreakDialogue.get_scene(character_name, GameState.day_number)
	_vn.start_dialogue(lines, character_name)


func _on_dialogue_finished() -> void:
	if _vn:
		_vn.queue_free()
		_vn = null
	if not _talking_to.is_empty():
		RelationshipStore.mark_break_conversation(_talking_to)
	_talking_to = ""
	break_finished.emit()


func _on_skip_pressed() -> void:
	break_finished.emit()


func _panel_set_busy(busy: bool) -> void:
	_character_list.visible = not busy
	_skip_button.visible = not busy
	for child in _character_list.get_children():
		if child is Button:
			child.disabled = busy
