extends Node

enum Phase { ARRIVAL, STINT, BREAK, POST_SHIFT, NOTICE }

signal phase_changed(new_phase: Phase)

var rules: Act1Rules = preload("res://data/act1_rules.tres")

var day_number: int = 1
var current_phase: Phase = Phase.ARRIVAL
var clock_minutes: int = 0
var stint_index: int = 0
var break_casts: Array = []
var stint_note: String = ""
var podium_timeline: String = ""

var shift_score: float = 0.0
var dealing_accuracy: float = 0.0
var tips: float = 0.0

var dealing_scorer: DealingScorer = DealingScorer.new()

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func start_day() -> void:
	shift_score = 0.0
	dealing_accuracy = 0.0
	tips = 0.0
	dealing_scorer.reset_shift()
	stint_note = ""
	podium_timeline = ""
	clock_minutes = rules.start_minutes()
	if RelationshipStore.notice_pending and not RelationshipStore.notice_seen:
		change_phase(Phase.NOTICE)
		return
	_open_night()


func change_phase(new_phase: Phase) -> void:
	current_phase = new_phase
	phase_changed.emit(new_phase)


func acknowledge_notice() -> void:
	RelationshipStore.notice_seen = true
	RelationshipStore.notice_pending = false
	_open_night()


func advance_from_arrival() -> void:
	_begin_stint()
	change_phase(Phase.STINT)


func is_full_stint() -> bool:
	return rules.is_full_stint(stint_index)


func is_roulette_stint() -> bool:
	return rules.is_roulette_stint(stint_index)


func bank_round() -> void:
	var round_stats := dealing_scorer.finish_round()
	shift_score += round_stats.score
	dealing_accuracy = dealing_scorer.get_shift_accuracy()
	tips += round_stats.tips


func on_stint_complete() -> void:
	clock_minutes += rules.stint_blocks * rules.block_minutes
	stint_note = ""
	change_phase(Phase.BREAK)


func advance_from_break() -> void:
	clock_minutes += rules.break_blocks * rules.block_minutes
	stint_index += 1
	if stint_index >= break_casts.size():
		_finish_night()
		change_phase(Phase.POST_SHIFT)
		return
	_begin_stint()
	change_phase(Phase.STINT)


func advance_from_post_shift() -> void:
	day_number += 1
	start_day()


func current_break_cast() -> PackedStringArray:
	if stint_index < 0 or stint_index >= break_casts.size():
		return PackedStringArray()
	return break_casts[stint_index]


func clock_text() -> String:
	return rules.format_clock(clock_minutes)


func banner_text() -> String:
	var when := "Night %d — %s" % [day_number, clock_text()]
	match current_phase:
		Phase.NOTICE:
			return "%s — The notice" % when
		Phase.ARRIVAL:
			if podium_timeline.is_empty():
				return "%s — Allocation" % when
			return "%s — Podium" % when
		Phase.STINT:
			var label := "%s — On the table" % when
			if not stint_note.is_empty():
				label += " — " + stint_note
			return label
		Phase.BREAK:
			return "%s — Break %d/%d" % [when, stint_index + 1, break_casts.size()]
		Phase.POST_SHIFT:
			return "%s — End of shift" % when
	return when


func _open_night() -> void:
	clock_minutes = rules.start_minutes()
	stint_index = 0
	break_casts = rules.build_break_casts(RelationshipStore.brenda_jealous, _rng)
	podium_timeline = _roll_podium()
	change_phase(Phase.ARRIVAL)


func _roll_podium() -> String:
	if RelationshipStore.brenda_jealous and not RelationshipStore.jealous_podium_done:
		RelationshipStore.jealous_podium_done = true
		RelationshipStore.note_floor_pressure()
		return rules.jealous_timeline
	if _rng.randf() < rules.podium_chance:
		RelationshipStore.note_floor_pressure()
		return rules.podium_timeline
	return ""


func _begin_stint() -> void:
	stint_note = ""
	if is_full_stint() and _rng.randf() < rules.sterling_stint_chance:
		stint_note = "Sterling is at your table"
		RelationshipStore.note_floor_pressure()


func _finish_night() -> void:
	RelationshipStore.nights_finished += 1
	if RelationshipStore.notice_seen or RelationshipStore.notice_pending:
		return
	var met := RelationshipStore.staff_met_count(rules.staff)
	var routine := (
		RelationshipStore.nights_finished >= rules.min_nights
		and met >= rules.min_staff_met
		and RelationshipStore.floor_pressed
	)
	var forced := RelationshipStore.nights_finished >= rules.night_ceiling
	if routine or forced:
		RelationshipStore.notice_pending = true
