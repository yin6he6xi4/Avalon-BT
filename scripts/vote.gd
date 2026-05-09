extends Control

# 投票流程：每位玩家輪流私下投票，最後揭示結果

var _voter_idx:  int  = 0    # 目前輪到第幾位玩家
var _in_voting:  bool = false

# Phase: "pass" → 傳遞手機 | "vote" → 投票 | "result" → 結果
var _phase: String = "pass"
var _last_approved: bool = false

# Network
var _my_player_index: int = -1   # Set by member_waiting via scene meta or stored externally
var _votes_received: int  = 0

# UI 節點
var _pass_panel:   VBoxContainer
var _pass_label:   Label
var _ready_btn:    Button

var _vote_panel:   VBoxContainer
var _voter_label:  Label
var _approve_btn:  Button
var _reject_btn:   Button

var _result_panel:  VBoxContainer
var _result_label:  Label
var _result_detail: Label
var _next_btn:      Button

func _ready() -> void:
	GameManager.make_bg(self)
	_build_pass_ui()
	_build_vote_ui()
	_build_result_ui()

	if NetworkManager.is_host():
		NetworkManager.send_game_state("vote")
		NetworkManager.player_action_received.connect(_on_player_action_received)
		_show_pass()
	elif NetworkManager.is_member():
		# Member: show vote UI immediately for this player
		_my_player_index = get_meta("my_player_index", 0)
		_voter_label.text = "%s 的投票\n（只有你能看見，請誠實投票）" % \
			GameManager.players[_my_player_index]["name"] if \
			_my_player_index < GameManager.players.size() else "你的投票"
		_pass_panel.visible   = false
		_vote_panel.visible   = true
		_result_panel.visible = false
		NetworkManager.game_state_received.connect(_on_game_state_received)
	else:
		_show_pass()

# ── 傳遞手機畫面 ──────────────────────────────────────────────────────────────
func _build_pass_ui() -> void:
	_pass_panel = VBoxContainer.new()
	_pass_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pass_panel.custom_minimum_size = Vector2(560, 0)
	_pass_panel.offset_left   = -280
	_pass_panel.offset_right  =  280
	_pass_panel.offset_top    = -200
	_pass_panel.offset_bottom =  200
	_pass_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_pass_panel.add_theme_constant_override("separation", 24)
	add_child(_pass_panel)

	var header := GameManager.make_label("🗳  投票階段", 28, GameManager.COLOR_GOLD)
	_pass_panel.add_child(header)

	_pass_label = GameManager.make_label("", 22, GameManager.COLOR_TEXT)
	_pass_label.custom_minimum_size = Vector2(560, 120)
	_pass_panel.add_child(_pass_label)

	_ready_btn = GameManager.make_button("我準備好了，開始投票", GameManager.COLOR_PANEL)
	_ready_btn.custom_minimum_size = Vector2(0, 64)
	_ready_btn.pressed.connect(_on_ready)
	_pass_panel.add_child(_ready_btn)

# ── 投票畫面 ──────────────────────────────────────────────────────────────────
func _build_vote_ui() -> void:
	_vote_panel = VBoxContainer.new()
	_vote_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_vote_panel.custom_minimum_size = Vector2(560, 0)
	_vote_panel.offset_left   = -280
	_vote_panel.offset_right  =  280
	_vote_panel.offset_top    = -240
	_vote_panel.offset_bottom =  240
	_vote_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_vote_panel.add_theme_constant_override("separation", 24)
	_vote_panel.visible = false
	add_child(_vote_panel)

	var header := GameManager.make_label("你的投票（秘密）", 26, GameManager.COLOR_GOLD)
	_vote_panel.add_child(header)

	_voter_label = GameManager.make_label("", 20, Color(0.7, 0.7, 0.7))
	_voter_label.custom_minimum_size = Vector2(560, 60)
	_vote_panel.add_child(_voter_label)

	_vote_panel.add_child(GameManager.make_separator())

	_approve_btn = GameManager.make_button("✓  贊成出任務", GameManager.COLOR_GOOD)
	_approve_btn.custom_minimum_size = Vector2(0, 80)
	_approve_btn.pressed.connect(func(): _cast_vote(true))
	_vote_panel.add_child(_approve_btn)

	_reject_btn = GameManager.make_button("✗  反對出任務", GameManager.COLOR_EVIL)
	_reject_btn.custom_minimum_size = Vector2(0, 80)
	_reject_btn.pressed.connect(func(): _cast_vote(false))
	_vote_panel.add_child(_reject_btn)

# ── 結果畫面 ──────────────────────────────────────────────────────────────────
func _build_result_ui() -> void:
	_result_panel = VBoxContainer.new()
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result_panel.custom_minimum_size = Vector2(580, 0)
	_result_panel.offset_left   = -290
	_result_panel.offset_right  =  290
	_result_panel.offset_top    = -260
	_result_panel.offset_bottom =  260
	_result_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_panel.add_theme_constant_override("separation", 20)
	_result_panel.visible = false
	add_child(_result_panel)

	var header := GameManager.make_label("🗳  投票結果", 28, GameManager.COLOR_GOLD)
	_result_panel.add_child(header)

	_result_label = GameManager.make_label("", 38, GameManager.COLOR_TEXT)
	_result_label.custom_minimum_size = Vector2(580, 100)
	_result_panel.add_child(_result_label)

	_result_detail = GameManager.make_label("", 20, Color(0.75, 0.75, 0.75))
	_result_panel.add_child(_result_detail)

	_result_panel.add_child(GameManager.make_separator())

	# 出任務隊伍
	var team_lbl := GameManager.make_label("本回合出任務成員：", 18, Color(0.6, 0.6, 0.6))
	_result_panel.add_child(team_lbl)

	var team_names: Array = []
	for idx in GameManager.current_team:
		team_names.append(GameManager.players[idx]["name"])
	var team_txt := GameManager.make_label("、".join(team_names), 20, GameManager.COLOR_GOOD)
	_result_panel.add_child(team_txt)

	_result_panel.add_child(GameManager.make_separator())

	_next_btn = GameManager.make_button("繼續 →", GameManager.COLOR_PANEL)
	_next_btn.custom_minimum_size = Vector2(0, 64)
	_next_btn.pressed.connect(_on_next)
	_result_panel.add_child(_next_btn)

# ── 流程邏輯 ──────────────────────────────────────────────────────────────────
func _show_pass() -> void:
	if _voter_idx >= GameManager.player_count:
		_show_result()
		return
	var player_name: String = GameManager.players[_voter_idx]["name"]
	_pass_label.text = "請將手機交給\n\n%s\n\n準備好後點擊下方按鈕" % player_name
	_pass_panel.visible = true
	_vote_panel.visible = false
	_result_panel.visible = false

func _on_ready() -> void:
	var player_name: String = GameManager.players[_voter_idx]["name"]
	_voter_label.text = "%s 的投票\n（只有你能看見，請誠實投票）" % player_name
	_pass_panel.visible = false
	_vote_panel.visible = true

func _cast_vote(approve: bool) -> void:
	if NetworkManager.is_member():
		NetworkManager.send_player_action(NetworkManager.ACTION_VOTE,
			{ "player_index": _my_player_index, "approve": approve })
		_vote_panel.visible = false
		_pass_panel.visible = false
		_result_panel.visible = false
		var waiting := GameManager.make_label("等待所有玩家投票...", 22, Color(0.7, 0.7, 0.7))
		waiting.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		add_child(waiting)
		return
	GameManager.submit_vote(_voter_idx, approve)
	_voter_idx += 1
	_show_pass()

func _show_result() -> void:
	var result := GameManager.resolve_vote()
	_pass_panel.visible   = false
	_vote_panel.visible   = false
	_result_panel.visible = true

	_last_approved = result["approved"]
	if _last_approved:
		_result_label.text = "✓  投票通過！"
		_result_label.add_theme_color_override("font_color", GameManager.COLOR_GOOD)
		_result_detail.text = "贊成 %d 票　反對 %d 票\n可以出任務了！" % [result["approve"], result["reject"]]
		_next_btn.text = "前往任務 →"
	else:
		_result_label.text = "✗  投票失敗"
		_result_label.add_theme_color_override("font_color", GameManager.COLOR_EVIL)
		var fail := GameManager.vote_fail_count
		_result_detail.text = "贊成 %d 票　反對 %d 票\n連續失敗 %d / 5 次\n領袖換為：%s" % [
			result["approve"], result["reject"], fail, GameManager.get_leader_name()]
		_next_btn.text = "換領袖，重新選人 →"

func _on_next() -> void:
	if _last_approved:
		get_tree().change_scene_to_file("res://scenes/mission.tscn")
	elif GameManager.vote_fail_count >= 5:
		if NetworkManager.is_host():
			var final_roles: Array = []
			for p in GameManager.players:
				final_roles.append({ "name": p["name"], "role": p["role"], "team": p["team"] })
			NetworkManager.send_game_end("evil", final_roles, -1)
		GameManager.final_winner = "evil"
		get_tree().change_scene_to_file("res://scenes/end_game.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/game_board.tscn")

# Host: collect votes arriving from Member devices
func _on_player_action_received(_peer_id: String, action_type: String, data: Dictionary) -> void:
	if action_type != NetworkManager.ACTION_VOTE:
		return
	var player_idx: int = data.get("player_index", -1)
	var approve: bool   = data.get("approve", false)
	if player_idx >= 0:
		GameManager.submit_vote(player_idx, approve)
		_votes_received += 1
		if _votes_received >= GameManager.player_count:
			NetworkManager.player_action_received.disconnect(_on_player_action_received)
			_voter_idx = GameManager.player_count
			_show_result()

# Member: apply game state update (vote_result phase) to show result
func _on_game_state_received(payload: Dictionary) -> void:
	var phase: String = payload.get("phase", "")
	if phase != "vote_result":
		return
	NetworkManager.game_state_received.disconnect(_on_game_state_received)
	# Sync Member's local GameManager state from payload
	GameManager.vote_fail_count = payload.get("vote_fail_count", GameManager.vote_fail_count)
	GameManager.current_leader  = payload.get("current_leader", GameManager.current_leader)
	# Show a simple result message then navigate
	get_tree().change_scene_to_file("res://scenes/member_waiting.tscn")
