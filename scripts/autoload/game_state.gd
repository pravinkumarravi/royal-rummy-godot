extends Node

const SAVE_PATH := "user://royal_rummy_save.cfg"

var player_name: String = "Player"
var chips: int = 12500
var games_played: int = 0
var games_won: int = 0
var best_win_streak: int = 0
var current_streak: int = 0
var last_daily_bonus_day: int = -1

# Match configuration selected in Main Menu
var selected_mode: String = "indian" # "indian" or "classic"
var selected_player_count: int = 4 # 2, 3, 4
var selected_difficulty: String = "pro" # "casual", "pro", "master"
var active_table_id: String = ""
var active_online_players: Array[String] = []

func _ready() -> void:
	load_data()

func load_data() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = cfg.get_value("profile", "name", "Player")
	chips = cfg.get_value("profile", "chips", 12500)
	games_played = cfg.get_value("stats", "played", 0)
	games_won = cfg.get_value("stats", "won", 0)
	best_win_streak = cfg.get_value("stats", "best_streak", 0)
	current_streak = cfg.get_value("stats", "streak", 0)
	last_daily_bonus_day = cfg.get_value("bonus", "last_day", -1)
	AudioManager.set_sfx_enabled(cfg.get_value("audio", "sfx", true))
	AudioManager.set_bgm_enabled(cfg.get_value("audio", "bgm", true))

func save_data() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("profile", "chips", chips)
	cfg.set_value("stats", "played", games_played)
	cfg.set_value("stats", "won", games_won)
	cfg.set_value("stats", "best_streak", best_win_streak)
	cfg.set_value("stats", "streak", current_streak)
	cfg.set_value("bonus", "last_day", last_daily_bonus_day)
	cfg.set_value("audio", "sfx", AudioManager.sfx_enabled)
	cfg.set_value("audio", "bgm", AudioManager.bgm_enabled)
	cfg.save(SAVE_PATH)

func record_round_result(human_won: bool, chip_delta: int) -> void:
	games_played += 1
	if human_won:
		games_won += 1
		current_streak += 1
		best_win_streak = max(best_win_streak, current_streak)
	else:
		current_streak = 0
	chips = max(0, chips + chip_delta)
	save_data()

func can_claim_daily_bonus() -> bool:
	var today := int(Time.get_unix_time_from_system() / 86400.0)
	return today > last_daily_bonus_day

func claim_daily_bonus() -> int:
	if not can_claim_daily_bonus():
		return 0
	var today := int(Time.get_unix_time_from_system() / 86400.0)
	last_daily_bonus_day = today
	var reward := 1500
	chips += reward
	save_data()
	return reward
