extends Control

enum Phase {
	DRAW,
	PLAY,
	AI_TURN,
	ARRANGE_SUBMIT,
	ROUND_OVER
}

# Match & Round State
var _mode: String = "indian"
var _player_count: int = 4
var _difficulty: String = "pro"
var _round_num: int = 1
var _phase: Phase = Phase.DRAW
var _current_turn: int = 0
var _winner_idx: int = -1

var _stockpile: Array[Dictionary] = []
var _discard_pile: Array[Dictionary] = []
var _wild_card: Dictionary = {}
var _wild_rank: int = 0
var _table_melds: Array[Dictionary] = []

var _players: Array[Dictionary] = []
var _selected_uids: Dictionary = {} # uid -> true

# 30s Arrange & Submit Timer
const ARRANGE_DURATION := 30.0
var _arrange_timer: float = 0.0
var _last_tick_sec: int = 30
var _ai_submit_timers: Array[float] = []

# UI Nodes
var _round_lbl: Label
var _wild_badge: Label
var _timer_panel: PanelContainer
var _timer_lbl: Label

var _opponents_left: VBoxContainer
var _opponents_top: HBoxContainer
var _opponents_right: VBoxContainer

var _draw_deck_btn: Button
var _draw_count_lbl: Label
var _wild_card_view: CardView
var _discard_card_view: CardView
var _discard_tap_btn: Button
var _classic_melds_scroll: ScrollContainer
var _classic_melds_hbox: HBoxContainer

var _pill_pure: Label
var _pill_seq2: Label
var _pill_sets: Label
var _pill_deadwood: Label
var _hand_scroll: ScrollContainer
var _hand_groups_hbox: HBoxContainer

var _btn_sort: Button
var _btn_group: Button
var _btn_discard: Button
var _btn_primary: Button

var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_tween: Tween
var _pause_modal: ColorRect
var _summary_modal: ColorRect
var _summary_title: Label
var _summary_db_badge: Label
var _summary_table_vbox: VBoxContainer
var _summary_log_lbl: Label
var _confetti: CPUParticles2D

const AI_NAMES := ["Elena", "Viktor", "Aria"]

func _ready() -> void:
	_build_ui()
	_connect_signals()
	FirebaseService.game_log_saved.connect(func(doc_id: String):
		if _summary_db_badge:
			_summary_db_badge.text = "  Saved to Cloud DB ✓  "
		if _summary_log_lbl:
			_summary_log_lbl.text = "Cloud DB Log #%s • Table %s • Round %d • Winner: %s" % [
				doc_id,
				GameState.active_table_id if not GameState.active_table_id.is_empty() else "SOLO",
				_round_num,
				_players[_winner_idx]["name"] if _winner_idx >= 0 else "-"
			]
	)
	_init_match()

func _process(delta: float) -> void:
	if _phase != Phase.ARRANGE_SUBMIT:
		return

	_arrange_timer -= delta
	var secs_left := maxi(0, ceili(_arrange_timer))
	_timer_lbl.text = "⏱ 00:%02d" % secs_left

	if not _players[0]["submitted"]:
		_btn_primary.text = "SUBMIT HAND (%ds)" % secs_left

	if secs_left != _last_tick_sec and secs_left > 0:
		_last_tick_sec = secs_left
		if secs_left <= 5:
			AudioManager.play_sfx("timer_urgent", -2.0)
			_timer_lbl.add_theme_color_override("font_color", UITheme.COL_DANGER)
			var tw := create_tween()
			tw.tween_property(_timer_panel, "scale", Vector2(1.08, 1.08), 0.12)
			tw.tween_property(_timer_panel, "scale", Vector2.ONE, 0.14)
		else:
			AudioManager.play_sfx("timer_tick", -8.0)

	# Check staggered AI submissions
	var any_ai_changed := false
	for i in range(1, _players.size()):
		if not _players[i]["submitted"]:
			_ai_submit_timers[i] -= delta
			if _ai_submit_timers[i] <= 0.0:
				_submit_ai_player(i)
				any_ai_changed = true

	if any_ai_changed:
		_refresh_opponents_ui()

	if _arrange_timer <= 0.0 or _all_players_submitted():
		# Auto-submit anyone still remaining
		for i in range(_players.size()):
			if not _players[i]["submitted"]:
				_players[i]["submitted"] = true
		_finalize_round()

func _connect_signals() -> void:
	_draw_deck_btn.pressed.connect(func(): _human_draw("stock"))
	_discard_tap_btn.pressed.connect(func(): _human_draw("discard"))
	_btn_sort.pressed.connect(_on_sort_pressed)
	_btn_group.pressed.connect(_on_group_pressed)
	_btn_discard.pressed.connect(_on_discard_pressed)
	_btn_primary.pressed.connect(_on_primary_pressed)

# ==============================================================================
# MATCH & ROUND LIFECYCLE
# ==============================================================================
func _init_match() -> void:
	_mode = GameState.selected_mode
	_player_count = GameState.selected_player_count
	_difficulty = GameState.selected_difficulty
	_round_num = 1
	_players.clear()

	_players.append({
		"id": 0,
		"name": GameState.player_name,
		"is_human": true,
		"groups": [],
		"submitted": false,
		"last_penalty": 0,
		"total_score": 0
	})

	for i in range(1, _player_count):
		var p_name: String = GameState.active_online_players[i] if i < GameState.active_online_players.size() else AI_NAMES[(i - 1) % AI_NAMES.size()]
		_players.append({
			"id": i,
			"name": p_name,
			"is_human": false,
			"groups": [],
			"submitted": false,
			"last_penalty": 0,
			"total_score": 0
		})

	_start_round()

func _start_round() -> void:
	_selected_uids.clear()
	_table_melds.clear()
	_discard_pile.clear()
	_wild_card = {}
	_wild_rank = 0
	_winner_idx = -1
	_current_turn = 0
	_phase = Phase.DRAW
	_summary_modal.visible = false
	_pause_modal.visible = false
	_timer_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)

	for p in _players:
		p["groups"] = []
		p["submitted"] = false
		p["last_penalty"] = 0

	var deck := RummyRules.build_deck(_mode, _player_count)
	var cards_per_player := 13 if _mode == "indian" else (10 if _player_count == 2 else 7)

	if _mode == "indian":
		_wild_card = deck.pop_back()
		_wild_rank = 1 if _wild_card.get("is_printed_joker", false) else int(_wild_card.get("rank", 1))

	var dealt: Array = []
	for p_idx in range(_player_count):
		dealt.append([])

	for c_idx in range(cards_per_player):
		for p_idx in range(_player_count):
			dealt[p_idx].append(deck.pop_back())

	_discard_pile.append(deck.pop_back())
	_stockpile = deck

	for p_idx in range(_player_count):
		if p_idx == 0:
			var sorted: Array = dealt[0].duplicate()
			sorted.sort_custom(func(a, b):
				var ja: bool = a.get("is_printed_joker", false)
				var jb: bool = b.get("is_printed_joker", false)
				if ja != jb:
					return not ja
				if a["suit"] != b["suit"]:
					return RummyRules.SUITS.find(a["suit"]) < RummyRules.SUITS.find(b["suit"])
				return a["rank"] < b["rank"]
			)
			_players[0]["groups"] = [sorted]
		else:
			_players[p_idx]["groups"] = [dealt[p_idx]]

	AudioManager.play_sfx("card_shuffle")
	_refresh_all_ui()
	_show_toast("Your Turn — Draw a card from Deck or Discard Pile")

# ==============================================================================
# HUMAN ACTIONS
# ==============================================================================
func _human_draw(source: String) -> void:
	if _current_turn != 0 or _phase != Phase.DRAW:
		return

	var card: Dictionary = {}
	if source == "stock":
		_check_reshuffle_stock()
		if _stockpile.is_empty():
			return
		card = _stockpile.pop_back()
	elif source == "discard":
		if _discard_pile.is_empty():
			return
		card = _discard_pile.pop_back()

	if card.is_empty():
		return

	var groups: Array = _players[0]["groups"]
	if groups.is_empty():
		groups.append([])
	groups[groups.size() - 1].append(card)

	_phase = Phase.PLAY
	AudioManager.play_sfx("card_draw")
	_refresh_all_ui()
	_show_toast("Arrange your hand & Discard 1 card (or Declare)")

func _on_sort_pressed() -> void:
	if _phase == Phase.ROUND_OVER or _players[0]["submitted"]:
		return
	var flat := _flatten_groups(_players[0]["groups"])
	_players[0]["groups"] = RummyRules.auto_organize_hand(flat, _wild_rank, _mode)
	_selected_uids.clear()
	AudioManager.play_sfx("meld_success", -4.0)
	_refresh_hand_ui()
	_refresh_eval_pills()

func _on_group_pressed() -> void:
	if _phase == Phase.ROUND_OVER or _players[0]["submitted"]:
		return
	if _selected_uids.is_empty():
		_show_toast("Tap cards to select, then press Group to move them together")
		return

	var new_group: Array = []
	var updated_groups: Array = []
	for g in _players[0]["groups"]:
		var kept: Array = []
		for c in g:
			if _selected_uids.has(c["uid"]):
				new_group.append(c)
			else:
				kept.append(c)
		if not kept.is_empty():
			updated_groups.append(kept)

	if not new_group.is_empty():
		updated_groups.append(new_group)
	_players[0]["groups"] = updated_groups
	_selected_uids.clear()
	AudioManager.play_sfx("card_select")
	_refresh_hand_ui()
	_refresh_eval_pills()

func _on_discard_pressed() -> void:
	if _current_turn != 0 or _phase != Phase.PLAY:
		_show_toast("Draw a card first before discarding")
		return
	if _selected_uids.size() != 1:
		_show_toast("Select exactly 1 card to discard")
		return

	var uid: int = _selected_uids.keys()[0]
	var card := _remove_human_card_by_uid(uid)
	if card.is_empty():
		return

	_selected_uids.clear()
	_discard_pile.append(card)
	AudioManager.play_sfx("card_discard")

	var rem_count := _flatten_groups(_players[0]["groups"]).size()
	if _mode == "classic" and rem_count == 0:
		_enter_arrange_submit_phase(0)
	else:
		_advance_turn()

func _on_primary_pressed() -> void:
	if _phase == Phase.ARRANGE_SUBMIT:
		if not _players[0]["submitted"]:
			_players[0]["submitted"] = true
			AudioManager.play_sfx("submit_confirm")
			_refresh_all_ui()
			_show_toast("Hand submitted! Waiting for other players...")
		return

	if _current_turn != 0 or _phase != Phase.PLAY:
		_show_toast("Draw a card on your turn first")
		return

	if _mode == "indian":
		_human_declare_indian()
	else:
		_human_meld_classic()

func _human_declare_indian() -> void:
	var human: Dictionary = _players[0]
	var flat := _flatten_groups(human["groups"])
	if flat.size() != 14:
		_show_toast("Draw a card first before declaring")
		return

	var discard_card: Dictionary = {}
	if _selected_uids.size() == 1:
		var uid: int = _selected_uids.keys()[0]
		discard_card = _find_human_card_by_uid(uid)
	else:
		for c in flat:
			if RummyRules.can_declare_with_discard(human["groups"], c, _wild_rank):
				discard_card = c
				break

	if discard_card.is_empty():
		_show_toast("Select 1 card to discard as your finish card")
		return

	if not RummyRules.can_declare_with_discard(human["groups"], discard_card, _wild_rank):
		_show_toast("Need 1+ Pure Seq, 2+ Sequences, and all 13 cards melded!")
		return

	_remove_human_card_by_uid(discard_card["uid"])
	_discard_pile.append(discard_card)
	_selected_uids.clear()
	_enter_arrange_submit_phase(0)

func _human_meld_classic() -> void:
	var human: Dictionary = _players[0]
	var cards_to_meld: Array = []

	if _selected_uids.size() >= 3:
		for g in human["groups"]:
			for c in g:
				if _selected_uids.has(c["uid"]):
					cards_to_meld.append(c)
	else:
		for g in human["groups"]:
			if RummyRules.validate_group(g, _wild_rank, "classic")["valid"]:
				cards_to_meld = g.duplicate()
				break

	if cards_to_meld.size() < 3:
		_show_toast("Select 3+ cards forming a valid Set or Sequence to meld")
		return

	var res := RummyRules.validate_group(cards_to_meld, _wild_rank, "classic")
	if not res["valid"]:
		_show_toast("Selected cards do not form a valid Set or Sequence")
		return

	for c in cards_to_meld:
		_remove_human_card_by_uid(c["uid"])
		_selected_uids.erase(c["uid"])

	_table_melds.append({
		"cards": cards_to_meld,
		"owner_id": 0
	})
	AudioManager.play_sfx("meld_success")
	_refresh_all_ui()

	if _flatten_groups(human["groups"]).is_empty():
		_enter_arrange_submit_phase(0)

func _on_table_meld_tapped(table_meld: Dictionary) -> void:
	if _mode != "classic" or _current_turn != 0 or _phase != Phase.PLAY:
		return
	if _selected_uids.size() != 1:
		_show_toast("Select 1 card to lay off onto this table meld")
		return
	var uid: int = _selected_uids.keys()[0]
	var card := _find_human_card_by_uid(uid)
	if card.is_empty():
		return
	var combined: Array = table_meld["cards"].duplicate()
	combined.append(card)
	var res := RummyRules.validate_group(combined, _wild_rank, "classic")
	if not res["valid"]:
		_show_toast("That card cannot be laid off onto this meld")
		return
	if res["type"] == "pure" or res["type"] == "impure":
		combined.sort_custom(func(a, b):
			var ja: bool = a.get("is_printed_joker", false)
			var jb: bool = b.get("is_printed_joker", false)
			if ja != jb:
				return not ja
			return a["rank"] < b["rank"]
		)
	table_meld["cards"] = combined
	_remove_human_card_by_uid(uid)
	_selected_uids.clear()
	AudioManager.play_sfx("meld_success")
	_refresh_all_ui()
	if _flatten_groups(_players[0]["groups"]).is_empty():
		_enter_arrange_submit_phase(0)

# ==============================================================================
# TURN & AI LOGIC
# ==============================================================================
func _advance_turn() -> void:
	if _phase == Phase.ARRANGE_SUBMIT or _phase == Phase.ROUND_OVER:
		return
	_current_turn = (_current_turn + 1) % _player_count
	if _current_turn == 0:
		_phase = Phase.DRAW
		_refresh_all_ui()
		_show_toast("Your Turn — Draw a card!")
	else:
		_phase = Phase.AI_TURN
		_refresh_all_ui()
		_run_ai_turn(_current_turn)

func _run_ai_turn(seat_idx: int) -> void:
	await get_tree().create_timer(0.55).timeout
	if _phase != Phase.AI_TURN or _current_turn != seat_idx:
		return

	var ai: Dictionary = _players[seat_idx]
	var flat_hand := _flatten_groups(ai["groups"])

	# Step 1: Draw
	var draw_from_discard := false
	if not _discard_pile.is_empty():
		var top_d: Dictionary = _discard_pile[_discard_pile.size() - 1]
		var util := RummyRules.evaluate_ai_card_utility(flat_hand, top_d, _wild_rank, _mode)
		if util >= 35.0:
			draw_from_discard = true

	var drawn: Dictionary = {}
	if draw_from_discard:
		drawn = _discard_pile.pop_back()
	else:
		_check_reshuffle_stock()
		if not _stockpile.is_empty():
			drawn = _stockpile.pop_back()

	if drawn.is_empty():
		_advance_turn()
		return

	AudioManager.play_sfx("card_draw", -4.0)
	flat_hand.append(drawn)
	ai["groups"] = RummyRules.auto_organize_hand(flat_hand, _wild_rank, _mode)
	_refresh_table_piles_ui()

	await get_tree().create_timer(0.55).timeout
	if _phase != Phase.AI_TURN or _current_turn != seat_idx:
		return

	# Classic mode: meld valid groups & layoffs
	if _mode == "classic":
		var rem_groups: Array = []
		var melded := false
		for g in ai["groups"]:
			if RummyRules.validate_group(g, _wild_rank, "classic")["valid"]:
				_table_melds.append({"cards": g, "owner_id": ai["id"]})
				melded = true
			else:
				rem_groups.append(g)
		if melded:
			ai["groups"] = rem_groups
			AudioManager.play_sfx("meld_success", -4.0)

		var left_cards := _flatten_groups(ai["groups"])
		var kept: Array = []
		for c in left_cards:
			var laid_off := false
			for tm in _table_melds:
				var combined: Array = tm["cards"].duplicate()
				combined.append(c)
				if RummyRules.validate_group(combined, _wild_rank, "classic")["valid"]:
					tm["cards"] = combined
					laid_off = true
					break
			if not laid_off:
				kept.append(c)
		ai["groups"] = [kept] if not kept.is_empty() else []
		if kept.is_empty():
			_enter_arrange_submit_phase(seat_idx)
			return

	# Indian Rummy: Check if AI can declare
	var all_now := _flatten_groups(ai["groups"])
	if _mode == "indian" and all_now.size() == 14:
		for cand in all_now:
			var rem := all_now.filter(func(c): return c["uid"] != cand["uid"])
			var org := RummyRules.auto_organize_hand(rem, _wild_rank, "indian")
			var ev := RummyRules.evaluate_indian_hand(org, _wild_rank)
			if ev["can_declare"]:
				ai["groups"] = org
				_discard_pile.append(cand)
				_enter_arrange_submit_phase(seat_idx)
				return

	# Discard worst card
	var worst := RummyRules.choose_ai_discard(all_now, _wild_rank, _mode, _difficulty)
	var after_discard := all_now.filter(func(c): return c["uid"] != worst["uid"])
	ai["groups"] = RummyRules.auto_organize_hand(after_discard, _wild_rank, _mode) if not after_discard.is_empty() else []
	_discard_pile.append(worst)
	AudioManager.play_sfx("card_discard", -3.0)

	if _mode == "classic" and after_discard.is_empty():
		_enter_arrange_submit_phase(seat_idx)
	else:
		_advance_turn()

# ==============================================================================
# 30-SECOND ARRANGE & SUBMIT PHASE
# ==============================================================================
func _enter_arrange_submit_phase(winner_idx: int) -> void:
	_phase = Phase.ARRANGE_SUBMIT
	_winner_idx = winner_idx
	_arrange_timer = ARRANGE_DURATION
	_last_tick_sec = int(ARRANGE_DURATION)
	_selected_uids.clear()

	_ai_submit_timers.clear()
	for i in range(_players.size()):
		_players[i]["submitted"] = (i == winner_idx)
		_players[i]["last_penalty"] = 0
		_ai_submit_timers.append(randf_range(2.2, 8.5))

	AudioManager.play_sfx("meld_success")
	_refresh_all_ui()
	_show_toast("🏆 %s finished! 30s to arrange & submit your hand!" % _players[winner_idx]["name"])

func _submit_ai_player(seat_idx: int) -> void:
	var p: Dictionary = _players[seat_idx]
	var flat := _flatten_groups(p["groups"])
	if not flat.is_empty():
		p["groups"] = RummyRules.auto_organize_hand(flat, _wild_rank, _mode)
	p["submitted"] = true
	AudioManager.play_sfx("submit_confirm", -6.0)

func _all_players_submitted() -> bool:
	for p in _players:
		if not p["submitted"]:
			return false
	return true

func _finalize_round() -> void:
	_phase = Phase.ROUND_OVER
	var total_pot := 0

	for i in range(_players.size()):
		var p: Dictionary = _players[i]
		if i == _winner_idx:
			p["last_penalty"] = 0
		elif _mode == "indian":
			if not p["is_human"]:
				var flat := _flatten_groups(p["groups"])
				p["groups"] = RummyRules.auto_organize_hand(flat, _wild_rank, "indian")
			var ev := RummyRules.evaluate_indian_hand(p["groups"], _wild_rank)
			p["last_penalty"] = ev["penalty"]
		else:
			var flat := _flatten_groups(p["groups"])
			var pts := 0
			for c in flat:
				pts += RummyRules.card_base_points(c, _wild_rank, "classic")
			p["last_penalty"] = pts

		p["total_score"] += p["last_penalty"]
		total_pot += int(p["last_penalty"]) * 25

	var human_won := (_winner_idx == 0)
	var human_chip_delta := total_pot if human_won else -int(_players[0]["last_penalty"]) * 25
	GameState.record_round_result(human_won, human_chip_delta)

	AudioManager.play_sfx("win_fanfare" if human_won else "lose_chime")
	if human_won and _confetti:
		_confetti.restart()
		_confetti.emitting = true
	_refresh_all_ui()
	_show_round_summary(human_won, human_chip_delta)

func _show_round_summary(human_won: bool, chip_delta: int) -> void:
	_summary_title.text = "👑  FINAL PLAYER TABLE — ROUND %d" % _round_num
	_summary_db_badge.text = "  Saving to Cloud DB...  "

	for child in _summary_table_vbox.get_children():
		child.queue_free()

	# Header Row
	_summary_table_vbox.add_child(_make_table_row(["RANK", "PLAYER", "STATUS", "HAND SUMMARY", "DEADWOOD", "CHIPS"], true, false))

	# Sort players by rank (winner first, then lowest deadwood penalty)
	var ranked := _players.duplicate()
	ranked.sort_custom(func(a, b):
		if a["id"] == _winner_idx:
			return true
		if b["id"] == _winner_idx:
			return false
		return a["last_penalty"] < b["last_penalty"]
	)

	var log_players: Array = []
	for rank_idx in range(ranked.size()):
		var p: Dictionary = ranked[rank_idx]
		var is_winner: bool = (p["id"] == _winner_idx)
		var rank_str := "#1 🏆" if is_winner else "#%d" % (rank_idx + 1)
		var status_str := "Winner (Declared)" if is_winner else ("Submitted ✓" if p["submitted"] else "Auto-Submitted")
		var summary_str := "Pure ✓ • Seq ✓ • Set ✓" if is_winner else ("%d pts left" % p["last_penalty"])
		if not is_winner and _mode == "indian":
			var ev := RummyRules.evaluate_indian_hand(p["groups"], _wild_rank)
			summary_str = "%s • %d pts" % ["Pure ✓" if ev["pure_count"] > 0 else "No Pure Seq", p["last_penalty"]]
		var dw_str := "%d pts" % p["last_penalty"]
		var delta_val: int = chip_delta if (p["id"] == 0 and human_won) else (-int(p["last_penalty"]) * 25 if not is_winner else chip_delta)
		var chip_str := "+%d 🪙" % delta_val if delta_val >= 0 else "%d 🪙" % delta_val
		_summary_table_vbox.add_child(_make_table_row([rank_str, p["name"], status_str, summary_str, dw_str, chip_str], false, is_winner))
		log_players.append({
			"name": p["name"],
			"rank": rank_idx + 1,
			"status": status_str,
			"deadwood": int(p["last_penalty"]),
			"chip_delta": delta_val
		})

	_summary_log_lbl.text = "Recent Game Log: Round %d • Winner: %s • Syncing to Firestore..." % [_round_num, _players[_winner_idx]["name"]]
	_summary_modal.visible = true

	FirebaseService.save_game_log({
		"table_id": GameState.active_table_id if not GameState.active_table_id.is_empty() else "SOLO",
		"mode": _mode,
		"round": _round_num,
		"winner": _players[_winner_idx]["name"],
		"players": log_players
	})

func _make_table_row(cols: Array[String], is_header: bool, highlight_winner: bool) -> PanelContainer:
	var row_panel := PanelContainer.new()
	var bg_col := Color(0.06, 0.22, 0.15, 0.65) if is_header else (Color(0.92, 0.70, 0.03, 0.16) if highlight_winner else Color(0.03, 0.12, 0.08, 0.55))
	var b_col := UITheme.COL_GOLD if highlight_winner else Color(0.918, 0.702, 0.031, 0.22)
	row_panel.add_theme_stylebox_override("panel", UITheme.make_pill_style(bg_col, b_col, 10, 1))

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	row_panel.add_child(pad)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	pad.add_child(h)

	var weights := [0.6, 1.0, 1.2, 1.6, 0.8, 0.9]
	for i in range(cols.size()):
		var lbl := Label.new()
		lbl.text = cols[i]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.size_flags_stretch_ratio = weights[i]
		lbl.add_theme_font_size_override("font_size", 11 if is_header else 13)
		if is_header:
			lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
		elif highlight_winner:
			lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT if i in [0, 1, 5] else UITheme.COL_TEXT_LIGHT)
		elif i == 5:
			lbl.add_theme_color_override("font_color", Color("#F87171") if cols[i].begins_with("-") else UITheme.COL_EMERALD)
		else:
			lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)
		if i >= 4:
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(lbl)

	return row_panel

# ==============================================================================
# HELPERS
# ==============================================================================
func _check_reshuffle_stock() -> void:
	if not _stockpile.is_empty() or _discard_pile.size() <= 1:
		return
	var top: Dictionary = _discard_pile.pop_back()
	_stockpile = _discard_pile.duplicate()
	_discard_pile = [top]
	_stockpile.shuffle()
	AudioManager.play_sfx("card_shuffle", -4.0)

func _flatten_groups(groups: Array) -> Array:
	var out: Array = []
	for g in groups:
		for c in g:
			out.append(c)
	return out

func _find_human_card_by_uid(uid: int) -> Dictionary:
	for g in _players[0]["groups"]:
		for c in g:
			if c["uid"] == uid:
				return c
	return {}

func _remove_human_card_by_uid(uid: int) -> Dictionary:
	var groups: Array = _players[0]["groups"]
	var removed: Dictionary = {}
	for i in range(groups.size()):
		var g: Array = groups[i]
		for j in range(g.size()):
			if g[j]["uid"] == uid:
				removed = g[j]
				g.remove_at(j)
				break
		if not removed.is_empty():
			break
	_players[0]["groups"] = groups.filter(func(g): return not g.is_empty())
	return removed

# ==============================================================================
# UI REFRESH
# ==============================================================================
func _refresh_all_ui() -> void:
	_round_lbl.text = "Round %d • %s" % [_round_num, "Indian" if _mode == "indian" else "Classic"]
	if _mode == "indian" and not _wild_card.is_empty():
		_wild_badge.visible = true
		_wild_badge.text = "  ★ Wild: %s  " % RummyRules.card_short_label(_wild_card)
	else:
		_wild_badge.visible = false

	if _phase == Phase.ARRANGE_SUBMIT:
		_timer_lbl.text = "⏱ 00:%02d" % maxi(0, ceili(_arrange_timer))
	elif _phase == Phase.DRAW and _current_turn == 0:
		_timer_lbl.text = "Your Turn: Draw"
	elif _phase == Phase.PLAY and _current_turn == 0:
		_timer_lbl.text = "Your Turn: Play"
	elif _phase == Phase.AI_TURN:
		_timer_lbl.text = "%s's Turn..." % _players[_current_turn]["name"]
	else:
		_timer_lbl.text = "Round Over"

	_refresh_opponents_ui()
	_refresh_table_piles_ui()
	_refresh_hand_ui()
	_refresh_eval_pills()
	_refresh_action_buttons()

func _refresh_opponents_ui() -> void:
	for c in [_opponents_left, _opponents_top, _opponents_right]:
		for child in c.get_children():
			child.queue_free()

	var opps: Array = []
	for i in range(1, _players.size()):
		opps.append(i)

	var containers: Array = []
	if opps.size() == 1:
		containers = [_opponents_top]
	elif opps.size() == 2:
		containers = [_opponents_left, _opponents_right]
	else:
		containers = [_opponents_left, _opponents_top, _opponents_right]

	for idx in range(opps.size()):
		var p_idx: int = opps[idx]
		var p: Dictionary = _players[p_idx]
		var card_cnt := _flatten_groups(p["groups"]).size()
		var status_txt := "Waiting"
		var green := false
		if _phase == Phase.ARRANGE_SUBMIT or _phase == Phase.ROUND_OVER:
			if p["submitted"]:
				status_txt = "Submitted ✓"
				green = true
			else:
				status_txt = "Arranging..."
		elif _current_turn == p_idx:
			status_txt = "Thinking..."
		containers[idx].add_child(_build_opponent_badge(p["name"], card_cnt, status_txt, green))

func _refresh_table_piles_ui() -> void:
	_draw_count_lbl.text = " %d " % _stockpile.size()
	if _mode == "indian" and not _wild_card.is_empty():
		_wild_card_view.visible = true
		_wild_card_view.setup(_wild_card, true, true)
	else:
		_wild_card_view.visible = false

	if not _discard_pile.is_empty():
		_discard_card_view.visible = true
		var top_d: Dictionary = _discard_pile[_discard_pile.size() - 1]
		_discard_card_view.setup(top_d, true, RummyRules.is_wild_card(top_d, _wild_rank, _mode))
	else:
		_discard_card_view.visible = false

	_classic_melds_scroll.visible = (_mode == "classic" and not _table_melds.is_empty())
	for child in _classic_melds_hbox.get_children():
		child.queue_free()
	for tm in _table_melds:
		var meld_btn := Button.new()
		meld_btn.flat = true
		meld_btn.custom_minimum_size = Vector2(max(96, tm["cards"].size() * 26 + 20), 62)
		_classic_melds_hbox.add_child(meld_btn)
		meld_btn.pressed.connect(func(): _on_table_meld_tapped(tm))

		var gh := HBoxContainer.new()
		gh.add_theme_constant_override("separation", -22)
		gh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meld_btn.add_child(gh)
		for c in tm["cards"]:
			var cv := CardView.new(Vector2(42, 60))
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gh.add_child(cv)
			cv.setup(c, true, RummyRules.is_wild_card(c, _wild_rank, _mode))

func _refresh_hand_ui() -> void:
	for child in _hand_groups_hbox.get_children():
		child.queue_free()

	for g in _players[0]["groups"]:
		var g_hbox := HBoxContainer.new()
		g_hbox.add_theme_constant_override("separation", -16)
		_hand_groups_hbox.add_child(g_hbox)
		for c in g:
			var cv := CardView.new(Vector2(64, 94))
			g_hbox.add_child(cv)
			var is_w := RummyRules.is_wild_card(c, _wild_rank, _mode)
			cv.setup(c, true, is_w)
			cv.set_selected(_selected_uids.has(c["uid"]))
			cv.card_tapped.connect(func(tapped: CardView):
				if _players[0]["submitted"] or _phase == Phase.ROUND_OVER:
					return
				AudioManager.play_sfx("card_select")
				var uid: int = tapped.card_data["uid"]
				if _selected_uids.has(uid):
					_selected_uids.erase(uid)
					tapped.set_selected(false)
				else:
					_selected_uids[uid] = true
					tapped.set_selected(true)
			)

func _refresh_eval_pills() -> void:
	if _mode == "indian":
		var ev := RummyRules.evaluate_indian_hand(_players[0]["groups"], _wild_rank)
		_update_pill(_pill_pure, "Pure Seq ✓" if ev["pure_count"] >= 1 else "Pure Seq", ev["pure_count"] >= 1, false)
		_update_pill(_pill_seq2, "2nd Seq ✓" if ev["seq_count"] >= 2 else "2nd Seq", ev["seq_count"] >= 2, false)
		_update_pill(_pill_sets, "Sets: %d" % ev["set_count"], ev["set_count"] > 0, false)
		_update_pill(_pill_deadwood, "Deadwood: %d pts" % ev["penalty"], ev["penalty"] == 0, ev["penalty"] > 0)
	else:
		var flat := _flatten_groups(_players[0]["groups"])
		var pts := 0
		for c in flat:
			pts += RummyRules.card_base_points(c, _wild_rank, "classic")
		_update_pill(_pill_pure, "Cards: %d" % flat.size(), flat.is_empty(), false)
		_update_pill(_pill_seq2, "Table Melds: %d" % _table_melds.size(), not _table_melds.is_empty(), false)
		_update_pill(_pill_sets, "Classic Mode", false, false)
		_update_pill(_pill_deadwood, "Deadwood: %d pts" % pts, pts == 0, pts > 0)

func _refresh_action_buttons() -> void:
	var locked: bool = (_phase == Phase.ROUND_OVER or bool(_players[0]["submitted"]))
	_btn_sort.disabled = locked
	_btn_group.disabled = locked
	_btn_discard.disabled = (_current_turn != 0 or _phase != Phase.PLAY)

	if _phase == Phase.ARRANGE_SUBMIT:
		_btn_primary.disabled = _players[0]["submitted"]
		_btn_primary.text = "SUBMITTED ✓" if _players[0]["submitted"] else "SUBMIT HAND (%ds)" % maxi(0, ceili(_arrange_timer))
	elif _mode == "indian":
		_btn_primary.disabled = (_current_turn != 0 or _phase != Phase.PLAY)
		_btn_primary.text = "DECLARE / SHOW"
	else:
		_btn_primary.disabled = (_current_turn != 0 or _phase != Phase.PLAY)
		_btn_primary.text = "MELD TO TABLE"

func _show_toast(msg: String) -> void:
	_toast_lbl.text = "  %s  " % msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.6)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func(): _toast_panel.visible = false)

# ==============================================================================
# UI BUILDERS
# ==============================================================================
func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = UITheme.COL_BG_DARK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	if ResourceLoader.exists("res://assets/textures/felt_bg.png"):
		var felt := TextureRect.new()
		felt.texture = load("res://assets/textures/felt_bg.png")
		felt.set_anchors_preset(Control.PRESET_FULL_RECT)
		felt.stretch_mode = TextureRect.STRETCH_TILE
		felt.modulate = Color(1, 1, 1, 0.35)
		add_child(felt)

	var outer_frame := Panel.new()
	outer_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_frame.offset_left = 10
	outer_frame.offset_top = 10
	outer_frame.offset_right = -10
	outer_frame.offset_bottom = -10
	outer_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0, 0, 0, 0)
	frame_sb.border_color = Color(0.918, 0.702, 0.031, 0.28)
	frame_sb.set_border_width_all(1)
	frame_sb.set_corner_radius_all(16)
	outer_frame.add_theme_stylebox_override("panel", frame_sb)
	add_child(outer_frame)

	var root_margin := MarginContainer.new()
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 18)
	root_margin.add_theme_constant_override("margin_right", 18)
	root_margin.add_theme_constant_override("margin_top", 14)
	root_margin.add_theme_constant_override("margin_bottom", 14)
	add_child(root_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	root_margin.add_child(root_vbox)

	# 1. TOP HUD BAR
	var hud_panel := PanelContainer.new()
	hud_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_GLASS, UITheme.COL_GOLD_BORDER, 16, 1))
	root_vbox.add_child(hud_panel)

	var hud_pad := MarginContainer.new()
	hud_pad.add_theme_constant_override("margin_left", 16)
	hud_pad.add_theme_constant_override("margin_right", 14)
	hud_pad.add_theme_constant_override("margin_top", 6)
	hud_pad.add_theme_constant_override("margin_bottom", 6)
	hud_panel.add_child(hud_pad)

	var hud_hbox := HBoxContainer.new()
	hud_hbox.add_theme_constant_override("separation", 12)
	hud_pad.add_child(hud_hbox)

	_round_lbl = Label.new()
	_round_lbl.add_theme_font_size_override("font_size", 15)
	_round_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)
	hud_hbox.add_child(_round_lbl)

	_wild_badge = Label.new()
	_wild_badge.add_theme_font_size_override("font_size", 13)
	_wild_badge.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	_wild_badge.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.92, 0.70, 0.03, 0.16), UITheme.COL_GOLD_BORDER, 12))
	hud_hbox.add_child(_wild_badge)

	var hud_sp1 := Control.new()
	hud_sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_hbox.add_child(hud_sp1)

	_timer_panel = PanelContainer.new()
	_timer_panel.add_theme_stylebox_override("panel", UITheme.make_pill_style(Color(0.06, 0.22, 0.15, 0.95), UITheme.COL_GOLD, 18, 1))
	hud_hbox.add_child(_timer_panel)

	var timer_pad := MarginContainer.new()
	timer_pad.add_theme_constant_override("margin_left", 16)
	timer_pad.add_theme_constant_override("margin_right", 16)
	timer_pad.add_theme_constant_override("margin_top", 4)
	timer_pad.add_theme_constant_override("margin_bottom", 4)
	_timer_panel.add_child(timer_pad)

	_timer_lbl = Label.new()
	_timer_lbl.add_theme_font_size_override("font_size", 15)
	_timer_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	timer_pad.add_child(_timer_lbl)

	var hud_sp2 := Control.new()
	hud_sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_hbox.add_child(hud_sp2)

	var menu_btn := Button.new()
	menu_btn.text = "☰"
	menu_btn.custom_minimum_size = Vector2(40, 36)
	menu_btn.add_theme_font_size_override("font_size", 16)
	UITheme.apply_glass_button(menu_btn, false, 10)
	menu_btn.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		_pause_modal.visible = true
	)
	hud_hbox.add_child(menu_btn)

	# 2. MIDDLE LANDSCAPE TABLE
	var mid_hbox := HBoxContainer.new()
	mid_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_hbox.add_theme_constant_override("separation", 18)
	root_vbox.add_child(mid_hbox)

	_opponents_left = VBoxContainer.new()
	_opponents_left.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_hbox.add_child(_opponents_left)

	var center_col := VBoxContainer.new()
	center_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_col.alignment = BoxContainer.ALIGNMENT_CENTER
	center_col.add_theme_constant_override("separation", 10)
	mid_hbox.add_child(center_col)

	_opponents_top = HBoxContainer.new()
	_opponents_top.alignment = BoxContainer.ALIGNMENT_CENTER
	center_col.add_child(_opponents_top)

	var table_panel := PanelContainer.new()
	table_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.03, 0.14, 0.09, 0.45), Color(0.918, 0.702, 0.031, 0.32), 24, 1))
	center_col.add_child(table_panel)

	var table_vbox := VBoxContainer.new()
	table_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	table_vbox.add_theme_constant_override("separation", 10)
	table_panel.add_child(table_vbox)

	var piles_hbox := HBoxContainer.new()
	piles_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	piles_hbox.add_theme_constant_override("separation", 56)
	table_vbox.add_child(piles_hbox)

	# Stockpile + Wild Card
	var stock_vbox := VBoxContainer.new()
	stock_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	stock_vbox.add_theme_constant_override("separation", 6)
	piles_hbox.add_child(stock_vbox)

	var stock_stage := Control.new()
	stock_stage.custom_minimum_size = Vector2(114, 118)
	stock_vbox.add_child(stock_stage)

	_wild_card_view = CardView.new(Vector2(70, 100))
	_wild_card_view.position = Vector2(38, 12)
	_wild_card_view.rotation_degrees = 14.0
	_wild_card_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stock_stage.add_child(_wild_card_view)

	var deck_card := CardView.new(Vector2(76, 108))
	deck_card.position = Vector2(4, 4)
	deck_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck_card.setup({}, false, false)
	stock_stage.add_child(deck_card)

	var count_pill := PanelContainer.new()
	count_pill.position = Vector2(48, 86)
	count_pill.add_theme_stylebox_override("panel", UITheme.make_pill_style(UITheme.COL_BG_DARK, UITheme.COL_GOLD, 12, 1))
	count_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stock_stage.add_child(count_pill)

	_draw_count_lbl = Label.new()
	_draw_count_lbl.add_theme_font_size_override("font_size", 12)
	_draw_count_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	count_pill.add_child(_draw_count_lbl)

	_draw_deck_btn = Button.new()
	_draw_deck_btn.flat = true
	_draw_deck_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	stock_stage.add_child(_draw_deck_btn)

	var stock_lbl := Label.new()
	stock_lbl.text = "DRAW DECK"
	stock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stock_lbl.add_theme_font_size_override("font_size", 11)
	stock_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)
	stock_vbox.add_child(stock_lbl)

	# Discard Pile
	var discard_vbox := VBoxContainer.new()
	discard_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	discard_vbox.add_theme_constant_override("separation", 6)
	piles_hbox.add_child(discard_vbox)

	var discard_stage := Control.new()
	discard_stage.custom_minimum_size = Vector2(80, 118)
	discard_vbox.add_child(discard_stage)

	_discard_card_view = CardView.new(Vector2(76, 108))
	_discard_card_view.position = Vector2(2, 4)
	_discard_card_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	discard_stage.add_child(_discard_card_view)

	_discard_tap_btn = Button.new()
	_discard_tap_btn.flat = true
	_discard_tap_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	discard_stage.add_child(_discard_tap_btn)

	var discard_lbl := Label.new()
	discard_lbl.text = "DISCARD PILE"
	discard_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	discard_lbl.add_theme_font_size_override("font_size", 11)
	discard_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)
	discard_vbox.add_child(discard_lbl)

	_classic_melds_scroll = ScrollContainer.new()
	_classic_melds_scroll.custom_minimum_size = Vector2(0, 66)
	_classic_melds_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	table_vbox.add_child(_classic_melds_scroll)

	_classic_melds_hbox = HBoxContainer.new()
	_classic_melds_hbox.add_theme_constant_override("separation", 14)
	_classic_melds_scroll.add_child(_classic_melds_hbox)

	_opponents_right = VBoxContainer.new()
	_opponents_right.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_hbox.add_child(_opponents_right)

	# 3. STATUS PILLS
	var pills_hbox := HBoxContainer.new()
	pills_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pills_hbox.add_theme_constant_override("separation", 10)
	root_vbox.add_child(pills_hbox)

	_pill_pure = Label.new()
	_pill_seq2 = Label.new()
	_pill_sets = Label.new()
	_pill_deadwood = Label.new()
	for p in [_pill_pure, _pill_seq2, _pill_sets, _pill_deadwood]:
		p.add_theme_font_size_override("font_size", 12)
		pills_hbox.add_child(p)

	# 4. BOTTOM HAND & ACTIONS
	var bottom_hbox := HBoxContainer.new()
	bottom_hbox.add_theme_constant_override("separation", 14)
	root_vbox.add_child(bottom_hbox)

	var hand_panel := PanelContainer.new()
	hand_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_panel.custom_minimum_size = Vector2(0, 140)
	hand_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.02, 0.09, 0.06, 0.72), Color(0.918, 0.702, 0.031, 0.25), 16, 1))
	bottom_hbox.add_child(hand_panel)

	_hand_scroll = ScrollContainer.new()
	_hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hand_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	hand_panel.add_child(_hand_scroll)

	var hand_pad := MarginContainer.new()
	hand_pad.add_theme_constant_override("margin_left", 14)
	hand_pad.add_theme_constant_override("margin_right", 14)
	hand_pad.add_theme_constant_override("margin_top", 20)
	hand_pad.add_theme_constant_override("margin_bottom", 8)
	_hand_scroll.add_child(hand_pad)

	_hand_groups_hbox = HBoxContainer.new()
	_hand_groups_hbox.add_theme_constant_override("separation", 20)
	hand_pad.add_child(_hand_groups_hbox)

	var actions_vbox := VBoxContainer.new()
	actions_vbox.custom_minimum_size = Vector2(260, 0)
	actions_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	actions_vbox.add_theme_constant_override("separation", 10)
	bottom_hbox.add_child(actions_vbox)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	actions_vbox.add_child(action_row)

	_btn_sort = Button.new()
	_btn_sort.text = "⇅ Sort"
	_btn_sort.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_sort.custom_minimum_size = Vector2(0, 48)
	_btn_sort.add_theme_font_size_override("font_size", 13)
	UITheme.apply_glass_button(_btn_sort, false, 14)
	action_row.add_child(_btn_sort)

	_btn_group = Button.new()
	_btn_group.text = "⊞ Group"
	_btn_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_group.custom_minimum_size = Vector2(0, 48)
	_btn_group.add_theme_font_size_override("font_size", 13)
	UITheme.apply_glass_button(_btn_group, false, 14)
	action_row.add_child(_btn_group)

	_btn_discard = Button.new()
	_btn_discard.text = "🗑 Discard"
	_btn_discard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_discard.custom_minimum_size = Vector2(0, 48)
	_btn_discard.add_theme_font_size_override("font_size", 13)
	UITheme.apply_glass_button(_btn_discard, false, 14)
	action_row.add_child(_btn_discard)

	_btn_primary = Button.new()
	_btn_primary.custom_minimum_size = Vector2(0, 56)
	_btn_primary.add_theme_font_size_override("font_size", 15)
	UITheme.apply_gold_button(_btn_primary, 16)
	actions_vbox.add_child(_btn_primary)

	_build_toast_and_modals()

func _update_pill(lbl: Label, text_val: String, valid: bool, is_amber: bool) -> void:
	lbl.text = "  %s  " % text_val
	if valid:
		lbl.add_theme_color_override("font_color", Color("#D1FAE5"))
		lbl.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.06, 0.45, 0.3, 0.85), Color("#34D399"), 12))
	elif is_amber:
		lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
		lbl.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.45, 0.30, 0.03, 0.55), UITheme.COL_GOLD, 12))
	else:
		lbl.add_theme_color_override("font_color", Color("#CBD5E1"))
		lbl.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.08, 0.2, 0.15, 0.8), Color(1, 1, 1, 0.2), 12))

func _build_opponent_badge(p_name: String, card_count: int, status_text: String, green: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(150, 88)
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_GLASS, UITheme.COL_GOLD_BORDER, 16, 1))

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	card.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 5)
	pad.add_child(vbox)

	var top_h := HBoxContainer.new()
	top_h.alignment = BoxContainer.ALIGNMENT_CENTER
	top_h.add_theme_constant_override("separation", 8)
	vbox.add_child(top_h)

	var avatar := Label.new()
	avatar.text = "🎭"
	avatar.add_theme_font_size_override("font_size", 20)
	top_h.add_child(avatar)

	var name_l := Label.new()
	name_l.text = p_name
	name_l.add_theme_font_size_override("font_size", 13)
	name_l.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)
	top_h.add_child(name_l)

	var cnt := Label.new()
	cnt.text = " %d " % card_count
	cnt.add_theme_font_size_override("font_size", 11)
	cnt.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	cnt.add_theme_stylebox_override("normal", UITheme.make_pill_style(UITheme.COL_BG_DARK, UITheme.COL_GOLD_BORDER, 10))
	top_h.add_child(cnt)

	var status_l := Label.new()
	status_l.text = " %s " % status_text
	status_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_l.add_theme_font_size_override("font_size", 11)
	if green:
		status_l.add_theme_color_override("font_color", Color("#D1FAE5"))
		status_l.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.06, 0.45, 0.3, 0.85), Color("#34D399"), 10))
	else:
		status_l.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
		status_l.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.45, 0.3, 0.03, 0.55), UITheme.COL_GOLD, 10))
	vbox.add_child(status_l)

	return card

func _build_toast_and_modals() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -260
	_toast_panel.offset_top = 68
	_toast_panel.offset_right = 260
	_toast_panel.offset_bottom = 102
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", UITheme.make_pill_style(UITheme.COL_PANEL_MODAL, UITheme.COL_GOLD, 18, 1))
	_toast_panel.visible = false
	add_child(_toast_panel)

	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 13)
	_toast_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	_toast_panel.add_child(_toast_lbl)

	# Pause Modal
	_pause_modal = ColorRect.new()
	_pause_modal.color = Color(0, 0, 0, 0.72)
	_pause_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_modal.visible = false
	add_child(_pause_modal)

	var p_panel := PanelContainer.new()
	p_panel.set_anchors_preset(Control.PRESET_CENTER)
	p_panel.offset_left = -220
	p_panel.offset_top = -150
	p_panel.offset_right = 220
	p_panel.offset_bottom = 150
	p_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_MODAL, UITheme.COL_GOLD, 22, 1))
	_pause_modal.add_child(p_panel)

	var p_pad := MarginContainer.new()
	p_pad.add_theme_constant_override("margin_left", 24)
	p_pad.add_theme_constant_override("margin_right", 24)
	p_pad.add_theme_constant_override("margin_top", 22)
	p_pad.add_theme_constant_override("margin_bottom", 22)
	p_panel.add_child(p_pad)

	var p_vbox := VBoxContainer.new()
	p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	p_vbox.add_theme_constant_override("separation", 12)
	p_pad.add_child(p_vbox)

	var p_title := Label.new()
	p_title.text = "GAME PAUSED"
	p_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_title.add_theme_font_size_override("font_size", 24)
	p_title.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	p_vbox.add_child(p_title)

	var resume_b := Button.new()
	resume_b.text = "RESUME GAME"
	resume_b.custom_minimum_size = Vector2(0, 46)
	UITheme.apply_gold_button(resume_b, 14)
	resume_b.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		_pause_modal.visible = false
	)
	p_vbox.add_child(resume_b)

	var restart_b := Button.new()
	restart_b.text = "Restart Round"
	restart_b.custom_minimum_size = Vector2(0, 42)
	UITheme.apply_emerald_button(restart_b, 14)
	restart_b.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		_start_round()
	)
	p_vbox.add_child(restart_b)

	var menu_b := Button.new()
	menu_b.text = "Exit to Main Menu"
	menu_b.custom_minimum_size = Vector2(0, 42)
	UITheme.apply_glass_button(menu_b, false, 14)
	menu_b.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	p_vbox.add_child(menu_b)

	# Final Player Table Modal
	_summary_modal = ColorRect.new()
	_summary_modal.color = Color(0, 0, 0, 0.80)
	_summary_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_summary_modal.visible = false
	add_child(_summary_modal)

	var s_panel := PanelContainer.new()
	s_panel.set_anchors_preset(Control.PRESET_CENTER)
	s_panel.offset_left = -460
	s_panel.offset_top = -255
	s_panel.offset_right = 460
	s_panel.offset_bottom = 255
	s_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_MODAL, UITheme.COL_GOLD, 22, 1))
	_summary_modal.add_child(s_panel)

	var s_pad := MarginContainer.new()
	s_pad.add_theme_constant_override("margin_left", 28)
	s_pad.add_theme_constant_override("margin_right", 28)
	s_pad.add_theme_constant_override("margin_top", 22)
	s_pad.add_theme_constant_override("margin_bottom", 22)
	s_panel.add_child(s_pad)

	var s_vbox := VBoxContainer.new()
	s_vbox.add_theme_constant_override("separation", 14)
	s_pad.add_child(s_vbox)

	var s_head := HBoxContainer.new()
	s_vbox.add_child(s_head)

	_summary_title = Label.new()
	_summary_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_title.add_theme_font_size_override("font_size", 24)
	_summary_title.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	s_head.add_child(_summary_title)

	_summary_db_badge = Label.new()
	_summary_db_badge.add_theme_font_size_override("font_size", 12)
	_summary_db_badge.add_theme_color_override("font_color", Color("#D1FAE5"))
	_summary_db_badge.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.06, 0.45, 0.3, 0.85), Color("#34D399"), 12))
	s_head.add_child(_summary_db_badge)

	_summary_table_vbox = VBoxContainer.new()
	_summary_table_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_summary_table_vbox.add_theme_constant_override("separation", 8)
	s_vbox.add_child(_summary_table_vbox)

	var s_bottom := HBoxContainer.new()
	s_bottom.add_theme_constant_override("separation", 14)
	s_vbox.add_child(s_bottom)

	var log_panel := PanelContainer.new()
	log_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_panel.add_theme_stylebox_override("panel", UITheme.make_pill_style(Color(0.04, 0.14, 0.10, 0.9), UITheme.COL_GOLD_BORDER, 12))
	s_bottom.add_child(log_panel)

	var log_pad := MarginContainer.new()
	log_pad.add_theme_constant_override("margin_left", 14)
	log_pad.add_theme_constant_override("margin_right", 14)
	log_pad.add_theme_constant_override("margin_top", 8)
	log_pad.add_theme_constant_override("margin_bottom", 8)
	log_panel.add_child(log_pad)

	_summary_log_lbl = Label.new()
	_summary_log_lbl.add_theme_font_size_override("font_size", 12)
	_summary_log_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	_summary_log_lbl.clip_text = true
	log_pad.add_child(_summary_log_lbl)

	var exit_b := Button.new()
	exit_b.text = "MAIN MENU"
	exit_b.custom_minimum_size = Vector2(140, 48)
	UITheme.apply_glass_button(exit_b, false, 14)
	exit_b.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	s_bottom.add_child(exit_b)

	var next_b := Button.new()
	next_b.text = "PLAY AGAIN"
	next_b.custom_minimum_size = Vector2(180, 48)
	UITheme.apply_gold_button(next_b, 16)
	next_b.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		_round_num += 1
		_start_round()
	)
	s_bottom.add_child(next_b)

	_confetti = CPUParticles2D.new()
	_confetti.position = Vector2(640, 120)
	_confetti.emitting = false
	_confetti.one_shot = true
	_confetti.amount = 64
	_confetti.lifetime = 2.4
	_confetti.explosiveness = 0.85
	_confetti.direction = Vector2(0, 1)
	_confetti.spread = 110.0
	_confetti.initial_velocity_min = 180.0
	_confetti.initial_velocity_max = 360.0
	_confetti.gravity = Vector2(0, 260)
	_confetti.scale_amount_min = 5.0
	_confetti.scale_amount_max = 9.0
	_confetti.color = UITheme.COL_GOLD_BRIGHT
	_summary_modal.add_child(_confetti)
