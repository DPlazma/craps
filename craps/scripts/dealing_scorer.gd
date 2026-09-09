class_name DealingScorer
extends RefCounted

const TIP_PER_PERFECT := 2.0
const TIP_PER_GOOD := 1.0
const TIP_PER_SLOPPY := 0.0

var _round_scores: Array[float] = []
var _shift_scores: Array[float] = []
var _round_perfects: int = 0
var _round_goods: int = 0
var _round_sloppies: int = 0


func record_placement(quality: int, score: float) -> void:
	_round_scores.append(score)
	match quality:
		BettingSpot.Quality.PERFECT:
			_round_perfects += 1
		BettingSpot.Quality.GOOD:
			_round_goods += 1
		BettingSpot.Quality.SLOPPY:
			_round_sloppies += 1


func finish_round() -> Dictionary:
	var accuracy := get_round_accuracy()
	_shift_scores.append_array(_round_scores)
	var round_tips := (
		_round_perfects * TIP_PER_PERFECT
		+ _round_goods * TIP_PER_GOOD
		+ _round_sloppies * TIP_PER_SLOPPY
	)
	var round_score := accuracy * 100.0
	_round_scores.clear()
	_round_perfects = 0
	_round_goods = 0
	_round_sloppies = 0
	return {
		"accuracy": accuracy,
		"score": round_score,
		"tips": round_tips,
	}


func get_round_accuracy() -> float:
	if _round_scores.is_empty():
		return 0.0
	var total := 0.0
	for s in _round_scores:
		total += s
	return total / _round_scores.size()


func get_shift_accuracy() -> float:
	if _shift_scores.is_empty():
		return 0.0
	var total := 0.0
	for s in _shift_scores:
		total += s
	return total / _shift_scores.size()


func get_round_tip_estimate() -> float:
	return (
		_round_perfects * TIP_PER_PERFECT
		+ _round_goods * TIP_PER_GOOD
		+ _round_sloppies * TIP_PER_SLOPPY
	)


func reset_shift() -> void:
	_round_scores.clear()
	_shift_scores.clear()
	_round_perfects = 0
	_round_goods = 0
	_round_sloppies = 0
