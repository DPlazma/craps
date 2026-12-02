extends Control

signal round_complete

const BettingSpotScene := preload("res://scenes/blackjack/betting_spot.tscn")
const DECISION_DELAY_MIN := 0.8
const DECISION_DELAY_MAX := 2.2

@onready var _spots_container: Control = $Felt/SpotsContainer
@onready var _dealer_container: Control = $Felt/DealerContainer
@onready var _phase_label: Label = $HUD/PhaseLabel
@onready var _feedback_label: Label = $HUD/FeedbackLabel
@onready var _hand_label: Label = $HUD/HandLabel
@onready var _pot_label: Label = $HUD/PotLabel
@onready var _continue_button: Button = $HUD/ContinueButton
@onready var _deal_another_button: Button = $HUD/DealAnotherButton

var _spots: Array[BettingSpot] = []
var _dealer: DealerArea
var _round: BlackjackRound = BlackjackRound.new()
var _active_indices: Array[int] = []
var _decision_timer: Timer
var _pending_decision: Dictionary = {}
var _shoes_dealt: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_continue_button.pressed.connect(_on_continue_pressed)
	_continue_button.visible = false
	_deal_another_button.pressed.connect(_on_deal_another_pressed)
	_deal_another_button.visible = false
	_decision_timer = Timer.new()
	_decision_timer.one_shot = true
	_decision_timer.timeout.connect(_on_bot_decision_timeout)
	add_child(_decision_timer)
	_setup_table()
	$Felt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	call_deferred("_layout_table")
	_start_round()


func _setup_table() -> void:
	_dealer = DealerArea.new()
	_dealer_container.add_child(_dealer)

	var spot_count := 6
	for i in spot_count:
		var spot: BettingSpot = BettingSpotScene.instantiate()
		spot.spot_index = i
		spot.debug_show_target = true
		spot.spot_interacted.connect(_on_spot_interacted)
		_spots_container.add_child(spot)
		_spots.append(spot)

	_active_indices = []
	for i in spot_count:
		if i != 2:
			_active_indices.append(i)
		_spots[i].setup_bet(i != 2)


func _layout_table() -> void:
	var rect_size := size
	if rect_size == Vector2.ZERO:
		rect_size = Vector2(960, 500)

	var arc_center := Vector2(rect_size.x * 0.5, rect_size.y * 0.58)
	var arc_radius := minf(rect_size.x, rect_size.y) * 0.38
	var start_angle := deg_to_rad(200.0)
	var end_angle := deg_to_rad(340.0)
	var spot_count := _spots.size()

	for i in spot_count:
		var t := float(i) / float(maxi(spot_count - 1, 1))
		var angle := lerpf(start_angle, end_angle, t)
		var arc_point := arc_center + Vector2(cos(angle), sin(angle)) * arc_radius
		var chip_point := arc_point + Vector2(0, BettingSpot.BASE_HEIGHT * 0.5 - BettingSpot.CHIP_ZONE_HEIGHT * 0.5)
		_spots[i].place_at(chip_point)

	_layout_dealer_position()


func _layout_dealer_position() -> void:
	var rect_size := size
	if rect_size == Vector2.ZERO:
		rect_size = Vector2(960, 500)
	_dealer.position = Vector2(
		rect_size.x * 0.5 - _dealer.size.x * 0.5,
		rect_size.y - _dealer.size.y - 16.0
	)


func _start_round() -> void:
	_cancel_bot_decision()
	for spot in _spots:
		spot.reset_hand()
	_dealer.reset_hand()
	_round.start_round(_spots.size(), _active_indices)
	for spot_idx in _active_indices:
		_sync_spot(spot_idx)
	_set_stint_choice_visible(false)
	_update_pot_label()
	_refresh_phase()


func _refresh_phase() -> void:
	_deactivate_all()
	_update_phase_ui()

	if _round.is_done():
		_finish_round()
		return

	match _round.current_phase:
		BlackjackRound.Phase.DEAL_FIRST, BlackjackRound.Phase.DEAL_SECOND:
			_activate_deal_spot()
		BlackjackRound.Phase.DEALER_UP, BlackjackRound.Phase.DEALER_SECOND, BlackjackRound.Phase.DEALER_HIT:
			_activate_dealer()
		BlackjackRound.Phase.PLAYER_TURN:
			_enter_player_turn()
		BlackjackRound.Phase.PLAYER_HIT_DEAL, BlackjackRound.Phase.PLAYER_SPLIT_DEAL, BlackjackRound.Phase.PLAYER_DOUBLE_DEAL:
			_activate_action_spot()
			_hand_label.text = _round.get_phase_label()
		BlackjackRound.Phase.PLAYER_COLLECT:
			_activate_action_spot()
			_hand_label.text = _round.get_phase_label()
		BlackjackRound.Phase.SETTLE:
			_activate_settle_spot()
		BlackjackRound.Phase.SWEEP:
			_activate_sweep()


func _enter_player_turn() -> void:
	while _round.current_phase == BlackjackRound.Phase.PLAYER_TURN:
		var turn_result := _round.begin_player_turn()
		if turn_result.is_empty():
			if _round.current_phase == BlackjackRound.Phase.PLAYER_TURN:
				continue
			break
		if turn_result.get("blackjack", false):
			_spots[turn_result.spot].set_status_text("Blackjack", int(turn_result.hand))
			continue
		var decision := _round.get_player_decision()
		if decision.is_empty():
			break
		_begin_bot_decision(decision)
		return
	_refresh_phase()


func _begin_bot_decision(decision: Dictionary) -> void:
	_pending_decision = decision
	var spot: int = decision.spot
	var hand_index := int(decision.hand)
	_spots[spot].set_target_hand(hand_index)
	_spots[spot].set_status_text("Thinking", hand_index)
	_hand_label.text = "Spot %d (%d) deciding..." % [spot + 1, decision.hand_value]
	_phase_label.text = "Spot %d thinking..." % (spot + 1)
	_decision_timer.wait_time = randf_range(DECISION_DELAY_MIN, DECISION_DELAY_MAX)
	_decision_timer.start()


func _on_bot_decision_timeout() -> void:
	if _pending_decision.is_empty():
		return
	var decision := _pending_decision
	_pending_decision = {}
	var spot: int = decision.spot
	var action: String = decision.action
	_spots[spot].set_status_text(action.capitalize(), int(decision.hand))
	var info := _round.apply_player_action(action)
	if info.get("action") == "split":
		_spots[spot].begin_split(int(info.hand))
	_sync_spot(spot)
	_refresh_phase()


func _cancel_bot_decision() -> void:
	_decision_timer.stop()
	_pending_decision = {}


func _activate_deal_spot() -> void:
	var idx := _round.get_active_spot()
	if idx < 0:
		_refresh_phase()
		return
	_focus_spot(idx)
	_update_spot_hand_label(idx)


func _activate_action_spot() -> void:
	var idx := _round.get_active_spot()
	if idx < 0:
		push_warning("No active spot for phase %s" % str(_round.current_phase))
		return
	_focus_spot(idx)
	if _round.current_phase == BlackjackRound.Phase.PLAYER_COLLECT:
		_spots[idx].set_status_text("Collect!")
	_update_spot_hand_label(idx)
	call_deferred("_ensure_spot_active", idx)


func _focus_spot(idx: int) -> void:
	_sync_spot(idx)
	_spots[idx].set_target_hand(_round.get_active_hand())
	_spots[idx].set_active(true)


func _sync_spot(idx: int) -> void:
	if idx < 0 or idx >= _spots.size():
		return
	_spots[idx].sync_stakes(_round.get_visible_stakes(idx))


func _ensure_spot_active(idx: int) -> void:
	if _round.get_active_spot() != idx:
		return
	if _round.current_phase in [
		BlackjackRound.Phase.PLAYER_HIT_DEAL,
		BlackjackRound.Phase.PLAYER_SPLIT_DEAL,
		BlackjackRound.Phase.PLAYER_DOUBLE_DEAL,
		BlackjackRound.Phase.PLAYER_COLLECT,
		BlackjackRound.Phase.SETTLE,
	]:
		_focus_spot(idx)


func _activate_settle_spot() -> void:
	var idx := _round.get_active_spot()
	if idx < 0:
		_refresh_phase()
		return
	var outcome: int = _round.get_settlement_outcome(idx)
	_focus_spot(idx)
	_spots[idx].set_status_text(_outcome_label(outcome))
	_hand_label.text = _round.get_settlement_hint()


func _activate_sweep() -> void:
	_dealer.set_active(true)
	for spot in _spots:
		if spot.has_cards():
			spot.set_all_status("Sweep")
	_hand_label.text = "Sweep all cards — click your hand"


func _activate_dealer() -> void:
	_dealer.set_active(true)
	_update_dealer_hand_label()
	call_deferred("_ensure_dealer_active")


func _ensure_dealer_active() -> void:
	if _round.current_phase in [
		BlackjackRound.Phase.DEALER_UP,
		BlackjackRound.Phase.DEALER_SECOND,
		BlackjackRound.Phase.DEALER_HIT,
	]:
		_dealer.set_active(true)
		_update_dealer_hand_label()


func _update_dealer_hand_label() -> void:
	var hint := _round.get_dealer_rule_hint()
	if hint.is_empty():
		_hand_label.text = "Deal to your hand (click below)"
	else:
		_hand_label.text = "%s | Showing: %s" % [hint, _dealer.get_display_value()]


func _deactivate_all() -> void:
	for spot in _spots:
		spot.set_active(false)
	_dealer.set_active(false)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _try_collect_click(event as InputEventMouseButton):
		get_viewport().set_input_as_handled()
		return
	if _try_dealer_click(event as InputEventMouseButton):
		get_viewport().set_input_as_handled()


func _try_dealer_click(event: InputEventMouseButton) -> bool:
	if not _round.needs_dealer_click():
		return false
	if not _dealer.contains_global_point(event.global_position):
		return false
	var local := _dealer.get_global_transform_with_canvas().affine_inverse() * event.global_position
	if not Rect2(Vector2.ZERO, _dealer.size).has_point(local):
		return false
	var result := _dealer.evaluate_click(local)
	_on_dealer_clicked(result.quality, result.score)
	return true


func _try_collect_click(event: InputEventMouseButton) -> bool:
	if _round.current_phase != BlackjackRound.Phase.PLAYER_COLLECT:
		return false
	var idx := _round.get_active_spot()
	if idx < 0:
		return false
	var spot := _spots[idx]
	if not spot.contains_global_point(event.global_position):
		return false
	var local := spot.get_global_transform_with_canvas().affine_inverse() * event.global_position
	if not Rect2(Vector2.ZERO, spot.size).has_point(local):
		return false
	var result := spot.evaluate_click(local)
	_process_collect(idx, result.quality, result.score)
	return true


func _process_collect(spot_idx: int, quality: BettingSpot.Quality, score: float) -> void:
	if _round.current_phase != BlackjackRound.Phase.PLAYER_COLLECT:
		return
	GameState.dealing_scorer.record_placement(quality, score)
	_show_feedback(quality, score)
	var hand_index := _round.get_active_hand()
	_round.on_collect()
	_spots[spot_idx].collect_hand(hand_index)
	_sync_spot(spot_idx)
	_spots[spot_idx].set_status_text("Taken", hand_index)
	_update_pot_label()
	_refresh_phase()


func _on_spot_interacted(clicked_spot: int, quality: BettingSpot.Quality, score: float) -> void:
	var phase := _round.current_phase
	var spot_idx := _round.get_active_spot()
	if spot_idx < 0 or clicked_spot != spot_idx:
		return

	match phase:
		BlackjackRound.Phase.DEAL_FIRST, BlackjackRound.Phase.DEAL_SECOND, BlackjackRound.Phase.PLAYER_HIT_DEAL, BlackjackRound.Phase.PLAYER_SPLIT_DEAL, BlackjackRound.Phase.PLAYER_DOUBLE_DEAL:
			GameState.dealing_scorer.record_placement(quality, score)
			_show_feedback(quality, score)
			var result := _round.on_deal_card()
			_apply_player_card(result, quality)
		BlackjackRound.Phase.PLAYER_COLLECT:
			_process_collect(spot_idx, quality, score)
		BlackjackRound.Phase.SETTLE:
			GameState.dealing_scorer.record_placement(quality, score)
			_show_feedback(quality, score)
			var result := _round.on_settle()
			_apply_settlement(result, spot_idx)
		_:
			pass


func _on_dealer_clicked(quality: BettingSpot.Quality, score: float) -> void:
	if _round.current_phase == BlackjackRound.Phase.SWEEP:
		_process_sweep(quality, score)
		return
	if not _round.needs_dealer_click():
		return
	GameState.dealing_scorer.record_placement(quality, score)
	_show_feedback(quality, score)
	var result := _round.on_deal_card()
	_apply_dealer_card(result, quality)


func _process_sweep(quality: BettingSpot.Quality, score: float) -> void:
	if _round.current_phase != BlackjackRound.Phase.SWEEP:
		return
	GameState.dealing_scorer.record_placement(quality, score)
	_show_feedback(quality, score)
	for spot in _spots:
		spot.collect_cards()
		spot.set_status_text("")
	_dealer.reset_hand()
	_round.on_sweep()
	_finish_round()


func _apply_player_card(result: Dictionary, quality: BettingSpot.Quality) -> void:
	if result.is_empty():
		return
	var spot: int = result.spot
	var hand_index := int(result.get("hand", 0))
	_spots[spot].add_card(result.rank, quality, hand_index)
	_update_spot_hand_label(spot)
	if result.get("busted", false):
		_spots[spot].set_status_text("BUST", hand_index)
	var dealt := "Dealt %s to spot %d" % [BlackjackHand.rank_label(result.rank), spot + 1]
	if _round.get_visible_stakes(spot).size() > 1:
		dealt += " hand %d" % (hand_index + 1)
	_feedback_label.text = dealt
	_refresh_phase()


func _apply_dealer_card(result: Dictionary, quality: BettingSpot.Quality) -> void:
	if result.is_empty():
		return
	_dealer.add_card(result.rank, false, quality)
	_layout_dealer_position()
	_update_dealer_hand_label()
	_feedback_label.text = "Your card: %s" % BlackjackHand.rank_label(result.rank)
	_refresh_phase()


func _apply_settlement(result: Dictionary, spot_idx: int) -> void:
	var outcome: int = result.outcome
	_spots[spot_idx].set_status_text(_settled_label(outcome, result.amount))
	_update_pot_label()
	_refresh_phase()


func _update_spot_hand_label(spot_idx: int) -> void:
	var totals := _spots[spot_idx].get_value_text()
	if totals.is_empty():
		_hand_label.text = "Spot %d" % (spot_idx + 1)
	else:
		_hand_label.text = "Spot %d total: %s" % [spot_idx + 1, totals]


func _update_phase_ui() -> void:
	if _round.current_phase != BlackjackRound.Phase.PLAYER_TURN or _pending_decision.is_empty():
		_phase_label.text = _round.get_phase_label()


func _update_pot_label() -> void:
	_pot_label.text = "Paid out: $%.0f | Collected: $%.0f" % [
		_round.round_payout_total,
		_round.round_collect_total,
	]


func _show_feedback(quality: BettingSpot.Quality, score: float) -> void:
	var tier := ""
	match quality:
		BettingSpot.Quality.PERFECT:
			tier = "Perfect"
		BettingSpot.Quality.GOOD:
			tier = "Good"
		BettingSpot.Quality.SLOPPY:
			tier = "Sloppy"
	_feedback_label.text = "%s (%.0f%%)" % [tier, score * 100.0]


func _outcome_label(outcome: int) -> String:
	match outcome:
		BlackjackRound.SettlementResult.WIN:
			return "Pay"
		BlackjackRound.SettlementResult.BLACKJACK_WIN:
			return "Blackjack"
		BlackjackRound.SettlementResult.LOSE:
			return "Lose"
		BlackjackRound.SettlementResult.LOSE_ORIGINAL:
			return "Original"
		BlackjackRound.SettlementResult.PUSH:
			return "Push"
		_:
			return ""


func _settled_label(outcome: int, _amount: float) -> String:
	match outcome:
		BlackjackRound.SettlementResult.WIN:
			return "Paid"
		BlackjackRound.SettlementResult.BLACKJACK_WIN:
			return "Paid"
		BlackjackRound.SettlementResult.LOSE:
			return "Taken"
		BlackjackRound.SettlementResult.LOSE_ORIGINAL:
			return "Original"
		BlackjackRound.SettlementResult.PUSH:
			return "Push"
		_:
			return ""


func _finish_round() -> void:
	_cancel_bot_decision()
	_deactivate_all()
	_phase_label.text = "Round complete"
	var accuracy := GameState.dealing_scorer.get_round_accuracy()
	var preview_tips := GameState.dealing_scorer.get_round_tip_estimate()
	_hand_label.text = "Your hand final: %d" % _dealer.get_hand_value()
	_shoes_dealt += 1
	_feedback_label.text = (
		"Shoe %d — Accuracy: %.0f%% | Est. tips: $%.0f | Paid: $%.0f | Collected: $%.0f"
		% [
			_shoes_dealt,
			accuracy * 100.0,
			preview_tips,
			_round.round_payout_total,
			_round.round_collect_total,
		]
	)
	_set_stint_choice_visible(true)
	_update_pot_label()


func _on_deal_another_pressed() -> void:
	_set_stint_choice_visible(false)
	GameState.bank_round()
	_start_round()


func _on_continue_pressed() -> void:
	_set_stint_choice_visible(false)
	GameState.bank_round()
	round_complete.emit()


func _set_stint_choice_visible(show_choice: bool) -> void:
	_continue_button.visible = show_choice
	_deal_another_button.visible = show_choice


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.12, 0.08))
