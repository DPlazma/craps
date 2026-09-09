class_name DealerArea
extends Control

const CARD_SIZE := Vector2(36, 52)
const BASE_WIDTH := 120.0
const BASE_HEIGHT := 80.0
const CHIP_ZONE_HEIGHT := 40.0

var _cards: Array[Control] = []
var _card_ranks: Array[int] = []
var _hole_hidden: bool = true
var _chip_center: Vector2 = Vector2.ZERO

var _active_highlight: bool = false


func _ready() -> void:
	_reset_size()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func reset_hand() -> void:
	for card in _cards:
		card.queue_free()
	_cards.clear()
	_card_ranks.clear()
	_hole_hidden = true
	_reset_size()
	queue_redraw()


func add_card(rank: int, hidden: bool = false, quality: BettingSpot.Quality = BettingSpot.Quality.PERFECT) -> void:
	_card_ranks.append(rank)
	_add_card_visual(rank, hidden, quality)
	_position_cards()
	queue_redraw()


func reveal_hole() -> void:
	_hole_hidden = false
	if _cards.size() >= 2:
		var hole: Control = _cards[1]
		if hole.get_child_count() > 0:
			var label: Label = hole.get_child(0)
			label.text = BlackjackHand.rank_label(_card_ranks[1])
		hole.modulate = Color.WHITE
	queue_redraw()


func set_hole_hidden(hidden: bool) -> void:
	_hole_hidden = hidden


func get_hand_value() -> int:
	var hand := BlackjackHand.new()
	for rank in _card_ranks:
		hand.add_card(rank)
	return hand.get_best_value()


func get_display_value() -> String:
	if _card_ranks.is_empty():
		return "—"
	if _hole_hidden and _card_ranks.size() >= 2:
		return str(BlackjackHand.card_blackjack_value(_card_ranks[0]))
	return str(get_hand_value())


func has_cards() -> bool:
	return not _card_ranks.is_empty()


func contains_global_point(global_point: Vector2) -> bool:
	var local := get_global_transform_with_canvas().affine_inverse() * global_point
	return Rect2(Vector2.ZERO, size).has_point(local)


func evaluate_click(local_pos: Vector2) -> Dictionary:
	var center := _chip_center
	var radius := minf(BASE_WIDTH, CHIP_ZONE_HEIGHT) * 0.42
	var dist := local_pos.distance_to(center)
	var ratio := dist / radius if radius > 0.0 else 1.0
	var quality: BettingSpot.Quality
	var score: float
	if ratio <= BettingSpot.PERFECT_THRESHOLD:
		quality = BettingSpot.Quality.PERFECT
		score = 1.0
	elif ratio <= BettingSpot.GOOD_THRESHOLD:
		quality = BettingSpot.Quality.GOOD
		score = 0.6
	else:
		quality = BettingSpot.Quality.SLOPPY
		score = 0.2
	return {"quality": quality, "score": score}


func handle_click_at(local_pos: Vector2) -> bool:
	if not _active_highlight:
		return false
	if not Rect2(Vector2.ZERO, size).has_point(local_pos):
		return false
	return true


func set_active(active: bool) -> void:
	_active_highlight = active
	mouse_filter = Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func is_active() -> bool:
	return _active_highlight


func _add_card_visual(rank: int, hidden: bool, quality: BettingSpot.Quality) -> void:
	var card := Panel.new()
	card.custom_minimum_size = CARD_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var label := Label.new()
	label.text = "?" if hidden else BlackjackHand.rank_label(rank)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.add_theme_font_size_override("font_size", 14)
	card.add_child(label)

	if hidden:
		card.modulate = Color(0.35, 0.4, 0.55)

	match quality:
		BettingSpot.Quality.PERFECT:
			card.rotation = 0.0
		BettingSpot.Quality.GOOD:
			card.rotation = deg_to_rad(randf_range(-8.0, 8.0))
		BettingSpot.Quality.SLOPPY:
			card.rotation = deg_to_rad(randf_range(-18.0, 18.0))

	_cards.append(card)
	add_child(card)


func _position_cards() -> void:
	var card_count := _cards.size()
	var stack_width := CARD_SIZE.x + maxi(0, card_count - 1) * 18
	var total_width := maxf(BASE_WIDTH, stack_width + 24.0)
	var total_height := maxf(BASE_HEIGHT, CARD_SIZE.y + 28.0)
	custom_minimum_size = Vector2(total_width, total_height)
	size = custom_minimum_size

	_chip_center = Vector2(size.x * 0.5, size.y - CHIP_ZONE_HEIGHT * 0.5)
	var card_y := size.y - CHIP_ZONE_HEIGHT - CARD_SIZE.y - 4.0

	for i in _cards.size():
		var card: Control = _cards[i]
		card.position = Vector2(
			size.x * 0.5 - stack_width * 0.5 + i * 18,
			card_y
		)


func _reset_size() -> void:
	custom_minimum_size = Vector2(BASE_WIDTH, BASE_HEIGHT)
	size = custom_minimum_size
	_chip_center = Vector2(size.x * 0.5, size.y - CHIP_ZONE_HEIGHT * 0.5)


func _draw() -> void:
	draw_string(ThemeDB.fallback_font, Vector2(4, 14), "Your hand", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.85, 0.8, 0.65))
	draw_string(ThemeDB.fallback_font, _chip_center + Vector2(-12, 20), get_display_value(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.9, 0.7))
	if _active_highlight:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 0.4, 0.12))
		draw_arc(_chip_center, 36, 0, TAU, 32, Color(1.0, 1.0, 0.4, 0.9), 3.0)
