extends Control

signal dialogue_finished

const SPEAKER_COLORS := {
	"Maya": Color(0.75, 0.9, 0.8),
	"Lexi": Color(0.95, 0.7, 0.85),
	"Elena": Color(0.7, 0.85, 0.95),
	"Roxy": Color(0.95, 0.65, 0.55),
	"Chanel": Color(0.9, 0.8, 0.95),
	"Sterling": Color(0.85, 0.75, 0.45),
	"Brenda": Color(0.8, 0.85, 0.65),
}

@onready var _backdrop: ColorRect = $Backdrop
@onready var _dialogue_box: Control = $DialogueBox
@onready var _name_label: Label = $DialogueBox/Panel/Margin/VBox/NameLabel
@onready var _text_label: Label = $DialogueBox/Panel/Margin/VBox/TextLabel
@onready var _hint_label: Label = $DialogueBox/Panel/Margin/VBox/HintLabel
@onready var _choices_box: VBoxContainer = $DialogueBox/Panel/Margin/VBox/ChoicesBox

var _lines: Array = []
var _index: int = 0
var _character: String = ""
var _waiting_for_choice: bool = false


func _ready() -> void:
	_dialogue_box.visible = false
	_backdrop.visible = false


func start_dialogue(lines: Array, character: String = "") -> void:
	_lines = lines
	_index = 0
	_character = character
	_waiting_for_choice = false
	_dialogue_box.visible = true
	_backdrop.visible = true
	_clear_choices()
	_show_current_line()


func _input(event: InputEvent) -> void:
	if not _dialogue_box.visible or _waiting_for_choice:
		return
	if event.is_action_pressed("ui_accept") or (
		event is InputEventMouseButton
		and event.pressed
		and event.button_index == MOUSE_BUTTON_LEFT
	):
		_advance()
		get_viewport().set_input_as_handled()


func _advance() -> void:
	var line: Dictionary = _lines[_index]
	if line.has("next"):
		_index = int(line.next)
	else:
		_index += 1
	if _index >= _lines.size():
		_close()
	else:
		_show_current_line()


func _close() -> void:
	_dialogue_box.visible = false
	_backdrop.visible = false
	_clear_choices()
	dialogue_finished.emit()


func _show_current_line() -> void:
	_clear_choices()
	var line: Dictionary = _lines[_index]

	if line.has("choices"):
		_waiting_for_choice = true
		_name_label.text = ""
		_text_label.text = line.get("prompt", "...")
		_hint_label.text = "Choose a response"
		_build_choices(line.choices)
		return

	_waiting_for_choice = false
	var speaker: String = line.get("speaker", "")
	_name_label.text = speaker
	_text_label.text = line.get("text", "")
	_hint_label.text = "Click to continue"
	_apply_speaker_color(speaker)


func _build_choices(options: Array) -> void:
	for option in options:
		var btn := Button.new()
		btn.text = option.get("text", "...")
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_on_choice_selected.bind(option))
		_choices_box.add_child(btn)


func _on_choice_selected(option: Dictionary) -> void:
	var delta: int = option.get("affinity", 0)
	if delta != 0 and not _character.is_empty():
		RelationshipStore.add_affinity(_character, delta)
	var jump: int = option.get("jump", _index + 1)
	_waiting_for_choice = false
	_clear_choices()
	_index = jump
	if _index >= _lines.size():
		_close()
	else:
		_show_current_line()


func _clear_choices() -> void:
	for child in _choices_box.get_children():
		child.queue_free()


func _apply_speaker_color(speaker: String) -> void:
	if SPEAKER_COLORS.has(speaker):
		_name_label.add_theme_color_override("font_color", SPEAKER_COLORS[speaker])
	else:
		_name_label.add_theme_color_override("font_color", Color(0.9, 0.75, 0.3))
