class_name BlackjackPlayerAI
extends RefCounted

## Casual UK-table choices. Split and double follow the obvious pairs and totals, with a little wobble.
static func choose_action(
	hand: BlackjackHand,
	dealer_up_rank: int,
	allow_split: bool,
	allow_double: bool,
	rng: RandomNumberGenerator,
) -> String:
	if allow_split and _wants_split(hand, dealer_up_rank, rng):
		return "split"
	if allow_double and _wants_double(hand, dealer_up_rank, rng):
		return "double"
	if wants_hit(hand, dealer_up_rank, rng):
		return "hit"
	return "stand"


static func wants_hit(hand: BlackjackHand, _dealer_up_rank: int, rng: RandomNumberGenerator) -> bool:
	if hand.is_busted() or hand.get_best_value() >= 21:
		return false
	if hand.is_blackjack():
		return false

	var total := hand.get_best_value()
	var soft := hand.is_soft()

	if rng.randf() < 0.06:
		if total >= 12 and total <= 15:
			return false
		if total == 17:
			return true

	if soft:
		return total <= 17

	if total >= 17:
		return false
	return true


static func _wants_split(hand: BlackjackHand, dealer_up_rank: int, rng: RandomNumberGenerator) -> bool:
	var pair_value := BlackjackHand.card_blackjack_value(hand.card_ranks[0])
	var up := 11 if dealer_up_rank == 1 else dealer_up_rank

	if pair_value == 11 or pair_value == 8:
		return rng.randf() > 0.05
	if pair_value == 5 or pair_value == 10:
		return rng.randf() < 0.04
	if pair_value == 9:
		if up == 7 or up >= 10:
			return false
		return rng.randf() > 0.12
	if pair_value == 4:
		return up >= 5 and up <= 6 and rng.randf() > 0.55
	if pair_value in [2, 3, 6, 7]:
		return up >= 2 and up <= 6 and rng.randf() > 0.18
	return false


static func _wants_double(hand: BlackjackHand, dealer_up_rank: int, rng: RandomNumberGenerator) -> bool:
	var total := hand.get_best_value()
	if total != 9 and total != 10 and total != 11:
		return false
	var up := 11 if dealer_up_rank == 1 else dealer_up_rank
	if total == 11:
		return rng.randf() > 0.08
	if total == 10 and up <= 9:
		return rng.randf() > 0.15
	if total == 9 and up >= 3 and up <= 6:
		return rng.randf() > 0.22
	return false
