extends Control

signal day_finished

@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _stats: Label = $Panel/Margin/VBox/Stats
@onready var _continue: Button = $Panel/Margin/VBox/ContinueButton


func _ready() -> void:
	_continue.pressed.connect(_on_continue_pressed)
	_title.text = "End of Day %d" % GameState.day_number
	_stats.text = (
		"Dealing accuracy: %.0f%%\n"
		+ "Shift score: %.0f\n"
		+ "Tips earned: $%.0f"
	) % [
		GameState.dealing_accuracy * 100.0,
		GameState.shift_score,
		GameState.tips,
	]


func _on_continue_pressed() -> void:
	day_finished.emit()
