class_name BlackjackRound
extends RefCounted

enum Phase {
	DEAL_FIRST,
	DEALER_UP,
	DEAL_SECOND,
	PLAYER_TURN,
	PLAYER_HIT_DEAL,
	PLAYER_SPLIT_DEAL,
	PLAYER_DOUBLE_DEAL,
	PLAYER_COLLECT,
	DEALER_SECOND,
	DEALER_HIT,
	SETTLE,
	SWEEP,
	DONE,
}

enum PlayerStatus { PLAYING, STOOD, BUSTED, BLACKJACK }

enum SettlementResult { NONE, WIN, LOSE, PUSH, BLACKJACK_WIN, LOSE_ORIGINAL }

const DEFAULT_BET := 10
const MAX_HANDS := 3

var current_phase: Phase = Phase.DEAL_FIRST
var active_spots: Array[int] = []
var deal_spot_index: int = 0

var dealer_hand: BlackjackHand = BlackjackHand.new()
var dealer_hole_hidden: bool = true

var _current_player_idx: int = 0
var _hand_idx: int = 0
var _pending_hit: bool = false
var _split_queue: Array[int] = []
var _settle_queue: Array[Vector2i] = []
var _settle_index: int = 0
var _shoe: Array[int] = []
var _rng := RandomNumberGenerator.new()

## spot -> Array of values, one entry per hand on that seat.
var _seat_hands: Dictionary = {}
var _seat_status: Dictionary = {}
var _seat_bets: Dictionary = {}
var _seat_outcomes: Dictionary = {}
var _seat_doubled: Dictionary = {}
var _split_seat: Dictionary = {}

var round_payout_total: float = 0.0
var round_collect_total: float = 0.0


func start_round(_spot_count: int, active_indices: Array[int]) -> void:
	_rng.randomize()
	_build_shoe()
	current_phase = Phase.DEAL_FIRST
	active_spots = active_indices.duplicate()
	deal_spot_index = 0
	dealer_hand = BlackjackHand.new()
	dealer_hole_hidden = true
	_current_player_idx = 0
	_hand_idx = 0
	_pending_hit = false
	_split_queue.clear()
	_settle_queue.clear()
	_settle_index = 0
	round_payout_total = 0.0
	round_collect_total = 0.0

	_seat_hands.clear()
	_seat_status.clear()
	_seat_bets.clear()
	_seat_outcomes.clear()
	_seat_doubled.clear()
	_split_seat.clear()
	for spot in active_spots:
		_seat_hands[spot] = [BlackjackHand.new()]
		_seat_status[spot] = [PlayerStatus.PLAYING]
		_seat_bets[spot] = [DEFAULT_BET]
		_seat_outcomes[spot] = [SettlementResult.NONE]
		_seat_doubled[spot] = [false]
		_split_seat[spot] = false


func get_active_spot() -> int:
	match current_phase:
		Phase.DEAL_FIRST, Phase.DEAL_SECOND:
			if deal_spot_index < 0 or deal_spot_index >= active_spots.size():
				return -1
			return active_spots[deal_spot_index]
		Phase.DEALER_UP, Phase.DEALER_SECOND, Phase.DEALER_HIT:
			return -1
		Phase.PLAYER_TURN, Phase.PLAYER_HIT_DEAL, Phase.PLAYER_SPLIT_DEAL, Phase.PLAYER_DOUBLE_DEAL, Phase.PLAYER_COLLECT:
			return _current_spot()
		Phase.SETTLE:
			if _settle_index < _settle_queue.size():
				return _settle_queue[_settle_index].x
			return -1
		_:
			return -1


func get_active_hand() -> int:
	match current_phase:
		Phase.PLAYER_SPLIT_DEAL:
			if _split_queue.is_empty():
				return _hand_idx
			return _split_queue[0]
		Phase.SETTLE:
			if _settle_index < _settle_queue.size():
				return _settle_queue[_settle_index].y
			return 0
		_:
			return _hand_idx


func get_current_player_spot() -> int:
	return _current_spot()


func is_dealing_initial() -> bool:
	return current_phase == Phase.DEAL_FIRST or current_phase == Phase.DEAL_SECOND


func is_player_phase() -> bool:
	return current_phase in [
		Phase.PLAYER_TURN,
		Phase.PLAYER_HIT_DEAL,
		Phase.PLAYER_SPLIT_DEAL,
		Phase.PLAYER_DOUBLE_DEAL,
		Phase.PLAYER_COLLECT,
	]


func is_dealer_phase() -> bool:
	return current_phase in [Phase.DEALER_UP, Phase.DEALER_SECOND, Phase.DEALER_HIT]


func is_settle_phase() -> bool:
	return current_phase == Phase.SETTLE or current_phase == Phase.SWEEP


func is_sweep_phase() -> bool:
	return current_phase == Phase.SWEEP


func is_done() -> bool:
	return current_phase == Phase.DONE


func needs_table_click() -> bool:
	return current_phase in [
		Phase.DEAL_FIRST,
		Phase.DEALER_UP,
		Phase.DEAL_SECOND,
		Phase.PLAYER_HIT_DEAL,
		Phase.PLAYER_SPLIT_DEAL,
		Phase.PLAYER_DOUBLE_DEAL,
		Phase.PLAYER_COLLECT,
		Phase.DEALER_SECOND,
		Phase.DEALER_HIT,
		Phase.SETTLE,
		Phase.SWEEP,
	]


func needs_dealer_click() -> bool:
	return current_phase in [
		Phase.DEALER_UP,
		Phase.DEALER_SECOND,
		Phase.DEALER_HIT,
		Phase.SWEEP,
	]


func get_phase_label() -> String:
	var spot := _current_spot()
	var hand_no := get_active_hand() + 1
	match current_phase:
		Phase.DEAL_FIRST:
			return "Deal first card to each player"
		Phase.DEALER_UP:
			return "Deal dealer up card"
		Phase.DEAL_SECOND:
			return "Deal second card to each player"
		Phase.PLAYER_TURN:
			return _player_turn_label()
		Phase.PLAYER_HIT_DEAL:
			return "Deal hit to spot %d%s" % [spot + 1, _hand_suffix(spot)]
		Phase.PLAYER_SPLIT_DEAL:
			return "Spot %d — deal to hand %d. Click that hand's stake." % [spot + 1, hand_no]
		Phase.PLAYER_DOUBLE_DEAL:
			return "Spot %d doubles — deal one card%s" % [spot + 1, _hand_suffix(spot)]
		Phase.PLAYER_COLLECT:
			return "Collect busted hand — spot %d%s" % [spot + 1, _hand_suffix(spot)]
		Phase.DEALER_SECOND:
			return "Deal your second card"
		Phase.DEALER_HIT:
			return _dealer_hit_label()
		Phase.SETTLE:
			return _settle_label()
		Phase.SWEEP:
			return "Sweep all cards from the table"
		Phase.DONE:
			return "Round complete"
		_:
			return ""


func get_visible_stakes(spot: int) -> Array:
	var result: Array = []
	var bets: Array = _seat_bets.get(spot, [])
	var statuses: Array = _seat_status.get(spot, [])
	for i in bets.size():
		if i < statuses.size() and statuses[i] == PlayerStatus.BUSTED:
			result.append(0)
		else:
			result.append(int(bets[i]))
	return result


func get_live_wager(spot: int) -> int:
	var total := 0
	var statuses: Array = _seat_status.get(spot, [])
	var bets: Array = _seat_bets.get(spot, [])
	for i in bets.size():
		if i < statuses.size() and statuses[i] == PlayerStatus.BUSTED:
			continue
		total += int(bets[i])
	return total


func get_player_decision() -> Dictionary:
	if current_phase != Phase.PLAYER_TURN:
		return {}
	var spot := _current_spot()
	if spot < 0:
		return {}
	var hand := _current_hand()
	if hand == null:
		return {}
	var dealer_up := dealer_hand.card_ranks[0] if not dealer_hand.card_ranks.is_empty() else 10
	var action := BlackjackPlayerAI.choose_action(
		hand,
		dealer_up,
		_can_split(spot),
		_can_double(spot),
		_rng,
	)
	return {
		"spot": spot,
		"hand": _hand_idx,
		"action": action,
		"hand_value": hand.get_best_value(),
	}


func begin_player_turn() -> Dictionary:
	if current_phase != Phase.PLAYER_TURN:
		return {}
	var spot := _current_spot()
	if spot < 0:
		_begin_dealer_turn()
		return {}
	var status: int = _statuses(spot)[_hand_idx]
	if status != PlayerStatus.PLAYING:
		_advance_from_hand()
		return {}
	var hand := _current_hand()
	if hand.is_blackjack() and not bool(_split_seat[spot]):
		var hand_index := _hand_idx
		_statuses(spot)[_hand_idx] = PlayerStatus.BLACKJACK
		_advance_from_hand()
		return {"spot": spot, "hand": hand_index, "blackjack": true}
	return {"spot": spot, "hand": _hand_idx, "blackjack": false}


func apply_player_action(action: String) -> Dictionary:
	if current_phase != Phase.PLAYER_TURN:
		return {}
	var spot := _current_spot()
	if spot < 0:
		return {}
	if action == "split" and _can_split(spot):
		return _apply_split(spot)
	if action == "double" and _can_double(spot):
		return _apply_double(spot)
	if action == "stand":
		_statuses(spot)[_hand_idx] = PlayerStatus.STOOD
		_advance_from_hand()
		return {"action": "stand", "spot": spot}
	if action == "hit":
		_pending_hit = true
		current_phase = Phase.PLAYER_HIT_DEAL
		return {"action": "hit", "spot": spot, "hand": _hand_idx}
	return {}


func confirm_player_decision() -> void:
	var decision := get_player_decision()
	if decision.is_empty():
		return
	apply_player_action(decision.action)


func on_deal_card() -> Dictionary:
	var rank := _draw_rank()
	match current_phase:
		Phase.DEAL_FIRST, Phase.DEAL_SECOND:
			return _deal_to_player(rank)
		Phase.DEALER_UP:
			dealer_hand.add_card(rank)
			current_phase = Phase.DEAL_SECOND
			deal_spot_index = 0
			return {"type": "dealer_card", "rank": rank, "hidden": false}
		Phase.DEALER_SECOND:
			dealer_hand.add_card(rank)
			dealer_hole_hidden = false
			return _finish_dealer_draw(rank)
		Phase.PLAYER_HIT_DEAL:
			return _deal_hit_to_player(rank)
		Phase.PLAYER_SPLIT_DEAL:
			return _deal_split_card(rank)
		Phase.PLAYER_DOUBLE_DEAL:
			return _deal_double_card(rank)
		Phase.DEALER_HIT:
			dealer_hand.add_card(rank)
			if dealer_hand.is_busted() or _dealer_must_stand():
				_begin_settlement()
			else:
				current_phase = Phase.DEALER_HIT
			return {"type": "dealer_card", "rank": rank, "hidden": false}
		_:
			return {}


func on_collect() -> Dictionary:
	if current_phase != Phase.PLAYER_COLLECT:
		return {}
	var spot := _current_spot()
	var hand_index := _hand_idx
	var bet: int = int(_bets(spot)[hand_index])
	round_collect_total += bet
	_outcomes(spot)[hand_index] = SettlementResult.LOSE
	_statuses(spot)[hand_index] = PlayerStatus.BUSTED
	current_phase = Phase.PLAYER_TURN
	_advance_from_hand()
	return {"type": "collected", "spot": spot, "hand": hand_index, "amount": bet}


func on_settle() -> Dictionary:
	if current_phase != Phase.SETTLE:
		return {}
	if _settle_index >= _settle_queue.size():
		current_phase = Phase.DONE
		return {"type": "round_done"}
	var entry := _settle_queue[_settle_index]
	var spot := entry.x
	var hand_index := entry.y
	var outcome: int = int(_outcomes(spot)[hand_index])
	var bet: int = int(_bets(spot)[hand_index])
	var amount := _settlement_amount(outcome, bet)
	match outcome:
		SettlementResult.WIN, SettlementResult.BLACKJACK_WIN:
			round_payout_total += amount
		SettlementResult.LOSE, SettlementResult.LOSE_ORIGINAL:
			round_collect_total += amount
	_settle_index += 1
	if _settle_index >= _settle_queue.size():
		current_phase = Phase.SWEEP
	return {
		"type": "settled",
		"spot": spot,
		"hand": hand_index,
		"outcome": outcome,
		"amount": amount,
	}


func reveal_dealer_hole() -> void:
	dealer_hole_hidden = false


func on_sweep() -> void:
	if current_phase != Phase.SWEEP:
		return
	current_phase = Phase.DONE


func get_dealer_rule_hint() -> String:
	if dealer_hand.card_ranks.is_empty():
		return ""
	if dealer_hand.is_busted():
		return "Dealer bust — pay all remaining hands"
	if _dealer_must_hit():
		return "You must hit on %d" % dealer_hand.get_best_value()
	return "You must stand on %d" % dealer_hand.get_best_value()


func get_dealer_display_value() -> String:
	if dealer_hand.card_ranks.is_empty():
		return "—"
	return str(dealer_hand.get_best_value())


func get_settlement_hint() -> String:
	if dealer_hand.is_blackjack() and dealer_hand.card_ranks.size() == 2:
		return "Dealer blackjack — original bets only. Extra split and double stakes go back."
	if dealer_hand.is_busted():
		return "Dealer bust — pay all remaining hands"
	return "Dealer stands on %d — pay winners, collect losers" % dealer_hand.get_best_value()


func get_settlement_outcome(_spot: int) -> int:
	if _settle_index >= _settle_queue.size():
		return SettlementResult.NONE
	var entry := _settle_queue[_settle_index]
	return int(_outcomes(entry.x)[entry.y])


func _deal_to_player(rank: int) -> Dictionary:
	var spot := active_spots[deal_spot_index]
	var hand: BlackjackHand = _hands(spot)[0]
	hand.add_card(rank)
	deal_spot_index += 1
	if deal_spot_index >= active_spots.size():
		if current_phase == Phase.DEAL_FIRST:
			current_phase = Phase.DEALER_UP
			deal_spot_index = 0
		else:
			current_phase = Phase.PLAYER_TURN
			_current_player_idx = 0
			_hand_idx = 0
			_skip_to_next_player()
	return {"type": "player_card", "spot": spot, "hand": 0, "rank": rank}


func _deal_hit_to_player(rank: int) -> Dictionary:
	var spot := _current_spot()
	var hand := _current_hand()
	hand.add_card(rank)
	_pending_hit = false
	if hand.is_busted():
		current_phase = Phase.PLAYER_COLLECT
		return {"type": "player_card", "spot": spot, "hand": _hand_idx, "rank": rank, "busted": true}
	current_phase = Phase.PLAYER_TURN
	return {"type": "player_card", "spot": spot, "hand": _hand_idx, "rank": rank, "busted": false}


func _deal_double_card(rank: int) -> Dictionary:
	var spot := _current_spot()
	var hand_index := _hand_idx
	var hand := _current_hand()
	hand.add_card(rank)
	if hand.is_busted():
		current_phase = Phase.PLAYER_COLLECT
		return {"type": "player_card", "spot": spot, "hand": hand_index, "rank": rank, "busted": true}
	_statuses(spot)[hand_index] = PlayerStatus.STOOD
	_advance_from_hand()
	return {"type": "player_card", "spot": spot, "hand": hand_index, "rank": rank, "busted": false}


func _deal_split_card(rank: int) -> Dictionary:
	var spot := _current_spot()
	var hand_index: int = _split_queue.pop_front()
	var hand: BlackjackHand = _hands(spot)[hand_index]
	hand.add_card(rank)
	if _split_queue.is_empty():
		current_phase = Phase.PLAYER_TURN
	return {"type": "player_card", "spot": spot, "hand": hand_index, "rank": rank, "busted": false}


func _apply_split(spot: int) -> Dictionary:
	var hands := _hands(spot)
	var hand: BlackjackHand = hands[_hand_idx]
	var moved: int = hand.card_ranks.pop_back()
	var new_hand := BlackjackHand.new()
	new_hand.add_card(moved)
	hands.append(new_hand)
	_statuses(spot).append(PlayerStatus.PLAYING)
	_bets(spot).append(int(_bets(spot)[_hand_idx]))
	_outcomes(spot).append(SettlementResult.NONE)
	_doubled(spot).append(false)
	_split_seat[spot] = true
	_split_queue = [_hand_idx, hands.size() - 1]
	current_phase = Phase.PLAYER_SPLIT_DEAL
	return {
		"action": "split",
		"spot": spot,
		"hand": _hand_idx,
		"new_hand": hands.size() - 1,
		"stake": int(_bets(spot)[_hand_idx]),
	}


func _apply_double(spot: int) -> Dictionary:
	_bets(spot)[_hand_idx] = int(_bets(spot)[_hand_idx]) * 2
	_doubled(spot)[_hand_idx] = true
	current_phase = Phase.PLAYER_DOUBLE_DEAL
	return {
		"action": "double",
		"spot": spot,
		"hand": _hand_idx,
		"stake": int(_bets(spot)[_hand_idx]),
	}


func _can_split(spot: int) -> bool:
	if _hands(spot).size() >= MAX_HANDS:
		return false
	var hand := _current_hand()
	return hand != null and hand.is_splittable_pair()


func _can_double(spot: int) -> bool:
	var hand := _current_hand()
	if hand == null or hand.card_ranks.size() != 2:
		return false
	var total := hand.get_best_value()
	return total == 9 or total == 10 or total == 11


func _advance_from_hand() -> void:
	_hand_idx += 1
	_skip_to_next_player()


func _skip_to_next_player() -> void:
	while _current_player_idx < active_spots.size():
		var spot := active_spots[_current_player_idx]
		var statuses: Array = _statuses(spot)
		while _hand_idx < statuses.size():
			if statuses[_hand_idx] == PlayerStatus.PLAYING:
				current_phase = Phase.PLAYER_TURN
				return
			_hand_idx += 1
		_hand_idx = 0
		_current_player_idx += 1
	_begin_dealer_turn()


func _begin_dealer_turn() -> void:
	current_phase = Phase.DEALER_SECOND


func _finish_dealer_draw(rank: int) -> Dictionary:
	if _dealer_must_hit():
		current_phase = Phase.DEALER_HIT
	else:
		_begin_settlement()
	return {"type": "dealer_card", "rank": rank, "hidden": false}


func _begin_settlement() -> void:
	_compute_outcomes()
	_build_settle_queue()
	if _settle_queue.is_empty():
		current_phase = Phase.SWEEP
	else:
		current_phase = Phase.SETTLE


func _compute_outcomes() -> void:
	var dealer_busted := dealer_hand.is_busted()
	var dealer_value := dealer_hand.get_best_value()
	var dealer_bj := dealer_hand.is_blackjack()

	for spot in active_spots:
		var hands: Array = _hands(spot)
		for hand_index in hands.size():
			if int(_outcomes(spot)[hand_index]) == SettlementResult.LOSE:
				continue
			var status: int = int(_statuses(spot)[hand_index])
			var hand: BlackjackHand = hands[hand_index]
			if status == PlayerStatus.BUSTED:
				_outcomes(spot)[hand_index] = SettlementResult.LOSE
				continue
			if status == PlayerStatus.BLACKJACK:
				if dealer_bj:
					_outcomes(spot)[hand_index] = SettlementResult.PUSH
				else:
					_outcomes(spot)[hand_index] = SettlementResult.BLACKJACK_WIN
				continue
			if dealer_bj:
				_apply_dealer_blackjack(spot, hand_index)
				continue
			if dealer_busted:
				_outcomes(spot)[hand_index] = SettlementResult.WIN
				continue
			var player_value := hand.get_best_value()
			if player_value > dealer_value:
				_outcomes(spot)[hand_index] = SettlementResult.WIN
			elif player_value < dealer_value:
				_outcomes(spot)[hand_index] = SettlementResult.LOSE
			else:
				_outcomes(spot)[hand_index] = SettlementResult.PUSH


## No hole card, so no insurance. A dealer blackjack takes the original stake only.
func _apply_dealer_blackjack(spot: int, hand_index: int) -> void:
	if hand_index > 0:
		_outcomes(spot)[hand_index] = SettlementResult.PUSH
		return
	if bool(_doubled(spot)[hand_index]):
		_outcomes(spot)[hand_index] = SettlementResult.LOSE_ORIGINAL
	else:
		_outcomes(spot)[hand_index] = SettlementResult.LOSE


func _dealer_must_hit() -> bool:
	return not dealer_hand.is_busted() and dealer_hand.get_best_value() < 17


func _dealer_must_stand() -> bool:
	return dealer_hand.is_busted() or dealer_hand.get_best_value() >= 17


func _dealer_hit_label() -> String:
	if _dealer_must_hit():
		return "You must hit — your hand is %d" % dealer_hand.get_best_value()
	return "Deal to your hand"


func _build_settle_queue() -> void:
	_settle_queue.clear()
	_settle_index = 0
	for spot in active_spots:
		var statuses: Array = _statuses(spot)
		for hand_index in statuses.size():
			if statuses[hand_index] == PlayerStatus.BUSTED:
				continue
			_settle_queue.append(Vector2i(spot, hand_index))


func _settle_label() -> String:
	if _settle_index >= _settle_queue.size():
		return "Round complete"
	var entry := _settle_queue[_settle_index]
	var outcome: int = int(_outcomes(entry.x)[entry.y])
	return _outcome_action_label(outcome, entry.x, entry.y)


func _outcome_action_label(outcome: int, spot: int, hand_index: int) -> String:
	var where := "spot %d%s" % [spot + 1, _hand_suffix(spot, hand_index)]
	match outcome:
		SettlementResult.WIN:
			return "Pay winner — %s" % where
		SettlementResult.BLACKJACK_WIN:
			return "Pay blackjack — %s" % where
		SettlementResult.LOSE:
			return "Collect bet — %s" % where
		SettlementResult.LOSE_ORIGINAL:
			return "Dealer blackjack — collect original bet only, %s" % where
		SettlementResult.PUSH:
			return "Return push — %s" % where
		_:
			return "Settle %s" % where


func _player_turn_label() -> String:
	var decision := get_player_decision()
	if decision.is_empty():
		return "Player turn"
	var spot: int = decision.spot
	return "Spot %d%s (%d) wants to %s" % [
		spot + 1,
		_hand_suffix(spot),
		decision.hand_value,
		decision.action,
	]


func _hand_suffix(spot: int, hand_index: int = -1) -> String:
	if spot < 0 or _hands(spot).size() <= 1:
		return ""
	var index := hand_index if hand_index >= 0 else _hand_idx
	return ", hand %d" % (index + 1)


func _settlement_amount(outcome: int, bet: int) -> float:
	match outcome:
		SettlementResult.WIN:
			return bet
		SettlementResult.BLACKJACK_WIN:
			return bet * 1.5
		SettlementResult.LOSE:
			return bet
		SettlementResult.LOSE_ORIGINAL:
			return bet * 0.5
		_:
			return 0.0


func _current_spot() -> int:
	if _current_player_idx < 0 or _current_player_idx >= active_spots.size():
		return -1
	return active_spots[_current_player_idx]


func _current_hand() -> BlackjackHand:
	var spot := _current_spot()
	if spot < 0:
		return null
	var hands: Array = _hands(spot)
	if _hand_idx < 0 or _hand_idx >= hands.size():
		return null
	return hands[_hand_idx]


func _hands(spot: int) -> Array:
	return _seat_hands[spot]


func _statuses(spot: int) -> Array:
	return _seat_status[spot]


func _bets(spot: int) -> Array:
	return _seat_bets[spot]


func _outcomes(spot: int) -> Array:
	return _outcomes_for(spot)


func _outcomes_for(spot: int) -> Array:
	return _seat_outcomes[spot]


func _doubled(spot: int) -> Array:
	return _seat_doubled[spot]


func _draw_rank() -> int:
	if _shoe.is_empty():
		_build_shoe()
	return _shoe.pop_back()


func _build_shoe() -> void:
	_shoe.clear()
	for _deck in 4:
		for rank in 13:
			for _copy in 4:
				_shoe.append(rank + 1)
	_shoe.shuffle()
