extends Control

signal round_complete

const CELL := Vector2(42, 30)
const ZERO_W := 36.0
const OUTSIDE_H := 26.0
const CHIP_UNIT := 10
const TARGET_RADIUS := 18.0
const WHEEL_RADIUS := 54.0
const CHIP_PICK_RADIUS := 20.0
const HAND_REACH := 36.0
const RAIL_HEIGHT := 72.0
const PERFECT_THRESHOLD := 0.15
const GOOD_THRESHOLD := 0.40

@onready var _phase_label: Label = $HUD/PhaseLabel
@onready var _feedback_label: Label = $HUD/FeedbackLabel
@onready var _hand_label: Label = $HUD/HandLabel
@onready var _pot_label: Label = $HUD/PotLabel
@onready var _again_button: Button = $HUD/SpinAgainButton
@onready var _continue_button: Button = $HUD/ContinueButton

var _round := RouletteRound.new()
var _spins: int = 0
var _dolly_down: bool = false
var _sweeping: bool = false
var _hand_out: bool = false
var _hand_pos: Vector2 = Vector2.ZERO
var _held: Array[int] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	$HUD.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_again_button.pressed.connect(_on_again_pressed)
	_continue_button.pressed.connect(_on_continue_pressed)
	_set_choice_visible(false)
	_start_spin()


func _start_spin() -> void:
	_dolly_down = false
	_sweeping = false
	_hand_out = false
	_held.clear()
	_round.start_spin()
	_set_choice_visible(false)
	_refresh()


func _gui_input(event: InputEvent) -> void:
	if _round.phase == RouletteRound.Phase.CLEAR or _round.phase == RouletteRound.Phase.DONE:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var click := event as InputEventMouseButton
	if _round.phase == RouletteRound.Phase.PAY:
		_pay_at(click.position)
		accept_event()
		return
	var quality := _score_click(click.position)
	GameState.dealing_scorer.record_placement(quality.quality, quality.score)
	_show_feedback(quality.quality, quality.score)
	match _round.phase:
		RouletteRound.Phase.SPIN:
			_round.spin()
			_feedback_label.text = RouletteRound.describe(_round.result_number)
		RouletteRound.Phase.DOLLY:
			_round.place_dolly()
			_dolly_down = true
	_refresh()
	accept_event()


func _input(event: InputEvent) -> void:
	if _round.phase != RouletteRound.Phase.CLEAR:
		_sweeping = false
		_hand_out = false
		_held.clear()
		return
	if event is InputEventMouseMotion and (_sweeping or _hand_out):
		_move_hand(_event_local(event))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var local := _event_local(event)
		if event.pressed:
			_begin_sweep(local)
		else:
			_end_sweep()
		get_viewport().set_input_as_handled()


func _event_local(event: InputEvent) -> Vector2:
	var mouse := event as InputEventMouse
	return get_global_transform_with_canvas().affine_inverse() * mouse.global_position


func _begin_sweep(local_pos: Vector2) -> void:
	_sweeping = true
	_hand_out = true
	_hand_pos = local_pos
	_catch_along(local_pos, local_pos)
	queue_redraw()


func _move_hand(local_pos: Vector2) -> void:
	var previous := _hand_pos
	_hand_pos = local_pos
	_catch_along(previous, local_pos)
	if _fingers().y >= _rail_top() and not _held.is_empty():
		_dump_held()
	queue_redraw()


func _end_sweep() -> void:
	_sweeping = false
	if _held.is_empty():
		_hand_out = false
	queue_redraw()


func _fingers() -> Vector2:
	return _hand_pos + Vector2(0, 28)


func _catch_along(start: Vector2, end: Vector2) -> void:
	_catch_capsule(start, end)
	_catch_capsule(start + Vector2(0, 28), end + Vector2(0, 28))


func _catch_capsule(start: Vector2, end: Vector2) -> void:
	for index in _round.bets.size():
		if _round.is_settled(index) or not _round.is_loser(index) or index in _held:
			continue
		var chip := _bet_center(_round.bets[index])
		if _distance_to_segment(chip, start, end) <= HAND_REACH:
			_held.append(index)


func _distance_to_segment(point: Vector2, start: Vector2, end: Vector2) -> float:
	var span := end - start
	var length_sq := span.length_squared()
	if length_sq <= 0.001:
		return point.distance_to(start)
	var along := clampf((point - start).dot(span) / length_sq, 0.0, 1.0)
	return point.distance_to(start + span * along)


func _dump_held() -> void:
	if _held.is_empty():
		return
	var depth := _fingers().y - _rail_top()
	var quality := _rail_quality(depth)
	for _index in _held.size():
		GameState.dealing_scorer.record_placement(quality.quality, quality.score)
	var labels := _round.take_losers(_held)
	_held.clear()
	if _round.phase != RouletteRound.Phase.CLEAR:
		_sweeping = false
		_hand_out = false
	if not labels.is_empty():
		_feedback_label.text = "Swept — %s" % ", ".join(labels)
		_refresh()


func _rail_top() -> float:
	return size.y - RAIL_HEIGHT


func _rail_quality(depth: float) -> Dictionary:
	if depth >= 28.0:
		return {"quality": BettingSpot.Quality.PERFECT, "score": 1.0}
	if depth >= 8.0:
		return {"quality": BettingSpot.Quality.GOOD, "score": 0.6}
	return {"quality": BettingSpot.Quality.SLOPPY, "score": 0.2}


func _pay_at(local_pos: Vector2) -> void:
	var index := _nearest_open_winner(local_pos)
	if index < 0:
		return
	var center := _bet_center(_round.bets[index])
	var quality := _score_at(local_pos, center, TARGET_RADIUS)
	GameState.dealing_scorer.record_placement(quality.quality, quality.score)
	_show_feedback(quality.quality, quality.score)
	var paid: Dictionary = _round.pay_at(index)
	if paid.is_empty():
		return
	var bet: Dictionary = paid.bet
	_feedback_label.text = "Paid %d — %s" % [int(paid.amount), str(bet.get("label", ""))]
	_refresh()


func _nearest_open_winner(local_pos: Vector2) -> int:
	var found := -1
	var nearest := CHIP_PICK_RADIUS
	for index in _round.bets.size():
		if _round.is_settled(index) or _round.is_loser(index):
			continue
		var distance := local_pos.distance_to(_bet_center(_round.bets[index]))
		if distance <= nearest:
			nearest = distance
			found = index
	return found


func _refresh() -> void:
	_phase_label.text = _round.phase_text()
	_hand_label.text = _result_line()
	_update_pot()
	if _round.phase == RouletteRound.Phase.DONE:
		_finish_spin()
	queue_redraw()


func _result_line() -> String:
	if _round.result_number < 0:
		return "Bets are down"
	return "Result: %s" % RouletteRound.describe(_round.result_number)


func _finish_spin() -> void:
	var accuracy := GameState.dealing_scorer.get_round_accuracy()
	var tips := GameState.dealing_scorer.get_round_tip_estimate()
	_spins += 1
	_feedback_label.text = (
		"Spin %d — Accuracy: %.0f%% | Est. tips: $%.0f | Paid: %d | Taken: %d"
		% [_spins, accuracy * 100.0, tips, _round.paid_total, _round.taken_total]
	)
	_set_choice_visible(true)


func _score_click(local_pos: Vector2) -> Dictionary:
	return _score_at(local_pos, _target_center(), _target_radius())


func _score_at(local_pos: Vector2, center: Vector2, radius: float) -> Dictionary:
	var ratio := local_pos.distance_to(center) / radius if radius > 0.0 else 1.0
	if ratio <= PERFECT_THRESHOLD:
		return {"quality": BettingSpot.Quality.PERFECT, "score": 1.0}
	if ratio <= GOOD_THRESHOLD:
		return {"quality": BettingSpot.Quality.GOOD, "score": 0.6}
	return {"quality": BettingSpot.Quality.SLOPPY, "score": 0.2}


func _target_center() -> Vector2:
	if _round.phase == RouletteRound.Phase.DOLLY:
		return _number_rect(_round.result_number).get_center()
	return _wheel_center()


func _target_radius() -> float:
	if _round.phase == RouletteRound.Phase.SPIN:
		return WHEEL_RADIUS
	return TARGET_RADIUS


func _board_origin() -> Vector2:
	return Vector2(16, 78)


func _number_rect(number: int) -> Rect2:
	var origin := _board_origin()
	if number <= 0:
		return Rect2(origin, Vector2(ZERO_W, CELL.y * 3.0))
	var index := number - 1
	var column := int(index / 3)
	var row := 2 - (index % 3)
	return Rect2(origin + Vector2(ZERO_W + column * CELL.x, row * CELL.y), CELL)


func _column_rect(column: int) -> Rect2:
	var row := 2 if column == 1 else (0 if column == 3 else 1)
	var origin := _board_origin()
	return Rect2(origin + Vector2(ZERO_W + 12.0 * CELL.x, row * CELL.y), CELL)


func _dozen_rect(dozen: int) -> Rect2:
	var origin := _board_origin()
	var width := 4.0 * CELL.x
	return Rect2(
		origin + Vector2(ZERO_W + float(dozen - 1) * width, 3.0 * CELL.y),
		Vector2(width, OUTSIDE_H)
	)


func _outside_rect(bet_type: String) -> Rect2:
	var order := ["low", "even", "red", "black", "odd", "high"]
	var index := order.find(bet_type)
	if index < 0:
		index = 0
	var origin := _board_origin()
	var width := (12.0 * CELL.x) / 6.0
	return Rect2(
		origin + Vector2(ZERO_W + float(index) * width, 3.0 * CELL.y + OUTSIDE_H),
		Vector2(width, OUTSIDE_H)
	)


func _bet_center(bet: Dictionary) -> Vector2:
	var bet_type := str(bet.type)
	if bet_type == "dozen":
		return _dozen_rect(int(bet.which)).get_center()
	if bet_type == "column":
		return _column_rect(int(bet.which)).get_center()
	if bet_type in ["red", "black", "odd", "even", "low", "high"]:
		return _outside_rect(bet_type).get_center()
	if bet_type == "street":
		return _street_anchor(int(bet.numbers[0]))
	if bet_type == "line":
		return _line_anchor(int(bet.numbers[0]))
	if bet_type == "trio":
		return _trio_anchor(bet.numbers)
	if bet_type == "basket":
		return _basket_anchor()
	var numbers: Array = bet.numbers
	var includes_zero := false
	for number in numbers:
		if int(number) == 0:
			includes_zero = true
	if numbers.size() == 2 and includes_zero:
		var other := int(numbers[0] if int(numbers[1]) == 0 else numbers[1])
		var rect := _number_rect(other)
		return Vector2(rect.position.x, rect.get_center().y)
	var total := Vector2.ZERO
	for number in numbers:
		total += _number_rect(int(number)).get_center()
	return total / float(maxi(numbers.size(), 1))


func _street_anchor(start: int) -> Vector2:
	var column := int((start - 1) / 3)
	return _board_origin() + Vector2(ZERO_W + column * CELL.x + CELL.x * 0.5, 3.0 * CELL.y)


func _line_anchor(start: int) -> Vector2:
	var column := int((start - 1) / 3)
	return _board_origin() + Vector2(ZERO_W + float(column + 1) * CELL.x, 3.0 * CELL.y)


func _trio_anchor(numbers: Array) -> Vector2:
	var touches_one := false
	for number in numbers:
		if int(number) == 1:
			touches_one = true
	var boundary := 2.0 if touches_one else 1.0
	return _board_origin() + Vector2(ZERO_W, boundary * CELL.y)


func _basket_anchor() -> Vector2:
	return _board_origin() + Vector2(ZERO_W, 3.0 * CELL.y)


func _wheel_center() -> Vector2:
	return Vector2(size.x - 120.0, 220.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.16, 0.08))
	_draw_grid()
	if _round.phase == RouletteRound.Phase.CLEAR:
		_draw_rail()
	_draw_bets()
	if _dolly_down:
		_draw_dolly()
	_draw_wheel()
	if _round.phase == RouletteRound.Phase.SPIN or _round.phase == RouletteRound.Phase.DOLLY:
		_draw_target()
	if _hand_out:
		_draw_held_chips()
		_draw_hand(_hand_pos)


func _draw_grid() -> void:
	_draw_cell(_number_rect(0), "0", Color(0.05, 0.38, 0.14))
	for number in range(1, 37):
		var fill := Color(0.62, 0.1, 0.12) if RouletteRound.is_red(number) else Color(0.1, 0.1, 0.1)
		_draw_cell(_number_rect(number), str(number), fill)
	for column in range(1, 4):
		_draw_cell(_column_rect(column), "2:1", Color(0.03, 0.2, 0.1))
	var dozen_labels := ["1st 12", "2nd 12", "3rd 12"]
	for dozen in range(1, 4):
		_draw_cell(_dozen_rect(dozen), dozen_labels[dozen - 1], Color(0.03, 0.2, 0.1))
	var outside := [
		["low", "1-18"],
		["even", "Even"],
		["red", "Red"],
		["black", "Black"],
		["odd", "Odd"],
		["high", "19-36"],
	]
	for entry in outside:
		var fill := Color(0.03, 0.2, 0.1)
		if entry[0] == "red":
			fill = Color(0.45, 0.08, 0.1)
		elif entry[0] == "black":
			fill = Color(0.08, 0.08, 0.08)
		_draw_cell(_outside_rect(entry[0]), entry[1], fill)


func _draw_cell(rect: Rect2, text: String, fill: Color) -> void:
	draw_rect(rect, fill)
	draw_rect(rect, Color(0.85, 0.75, 0.35, 0.7), false, 1.0)
	var font := ThemeDB.fallback_font
	var font_size := 12
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := rect.get_center() - Vector2(text_size.x * 0.5, -text_size.y * 0.3)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.95, 0.92, 0.84))


func _draw_rail() -> void:
	var rail := Rect2(0, _rail_top(), size.x, RAIL_HEIGHT)
	draw_rect(rail, Color(0.02, 0.08, 0.04, 0.92))
	draw_line(Vector2(0, _rail_top()), Vector2(size.x, _rail_top()), Color(0.86, 0.72, 0.28), 2.0)
	draw_string(
		ThemeDB.fallback_font,
		Vector2(16, _rail_top() + 28),
		"Sweep losing chips down here",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		14,
		Color(0.9, 0.84, 0.6)
	)


func _draw_bets() -> void:
	for index in _round.bets.size():
		if _round.is_settled(index) or index in _held:
			continue
		var bet: Dictionary = _round.bets[index]
		_draw_stack(_bet_center(bet), int(bet.stake))


func _draw_held_chips() -> void:
	for slot in _held.size():
		var bet: Dictionary = _round.bets[_held[slot]]
		var offset := Vector2(-12.0 + float(slot % 4) * 8.0, 30.0 + float(slot / 4) * 6.0)
		_draw_stack(_hand_pos + offset, int(bet.stake))


func _draw_stack(center: Vector2, stake: int) -> void:
	var units := maxi(1, int(round(float(stake) / float(CHIP_UNIT))))
	var radius := 7.0
	for index in units:
		var chip := center + Vector2(0, -index * 4.0)
		draw_circle(chip, radius, Color(0.82, 0.12, 0.14))
		draw_arc(chip, radius, 0, TAU, 16, Color(0.95, 0.85, 0.4), 1.2)


func _draw_hand(at: Vector2) -> void:
	var skin := Color(0.9, 0.73, 0.58)
	var edge := Color(0.42, 0.26, 0.18)
	var palm := at + Vector2(0, -6)
	_draw_ellipse(palm, Vector2(22, 15), skin, edge)
	for finger in 4:
		var root := palm + Vector2(-15.0 + float(finger) * 10.0, 8.0)
		_draw_capsule(root, root + Vector2(0, 20), 4.2, skin, edge)
	_draw_capsule(palm + Vector2(-18, -2), palm + Vector2(-30, 10), 4.6, skin, edge)


func _draw_ellipse(center: Vector2, radii: Vector2, fill: Color, edge: Color) -> void:
	var points := PackedVector2Array()
	for step in 20:
		var angle := TAU * float(step) / 20.0
		points.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	draw_colored_polygon(points, fill)
	if points.size() > 1:
		points.append(points[0])
	draw_polyline(points, edge, 1.5, true)


func _draw_capsule(start: Vector2, tip: Vector2, radius: float, fill: Color, edge: Color) -> void:
	draw_line(start, tip, fill, radius * 2.0)
	draw_circle(start, radius, fill)
	draw_circle(tip, radius, fill)
	draw_arc(tip, radius, 0, TAU, 12, edge, 1.2)


func _draw_dolly() -> void:
	var center := _number_rect(_round.result_number).get_center()
	draw_circle(center, 6.0, Color(0.95, 0.95, 0.9))
	draw_arc(center, 6.0, 0, TAU, 16, Color(0.9, 0.75, 0.2), 1.5)


func _draw_wheel() -> void:
	var center := _wheel_center()
	draw_circle(center, WHEEL_RADIUS, Color(0.12, 0.05, 0.05))
	draw_arc(center, WHEEL_RADIUS, 0, TAU, 48, Color(0.86, 0.72, 0.28), 3.0)
	draw_circle(center, 16.0, Color(0.05, 0.28, 0.12))
	var text := "Spin"
	if _round.result_number >= 0:
		text = str(_round.result_number)
	var font := ThemeDB.fallback_font
	var font_size := 16
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(
		font,
		center - Vector2(text_size.x * 0.5, -text_size.y * 0.3),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color(0.95, 0.92, 0.84)
	)


func _draw_target() -> void:
	var center := _target_center()
	var radius := _target_radius()
	draw_arc(center, radius + 4.0, 0, TAU, 32, Color(1.0, 1.0, 0.4, 0.9), 2.0)
	draw_circle(center, radius * PERFECT_THRESHOLD, Color(0.2, 1.0, 0.3, 0.35))


func _show_feedback(quality: BettingSpot.Quality, score: float) -> void:
	var tier := "Sloppy"
	if quality == BettingSpot.Quality.PERFECT:
		tier = "Perfect"
	elif quality == BettingSpot.Quality.GOOD:
		tier = "Good"
	_feedback_label.text = "%s (%.0f%%)" % [tier, score * 100.0]


func _update_pot() -> void:
	_pot_label.text = "Paid: %d | Taken: %d" % [_round.paid_total, _round.taken_total]


func _set_choice_visible(show_choice: bool) -> void:
	_again_button.visible = show_choice
	_continue_button.visible = show_choice


func _on_again_pressed() -> void:
	_set_choice_visible(false)
	GameState.bank_round()
	_start_spin()


func _on_continue_pressed() -> void:
	_set_choice_visible(false)
	GameState.bank_round()
	round_complete.emit()
