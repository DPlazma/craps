class_name RouletteRound
extends RefCounted

enum Phase { SPIN, DOLLY, CLEAR, PAY, DONE }

const STAKE := 10
const RED_BITS := 91447186090
const BET_COUNT := 16

var phase: Phase = Phase.SPIN
var result_number: int = -1
var bets: Array = []
var paid_total: int = 0
var taken_total: int = 0

var _settled: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func start_spin() -> void:
	_rng.randomize()
	result_number = -1
	paid_total = 0
	taken_total = 0
	_settled.clear()
	bets = _make_bets()
	phase = Phase.SPIN


func spin() -> int:
	return land(_rng.randi_range(0, 36))


func land(number: int) -> int:
	result_number = clampi(number, 0, 36)
	phase = Phase.DOLLY
	return result_number


func place_dolly() -> void:
	_settled.clear()
	_advance_after_dolly()


func is_settled(index: int) -> bool:
	return _settled.has(index)


func is_loser(index: int) -> bool:
	if index < 0 or index >= bets.size():
		return false
	return not wins(bets[index], result_number)


func take_at(index: int) -> Dictionary:
	var labels := take_losers([index])
	if labels.is_empty():
		return {}
	return bets[index]


func take_losers(indexes: Array) -> PackedStringArray:
	var labels := PackedStringArray()
	if phase != Phase.CLEAR:
		return labels
	for index in indexes:
		var bet_index := int(index)
		if not is_loser(bet_index) or is_settled(bet_index):
			continue
		_settled[bet_index] = true
		taken_total += int(bets[bet_index].stake)
		labels.append(str(bets[bet_index].get("label", "")))
	if not labels.is_empty():
		_advance_after_dolly()
	return labels


func pay_at(index: int) -> Dictionary:
	if phase != Phase.PAY or is_loser(index) or is_settled(index):
		return {}
	_settled[index] = true
	var amount := int(bets[index].stake) * odds_for(str(bets[index].type))
	paid_total += amount
	_advance_after_dolly()
	return {"bet": bets[index], "amount": amount}


func phase_text() -> String:
	match phase:
		Phase.SPIN:
			return "Spin the wheel"
		Phase.DOLLY:
			return "%s — place the dolly on the layout" % describe(result_number)
		Phase.CLEAR:
			return "Drag the hand across the layout to sweep losing chips, or click a stack to pick it up"
		Phase.PAY:
			return "Click each winning stack to pay it"
		Phase.DONE:
			if result_number == 0:
				return "Zero. Outside bets lose."
			return "Spin complete"
		_:
			return ""


static func describe(number: int) -> String:
	if number == 0:
		return "0 green"
	return "%d %s" % [number, "red" if is_red(number) else "black"]


static func is_red(number: int) -> bool:
	if number <= 0 or number > 36:
		return false
	return (RED_BITS & (1 << number)) != 0


static func odds_for(bet_type: String) -> int:
	match bet_type:
		"straight":
			return 35
		"split":
			return 17
		"street", "trio":
			return 11
		"corner", "basket":
			return 8
		"line":
			return 5
		"dozen", "column":
			return 2
		_:
			return 1


static func wins(bet: Dictionary, number: int) -> bool:
	for covered in bet.numbers:
		if int(covered) == number:
			return true
	return false


static func column_numbers(column: int) -> Array:
	var result: Array = []
	for number in range(1, 37):
		var which := 3 if number % 3 == 0 else number % 3
		if which == column:
			result.append(number)
	return result


static func dozen_numbers(dozen: int) -> Array:
	var start := 1 + (dozen - 1) * 12
	var result: Array = []
	for number in range(start, start + 12):
		result.append(number)
	return result


func _advance_after_dolly() -> void:
	if _has_open(false):
		phase = Phase.CLEAR
	elif _has_open(true):
		phase = Phase.PAY
	else:
		phase = Phase.DONE


func _has_open(want_winner: bool) -> bool:
	for index in bets.size():
		if _settled.has(index):
			continue
		if wins(bets[index], result_number) == want_winner:
			return true
	return false


func _make_bets() -> Array:
	var made: Array = []
	var seen := {}
	_fill(made, seen, 4, _random_straight)
	_fill(made, seen, 3, _split_bet)
	_fill(made, seen, 2, _street_bet)
	_fill(made, seen, 2, _corner_bet)
	_fill(made, seen, 1, _line_bet)
	_fill(made, seen, 1, _zero_section_bet)
	_fill(made, seen, 2, _section_bet)
	_fill(made, seen, 1, _even_money_bet)
	if made.size() != BET_COUNT:
		push_error("Roulette layout built %d bets" % made.size())
	return made


func _fill(made: Array, seen: Dictionary, count: int, maker: Callable) -> void:
	var added := 0
	var guard := 0
	while added < count and guard < 40:
		guard += 1
		var bet: Dictionary = maker.call()
		var key := "%s:%s" % [str(bet.type), str(bet.numbers)]
		if seen.has(key):
			continue
		seen[key] = true
		made.append(bet)
		added += 1


func _random_straight() -> Dictionary:
	return _straight(_rng.randi_range(0, 36))


func _section_bet() -> Dictionary:
	if _rng.randf() < 0.5:
		return _dozen_bet(_rng.randi_range(1, 3))
	return _column_bet(_rng.randi_range(1, 3))


func _even_money_bet() -> Dictionary:
	match _rng.randi_range(0, 2):
		0:
			return _color_bet(_rng.randf() < 0.5)
		1:
			return _parity_bet(_rng.randf() < 0.5)
		_:
			return _range_bet(_rng.randf() < 0.5)


func _zero_section_bet() -> Dictionary:
	if _rng.randf() < 0.34:
		return {
			"type": "basket",
			"numbers": [0, 1, 2, 3],
			"stake": _stake(),
			"label": "0-3",
		}
	var low := _rng.randf() < 0.5
	return {
		"type": "trio",
		"numbers": [0, 1, 2] if low else [0, 2, 3],
		"stake": _stake(),
		"label": "0/1/2" if low else "0/2/3",
	}


func _stake() -> int:
	return STAKE * _rng.randi_range(1, 2)


func _straight(number: int) -> Dictionary:
	return {
		"type": "straight",
		"numbers": [number],
		"stake": _stake(),
		"label": str(number),
	}


func _color_bet(red: bool) -> Dictionary:
	var numbers: Array = []
	for number in range(1, 37):
		if is_red(number) == red:
			numbers.append(number)
	return {
		"type": "red" if red else "black",
		"numbers": numbers,
		"stake": _stake(),
		"label": "Red" if red else "Black",
	}


func _parity_bet(even: bool) -> Dictionary:
	var numbers: Array = []
	for number in range(1, 37):
		if (number % 2 == 0) == even:
			numbers.append(number)
	return {
		"type": "even" if even else "odd",
		"numbers": numbers,
		"stake": _stake(),
		"label": "Even" if even else "Odd",
	}


func _range_bet(low: bool) -> Dictionary:
	var numbers: Array = []
	var span: Array = range(1, 19) if low else range(19, 37)
	for number in span:
		numbers.append(number)
	return {
		"type": "low" if low else "high",
		"numbers": numbers,
		"stake": _stake(),
		"label": "1-18" if low else "19-36",
	}


func _dozen_bet(dozen: int) -> Dictionary:
	var labels := ["1st 12", "2nd 12", "3rd 12"]
	return {
		"type": "dozen",
		"which": dozen,
		"numbers": dozen_numbers(dozen),
		"stake": _stake(),
		"label": labels[dozen - 1],
	}


func _column_bet(column: int) -> Dictionary:
	return {
		"type": "column",
		"which": column,
		"numbers": column_numbers(column),
		"stake": _stake(),
		"label": "Column %d" % column,
	}


func _split_bet() -> Dictionary:
	var numbers: Array = []
	if _rng.randf() < 0.5:
		var number := _rng.randi_range(1, 33)
		numbers = [number, number + 3]
	else:
		var number := _rng.randi_range(1, 35)
		if number % 3 == 0:
			number -= 1
		numbers = [number, number + 1]
	return {
		"type": "split",
		"numbers": numbers,
		"stake": _stake(),
		"label": "%d/%d" % [numbers[0], numbers[1]],
	}


func _street_bet() -> Dictionary:
	var start := 1 + 3 * _rng.randi_range(0, 11)
	return {
		"type": "street",
		"numbers": [start, start + 1, start + 2],
		"stake": _stake(),
		"label": "%d-%d" % [start, start + 2],
	}


func _corner_bet() -> Dictionary:
	var column := _rng.randi_range(0, 10)
	var row := _rng.randi_range(0, 1)
	var number := 1 + row + column * 3
	var numbers := [number, number + 1, number + 3, number + 4]
	return {
		"type": "corner",
		"numbers": numbers,
		"stake": _stake(),
		"label": "%d/%d/%d/%d" % [numbers[0], numbers[1], numbers[2], numbers[3]],
	}


func _line_bet() -> Dictionary:
	var start := 1 + 3 * _rng.randi_range(0, 10)
	var numbers := []
	for offset in 6:
		numbers.append(start + offset)
	return {
		"type": "line",
		"numbers": numbers,
		"stake": _stake(),
		"label": "%d-%d" % [start, start + 5],
	}
