class_name BettingSpot
extends Control

enum Quality { PERFECT, GOOD, SLOPPY }

signal spot_interacted(spot_index: int, quality: Quality, score: float)

const SPOT_WIDTH := 80.0
const BASE_HEIGHT := 110.0
const CHIP_ZONE_HEIGHT := 48.0
const CARD_SIZE := Vector2(36, 52)
const HAND_GAP := 28.0
const COLUMN_WIDTH := CARD_SIZE.x + HAND_GAP
const TOTAL_BAND := 16.0
const STATUS_BAND := 16.0
const CHIP_UNIT := 10
const PERFECT_THRESHOLD := 0.15
const GOOD_THRESHOLD := 0.40

@export var spot_index: int = 0
@export var has_bet: bool = true
@export var debug_show_target: bool = false

var _active: bool = false
var _hands: Array = []
var _last_quality: Quality = Quality.PERFECT
var _base_bet: int = 10
var _hand_bets: Array[int] = [10]
var _target_hand: int = 0
var _hand_status: Array[String] = [""]
var _chip_center: Vector2 = Vector2.ZERO
var _chip_centers: Array[Vector2] = []
var _anchor: Vector2 = Vector2.ZERO
var _has_anchor: bool = false


func _ready() -> void:
	_clear_hand_data()
	_reset_size()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_highlight()


func set_active(active: bool) -> void:
	_active = active
	mouse_filter = Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	_update_highlight()


func is_active() -> bool:
	return _active


func setup_bet(enabled: bool, amount: int = 10) -> void:
	has_bet = enabled
	_base_bet = amount
	_hand_bets = [amount]
	visible = enabled
	queue_redraw()


func get_bet_amount() -> int:
	return _stake_of(_target_hand)


func get_hand_stakes() -> Array[int]:
	return _hand_bets.duplicate()


func get_chip_center(hand_index: int) -> Vector2:
	if hand_index >= 0 and hand_index < _chip_centers.size():
		return _chip_centers[hand_index]
	return _chip_center


func place_at(bottom_center: Vector2) -> void:
	_anchor = bottom_center
	_has_anchor = true
	_apply_anchor()


func set_target_hand(hand_index: int) -> void:
	_target_hand = maxi(hand_index, 0)
	_update_active_center()
	queue_redraw()


func reset_hand() -> void:
	for hand in _hands:
		for card in hand.cards:
			card.queue_free()
	_clear_hand_data()
	_hand_bets = [_base_bet]
	_hand_status = [""]
	_target_hand = 0
	_reset_size()
	queue_redraw()


func sync_from_hand(hand: BlackjackHand) -> void:
	reset_hand()
	for rank in hand.card_ranks:
		add_card(rank, Quality.PERFECT, 0)


func add_card(rank: int, quality: Quality = Quality.PERFECT, hand_index: int = 0) -> void:
	_ensure_hand(hand_index)
	var hand: Dictionary = _hands[hand_index]
	hand.ranks.append(rank)
	_last_quality = quality
	_add_card_visual(rank, quality, hand)
	_position_cards()
	queue_redraw()


func begin_split(from_hand: int) -> void:
	_ensure_hand(from_hand)
	var hand: Dictionary = _hands[from_hand]
	if hand.ranks.is_empty():
		return
	var rank: int = hand.ranks.pop_back()
	var card: Control = hand.cards.pop_back()
	_hands.append({"ranks": [rank], "cards": [card]})
	_hand_bets.append(_stake_of(from_hand))
	_position_cards()
	queue_redraw()


func sync_stakes(amounts: Array) -> void:
	_hand_bets.clear()
	for amount in amounts:
		_hand_bets.append(int(amount))
	if _hand_bets.is_empty():
		_hand_bets.append(_base_bet)
	queue_redraw()


func collect_hand(hand_index: int) -> void:
	if hand_index < 0 or hand_index >= _hands.size():
		return
	var hand: Dictionary = _hands[hand_index]
	for card in hand.cards:
		card.queue_free()
	hand.ranks.clear()
	hand.cards.clear()
	_position_cards()
	queue_redraw()


func collect_cards() -> void:
	reset_hand()


func set_status_text(text: String, hand_index: int = -1) -> void:
	var index := hand_index if hand_index >= 0 else _target_hand
	_write_status(index, text)


func set_all_status(text: String) -> void:
	var count := maxi(_hands.size(), 1)
	for index in count:
		_write_status(index, text)


func get_hand_value() -> int:
	if _hands.is_empty() or _hands[0].ranks.is_empty():
		return 0
	return _value_of(_hands[0].ranks)


func get_value_text() -> String:
	var parts: PackedStringArray = []
	for hand in _hands:
		if hand.ranks.is_empty():
			continue
		var total := _value_of(hand.ranks)
		var text := str(total)
		if total > 21:
			text += " BUST"
		parts.append(text)
	return " / ".join(parts)


func is_busted() -> bool:
	return get_hand_value() > 21


func has_cards() -> bool:
	for hand in _hands:
		if not hand.ranks.is_empty():
			return true
	return false


func contains_global_point(global_point: Vector2) -> bool:
	var local := get_global_transform_with_canvas().affine_inverse() * global_point
	return Rect2(Vector2.ZERO, size).has_point(local)


func evaluate_click(local_pos: Vector2) -> Dictionary:
	return _evaluate_click(local_pos)


func handle_click_at(local_pos: Vector2) -> bool:
	if not _active or not has_bet:
		return false
	if not Rect2(Vector2.ZERO, size).has_point(local_pos):
		return false
	var result := _evaluate_click(local_pos)
	spot_interacted.emit(spot_index, result.quality, result.score)
	return true


func _gui_input(event: InputEvent) -> void:
	if not _active or not has_bet:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mouse_event := event as InputEventMouseButton
		handle_click_at(mouse_event.position)


func _evaluate_click(local_pos: Vector2) -> Dictionary:
	var center := _chip_center
	var radius := _chip_radius()
	var dist := local_pos.distance_to(center)
	var ratio := dist / radius if radius > 0.0 else 1.0
	var quality: Quality
	var score: float
	if ratio <= PERFECT_THRESHOLD:
		quality = Quality.PERFECT
		score = 1.0
	elif ratio <= GOOD_THRESHOLD:
		quality = Quality.GOOD
		score = 0.6
	else:
		quality = Quality.SLOPPY
		score = 0.2
	return {"quality": quality, "score": score, "ratio": ratio}


func _add_card_visual(rank: int, quality: Quality, hand: Dictionary) -> void:
	var card := Panel.new()
	card.custom_minimum_size = CARD_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var label := Label.new()
	label.text = BlackjackHand.rank_label(rank)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.add_theme_font_size_override("font_size", 14)
	card.add_child(label)

	match quality:
		Quality.PERFECT:
			card.rotation = 0.0
		Quality.GOOD:
			card.rotation = deg_to_rad(randf_range(-10.0, 10.0))
		Quality.SLOPPY:
			card.rotation = deg_to_rad(randf_range(-22.0, 22.0))

	hand.cards.append(card)
	add_child(card)


func _position_cards() -> void:
	var max_cards := 0
	for hand in _hands:
		max_cards = maxi(max_cards, hand.cards.size())
	var chip_y := _layout_targets(max_cards)
	var card_top := chip_y - _chip_radius() - TOTAL_BAND - CARD_SIZE.y
	for hand_index in _hands.size():
		var cards: Array = _hands[hand_index].cards
		var column_x := _chip_centers[hand_index].x - CARD_SIZE.x * 0.5
		for i in cards.size():
			var card: Control = cards[i]
			card.position = Vector2(column_x, card_top - i * 14)


func _clear_hand_data() -> void:
	_hands = [{"ranks": [], "cards": []}]


func _ensure_hand(index: int) -> void:
	while _hands.size() <= index:
		_hands.append({"ranks": [], "cards": []})


func _value_of(ranks: Array) -> int:
	var hand := BlackjackHand.new()
	for rank in ranks:
		hand.add_card(rank)
	return hand.get_best_value()


func _reset_size() -> void:
	_layout_targets(0)


func _layout_targets(max_cards: int) -> float:
	var hand_count := maxi(_hands.size(), 1)
	var stack_height := 0.0
	if max_cards > 0:
		stack_height = CARD_SIZE.y + float(max_cards - 1) * 14.0
	var block := TOTAL_BAND + CHIP_ZONE_HEIGHT + STATUS_BAND
	var height := maxf(BASE_HEIGHT, stack_height + block + 4.0)
	var width := SPOT_WIDTH
	if hand_count > 1:
		width = SPOT_WIDTH * 0.5 + float(hand_count - 1) * COLUMN_WIDTH + COLUMN_WIDTH * 0.5 + 6.0
	custom_minimum_size = Vector2(width, height)
	size = custom_minimum_size
	var chip_y := size.y - STATUS_BAND - CHIP_ZONE_HEIGHT * 0.5
	_chip_centers.clear()
	for hand_index in hand_count:
		_chip_centers.append(Vector2(SPOT_WIDTH * 0.5 + float(hand_index) * COLUMN_WIDTH, chip_y))
	_update_active_center()
	_apply_anchor()
	return chip_y


func _write_status(hand_index: int, text: String) -> void:
	var index := maxi(hand_index, 0)
	while _hand_status.size() <= index:
		_hand_status.append("")
	_hand_status[index] = text
	queue_redraw()


func _update_highlight() -> void:
	queue_redraw()


func _stake_of(hand_index: int) -> int:
	if hand_index >= 0 and hand_index < _hand_bets.size():
		return _hand_bets[hand_index]
	return _base_bet


func _chip_radius() -> float:
	return minf(SPOT_WIDTH, CHIP_ZONE_HEIGHT) * 0.42


func _update_active_center() -> void:
	if _target_hand >= 0 and _target_hand < _chip_centers.size():
		_chip_center = _chip_centers[_target_hand]
	elif not _chip_centers.is_empty():
		_chip_center = _chip_centers[0]


func _apply_anchor() -> void:
	if not _has_anchor or _chip_centers.is_empty():
		return
	position = _anchor - _chip_centers[0]


func _draw() -> void:
	var radius := _chip_radius()
	if has_bet:
		for hand_index in _chip_centers.size():
			_draw_hand_stake(_chip_centers[hand_index], _stake_of(hand_index), hand_index == _target_hand)

	for hand_index in _hands.size():
		_draw_hand_total(hand_index)
		_draw_hand_status(hand_index)

	if debug_show_target:
		draw_circle(_chip_center, radius * PERFECT_THRESHOLD, Color(0.2, 1.0, 0.3, 0.25))
		draw_circle(_chip_center, radius * GOOD_THRESHOLD, Color(1.0, 0.9, 0.2, 0.15))


func _draw_hand_total(hand_index: int) -> void:
	if hand_index >= _hands.size() or _hands[hand_index].ranks.is_empty():
		return
	if hand_index >= _chip_centers.size():
		return
	var total := _value_of(_hands[hand_index].ranks)
	var text := str(total)
	if total > 21:
		text += " BUST"
	_draw_centered(text, _chip_centers[hand_index] + Vector2(0, -_chip_radius() - 3), 12, Color(0.95, 0.9, 0.7))


func _draw_hand_status(hand_index: int) -> void:
	if hand_index >= _hand_status.size() or hand_index >= _chip_centers.size():
		return
	var text := _hand_status[hand_index]
	if text.is_empty():
		return
	_draw_centered(text, _chip_centers[hand_index] + Vector2(0, _chip_radius() + 13), 11, Color(0.9, 0.85, 0.5))


func _draw_centered(text: String, baseline_center: Vector2, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, baseline_center - Vector2(width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_hand_stake(center: Vector2, amount: int, is_target: bool) -> void:
	if amount <= 0:
		return
	var radius := _chip_radius()
	var ring := Color(0.85, 0.75, 0.2, 0.9 if is_target else 0.35)
	draw_circle(center, radius, Color(0.1, 0.35, 0.15, 0.35 if is_target else 0.16))
	draw_arc(center, radius, 0, TAU, 32, ring, 2.0 if is_target else 1.0)
	var units := maxi(1, int(round(float(amount) / float(CHIP_UNIT))))
	var chip_r := radius * 0.42
	for i in units:
		var chip_center := center + Vector2(0, -i * chip_r * 0.7)
		draw_circle(chip_center, chip_r, Color(0.82, 0.12, 0.14))
		draw_arc(chip_center, chip_r, 0, TAU, 20, Color(0.95, 0.85, 0.45), 1.5)
		draw_arc(chip_center, chip_r * 0.45, 0, TAU, 16, Color(0.95, 0.85, 0.45, 0.8), 1.0)
	if is_target and _active:
		draw_arc(center, radius + 4, 0, TAU, 32, Color(1.0, 1.0, 0.4, 0.9), 3.0)
