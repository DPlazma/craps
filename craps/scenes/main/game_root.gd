extends Control

const BlackjackTableScene := preload("res://scenes/blackjack/blackjack_table.tscn")
const RouletteTableScene := preload("res://scenes/roulette/roulette_table.tscn")
const BreakMenuScene := preload("res://scenes/day/break_menu.tscn")
const DaySummaryScene := preload("res://scenes/day/day_summary.tscn")

@onready var _content: Control = $Content
@onready var _phase_banner: Label = $PhaseBanner
@onready var _body_label: Label = $BodyLabel
@onready var _continue_button: Button = $ContinueButton

var _current_scene: Node = null
var _timeline_done := Callable()


func _ready() -> void:
	GameState.phase_changed.connect(_on_phase_changed)
	_continue_button.pressed.connect(_on_continue_pressed)
	_body_label.visible = false
	GameState.start_day()


func _on_phase_changed(_phase: GameState.Phase) -> void:
	_apply_phase()


func _apply_phase() -> void:
	_clear_content()
	_disconnect_timeline()
	_phase_banner.text = GameState.banner_text()
	_body_label.visible = false
	_continue_button.visible = false

	match GameState.current_phase:
		GameState.Phase.NOTICE:
			_show_gate(
				"Brenda gathers the night crew before anyone is allowed on the floor.",
				"Clock in",
			)
			_continue_button.visible = false
			_play_timeline(GameState.rules.notice_timeline, _show_clock_in)
		GameState.Phase.ARRIVAL:
			if GameState.podium_timeline.is_empty():
				_show_gate(
					"The night crew comes down. Brenda points you at a table.",
					"Take the table",
				)
			else:
				_show_gate("Brenda holds you at the podium.", "Take the table")
				_continue_button.visible = false
				_play_timeline(GameState.podium_timeline, _release_from_podium)
		GameState.Phase.STINT:
			if GameState.is_full_stint():
				if GameState.is_roulette_stint():
					_load_roulette_table()
				else:
					_load_blackjack_table()
			else:
				_show_gate(
					"You take the table. The hour passes without anyone pulling you off it.",
					"Hour passes",
				)
		GameState.Phase.BREAK:
			_load_break_menu()
		GameState.Phase.POST_SHIFT:
			_load_day_summary()


func _show_gate(body: String, button_text: String) -> void:
	_body_label.text = body
	_body_label.visible = true
	_continue_button.text = button_text
	_continue_button.visible = true


func _show_clock_in() -> void:
	_show_gate("The section is already thinner than it was yesterday. Your shift is still on the sheet.", "Clock in")


func _release_from_podium() -> void:
	_phase_banner.text = GameState.banner_text()
	_show_gate("She lets you go.", "Take the table")


func _on_continue_pressed() -> void:
	match GameState.current_phase:
		GameState.Phase.NOTICE:
			GameState.acknowledge_notice()
		GameState.Phase.ARRIVAL:
			GameState.advance_from_arrival()
		GameState.Phase.STINT:
			GameState.on_stint_complete()


func _on_round_complete() -> void:
	GameState.on_stint_complete()


func _on_break_finished() -> void:
	GameState.advance_from_break()


func _on_day_finished() -> void:
	GameState.advance_from_post_shift()


func _load_roulette_table() -> void:
	var table: Control = RouletteTableScene.instantiate()
	table.round_complete.connect(_on_round_complete)
	_content.add_child(table)
	_current_scene = table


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


func _play_timeline(path: String, on_done: Callable) -> void:
	if not Dialogic.timeline_exists(path):
		push_warning("Missing timeline: %s" % path)
		on_done.call()
		return
	_timeline_done = on_done
	if not Dialogic.timeline_ended.is_connected(_on_timeline_ended):
		Dialogic.timeline_ended.connect(_on_timeline_ended)
	Dialogic.start(path)


func _on_timeline_ended() -> void:
	_disconnect_timeline()
	var done := _timeline_done
	_timeline_done = Callable()
	if done.is_valid():
		done.call()


func _disconnect_timeline() -> void:
	if Dialogic.timeline_ended.is_connected(_on_timeline_ended):
		Dialogic.timeline_ended.disconnect(_on_timeline_ended)


func _clear_content() -> void:
	if _current_scene:
		_current_scene.queue_free()
		_current_scene = null
	for child in _content.get_children():
		child.queue_free()
