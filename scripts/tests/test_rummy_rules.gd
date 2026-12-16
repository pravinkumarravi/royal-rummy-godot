extends SceneTree

func _c(uid: int, suit: String, rank: int, jkr: bool = false) -> Dictionary:
	return {"uid": uid, "suit": suit, "rank": rank, "is_printed_joker": jkr}

var _passed := 0
var _failed := 0

func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + msg)

func _init() -> void:
	# 1. Pure Sequence (Ace-low & Ace-high)
	_assert_true(RummyRules.is_pure_sequence([_c(1, "spades", 1), _c(2, "spades", 2), _c(3, "spades", 3)]), "A-2-3 pure sequence")
	_assert_true(RummyRules.is_pure_sequence([_c(4, "hearts", 12), _c(5, "hearts", 13), _c(6, "hearts", 1)]), "Q-K-A pure sequence")
	_assert_true(not RummyRules.is_pure_sequence([_c(7, "hearts", 12), _c(8, "hearts", 13), _c(9, "joker", 0, true)]), "Printed joker cannot be in pure sequence")

	# 2. Impure Sequence (with Printed Joker & Wild Rank)
	_assert_true(RummyRules.is_impure_sequence([_c(10, "clubs", 5), _c(11, "clubs", 7), _c(12, "joker", 0, true)], 9, "indian"), "5-JKR-7 impure sequence")
	_assert_true(RummyRules.is_impure_sequence([_c(13, "diamonds", 10), _c(14, "diamonds", 11), _c(15, "spades", 9)], 9, "indian"), "10-J-Wild9 impure sequence")

	# 3. Valid Set (distinct suits, 3-4 cards)
	_assert_true(RummyRules.is_valid_set([_c(20, "spades", 8), _c(21, "hearts", 8), _c(22, "diamonds", 8)], 0, "indian"), "8S-8H-8D valid set")
	_assert_true(not RummyRules.is_valid_set([_c(23, "spades", 8), _c(24, "spades", 8), _c(25, "diamonds", 8)], 0, "indian"), "Duplicate suit in set is invalid")

	# 4. Full Indian 13-card hand evaluation & declaration
	var valid_groups := [
		[_c(30, "spades", 1), _c(31, "spades", 2), _c(32, "spades", 3), _c(33, "spades", 4)], # Pure 4
		[_c(34, "hearts", 10), _c(35, "hearts", 11), _c(36, "joker", 0, true)], # Impure 3
		[_c(37, "clubs", 9), _c(38, "diamonds", 9), _c(39, "hearts", 9)], # Set 3
		[_c(40, "spades", 7), _c(41, "hearts", 7), _c(42, "clubs", 7)], # Set 3
	]
	var ev := RummyRules.evaluate_indian_hand(valid_groups, 5)
	_assert_true(ev["can_declare"] == true and ev["penalty"] == 0, "Valid 13-card Indian hand can declare with 0 penalty")

	# 5. Penalty cap at 80 when no pure sequence
	var bad_groups := [
		[_c(50, "spades", 13), _c(51, "hearts", 13), _c(52, "diamonds", 13)], # 30
		[_c(53, "spades", 12), _c(54, "hearts", 12), _c(55, "diamonds", 12)], # 30
		[_c(56, "clubs", 11), _c(57, "hearts", 11), _c(58, "spades", 11)], # 30
		[_c(59, "clubs", 10), _c(60, "diamonds", 10), _c(61, "hearts", 10), _c(62, "spades", 1)], # 40
	]
	var ev_bad := RummyRules.evaluate_indian_hand(bad_groups, 2)
	_assert_true(ev_bad["can_declare"] == false and ev_bad["penalty"] == 80, "Penalty capped at 80 without pure sequence")

	# 6. Auto-organize hand preserves all 13 cards
	var flat := []
	for g in valid_groups:
		for c in g:
			flat.append(c)
	var org := RummyRules.auto_organize_hand(flat, 5, "indian")
	var org_cnt := 0
	for g in org:
		org_cnt += g.size()
	_assert_true(org_cnt == 13, "Auto-organize preserves all 13 cards")

	# 7. Deck building counts
	var d_indian := RummyRules.build_deck("indian", 4)
	_assert_true(d_indian.size() == 3 * 52 + 3, "Indian 4p uses 3 decks + 3 jokers (159 cards)")
	var d_classic := RummyRules.build_deck("classic", 4)
	_assert_true(d_classic.size() == 52 + 2, "Classic 4p uses 1 deck + 2 jokers (54 cards)")

	print("RummyRules Tests: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
