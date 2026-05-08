extends Node

# ── Signals ─────────────────────────────────────────────────────────────────
signal vote_completed(approved: bool, approve_count: int, reject_count: int)
signal mission_completed(success: bool, fail_count: int)

# ── Constants ────────────────────────────────────────────────────────────────
const COLOR_BG     := Color(0.102, 0.102, 0.180)  # #1a1a2e
const COLOR_GOOD   := Color(0.290, 0.565, 0.851)  # #4a90d9
const COLOR_EVIL   := Color(0.906, 0.298, 0.235)  # #e74c3c
const COLOR_GOLD   := Color(0.953, 0.612, 0.071)  # #f39c12
const COLOR_TEXT   := Color(1.0, 1.0, 1.0)
const COLOR_PANEL  := Color(0.173, 0.243, 0.314)  # #2c3e50
const COLOR_DARK   := Color(0.08, 0.08, 0.14)

const ROLES := {
	"merlin":   { "name_zh": "梅林",          "team": "good", "info": "能看見邪惡玩家（莫德雷德除外）" },
	"percival": { "name_zh": "派西維爾",       "team": "good", "info": "能看見梅林（與莫甘娜的拇指）" },
	"loyal":    { "name_zh": "亞瑟的忠誠",     "team": "good", "info": "無特殊能力，支持正義" },
	"assassin": { "name_zh": "刺客",           "team": "evil", "info": "正義方獲勝時可指認梅林逆轉勝" },
	"morgana":  { "name_zh": "莫甘娜",         "team": "evil", "info": "辨識階段假扮梅林混淆派西維爾" },
	"minion":   { "name_zh": "莫德雷德的爪牙", "team": "evil", "info": "無特殊能力，效忠邪惡" },
}

# 各人數角色配置 (good roles, evil roles)
const ROLE_POOLS := {
	5: { "good": ["merlin", "loyal",    "loyal"],          "evil": ["assassin", "minion"]   },
	6: { "good": ["merlin", "percival", "loyal", "loyal"], "evil": ["assassin", "morgana"]  },
}

# 各回合任務人數 [回合1..5]
const MISSION_SIZES := {
	5: [2, 3, 2, 3, 3],
	6: [2, 3, 4, 3, 4],
}

# ── Game State ───────────────────────────────────────────────────────────────
var player_count:    int   = 5
var players:         Array = []   # [{ name, role, team }]
var current_round:   int   = 0   # 0-indexed (0 = 第1回合)
var current_leader:  int   = 0
var vote_fail_count: int   = 0   # 連續投票失敗次數
var mission_results: Array = []  # Array[bool] true=成功
var current_team:    Array = []  # Array[int] 出任務的玩家 index
var assassin_index:  int   = -1

# 本回合暫存
var _votes:         Dictionary = {}  # { player_index: bool }
var _mission_cards: Array      = []  # Array[bool]

# 最終勝者 (assassination 後確認)
var final_winner: String = ""  # "good" | "evil"

# ── Setup ────────────────────────────────────────────────────────────────────
func setup_game(count: int, names: Array, roles: Array) -> void:
	player_count = count
	players.clear()
	for i in count:
		players.append({
			"name": names[i],
			"role": roles[i],
			"team": ROLES[roles[i]]["team"],
		})
	assassin_index = -1
	for i in count:
		if players[i]["role"] == "assassin":
			assassin_index = i
	current_round   = 0
	current_leader  = 0
	vote_fail_count = 0
	mission_results.clear()
	current_team.clear()
	_votes.clear()
	_mission_cards.clear()
	final_winner = ""

# ── Accessors ────────────────────────────────────────────────────────────────
func get_mission_size() -> int:
	return MISSION_SIZES[player_count][current_round]

func get_leader_name() -> String:
	return players[current_leader]["name"]

func get_good_wins() -> int:
	return mission_results.count(true)

func get_evil_wins() -> int:
	return mission_results.count(false)

func has_role(role: String) -> bool:
	for p in players:
		if p["role"] == role:
			return true
	return false

# ── Team ─────────────────────────────────────────────────────────────────────
func set_team(team: Array) -> void:
	current_team = team.duplicate()

# ── Voting ───────────────────────────────────────────────────────────────────
func submit_vote(player_idx: int, approve: bool) -> void:
	_votes[player_idx] = approve

func resolve_vote() -> Dictionary:
	var approve := 0
	var reject  := 0
	for v in _votes.values():
		if v: approve += 1
		else: reject  += 1
	var approved := approve > reject
	if approved:
		vote_fail_count = 0
	else:
		vote_fail_count += 1
		current_leader = (current_leader + 1) % player_count
	_votes.clear()
	vote_completed.emit(approved, approve, reject)
	return { "approved": approved, "approve": approve, "reject": reject }

# ── Mission ──────────────────────────────────────────────────────────────────
func submit_mission_card(success: bool) -> void:
	_mission_cards.append(success)

func resolve_mission() -> Dictionary:
	var fail_count := 0
	for card in _mission_cards:
		if not card: fail_count += 1
	var success := fail_count == 0
	mission_results.append(success)
	_mission_cards.clear()
	mission_completed.emit(success, fail_count)
	return { "success": success, "fail_count": fail_count }

func advance_round() -> void:
	current_round  += 1
	current_leader  = (current_leader + 1) % player_count

# ── Win Check ────────────────────────────────────────────────────────────────
# Returns: "" (繼續) | "assassination" (正義方贏，進刺殺) | "evil" (邪惡方勝)
func check_winner() -> String:
	if vote_fail_count >= 5:
		return "evil"
	if get_evil_wins() >= 3:
		return "evil"
	if get_good_wins() >= 3:
		return "assassination"
	return ""

func resolve_assassination(target_idx: int) -> String:
	if players[target_idx]["role"] == "merlin":
		final_winner = "evil"
	else:
		final_winner = "good"
	return final_winner

# ── UI Helpers ───────────────────────────────────────────────────────────────
func make_bg(parent: Node) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = COLOR_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.z_index = -1
	parent.add_child(bg)
	return bg

func make_label(text: String, size: int = 20, color: Color = COLOR_TEXT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl

func make_button(text: String, bg_color: Color = COLOR_PANEL) -> Button:
	var btn := Button.new()
	btn.text = text
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_corner_radius_all(8)
	style.content_margin_left   = 20
	style.content_margin_right  = 20
	style.content_margin_top    = 14
	style.content_margin_bottom = 14
	btn.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = bg_color.lightened(0.15)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_font_size_override("font_size", 20)
	return btn

func make_separator() -> Control:
	var sep := HSeparator.new()
	sep.custom_minimum_size = Vector2(0, 12)
	return sep
