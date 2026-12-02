extends Control

signal day_finished

@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _stats: Label = $Panel/Margin/VBox/Stats
@onready var _continue: Button = $Panel/Margin/VBox/ContinueButton


func _ready() -> void:
	_continue.pressed.connect(_on_continue_pressed)
	_title.text = "End of night %d" % GameState.day_number
	var met := ", ".join(RelationshipStore.met_staff_names(GameState.rules.staff))
	if met.is_empty():
		met = "no one yet"
	var lines: PackedStringArray = [
		"Off the floor at %s." % GameState.clock_text(),
		"Dealing accuracy: %.0f%%" % (GameState.dealing_accuracy * 100.0),
		"Shift score: %.0f" % GameState.shift_score,
		"Tips earned: $%.0f" % GameState.tips,
		"Talked to: %s." % met,
	]
	if RelationshipStore.brenda_jealous:
		lines.append("Brenda has noticed who you keep spending breaks with.")
	if RelationshipStore.notice_pending:
		lines.append("The notice goes up before your next shift.")
	elif RelationshipStore.notice_seen:
		lines.append("The section cut is already on the sheet.")
	_stats.text = "\n".join(lines)


func _on_continue_pressed() -> void:
	day_finished.emit()
