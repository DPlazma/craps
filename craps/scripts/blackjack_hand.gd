class_name BlackjackHand
extends RefCounted

const RANK_LABELS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

var card_ranks: Array[int] = []


func clear() -> void:
	card_ranks.clear()


func duplicate_hand() -> BlackjackHand:
	var copy := BlackjackHand.new()
	copy.card_ranks = card_ranks.duplicate()
	return copy


func add_card(rank: int) -> void:
	card_ranks.append(rank)


static func rank_label(rank: int) -> String:
	return RANK_LABELS[rank - 1]


static func card_blackjack_value(rank: int) -> int:
	if rank == 1:
		return 11
	if rank >= 10:
		return 10
	return rank


func get_best_value() -> int:
	var total := 0
	var aces := 0
	for rank in card_ranks:
		if rank == 1:
			aces += 1
			total += 11
		elif rank >= 10:
			total += 10
		else:
			total += rank
	while total > 21 and aces > 0:
		total -= 10
		aces -= 1
	return total


func is_soft() -> bool:
	var total := 0
	var aces := 0
	for rank in card_ranks:
		if rank == 1:
			aces += 1
			total += 11
		elif rank >= 10:
			total += 10
		else:
			total += rank
	while total > 21 and aces > 0:
		total -= 10
		aces -= 1
	return aces > 0 and total <= 21


func is_busted() -> bool:
	return get_best_value() > 21


func is_blackjack() -> bool:
	return card_ranks.size() == 2 and get_best_value() == 21


## A pair, including any two ten-value cards.
func is_splittable_pair() -> bool:
	if card_ranks.size() != 2:
		return false
	var first := card_ranks[0]
	var second := card_ranks[1]
	if first == second:
		return true
	return first >= 10 and second >= 10
