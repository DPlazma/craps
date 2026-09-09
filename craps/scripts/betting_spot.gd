class_name BettingSpot
extends Control

enum Quality { PERFECT, GOOD, SLOPPY }

signal spot_interacted(spot_index: int, quality: Quality, score: float)

const SPOT_WIDTH := 80.0
const BASE_HEIGHT := 110.0
const CHIP_ZONE_HEIGHT := 48.0
const CARD_SIZE := Vector2(36, 52)
const PERFECT_THRESHOLD := 0.15
const GOOD_THRESHOLD := 0.40

@export var spot_index: int = 0
@export var has_bet: bool = true
@export var debug_show_target: bool = false

var _active: bool = false
var _cards: Array[Control] = []
var _card_ranks: Array[int] = []
var _last_quality: Quality = Quality.PERFECT
var _bet_amount: int = 10
var _status_text: String = ""
var _chip_center: Vector2 = Vector2.ZERO


func _ready() -> void:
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
	_bet_amount = amount
	visible = enabled
	queue_redraw()


func get_bet_amount() -> int:
	return _bet_amount


func reset_hand() -> void:
	for card in _cards:
		card.queue_free()
	_cards.clear()
	_card_ranks.clear()
	_status_text = ""
	_reset_size()
	queue_redraw()


func sync_from_hand(hand: BlackjackHand) -> void:
	reset_hand()
	for rank in hand.card_ranks:
		_add_card_visual(rank, Quality.PERFECT)


func add_card(rank: int, quality: Quality = Quality.PERFECT) -> void:
	_card_ranks.append(rank)
	_last_quality = quality
	_add_card_visual(rank, quality)
	_position_cards()
	queue_redraw()


func collect_cards() -> void:
	reset_hand()


func set_status_text(text: String) -> void:
	_status_text = text
	queue_redraw()


func get_hand_value() -> int:
	var hand := BlackjackHand.new()
	for rank in _card_ranks:
		hand.add_card(rank)
	return hand.get_best_value()


func is_busted() -> bool:
	return get_hand_value() > 21


func has_cards() -> bool:
	return not _card_ranks.is_empty()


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
	set_active(false)
	return true


func _gui_input(event: InputEvent) -> void:
	if not _active or not has_bet:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mouse_event := event as InputEventMouseButton
		handle_click_at(mouse_event.position)


func _evaluate_click(local_pos: Vector2) -> Dictionary:
	var center := _chip_center
	var radius := minf(SPOT_WIDTH, CHIP_ZONE_HEIGHT) * 0.42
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


func _add_card_visual(rank: int, quality: Quality) -> void:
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

	_cards.append(card)
	add_child(card)


func _position_cards() -> void:
	var card_count := _cards.size()
	var stack_height := CARD_SIZE.y + maxi(0, card_count - 1) * 14
	var total_height := CHIP_ZONE_HEIGHT + stack_height + 20.0
	custom_minimum_size = Vector2(SPOT_WIDTH, maxf(BASE_HEIGHT, total_height))
	size = custom_minimum_size

	_chip_center = Vector2(size.x * 0.5, size.y - CHIP_ZONE_HEIGHT * 0.5)
	var card_base_y := size.y - CHIP_ZONE_HEIGHT - CARD_SIZE.y * 0.5 - 6.0

	var offset_base := Vector2.ZERO
	match _last_quality:
		Quality.PERFECT:
			offset_base = Vector2.ZERO
		Quality.GOOD:
			offset_base = Vector2(4, 3)
		Quality.SLOPPY:
			offset_base = Vector2(10, 8)

	for i in _cards.size():
		var card: Control = _cards[i]
		card.position = Vector2(
			size.x * 0.5 - CARD_SIZE.x * 0.5 + i * 2 + offset_base.x,
			card_base_y - i * 14 + offset_base.y
		)


func _reset_size() -> void:
	custom_minimum_size = Vector2(SPOT_WIDTH, BASE_HEIGHT)
	size = custom_minimum_size
	_chip_center = Vector2(size.x * 0.5, size.y - CHIP_ZONE_HEIGHT * 0.5)


func _update_highlight() -> void:
	queue_redraw()


func _draw() -> void:
	var center := _chip_center
	var radius := minf(SPOT_WIDTH, CHIP_ZONE_HEIGHT) * 0.42

	if has_bet:
		draw_circle(center, radius, Color(0.1, 0.35, 0.15, 0.35))
		draw_arc(center, radius, 0, TAU, 32, Color(0.85, 0.75, 0.2, 0.6), 2.0)
		draw_circle(center - Vector2(0, radius * 0.55), 8, Color(0.9, 0.2, 0.2))
		var bet_text := "$%d" % _bet_amount
		draw_string(ThemeDB.fallback_font, center + Vector2(-14, radius * 0.55 + 4), bet_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1))

	if not _card_ranks.is_empty():
		var value_text := str(get_hand_value())
		if is_busted():
			value_text += " BUST"
		draw_string(ThemeDB.fallback_font, Vector2(4, 14), value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.9, 0.7))

	if not _status_text.is_empty():
		draw_string(ThemeDB.fallback_font, center + Vector2(-30, radius + 18), _status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.9, 0.85, 0.5))

	if debug_show_target:
		draw_circle(center, radius * PERFECT_THRESHOLD, Color(0.2, 1.0, 0.3, 0.25))
		draw_circle(center, radius * GOOD_THRESHOLD, Color(1.0, 0.9, 0.2, 0.15))

	if _active:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 0.4, 0.12))
		draw_arc(center, radius + 4, 0, TAU, 32, Color(1.0, 1.0, 0.4, 0.9), 3.0)
