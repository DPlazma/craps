extends Control

const BlackjackTableScene := preload("res://scenes/blackjack/blackjack_table.tscn")
const BreakMenuScene := preload("res://scenes/day/break_menu.tscn")
const DaySummaryScene := preload("res://scenes/day/day_summary.tscn")

@onready var _content: Control = $Content
@onready var _phase_banner: Label = $PhaseBanner
@onready var _continue_button: Button = $ContinueButton

var _current_scene: Node = null


func _ready() -> void:
	GameState.phase_changed.connect(_on_phase_changed)
	_continue_button.pressed.connect(_on_continue_pressed)
	GameState.start_day()
	_apply_phase(GameState.current_phase)


func _on_phase_changed(phase: GameState.Phase) -> void:
	_apply_phase(phase)


func _apply_phase(phase: GameState.Phase) -> void:
	_clear_content()
	_continue_button.visible = false

	match phase:
		GameState.Phase.PRE_SHIFT:
			_phase_banner.text = "Day %d — Pre-shift" % GameState.day_number
			_continue_button.text = "Start Shift"
			_continue_button.visible = true
		GameState.Phase.ON_FLOOR:
			_phase_banner.text = "Day %d — On the floor (Round %d/%d)" % [
				GameState.day_number,
				GameState.rounds_completed + 1,
				GameState.TOTAL_ROUNDS,
			]
			_load_blackjack_table()
		GameState.Phase.BREAK:
			_phase_banner.text = "Day %d — Break" % GameState.day_number
			_load_break_menu()
		GameState.Phase.POST_SHIFT:
			_phase_banner.text = "Day %d — Post-shift" % GameState.day_number
			_load_day_summary()


func _load_blackjack_table() -> void:
	var table: Control = BlackjackTableScene.instantiate()
	table.round_complete.connect(_on_round_complete)
	_content.add_child(table)
	_current_scene = table


func _load_break_menu() -> void:
	var menu: Control = BreakMenuScene.instantiate()
	menu.break_finished.connect(_on_break_finished)
	_content.add_child(menu)
	_current_scene = menu


func _load_day_summary() -> void:
	var summary: Control = DaySummaryScene.instantiate()
	summary.day_finished.connect(_on_day_finished)
	_content.add_child(summary)
	_current_scene = summary


func _on_continue_pressed() -> void:
	if GameState.current_phase == GameState.Phase.PRE_SHIFT:
		GameState.advance_from_pre_shift()


func _on_round_complete() -> void:
	var previous_phase := GameState.current_phase
	GameState.on_round_complete()
	if GameState.current_phase == GameState.Phase.ON_FLOOR and previous_phase == GameState.Phase.ON_FLOOR:
		_apply_phase(GameState.Phase.ON_FLOOR)


func _on_break_finished() -> void:
	GameState.advance_from_break()


func _on_day_finished() -> void:
	GameState.advance_from_post_shift()


func _clear_content() -> void:
	if _current_scene:
		_current_scene.queue_free()
		_current_scene = null
	for child in _content.get_children():
		child.queue_free()
