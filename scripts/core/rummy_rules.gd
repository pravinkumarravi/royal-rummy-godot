class_name RummyRules
extends RefCounted

const SUITS := ["spades", "hearts", "diamonds", "clubs"]
const SUIT_SYMBOLS := {
	"spades": "♠",
	"hearts": "♥",
	"diamonds": "♦",
	"clubs": "♣",
	"joker": "★"
}
const RANK_LABELS := {
	0: "JKR", 1: "A", 2: "2", 3: "3", 4: "4", 5: "5",
	6: "6", 7: "7", 8: "8", 9: "9", 10: "10", 11: "J", 12: "Q", 13: "K"
}

static func card_short_label(card: Dictionary) -> String:
	if card.get("is_printed_joker", false):
		return "JKR"
	var r: int = card.get("rank", 1)
	var s: String = card.get("suit", "spades")
	return "%s%s" % [RANK_LABELS.get(r, str(r)), SUIT_SYMBOLS.get(s, "")]

static func card_base_points(card: Dictionary, wild_rank: int, mode: String) -> int:
	if card.get("is_printed_joker", false):
		return 0
	var r: int = card.get("rank", 1)
	if mode == "indian" and wild_rank > 0 and r == wild_rank:
		return 0
	if r == 1 or r >= 10:
		return 10
	return r

static func is_wild_card(card: Dictionary, wild_rank: int, mode: String) -> bool:
	if card.get("is_printed_joker", false):
		return true
	if mode == "indian" and wild_rank > 0 and card.get("rank", 0) == wild_rank:
		return true
	return false

static func build_deck(mode: String, player_count: int) -> Array[Dictionary]:
	var deck_count := 2
	var printed_jokers := 2
	if mode == "indian":
		deck_count = 2 if player_count <= 3 else 3
		printed_jokers = deck_count
	else:
		deck_count = 1 if player_count <= 4 else 2
		printed_jokers = 2

	var cards: Array[Dictionary] = []
	var uid := 1
	for d in range(deck_count):
		for suit in SUITS:
			for rank in range(1, 14):
				cards.append({
					"uid": uid,
					"suit": suit,
					"rank": rank,
					"is_printed_joker": false
				})
				uid += 1

	for j in range(printed_jokers):
		cards.append({
			"uid": uid,
			"suit": "joker",
			"rank": 0,
			"is_printed_joker": true
		})
		uid += 1

	cards.shuffle()
	return cards

static func is_pure_sequence(cards: Array) -> bool:
	if cards.size() < 3 or cards.size() > 13:
		return false
	for c in cards:
		if c.get("is_printed_joker", false):
			return false

	var suit: String = cards[0].get("suit", "")
	var ranks: Array[int] = []
	var seen := {}
	for c in cards:
		if c.get("suit", "") != suit:
			return false
		var r: int = c.get("rank", 0)
		if seen.has(r):
			return false
		seen[r] = true
		ranks.append(r)

	# Ace-low (A=1..13)
	var low := ranks.duplicate()
	low.sort()
	var ok_low := true
	for i in range(1, low.size()):
		if low[i] != low[i - 1] + 1:
			ok_low = false
			break
	if ok_low:
		return true

	# Ace-high (2..13, A=14)
	if seen.has(1):
		var high: Array[int] = []
		for r in ranks:
			high.append(14 if r == 1 else r)
		high.sort()
		var ok_high := true
		for i in range(1, high.size()):
			if high[i] != high[i - 1] + 1:
				ok_high = false
				break
		if ok_high:
			return true

	return false

static func is_impure_sequence(cards: Array, wild_rank: int, mode: String) -> bool:
	if cards.size() < 3 or cards.size() > 13:
		return false
	var naturals: Array = []
	var joker_count := 0
	for c in cards:
		if is_wild_card(c, wild_rank, mode):
			joker_count += 1
		else:
			naturals.append(c)

	if naturals.is_empty():
		return joker_count >= 3

	var suit: String = naturals[0].get("suit", "")
	var ranks: Array[int] = []
	var seen := {}
	for c in naturals:
		if c.get("suit", "") != suit:
			return false
		var r: int = c.get("rank", 0)
		if seen.has(r):
			return false
		seen[r] = true
		ranks.append(r)

	var can_fill := func(sorted_ranks: Array[int]) -> bool:
		var min_r: int = sorted_ranks[0]
		var max_r: int = sorted_ranks[sorted_ranks.size() - 1]
		var span := max_r - min_r + 1
		var gaps := span - sorted_ranks.size()
		return gaps <= joker_count

	var low := ranks.duplicate()
	low.sort()
	if can_fill.call(low):
		return true

	if seen.has(1):
		var high: Array[int] = []
		for r in ranks:
			high.append(14 if r == 1 else r)
		high.sort()
		if can_fill.call(high):
			return true

	return false

static func is_valid_set(cards: Array, wild_rank: int, mode: String) -> bool:
	if cards.size() < 3 or cards.size() > 4:
		return false
	var naturals: Array = []
	var joker_count := 0
	for c in cards:
		if is_wild_card(c, wild_rank, mode):
			joker_count += 1
		else:
			naturals.append(c)

	if naturals.is_empty():
		return joker_count >= 3 and joker_count <= 4

	var rank: int = naturals[0].get("rank", 0)
	var suits_seen := {}
	for c in naturals:
		if c.get("rank", 0) != rank:
			return false
		var s: String = c.get("suit", "")
		if suits_seen.has(s):
			return false
		suits_seen[s] = true

	return (naturals.size() + joker_count) <= 4

static func validate_group(cards: Array, wild_rank: int, mode: String) -> Dictionary:
	var pts := 0
	for c in cards:
		pts += card_base_points(c, wild_rank, mode)
	if cards.size() < 3:
		return {"type": "invalid", "valid": false, "label": "Invalid (%d pts)" % pts, "points": pts}
	if is_pure_sequence(cards):
		return {"type": "pure", "valid": true, "label": "Pure Seq ✓", "points": 0}
	if is_impure_sequence(cards, wild_rank, mode):
		return {"type": "impure", "valid": true, "label": "Impure Seq ✓", "points": 0}
	if is_valid_set(cards, wild_rank, mode):
		return {"type": "set", "valid": true, "label": "Set ✓", "points": 0}
	return {"type": "invalid", "valid": false, "label": "Invalid (%d pts)" % pts, "points": pts}

static func evaluate_indian_hand(groups: Array, wild_rank: int) -> Dictionary:
	var pure_count := 0
	var seq_count := 0
	var set_count := 0
	var all_valid := true
	var total_cards := 0
	var invalid_pts := 0
	var all_cards_pts := 0
	var group_results: Array[Dictionary] = []

	for g in groups:
		total_cards += g.size()
		var res := validate_group(g, wild_rank, "indian")
		var raw_pts := 0
		for c in g:
			raw_pts += card_base_points(c, wild_rank, "indian")
		all_cards_pts += raw_pts
		if res["type"] == "pure":
			pure_count += 1
			seq_count += 1
		elif res["type"] == "impure":
			seq_count += 1
		elif res["type"] == "set":
			set_count += 1
		elif not res["valid"]:
			all_valid = false
			invalid_pts += raw_pts
		group_results.append(res)

	var penalty := 0
	if pure_count == 0:
		penalty = all_cards_pts
	elif seq_count < 2:
		for idx in range(groups.size()):
			if group_results[idx]["type"] == "pure":
				continue
			for c in groups[idx]:
				penalty += card_base_points(c, wild_rank, "indian")
	else:
		penalty = invalid_pts

	penalty = mini(80, penalty)
	var can_declare := (total_cards == 13 and pure_count >= 1 and seq_count >= 2 and all_valid)
	return {
		"pure_count": pure_count,
		"seq_count": seq_count,
		"set_count": set_count,
		"all_valid": all_valid and total_cards > 0,
		"total_cards": total_cards,
		"penalty": penalty,
		"can_declare": can_declare,
		"group_results": group_results
	}

static func can_declare_with_discard(groups: Array, card_to_discard: Dictionary, wild_rank: int) -> bool:
	var disc_uid: int = card_to_discard.get("uid", -1)
	var cloned: Array = []
	for g in groups:
		var ng: Array = []
		for c in g:
			if c.get("uid", -2) != disc_uid:
				ng.append(c)
		if not ng.is_empty():
			cloned.append(ng)
	var ev := evaluate_indian_hand(cloned, wild_rank)
	return ev["can_declare"]

static func auto_organize_hand(all_cards: Array, wild_rank: int, mode: String) -> Array:
	var pool := all_cards.duplicate()
	var groups: Array = []
	var jokers: Array = []
	var naturals: Array = []

	for c in pool:
		if is_wild_card(c, wild_rank, mode):
			jokers.append(c)
		else:
			naturals.append(c)

	var by_suit := {"spades": [], "hearts": [], "diamonds": [], "clubs": []}
	for c in naturals:
		by_suit[c["suit"]].append(c)

	var used_uids := {}

	# 1. Pure Sequences from naturals
	for suit in SUITS:
		var list: Array = by_suit[suit].duplicate()
		list.sort_custom(func(a, b): return a["rank"] < b["rank"])
		var remaining := list.duplicate()
		var found := true
		while found:
			found = false
			var unique_by_rank: Array = []
			var seen_r := {}
			for c in remaining:
				if not seen_r.has(c["rank"]):
					seen_r[c["rank"]] = true
					unique_by_rank.append(c)

			var run: Array = []
			for c in unique_by_rank:
				if run.is_empty() or c["rank"] == run[run.size() - 1]["rank"] + 1:
					run.append(c)
				else:
					if run.size() >= 3:
						break
					run = [c]

			if run.size() >= 3:
				groups.append(run)
				for c in run:
					used_uids[c["uid"]] = true
				remaining = remaining.filter(func(c): return not used_uids.has(c["uid"]))
				found = true
			else:
				var q = null
				var k = null
				var a = null
				for c in unique_by_rank:
					if c["rank"] == 12: q = c
					elif c["rank"] == 13: k = c
					elif c["rank"] == 1: a = c
				if q != null and k != null and a != null:
					var qka := [q, k, a]
					groups.append(qka)
					for c in qka:
						used_uids[c["uid"]] = true
					remaining = remaining.filter(func(c): return not used_uids.has(c["uid"]))
					found = true

	# 2. Sets of 3 or 4 from remaining naturals
	var rem_nat := naturals.filter(func(c): return not used_uids.has(c["uid"]))
	var by_rank := {}
	for c in rem_nat:
		var r: int = c["rank"]
		if not by_rank.has(r):
			by_rank[r] = []
		by_rank[r].append(c)

	for r in by_rank.keys():
		var distinct_suit: Array = []
		var s_seen := {}
		for c in by_rank[r]:
			if not s_seen.has(c["suit"]):
				s_seen[c["suit"]] = true
				distinct_suit.append(c)
		if distinct_suit.size() >= 3:
			groups.append(distinct_suit)
			for c in distinct_suit:
				used_uids[c["uid"]] = true

	# 3. Jokers to form Impure Sequences from 2-card near-runs
	rem_nat = naturals.filter(func(c): return not used_uids.has(c["uid"]))
	var rem_jokers := jokers.duplicate()
	for suit in SUITS:
		if rem_jokers.is_empty():
			break
		var list := rem_nat.filter(func(c): return c["suit"] == suit and not used_uids.has(c["uid"]))
		list.sort_custom(func(a, b): return a["rank"] < b["rank"])
		for i in range(list.size() - 1):
			if rem_jokers.is_empty():
				break
			var ca: Dictionary = list[i]
			var cb: Dictionary = list[i + 1]
			if used_uids.has(ca["uid"]) or used_uids.has(cb["uid"]):
				continue
			var diff: int = cb["rank"] - ca["rank"]
			if diff == 1 or diff == 2:
				var jk: Dictionary = rem_jokers.pop_back()
				groups.append([ca, cb, jk])
				used_uids[ca["uid"]] = true
				used_uids[cb["uid"]] = true
				used_uids[jk["uid"]] = true

	# 4. Remaining jokers to form Sets from pairs
	rem_nat = naturals.filter(func(c): return not used_uids.has(c["uid"]))
	var pair_by_rank := {}
	for c in rem_nat:
		var r: int = c["rank"]
		if not pair_by_rank.has(r):
			pair_by_rank[r] = []
		pair_by_rank[r].append(c)

	for r in pair_by_rank.keys():
		if rem_jokers.is_empty():
			break
		var distinct: Array = []
		var s_seen := {}
		for c in pair_by_rank[r]:
			if not s_seen.has(c["suit"]):
				s_seen[c["suit"]] = true
				distinct.append(c)
		if distinct.size() == 2:
			var jk: Dictionary = rem_jokers.pop_back()
			groups.append([distinct[0], distinct[1], jk])
			used_uids[distinct[0]["uid"]] = true
			used_uids[distinct[1]["uid"]] = true
			used_uids[jk["uid"]] = true

	# 5. Leftovers sorted cleanly by suit & rank
	var leftovers := pool.filter(func(c): return not used_uids.has(c["uid"]))
	if not leftovers.is_empty():
		leftovers.sort_custom(func(a, b):
			var ja: bool = a.get("is_printed_joker", false)
			var jb: bool = b.get("is_printed_joker", false)
			if ja != jb:
				return not ja
			if a["suit"] != b["suit"]:
				return SUITS.find(a["suit"]) < SUITS.find(b["suit"])
			return a["rank"] < b["rank"]
		)
		groups.append(leftovers)

	return groups

static func evaluate_ai_card_utility(hand: Array, candidate: Dictionary, wild_rank: int, mode: String) -> float:
	if is_wild_card(candidate, wild_rank, mode):
		return 100.0
	var score := 0.0
	var c_uid: int = candidate.get("uid", -1)
	var c_suit: String = candidate.get("suit", "")
	var c_rank: int = candidate.get("rank", 0)
	for c in hand:
		if c.get("uid", -2) == c_uid:
			continue
		if c.get("suit", "") == c_suit:
			var diff := absi(c.get("rank", 0) - c_rank)
			if diff == 1:
				score += 25.0
			elif diff == 2:
				score += 12.0
		if c.get("rank", 0) == c_rank and c.get("suit", "") != c_suit:
			score += 22.0
	return score

static func choose_ai_discard(hand: Array, wild_rank: int, mode: String, difficulty: String = "pro") -> Dictionary:
	if hand.is_empty():
		return {}
	var candidates := hand.filter(func(c): return not is_wild_card(c, wild_rank, mode))
	var pool: Array = candidates if not candidates.is_empty() else hand

	if difficulty == "casual" and randf() < 0.25:
		return pool[randi() % pool.size()]

	var worst_card: Dictionary = pool[0]
	var worst_score := INF
	for c in pool:
		var util := evaluate_ai_card_utility(hand, c, wild_rank, mode)
		var pts := float(card_base_points(c, wild_rank, mode))
		var keep_score := util - pts * 1.4
		if keep_score < worst_score:
			worst_score = keep_score
			worst_card = c
	return worst_card
