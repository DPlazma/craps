class_name BlackjackPlayerAI
extends RefCounted

## Casual-table heuristics: hit low totals, stand on 17+, occasional "gut feeling" overrides.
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
