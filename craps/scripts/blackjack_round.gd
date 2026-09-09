class_name BlackjackRound
extends RefCounted

enum Phase {
	DEAL_FIRST,
	DEALER_UP,
	DEAL_SECOND,
	PLAYER_TURN,
	PLAYER_HIT_DEAL,
	PLAYER_COLLECT,
	DEALER_SECOND,
	DEALER_HIT,
	SETTLE,
	SWEEP,
	DONE,
}

enum PlayerStatus { PLAYING, STOOD, BUSTED, BLACKJACK }

enum SettlementResult { NONE, WIN, LOSE, PUSH, BLACKJACK_WIN }

const DEFAULT_BET := 10

var current_phase: Phase = Phase.DEAL_FIRST
var active_spots: Array[int] = []
var deal_spot_index: int = 0

var player_hands: Dictionary = {}
var player_status: Dictionary = {}
var player_outcomes: Dictionary = {}
var bets: Dictionary = {}

var dealer_hand: BlackjackHand = BlackjackHand.new()
var dealer_hole_hidden: bool = true

var _current_player_idx: int = 0
var _pending_hit: bool = false
var _settle_queue: Array[int] = []
var _settle_index: int = 0
var _shoe: Array[int] = []
var _rng := RandomNumberGenerator.new()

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
	_pending_hit = false
	_settle_queue.clear()
	_settle_index = 0
	round_payout_total = 0.0
	round_collect_total = 0.0

	player_hands.clear()
	player_status.clear()
	player_outcomes.clear()
	bets.clear()
	for spot in active_spots:
		player_hands[spot] = BlackjackHand.new()
		player_status[spot] = PlayerStatus.PLAYING
		player_outcomes[spot] = SettlementResult.NONE
		bets[spot] = DEFAULT_BET


func get_active_spot() -> int:
	match current_phase:
		Phase.DEAL_FIRST, Phase.DEAL_SECOND:
			if deal_spot_index < 0 or deal_spot_index >= active_spots.size():
				return -1
			return active_spots[deal_spot_index]
		Phase.DEALER_UP, Phase.DEALER_SECOND, Phase.DEALER_HIT:
			return -1
		Phase.PLAYER_TURN, Phase.PLAYER_HIT_DEAL, Phase.PLAYER_COLLECT:
			return _current_spot()
		Phase.SETTLE:
			if _settle_index < _settle_queue.size():
				return _settle_queue[_settle_index]
			return -1
		_:
			return -1


func get_current_player_spot() -> int:
	return _current_spot()


func is_dealing_initial() -> bool:
	return current_phase == Phase.DEAL_FIRST or current_phase == Phase.DEAL_SECOND


func is_player_phase() -> bool:
	return current_phase in [
		Phase.PLAYER_TURN,
		Phase.PLAYER_HIT_DEAL,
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
			return "Deal hit to spot %d" % (_current_spot() + 1)
		Phase.PLAYER_COLLECT:
			return "Collect busted hand — spot %d" % (_current_spot() + 1)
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


func get_player_decision() -> Dictionary:
	if current_phase != Phase.PLAYER_TURN:
		return {}
	var spot := _current_spot()
	if spot < 0:
		return {}
	var hand: BlackjackHand = player_hands[spot]
	var dealer_up := dealer_hand.card_ranks[0] if not dealer_hand.card_ranks.is_empty() else 10
	var wants_hit := BlackjackPlayerAI.wants_hit(hand, dealer_up, _rng)
	return {
		"spot": spot,
		"action": "hit" if wants_hit else "stand",
		"hand_value": hand.get_best_value(),
	}


func begin_player_turn() -> Dictionary:
	if current_phase != Phase.PLAYER_TURN:
		return {}
	var spot := _current_spot()
	if spot < 0:
		_begin_dealer_turn()
		return {}
	var status: int = player_status[spot]
	if status != PlayerStatus.PLAYING:
		_advance_player_turn()
		return {}
	var hand: BlackjackHand = player_hands[spot]
	if hand.is_blackjack():
		player_status[spot] = PlayerStatus.BLACKJACK
		_advance_player_turn()
		return {"spot": spot, "blackjack": true}
	return {"spot": spot, "blackjack": false}


func apply_player_action(action: String) -> void:
	if current_phase != Phase.PLAYER_TURN:
		return
	var spot := _current_spot()
	if spot < 0:
		return
	if action == "stand":
		player_status[spot] = PlayerStatus.STOOD
		_advance_player_turn()
	elif action == "hit":
		_pending_hit = true
		current_phase = Phase.PLAYER_HIT_DEAL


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
	var bet: int = bets[spot]
	round_collect_total += bet
	player_outcomes[spot] = SettlementResult.LOSE
	current_phase = Phase.PLAYER_TURN
	_advance_player_turn()
	return {"type": "collected", "spot": spot, "amount": bet}


func on_settle() -> Dictionary:
	if current_phase != Phase.SETTLE:
		return {}
	if _settle_index >= _settle_queue.size():
		current_phase = Phase.DONE
		return {"type": "round_done"}
	var spot := _settle_queue[_settle_index]
	var outcome: int = player_outcomes[spot]
	var bet: int = bets[spot]
	var amount := 0.0
	match outcome:
		SettlementResult.WIN:
			amount = bet
			round_payout_total += amount
		SettlementResult.BLACKJACK_WIN:
			amount = bet * 1.5
			round_payout_total += amount
		SettlementResult.LOSE:
			amount = bet
			round_collect_total += amount
		SettlementResult.PUSH:
			amount = 0.0
	_settle_index += 1
	if _settle_index >= _settle_queue.size():
		current_phase = Phase.SWEEP
	return {
		"type": "settled",
		"spot": spot,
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
	if dealer_hand.is_busted():
		return "Dealer bust — pay all remaining hands"
	return "Dealer stands on %d — pay winners, collect losers" % dealer_hand.get_best_value()


func get_settlement_outcome(spot: int) -> int:
	return player_outcomes.get(spot, SettlementResult.NONE)


func _deal_to_player(rank: int) -> Dictionary:
	var spot := active_spots[deal_spot_index]
	var hand: BlackjackHand = player_hands[spot]
	hand.add_card(rank)
	deal_spot_index += 1
	if deal_spot_index >= active_spots.size():
		if current_phase == Phase.DEAL_FIRST:
			current_phase = Phase.DEALER_UP
			deal_spot_index = 0
		else:
			current_phase = Phase.PLAYER_TURN
			_current_player_idx = 0
			_skip_to_next_player()
	return {"type": "player_card", "spot": spot, "rank": rank}


func _deal_hit_to_player(rank: int) -> Dictionary:
	var spot := _current_spot()
	var hand: BlackjackHand = player_hands[spot]
	hand.add_card(rank)
	_pending_hit = false
	if hand.is_busted():
		player_status[spot] = PlayerStatus.BUSTED
		current_phase = Phase.PLAYER_COLLECT
		return {"type": "player_card", "spot": spot, "rank": rank, "busted": true}
	current_phase = Phase.PLAYER_TURN
	return {"type": "player_card", "spot": spot, "rank": rank, "busted": false}


func _advance_player_turn() -> void:
	_current_player_idx += 1
	_skip_to_next_player()


func _skip_to_next_player() -> void:
	while _current_player_idx < active_spots.size():
		var spot := active_spots[_current_player_idx]
		var status: int = player_status[spot]
		if status == PlayerStatus.PLAYING:
			current_phase = Phase.PLAYER_TURN
			return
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
		if player_outcomes[spot] == SettlementResult.LOSE:
			continue
		var status: int = player_status[spot]
		var hand: BlackjackHand = player_hands[spot]
		if status == PlayerStatus.BUSTED:
			player_outcomes[spot] = SettlementResult.LOSE
			continue
		if status == PlayerStatus.BLACKJACK:
			if dealer_bj:
				player_outcomes[spot] = SettlementResult.PUSH
			else:
				player_outcomes[spot] = SettlementResult.BLACKJACK_WIN
			continue
		if dealer_busted:
			player_outcomes[spot] = SettlementResult.WIN
			continue
		var player_value := hand.get_best_value()
		if player_value > dealer_value:
			player_outcomes[spot] = SettlementResult.WIN
		elif player_value < dealer_value:
			player_outcomes[spot] = SettlementResult.LOSE
		else:
			player_outcomes[spot] = SettlementResult.PUSH


func _resolve_all_blackjacks() -> void:
	_compute_outcomes()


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
		if player_status[spot] == PlayerStatus.BUSTED:
			continue
		_settle_queue.append(spot)


func _settle_label() -> String:
	if _settle_index >= _settle_queue.size():
		return "Round complete"
	var spot := _settle_queue[_settle_index]
	return _outcome_action_label(player_outcomes[spot], spot)


func _outcome_action_label(outcome: int, spot: int) -> String:
	match outcome:
		SettlementResult.WIN:
			return "Pay winner — spot %d" % (spot + 1)
		SettlementResult.BLACKJACK_WIN:
			return "Pay blackjack — spot %d" % (spot + 1)
		SettlementResult.LOSE:
			return "Collect bet — spot %d" % (spot + 1)
		SettlementResult.PUSH:
			return "Return push — spot %d" % (spot + 1)
		_:
			return "Settle spot %d" % (spot + 1)


func _player_turn_label() -> String:
	var decision := get_player_decision()
	if decision.is_empty():
		return "Player turn"
	return "Spot %d (%d) wants to %s" % [
		decision.spot + 1,
		decision.hand_value,
		decision.action,
	]


func _current_spot() -> int:
	if _current_player_idx < 0 or _current_player_idx >= active_spots.size():
		return -1
	return active_spots[_current_player_idx]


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
