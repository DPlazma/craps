extends Node

enum Phase { PRE_SHIFT, ON_FLOOR, BREAK, POST_SHIFT }

signal phase_changed(new_phase: Phase)

const TOTAL_ROUNDS := 3
const ROUNDS_BEFORE_BREAK := 2

var day_number: int = 1
var current_phase: Phase = Phase.PRE_SHIFT
var rounds_completed: int = 0

var shift_score: float = 0.0
var dealing_accuracy: float = 0.0
var tips: float = 0.0

var dealing_scorer: DealingScorer = DealingScorer.new()


func start_day() -> void:
	rounds_completed = 0
	shift_score = 0.0
	dealing_accuracy = 0.0
	tips = 0.0
	dealing_scorer.reset_shift()
	change_phase(Phase.PRE_SHIFT)


func change_phase(new_phase: Phase) -> void:
	current_phase = new_phase
	phase_changed.emit(new_phase)


func advance_from_pre_shift() -> void:
	change_phase(Phase.ON_FLOOR)


func on_round_complete() -> void:
	rounds_completed += 1
	var round_stats := dealing_scorer.finish_round()
	shift_score += round_stats.score
	dealing_accuracy = dealing_scorer.get_shift_accuracy()
	tips += round_stats.tips

	if rounds_completed == ROUNDS_BEFORE_BREAK:
		change_phase(Phase.BREAK)
	elif rounds_completed >= TOTAL_ROUNDS:
		change_phase(Phase.POST_SHIFT)


func advance_from_break() -> void:
	change_phase(Phase.ON_FLOOR)


func advance_from_post_shift() -> void:
	day_number += 1
	start_day()


func get_rounds_remaining() -> int:
	return TOTAL_ROUNDS - rounds_completed
